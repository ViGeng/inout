import SwiftUI
import CoreData

// MARK: - Binding Extension

/// An extension to create a binding to a non-optional value from an optional source.
/// If the source's wrapped value is `nil`, it provides a default value.
/// When the binding is updated, if the new value is the same as the default, the source is set to `nil`.
extension Binding where Value: Equatable {
    init(_ source: Binding<Value?>, replacingNilWith nilValue: Value) {
        self.init(
            get: { source.wrappedValue ?? nilValue },
            set: { newValue in
                if newValue == nilValue {
                    source.wrappedValue = nil
                } else {
                    source.wrappedValue = newValue
                }
            }
        )
    }
}

// MARK: - Date Formatter

/// A shared number formatter for handling decimal inputs consistently.
let decimalFormatter: NumberFormatter = {
    let formatter = NumberFormatter()
    formatter.numberStyle = .decimal
    formatter.maximumFractionDigits = 0
    formatter.minimumFractionDigits = 0
    return formatter
}()

/// A shared date formatter for displaying timestamps consistently across the app.
let itemFormatter: DateFormatter = {
    let formatter = DateFormatter()
    formatter.dateStyle = .short
    formatter.timeStyle = .short
    return formatter
}()

/// A shared date-only formatter (no time) for views where time is not relevant.
let dateOnlyFormatter: DateFormatter = {
    let formatter = DateFormatter()
    formatter.dateStyle = .short
    formatter.timeStyle = .none
    return formatter
}()

/// A shared date formatter for displaying month and year consistently across the app.
let monthYearFormatter: DateFormatter = {
    let formatter = DateFormatter()
    formatter.dateFormat = "MMMM"
    return formatter
}()

// MARK: - Grouping Helper

/// Groups a list of items by date.
/// - Parameter items: The list of items to group.
/// - Returns: A dictionary where the keys are dates and the values are the items for that date.
func groupItemsByDate(items: [Item]) -> [Date: [Item]] {
    let calendar = Calendar.current
    let groupedItems = Dictionary(grouping: items) { (item) -> Date in
        return calendar.startOfDay(for: item.timestamp ?? Date())
    }
    return groupedItems
}

extension NSManagedObjectContext {
    func saveWithHaptics() throws {
        do {
            try save()
            HapticManager.shared.playSuccess()
        } catch {
            rollback()
            throw error
        }
    }
}

// MARK: - Subscription Helpers

/// Human-friendly description for a subscription cycle (e.g., "monthly", "every 3 months").
func describeSubscriptionCycle(count: Int, unit: String) -> String {
    let n = max(1, count)
    guard let u = SubscriptionSchedule.Unit(unit)?.rawValue.lowercased() else { return "Unknown cycle" }
    if n == 1 {
        switch u {
        case "day": return "daily"
        case "week": return "weekly"
        case "year": return "yearly"
        default: return "monthly"
        }
    } else {
        let plural = u == "day" ? "days" : u == "week" ? "weeks" : u == "year" ? "years" : "months"
        return "every \(n) \(plural)"
    }
}

func renewalStatus(for subscription: Subscription, now: Date = Date()) -> String {
    guard let schedule = SubscriptionSchedule(subscription) else { return "—" }
    let previous = max(now, subscription.lastGeneratedDate ?? now)
    guard let next = schedule.next(after: previous) else { return "Ended" }
    let label = schedule.next(after: next) == nil ? "Final" : "Next"
    return "\(label): \(dateOnlyFormatter.string(from: next))"
}

/// Keep entered precision while displaying the user's decimal separator.
func displayAmount(_ amount: NSDecimalNumber?, currency: String?, income: Bool = false,
                   locale: Locale = .current) -> String {
    let value = amount ?? .zero
    var digits = value.stringValue
    if let dot = digits.firstIndex(of: "."), digits[dot...].count == 2 {
        digits += "0"
    }
    digits = digits.replacingOccurrences(of: ".", with: locale.decimalSeparator ?? ".")
    let prefix = income && value.compare(NSDecimalNumber.zero) == .orderedDescending ? "+" : ""
    return [prefix + digits, currency ?? ""].filter { !$0.isEmpty }.joined(separator: " ")
}
