import CoreData
import Foundation

extension MonthlySummary.Entry {
    fileprivate init?(_ item: Item, includeCategory: Bool) {
        guard let date = item.timestamp else { return nil }
        self.init(
            date: date,
            amount: item.amount ?? .zero,
            currency: item.currency,
            kind: item.isReimbursable ? .reimbursable : (item.type == "Income" ? .income : .expense),
            refunded: item.repaidAmount,
            category: includeCategory ? item.category : nil
        )
    }
}

extension MonthlySummary {
    static func group(
        _ items: some Sequence<Item>, target: String = CurrencyConverter.localCurrencyCode,
        history: ExchangeRateHistory = ExchangeRateHistory(), calendar: Calendar = .current
    ) -> [MonthlySummary] {
        let entries = items.lazy.compactMap { Entry($0, includeCategory: true) }
        return aggregate(entries, calendar: calendar, target: target, history: history)
    }
}

extension Item {
    static func monthlyPurchases(in range: Range<Date>) -> NSFetchRequest<Item> {
        let request = Item.fetchRequest()
        request.predicate = NSPredicate(
            format: "timestamp >= %@ AND timestamp < %@ AND (type == nil OR (type != %@ AND type != %@))",
            range.lowerBound as NSDate, range.upperBound as NSDate, "Income", Item.reimbursableType
        )
        // Refunds apply to the purchase even when they arrive after this month.
        request.relationshipKeyPathsForPrefetching = ["repayments"]
        return request
    }
}

extension MonthlySpendingQuery {
    init(
        context: NSManagedObjectContext, target: String = CurrencyConverter.localCurrencyCode,
        history: ExchangeRateHistory
    ) {
        self.init(target: target, history: history) { range in
            try context.performAndWait {
                try context.fetch(Item.monthlyPurchases(in: range)).compactMap {
                    MonthlySummary.Entry($0, includeCategory: false)
                }
            }
        }
    }
}
