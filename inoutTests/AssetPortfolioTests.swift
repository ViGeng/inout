import CoreData
import XCTest

@testable import `inout`

final class AssetPortfolioTests: XCTestCase {
    private let start = Date(timeIntervalSinceReferenceDate: 700_000_000)
    private let calendar: Calendar = {
        var calendar = Calendar(identifier: .gregorian)
        calendar.timeZone = TimeZone(secondsFromGMT: 0)!
        return calendar
    }()

    private func holding(in account: AssetAccount, category: String, currency: String = "EUR") throws -> Holding {
        let context = try XCTUnwrap(account.managedObjectContext)
        let holding = Holding(context: context)
        holding.account = account
        holding.name = "Position"
        holding.category = category
        holding.currency = currency
        return holding
    }

    func testPortfolioCarriesBalancesForwardWithoutCombiningCurrencies() throws {
        let controller = PersistenceController(inMemory: true)
        let context = controller.container.viewContext
        let bank = AssetAccount(context: context)
        let brokerage = AssetAccount(context: context)
        let savings = try holding(in: bank, category: "Cash")
        let stock = try holding(in: brokerage, category: "Stocks")
        let cash = try holding(in: brokerage, category: "Cash")
        let fund = try holding(in: brokerage, category: "ETFs", currency: "USD")
        try savings.recordValue(100, on: start, calendar: calendar)
        try stock.recordValue(75, on: start + 172_800, calendar: calendar)
        try stock.recordValue(50, on: start, calendar: calendar)
        try cash.recordValue(NSDecimalNumber(string: "12.34"), on: start + 86_400, calendar: calendar)
        try fund.recordValue(500, on: start, calendar: calendar)
        try context.save()
        let values = try context.fetch(Valuation.fetchRequest())
        let portfolio = AssetPortfolio(values, currency: "EUR")
        let cashValue = Decimal(1234) / 100
        XCTAssertEqual(portfolio.balances.map(\.amount), [150, 150 + cashValue, 175 + cashValue])
        XCTAssertEqual(portfolio.change, 25 + cashValue)
        XCTAssertEqual(portfolio.allocation, ["Cash": 100 + cashValue, "Stocks": 75])
        XCTAssertEqual(AssetPortfolio(values, currency: "USD").total, 500)
        XCTAssertTrue(AssetPortfolio(values, currency: "GBP").balances.isEmpty)

        let request = Valuation.fetchRequest()
        request.predicate = NSPredicate(format: "holding.account == %@", brokerage)
        let account = AssetPortfolio(try context.fetch(request), currency: "EUR")
        XCTAssertEqual(account.total, 75 + cashValue)
        XCTAssertEqual(account.allocation, ["Cash": cashValue, "Stocks": 75])
    }

    func testSameDayCorrectionAndClosingValuePreserveHistory() throws {
        let controller = PersistenceController(inMemory: true)
        let context = controller.container.viewContext
        let account = AssetAccount(context: context)
        let gold = try holding(in: account, category: "Gold")
        try gold.recordValue(50, on: start, calendar: calendar)
        try context.save()
        try gold.recordValue(60, on: start + 60, calendar: calendar)
        try context.save()
        try gold.recordValue(0, on: start + 86_400, calendar: calendar)
        try context.save()
        let id = gold.objectID
        context.reset()
        let reopened = try XCTUnwrap(context.existingObject(with: id) as? Holding)
        XCTAssertEqual(reopened.valueHistory.compactMap(\.amount), [0, 60])
        let portfolio = AssetPortfolio(reopened.valueHistory, currency: "EUR")
        XCTAssertEqual(portfolio.balances.map(\.amount), [60, 0])
        XCTAssertEqual(portfolio.change, -60)
        XCTAssertTrue(portfolio.allocation.isEmpty)
        context.delete(try XCTUnwrap(reopened.account))
        try context.save()
        XCTAssertEqual(try context.count(for: Holding.fetchRequest()), 0)
        XCTAssertEqual(try context.count(for: Valuation.fetchRequest()), 0)
    }

    func testInvalidValuesDoNotChangeAnExistingHolding() throws {
        let controller = PersistenceController(inMemory: true)
        let context = controller.container.viewContext
        let cash = try holding(in: AssetAccount(context: context), category: "Cash")
        try cash.recordValue(100, on: start)
        try context.save()
        XCTAssertThrowsError(try cash.recordValue(-1, on: start))
        XCTAssertThrowsError(try cash.recordValue(.notANumber, on: start))
        XCTAssertThrowsError(try cash.recordValue(30, on: .distantFuture))
        XCTAssertFalse(context.hasChanges)
        XCTAssertEqual(cash.valueHistory.compactMap(\.amount), [100])
    }
}
