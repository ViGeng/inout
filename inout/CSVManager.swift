import Foundation
import CoreData

// MARK: - CSV Helpers

struct CSVManager {
    struct Columns {
        static let header = ["title", "amount", "currency", "type", "category", "notes", "timestamp"]
        static let withRepayments = header + ["repayments"]
    }
    
    // Helper struct for category-type pairs
    private struct CategoryTypePair: Hashable {
        let name: String
        let type: String
    }

    // Export an array of Item to CSV string (photos are ignored)
    static func exportItemsToCSV(_ items: [Item]) -> String {
        var lines: [String] = []
        let includeRepayments = items.contains { ($0.repayments?.count ?? 0) > 0 }
        lines.append((includeRepayments ? Columns.withRepayments : Columns.header).joined(separator: ","))

        let iso = ISO8601DateFormatter()
        iso.formatOptions = [.withInternetDateTime, .withFractionalSeconds]

        for item in items {
            let title = csvEscape(item.title ?? "")
            let amount = csvEscape(item.amount?.stringValue ?? "")
            let currency = csvEscape(item.currency ?? "")
            let type = csvEscape(item.type ?? "")
            let category = csvEscape(item.category ?? "")
            let notes = csvEscape(item.notes ?? "")
            let ts = item.timestamp ?? Date()
            let timestamp = csvEscape(iso.string(from: ts))

            var row = [title, amount, currency, type, category, notes, timestamp]
            if includeRepayments {
                let payments = item.repaymentHistory.compactMap { payment -> String? in
                    guard let date = payment.timestamp, let value = payment.amount else { return nil }
                    return "\(iso.string(from: date))=\(value.stringValue)"
                }
                row.append(csvEscape(payments.joined(separator: "|")))
            }
            lines.append(row.joined(separator: ","))
        }

        return lines.joined(separator: "\n") + "\n"
    }

    /// All selected fields must match. With none selected, import every row.
    struct DuplicateCriteria {
        /// Check if the transaction amount matches
        let checkAmount: Bool
        /// Check if the transaction timestamp matches (within timeThreshold)
        let checkTimestamp: Bool  
        /// Check if the transaction title matches (case-insensitive)
        let checkTitle: Bool
        /// Check whether the transaction types match.
        let checkType: Bool
        /// Check if the transaction category matches (case-insensitive)
        let checkCategory: Bool
        /// Check if the transaction currency matches
        let checkCurrency: Bool
        /// Time threshold in seconds - transactions within this time range are considered to have the same timestamp
        let timeThreshold: TimeInterval
        
        static let `default` = DuplicateCriteria(
            checkAmount: true,
            checkTimestamp: true,
            checkTitle: true,
            checkType: true,
            checkCategory: false,
            checkCurrency: true,
            timeThreshold: 60
        )
    }
    
    typealias ImportResult = (imported: Int, skipped: Int, duplicates: Int)

    enum ImportSource {
        case file(URL)
        case generated(@Sendable () -> String)

        func read() throws -> String {
            switch self {
            case .file(let url):
                let access = url.startAccessingSecurityScopedResource()
                defer { if access { url.stopAccessingSecurityScopedResource() } }
                return try String(contentsOf: url, encoding: .utf8)
            case .generated(let generate):
                return generate()
            }
        }
    }

    static func importCSV(
        _ source: ImportSource, coordinator: NSPersistentStoreCoordinator, criteria: DuplicateCriteria
    ) async throws -> ImportResult {
        let context = LedgerContext(concurrencyType: .privateQueueConcurrencyType)
        context.persistentStoreCoordinator = coordinator
        return try await context.perform {
            try importRows(source.read(), into: context, duplicateCriteria: criteria)
        }
    }

    static func importItemsFromCSV(_ csv: String, into context: NSManagedObjectContext,
                                   duplicateCriteria: DuplicateCriteria = .default) throws -> ImportResult {
        try context.performAndWait {
            try importRows(csv, into: context, duplicateCriteria: duplicateCriteria)
        }
    }

