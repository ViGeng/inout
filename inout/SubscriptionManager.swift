import Foundation
import CoreData

struct SubscriptionSchedule {
    enum Unit: String, CaseIterable {
        case day = "Day", week = "Week", month = "Month", year = "Year"

        init?(_ value: String?) {
            switch value?.lowercased() {
            case "day", "daily": self = .day
            case "week", "weekly": self = .week
            case "month", "monthly": self = .month
            case "year", "yearly", "annually": self = .year
            default: return nil
            }
        }

        var component: Calendar.Component {
            switch self {
            case .day: return .day
            case .week: return .weekOfYear
            case .month: return .month
            case .year: return .year
            }
        }
    }

    private let start: Date
    private let end: Date?
    private let component: Calendar.Component
    private let count: Int
    private let calendar: Calendar

    init?(_ subscription: Subscription, calendar: Calendar = .current) {
        guard let start = subscription.startDate, let unit = Unit(subscription.cycleUnit),
              subscription.cycleCount > 0 else { return nil }
        self.start = start
        end = subscription.endDate
        component = unit.component
        count = Int(subscription.cycleCount)
        self.calendar = calendar
    }

    // Always count from the original start so a short February doesn't shift March.
    func next(after previous: Date?) -> Date? {
        var offset = 0
        if let previous, previous >= start {
            let elapsed = calendar.dateComponents([component], from: start, to: previous).value(for: component) ?? 0
            offset = max(0, elapsed / count) * count
        }
        guard var date = calendar.date(byAdding: component, value: offset, to: start) else { return nil }
        while let previous, date <= previous {
            offset += count
            guard let next = calendar.date(byAdding: component, value: offset, to: start),
                  next > date else { return nil }
            date = next
        }
        if let end, calendar.compare(date, to: end, toGranularity: .day) == .orderedDescending { return nil }
        return date
    }
}

enum SubscriptionManager {
    static func generateTransactions(in context: NSManagedObjectContext, now: Date = Date()) throws {
        let request: NSFetchRequest<Subscription> = Subscription.fetchRequest()
        for subscription in try context.fetch(request) {
            generateTransactions(for: subscription, now: now)
        }
        if context.hasChanges { try context.save() }
    }

    static func generateTransactions(for subscription: Subscription, now: Date = Date()) {
        guard let context = subscription.managedObjectContext,
              let schedule = SubscriptionSchedule(subscription),
              let amount = subscription.amount, let type = subscription.type else { return }

        while let date = schedule.next(after: subscription.lastGeneratedDate), date <= now {
            let item = Item(context: context)
            item.link(to: subscription)
            item.timestamp = date
            item.title = subscription.title
            item.amount = amount
            item.currency = subscription.currency
            item.type = type
            item.category = subscription.category
            item.notes = subscription.notes
            subscription.lastGeneratedDate = date
        }
    }
}
