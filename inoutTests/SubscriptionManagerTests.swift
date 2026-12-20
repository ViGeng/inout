import CoreData
import XCTest
@testable import `inout`
import class `inout`.Subscription

final class SubscriptionManagerTests: XCTestCase {
    private func date(_ year: Int, _ month: Int, _ day: Int, hour: Int = 12) -> Date {
        Calendar.current.date(from: DateComponents(year: year, month: month, day: day, hour: hour))!
    }

    private func subscription(in context: NSManagedObjectContext) -> Subscription {
        let subscription = Subscription(context: context)
        subscription.startDate = date(2024, 1, 31)
        subscription.title = "Music"
        subscription.amount = NSDecimalNumber(string: "8.99")
        subscription.currency = "EUR"
        subscription.type = "Outcome"
        subscription.cycleCount = 1
        subscription.cycleUnit = "month"
        return subscription
    }

    func testCatchUpEndsInclusivelyAndDoesNotRepeat() throws {
        let pc = PersistenceController(inMemory: true)
        let context = pc.container.viewContext
        let plan = subscription(in: context)
        plan.endDate = date(2024, 3, 31, hour: 0)
        try SubscriptionManager.generateTransactions(in: context, now: date(2024, 1, 30))
        XCTAssertNil(plan.lastGeneratedDate)
        try SubscriptionManager.generateTransactions(in: context, now: date(2024, 2, 29))
        XCTAssertEqual(plan.lastGeneratedDate, date(2024, 2, 29))
        for _ in 0..<2 {
            try SubscriptionManager.generateTransactions(in: context, now: date(2024, 5, 1))
        }
        let request: NSFetchRequest<Item> = Item.fetchRequest()
        let items = try context.fetch(request)
        XCTAssertEqual(items.compactMap { $0.timestamp }.sorted(),
                       [date(2024, 1, 31), date(2024, 2, 29), date(2024, 3, 31)])
        XCTAssertTrue(items.allSatisfy { $0.amount == plan.amount && $0.currency == "EUR" && $0.type == "Outcome" })
        XCTAssertEqual(plan.lastGeneratedDate, date(2024, 3, 31))
    }

    func testAnnualRenewalReturnsToLeapDayAfterThreeShorterYears() throws {
        let context = PersistenceController(inMemory: true).container.ledgerContext
        let plan = subscription(in: context)
        plan.startDate = date(2024, 2, 29)
        plan.cycleUnit = "year"
        plan.endDate = date(2028, 2, 29, hour: 0)
        try SubscriptionManager.generateTransactions(in: context, now: date(2027, 3, 1))
        try context.rebuildProjections()
        try SubscriptionManager.generateTransactions(in: context, now: date(2029, 3, 1))
        let dates = try context.fetch(Item.transactionRequest).compactMap(\.timestamp)
        XCTAssertEqual(
            dates,
            [date(2028, 2, 29), date(2027, 2, 28), date(2026, 2, 28), date(2025, 2, 28), date(2024, 2, 29)])
    }

    func testMonthlySalaryKeepsCategoryAndNotesWithoutATitle() throws {
        let pc = PersistenceController(inMemory: true)
        let context = pc.container.viewContext
        let salary = subscription(in: context)
        salary.title = nil
        salary.category = "Salary"
        salary.type = "Income"
        salary.notes = "Payroll"
        salary.amount = 3500

        for _ in 0..<2 {
            try SubscriptionManager.generateTransactions(in: context, now: date(2024, 3, 31))
        }
        let items = try context.fetch(Item.fetchRequest()) as [Item]
        XCTAssertEqual(items.count, 3)
        for item in items {
            XCTAssertNil(item.title)
            XCTAssertEqual(item.type, "Income")
            XCTAssertEqual(item.category, "Salary")
            XCTAssertEqual(item.notes, "Payroll")
            XCTAssertEqual(item.currency, "EUR")
            XCTAssertEqual(item.amount, salary.amount)
        }
    }

    func testIntervalsAndInvalidSchedules() throws {
        let pc = PersistenceController(inMemory: true)
        let context = pc.container.viewContext
        let plan = subscription(in: context)
        plan.cycleCount = 2
        for (unit, expected) in [("Day", date(2024, 2, 2)), ("weekly", date(2024, 2, 14)),
                                 ("Month", date(2024, 3, 31)), ("year", date(2026, 1, 31))] {
            plan.cycleUnit = unit
            XCTAssertEqual(SubscriptionSchedule(plan)?.next(after: plan.startDate), expected)
        }
        plan.cycleUnit = "invalid"
        try SubscriptionManager.generateTransactions(in: context, now: date(2024, 6, 1))
        plan.cycleUnit = "Day"
        plan.cycleCount = 0
        try SubscriptionManager.generateTransactions(in: context, now: date(2024, 6, 1))
        let request: NSFetchRequest<Item> = Item.fetchRequest()
        let items = try context.fetch(request)
        XCTAssertTrue(items.isEmpty)
        XCTAssertNil(plan.lastGeneratedDate)
    }
}