    private static func importRows(_ csv: String, into context: NSManagedObjectContext,
                                   duplicateCriteria: DuplicateCriteria) throws -> ImportResult {
        var imported = 0
        var skipped = 0
        var duplicates = 0
        let hadChanges = context.hasChanges
        let dateFormats = [
            "yyyy-MM-dd'T'HH:mm:ss.SSSXXXXX",
            "yyyy-MM-dd'T'HH:mm:ssXXXXX",
            "yyyy-MM-dd HH:mm:ssZ",
            "yyyy-MM-dd"
        ]
        let dateFormatters: [DateFormatter] = dateFormats.map { fmt in
            let df = DateFormatter()
            df.locale = Locale(identifier: "en_US_POSIX")
            df.dateFormat = fmt
            return df
        }

        var categoryTypePairs: Set<CategoryTypePair> = []
        var index = DuplicateIndex(criteria: duplicateCriteria)
        if index.enabled {
            let request: NSFetchRequest<Item> = Item.fetchRequest()
            request.fetchBatchSize = 512
            for item in try context.fetch(request) {
                index.record(title: item.title, amount: item.amount, timestamp: item.timestamp,
                             currency: item.currency, type: item.type, category: item.category)
            }
        }

        func parseDate(_ text: String) -> Date? {
            if text.utf8.count == 10 { return dateFormatters.last?.date(from: text) }
            return dateFormatters.lazy.compactMap { $0.date(from: text) }.first
        }

        var firstRow = true
        forEachRow(in: csv) { fields in
            let header = firstRow && matchesHeader(fields)
            firstRow = false
            if header { return }
            guard fields.count == Columns.header.count || fields.count == Columns.withRepayments.count,
                  let amount = AmountParser.parse(fields[1]),
                  let dateText = emptyToNil(fields[6]),
                  let timestamp = parseDate(dateText) else {
                skipped += 1
                return
            }

            let title = emptyToNil(fields[0])
            let finalCurrency = emptyToNil(fields[2])?.uppercased() ?? CurrencyConverter.localCurrencyCode
            let category = emptyToNil(fields[4])
            let notes = fields[5].isEmpty ? nil : fields[5]
            let finalType: String
            switch emptyToNil(fields[3])?.lowercased() {
            case "income", "in": finalType = "Income"
            case "outcome", "out", "expense", nil: finalType = "Outcome"
            case "reimbursable": finalType = Item.reimbursableType
            default:
                skipped += 1
                return
            }

            if index.contains(title: title, amount: amount, timestamp: timestamp,
                              currency: finalCurrency, type: finalType, category: category) {
                duplicates += 1
                return
            }

            // Create Item
            let newItem = Item(context: context)
            newItem.title = title
            newItem.amount = amount
            newItem.currency = finalCurrency
            newItem.type = finalType
            newItem.category = category
            newItem.notes = notes
            newItem.timestamp = timestamp

            do {
                try Item.validatePayment(type: finalType, amount: amount, currency: finalCurrency, date: timestamp)
                if fields.count == Columns.withRepayments.count, let history = emptyToNil(fields[7]) {
                    for entry in history.split(separator: "|", omittingEmptySubsequences: false) {
                        let pair = entry.components(separatedBy: "=")
                        guard pair.count == 2, let date = parseDate(pair[0]), let value = AmountParser.parse(pair[1])
                        else { throw CocoaError(.fileReadCorruptFile) }
                        try newItem.addRepayment(amount: value, date: date)
                    }
                }
            } catch {
                context.delete(newItem)
                skipped += 1
                return
            }

            index.record(title: title, amount: amount, timestamp: timestamp,
                         currency: finalCurrency, type: finalType, category: category)
            if let category {
                categoryTypePairs.insert(CategoryTypePair(name: category, type: Item.categoryType(for: finalType)))
            }
            imported += 1
        }

        guard imported > 0 else {
            // Discard rejected rows without rolling back edits that predate the import.
            if hadChanges {
                context.processPendingChanges()
            } else if context.hasChanges {
                context.rollback()
            }
            return (0, skipped, duplicates)
        }
        if !categoryTypePairs.isEmpty {
            let request: NSFetchRequest<Category> = Category.fetchRequest()
            for category in try context.fetch(request) {
                categoryTypePairs.remove(CategoryTypePair(name: category.name ?? "", type: category.type ?? ""))
            }
            for pair in categoryTypePairs {
                let category = Category(context: context)
                category.name = pair.name
                category.type = pair.type
            }
        }
        try context.save()
        return (imported: imported, skipped: skipped, duplicates: duplicates)
    }

    private struct DuplicateIndex {
        struct Key: Hashable {
            let title: String?
            let amount: Decimal?
            let currency: String?
            let type: String?
            let category: String?
            let day: Date?
            var bucket = 0
        }

        let criteria: DuplicateCriteria
        var entries: [Key: [Date]] = [:]

