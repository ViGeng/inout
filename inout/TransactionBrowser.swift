import CoreData
import Foundation

enum TransactionScope: String, CaseIterable {
    case activity = "Activity"
    case outstanding = "Outstanding"
    case schedules = "Schedules"
}

extension TransactionOrigin {
    var label: String {
        switch self {
        case .oneTime: return "One-time"
        case .schedule: return "From schedule"
        case .unknown: return "Unknown"
        }
    }
}

/// The list and the detail column share this state across layout changes.
struct TransactionBrowser {
    var scope = TransactionScope.activity
    var search = ""
    var origin: TransactionOrigin?
    var selection: NSManagedObjectID?
    var path: [NSManagedObjectID] = []
    private(set) var draft: TransactionDraft?
    private(set) var composing = false

    mutating func add() {
        if draft == nil {
            draft = TransactionDraft(repeating: scope == .schedules, reimbursable: scope == .outstanding)
        }
        composing = true
    }

    mutating func cancel() {
        draft = nil
        composing = false
    }

    mutating func select(_ id: NSManagedObjectID?) {
        selection = id
        composing = false
    }

    mutating func switchTo(_ next: TransactionScope) {
        guard scope != next else { return }
        scope = next
        search = ""
        select(nil)
    }

    mutating func reveal(_ record: NSManagedObject) {
        if record is Subscription {
            switchTo(.schedules)
        } else if let item = record as? Item {
            if scope != .outstanding || !item.isOutstanding { switchTo(.activity) }
            if origin != item.origin { origin = nil }
        }
        search = ""
        select(record.objectID)
    }

    mutating func follow(_ record: NSManagedObject, split: Bool) {
        if split {
            reveal(record)
        } else if let index = path.firstIndex(of: record.objectID) {
            path.removeSubrange((index + 1)...)
        } else {
            path.append(record.objectID)
        }
    }

    func transactions(in items: some Sequence<Item>) -> [Item] {
        guard scope != .schedules else { return [] }
        let query = RecordSearch(search)
        return items.filter { item in
            if scope == .outstanding {
                guard item.isOutstanding else { return false }
            } else if let origin, origin != item.origin {
                return false
            }
            if query.text.isEmpty { return true }
            return query.matches(
                item.amount, fields: item.title, item.category.nonblank(or: "Uncategorized"), item.notes,
                item.currency, item.type, item.type == "Outcome" ? "Expense" : nil,
                item.repaymentStatus?.rawValue
            ) || query.matches(item.remainingAmount)
        }
    }

    func plans(in schedules: some Sequence<Subscription>) -> [Subscription] {
        guard scope == .schedules else { return [] }
        let query = RecordSearch(search)
        return schedules.filter {
            query.matches(
                $0.amount, fields: $0.title, $0.category.nonblank(or: "Uncategorized"), $0.notes,
                $0.currency, $0.cycleUnit, $0.type, $0.type == "Outcome" ? "Expense" : nil
            )
        }
    }
}
