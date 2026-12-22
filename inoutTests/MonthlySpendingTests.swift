import CoreData
import XCTest

@testable import `inout`

final class MonthlySpendingTests: XCTestCase {
    private let berlin = TimeZone(identifier: "Europe/Berlin")!

    func testCalendarMonthsFollowBothDaylightSavingTransitions() throws {
        for (start, end) in [
            ("2026-02-28T23:00:00Z", "2026-03-31T22:00:00Z"),
            ("2026-09-30T22:00:00Z", "2026-10-31T23:00:00Z"),
        ] {
            let first = try Date(start, strategy: .iso8601)
            let next = try Date(end, strategy: .iso8601)
            let query = MonthlySpendingQuery(target: "EUR", history: ExchangeRateHistory()) { range in
                XCTAssertEqual(range, first..<next)
                return [
                    .init(date: first - 1, amount: 100, currency: "EUR"),
                    .init(date: first, amount: 2, currency: "EUR"),
                    .init(date: next - 1, amount: 3, currency: "EUR"),
                    .init(date: next, amount: 200, currency: "EUR"),
                ]
            }
            let report = try query.summary(containing: first, timeZone: berlin)
            XCTAssertEqual(report, MonthlySpending(month: first, timeZone: "Europe/Berlin", netExpenses: ["EUR": 5]))
        }
    }

    func testSharedRulesNetRefundsAndKeepCurrenciesWithMissingRatesSeparate() throws {
        let day = try Date("2026-03-10T12:00:00Z", strategy: .iso8601)
        var calendar = Calendar(identifier: .gregorian)
        calendar.timeZone = berlin
        let entries: [MonthlySummary.Entry] = [
            .init(date: day, amount: 20, currency: "USD", refunded: 5, category: "Books"),
            .init(date: day, amount: -2, currency: "EUR"),
            .init(date: day, amount: 1500, currency: "JPY"),
            .init(date: day, amount: 100, currency: "EUR", kind: .income),
            .init(date: day, amount: 25, currency: "CHF", kind: .reimbursable),
        ]
        let history = ExchangeRateHistory()
        let dashboard = MonthlySummary.aggregate(entries, calendar: calendar, target: "EUR", history: history)
        XCTAssertEqual(dashboard.map(\.currency), ["EUR", "JPY"])
        let euros = try XCTUnwrap(dashboard.first)
        XCTAssertEqual(euros.income, 100)
        XCTAssertEqual(euros.categoryExpenses["Books"], NSDecimalNumber(string: "13.80"))
        let query = MonthlySpendingQuery(target: "EUR", history: history) { _ in entries }
        let report = try query.summary(containing: day, timeZone: berlin)
        XCTAssertEqual(report.netExpenses, ["EUR": 11.80, "JPY": 1500])
        XCTAssertEqual(report.netExpenses["EUR"], euros.expenses.decimalValue)
    }

    func testLocalFetchIsBoundedAndAppliesALaterRefundAtThePurchaseRate() throws {
        let controller = PersistenceController(inMemory: true)
        let context = controller.container.viewContext
        let start = try Date("2026-02-28T23:00:00Z", strategy: .iso8601)
        let end = try Date("2026-03-31T22:00:00Z", strategy: .iso8601)
        var calendar = Calendar(identifier: .gregorian)
        calendar.timeZone = berlin
        var history = ExchangeRateHistory()
        history.set(2, from: "USD", to: "EUR", starting: start, calendar: calendar)
        history.set(3, from: "USD", to: "EUR", starting: end, calendar: calendar)

        @discardableResult
        func insert(_ date: Date, _ amount: NSDecimalNumber, type: String? = "Outcome") -> Item {
            let item = Item(context: context)
            item.timestamp = date
            item.amount = amount
            item.type = type
            item.currency = "USD"
            item.notes = "Private note"
            item.category = "Books"
            return item
        }
        insert(start - 1, 100)
        let purchase = insert(start, 20)
        insert(start, 50, type: "Income")
        insert(start, 80, type: Item.reimbursableType)
        insert(end - 1, 3, type: nil)
        insert(end, 4)
        try purchase.addRepayment(amount: 5, date: end + 100)
        try context.save()
        context.reset()

        let fetched = try context.fetch(Item.monthlyPurchases(in: start..<end))
        XCTAssertEqual(fetched.compactMap(\.timestamp).sorted(), [start, end - 1])
        let query = MonthlySpendingQuery(context: context, target: "EUR", history: history)
        let march = try query.summary(containing: end - 1, timeZone: berlin)
        XCTAssertEqual(march.netExpenses, ["EUR": 36])
        let dashboard = MonthlySummary.group(fetched, target: "EUR", history: history, calendar: calendar)
        XCTAssertEqual(dashboard.first?.expenses, 36)
        let april = try query.summary(containing: end, timeZone: berlin)
        XCTAssertEqual(april.netExpenses, ["EUR": 12])
        let may = try query.summary(containing: Date("2026-05-10T12:00:00Z", strategy: .iso8601), timeZone: berlin)
        XCTAssertTrue(may.netExpenses.isEmpty)
        let data = try JSONEncoder().encode(march)
        let fields = try XCTUnwrap(JSONSerialization.jsonObject(with: data) as? [String: Any])
        XCTAssertEqual(Set(fields.keys), ["month", "timeZone", "netExpenses"])
        XCTAssertFalse(context.hasChanges)
    }
}
