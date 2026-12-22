import Foundation

struct MonthlySummary: Identifiable {
    struct Entry {
        enum Kind { case income, expense, reimbursable }

        let date: Date
        let amount: NSDecimalNumber
        let currency: String?
        var kind: Kind = .expense
        var refunded: NSDecimalNumber = .zero
        var category: String?
    }

    struct ID: Hashable {
        let month: Date
        let currency: String
    }

    let id: ID
    var month: Date { id.month }
    var currency: String { id.currency }
    var income = NSDecimalNumber.zero
    var expenses = NSDecimalNumber.zero
    var balance: NSDecimalNumber { income.subtracting(expenses) }
    var categoryExpenses: [String: NSDecimalNumber] = [:]

    static func aggregate(
        _ entries: some Sequence<Entry>, calendar: Calendar,
        target: String, history: ExchangeRateHistory
    ) -> [MonthlySummary] {
        var summaries: [ID: MonthlySummary] = [:]
        for entry in entries where entry.kind != .reimbursable {
            guard let month = calendar.dateInterval(of: .month, for: entry.date)?.start else { continue }
            let value = CurrencyConverter.summaryAmount(
                entry.amount.subtracting(entry.refunded), from: entry.currency,
                to: target, on: entry.date, history: history
            )
            let id = ID(month: month, currency: value.currency)
            summaries[id, default: MonthlySummary(id: id)].add(value.amount, entry: entry)
        }
        return summaries.values.sorted {
            $0.month == $1.month ? $0.currency < $1.currency : $0.month > $1.month
        }
    }

    static func trend(_ summaries: [MonthlySummary], currency: String, calendar: Calendar = .current)
        -> [MonthlySummary]
    {
        let matching = summaries.filter { $0.currency == currency }
        guard let latest = matching.map(\.month).max() else { return [] }
        return (-5...0).compactMap { offset in
            guard let date = calendar.date(byAdding: .month, value: offset, to: latest) else { return nil }
            return matching.first { $0.month == date } ?? MonthlySummary(id: ID(month: date, currency: currency))
        }
    }

    var positiveCategoryTotal: Double {
        categoryExpenses.values.reduce(0) { $0 + max(0, $1.doubleValue) }
    }

    private mutating func add(_ amount: NSDecimalNumber, entry: Entry) {
        if entry.kind == .income {
            income = income.adding(amount)
        } else {
            guard amount != .zero else { return }
            expenses = expenses.adding(amount)
            let name = entry.category?.trimmingCharacters(in: .whitespacesAndNewlines) ?? ""
            let key = name.isEmpty ? "Uncategorized" : name
            categoryExpenses[key] = (categoryExpenses[key] ?? .zero).adding(amount)
        }
    }
}