        var enabled: Bool {
            criteria.checkAmount || criteria.checkTimestamp || criteria.checkTitle ||
            criteria.checkCurrency || criteria.checkType || criteria.checkCategory
        }

        var compareTime: Bool { criteria.checkTimestamp && criteria.timeThreshold < 86400 }

        func key(title: String?, amount: NSDecimalNumber?, timestamp: Date?,
                 currency: String?, type: String?, category: String?) -> Key {
            Key(title: criteria.checkTitle ? (title ?? "").trimmingCharacters(in: .whitespacesAndNewlines).lowercased() : nil,
                amount: criteria.checkAmount ? amount?.decimalValue : nil,
                currency: criteria.checkCurrency ? currency : nil,
                type: criteria.checkType ? type : nil,
                category: criteria.checkCategory ? (category ?? "").trimmingCharacters(in: .whitespacesAndNewlines).lowercased() : nil,
                day: criteria.checkTimestamp && !compareTime ? timestamp.map(Calendar.current.startOfDay) : nil)
        }

        // A matching time can only be in the same interval or a neighboring one.
        func bucket(for date: Date) -> Int {
            Int(floor(date.timeIntervalSinceReferenceDate / max(1, criteria.timeThreshold)))
        }

        mutating func record(title: String?, amount: NSDecimalNumber?, timestamp: Date?,
                             currency: String?, type: String?, category: String?) {
            guard enabled else { return }
            var key = key(title: title, amount: amount, timestamp: timestamp,
                          currency: currency, type: type, category: category)
            if compareTime {
                guard let timestamp else { return }
                key.bucket = bucket(for: timestamp)
                entries[key, default: []].append(timestamp)
            } else {
                entries[key] = []
            }
        }

        func contains(title: String?, amount: NSDecimalNumber?, timestamp: Date,
                      currency: String, type: String, category: String?) -> Bool {
            guard enabled else { return false }
            var key = key(title: title, amount: amount, timestamp: timestamp,
                          currency: currency, type: type, category: category)
            guard compareTime else { return entries[key] != nil }
            let current = bucket(for: timestamp)
            for interval in (current - 1)...(current + 1) {
                key.bucket = interval
                if let dates = entries[key], dates.contains(where: {
                    abs($0.timeIntervalSince(timestamp)) <= criteria.timeThreshold
                }) { return true }
            }
            return false
        }
    }

    private static func matchesHeader(_ header: [String]) -> Bool {
        let lower = header.map { $0.trimmingCharacters(in: .whitespacesAndNewlines).lowercased() }
        return lower == Columns.header || lower == Columns.withRepayments
    }

    private static func emptyToNil(_ s: String) -> String? {
        let t = s.trimmingCharacters(in: .whitespacesAndNewlines)
        return t.isEmpty ? nil : t
    }

    // Escape field for CSV (wrap in quotes if needed, escape quotes by doubling)
    private static func csvEscape(_ field: String) -> String {
        guard field.contains(where: { $0 == "," || $0.isNewline || $0 == "\"" }) else { return field }
        return "\"" + field.replacingOccurrences(of: "\"", with: "\"\"") + "\""
    }

    // Emit one logical record at a time. An empty field array marks a malformed record.
    private static func forEachRow(in csv: String, _ consume: ([String]) -> Void) {
        enum State { case unquoted, quoted, afterQuote, invalid }
        var state = State.unquoted
        var fields: [String] = []
        var field = ""

        func finishRow() {
            if state == .invalid || state == .quoted {
                consume([])
            } else if !fields.isEmpty || !field.isEmpty || state == .afterQuote {
                fields.append(field)
                consume(fields)
            }
            fields.removeAll(keepingCapacity: true)
            field = ""
            state = .unquoted
        }

        for ch in csv.dropFirst(csv.first == "\u{FEFF}" ? 1 : 0) {
            if state == .quoted {
                if ch == "\"" { state = .afterQuote } else { field.append(ch) }
            } else if ch.isNewline {
                finishRow()
            } else if state == .invalid {
                continue
            } else if ch == "," {
                fields.append(field)
                field = ""
                state = .unquoted
            } else if ch == "\"" && state == .afterQuote {
                field.append(ch)
                state = .quoted
            } else if ch == "\"" && field.isEmpty {
                state = .quoted
            } else if ch == "\"" || state == .afterQuote {
                state = .invalid
            } else {
                field.append(ch)
            }
        }
        finishRow()
    }
}
