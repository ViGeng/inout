import CoreData
import XCTest

@testable import `inout`

final class GlobalSearchTests: XCTestCase {
    func testBlankSearchReturnsNoRecords() {
        let context = PersistenceController(inMemory: true).container.viewContext
        let results = GlobalSearchResults(
            query: RecordSearch(" \n "), items: [Item(context: context)], schedules: [Subscription(context: context)],
            summaries: [MonthlySummary(id: .init(month: Date(), currency: "EUR"))],
            accounts: [AssetAccount(context: context)])

        XCTAssertTrue(results.isEmpty)
        XCTAssertTrue(results.transactions.isEmpty)
        XCTAssertTrue(results.schedules.isEmpty)
        XCTAssertTrue(results.months.isEmpty)
        XCTAssertTrue(results.assets.isEmpty)
    }

    func testCurrencyMatchesAllGroupsAndListsEachAccountOnce() {
        let context = PersistenceController(inMemory: true).container.viewContext
        let expense = Item(context: context)
        expense.type = "Outcome"
        expense.currency = "EUR"
        expense.timestamp = Date()
        expense.amount = 20
        let plan = Subscription(context: context)
        plan.currency = "EUR"
        let months = MonthlySummary.group([expense], target: "EUR")
        let account = AssetAccount(context: context)
        account.name = "Brokerage"
        let bank = AssetAccount(context: context)
        bank.name = "Bank"
        for name in ["Reserve", "Savings"] {
            let holding = Holding(context: context)
            holding.name = name
            holding.currency = "EUR"
            holding.account = account
        }
        func search(_ text: String) -> GlobalSearchResults {
            GlobalSearchResults(
                query: RecordSearch(text), items: [expense], schedules: [plan], summaries: months,
                accounts: [account, bank])
        }

        let results = search(" eur ")
        XCTAssertFalse(results.isEmpty)
        XCTAssertEqual(results.transactions, [expense])
        XCTAssertEqual(results.schedules, [plan])
        XCTAssertEqual(results.months.map(\.currency), ["EUR"])
        XCTAssertEqual(results.assets, [account])
        XCTAssertEqual(search("brokerage").assets, [account])
        XCTAssertEqual(search("reserve").assets, [account])
        XCTAssertTrue(search("unmatched").isEmpty)
    }

    func testSearchMatchesRepaymentStatusAndRemainingBalance() throws {
        let context = PersistenceController(inMemory: true).container.viewContext
        let date = Date()
        let deposit = Item(context: context)
        deposit.type = Item.reimbursableType
        deposit.timestamp = date
        deposit.amount = 50
        try deposit.addRepayment(amount: NSDecimalNumber(string: "12.50"), date: date)
        func search(_ text: String) -> GlobalSearchResults {
            GlobalSearchResults(
                query: RecordSearch(text), items: [deposit], schedules: [Subscription](),
                summaries: [], accounts: [AssetAccount]())
        }

        XCTAssertEqual(search("outstanding").transactions, [deposit])
        XCTAssertEqual(search("37,50").transactions, [deposit])
        try deposit.addRepayment(amount: deposit.remainingAmount, date: date)
        XCTAssertTrue(search("outstanding").isEmpty)
        XCTAssertEqual(search("settled").transactions, [deposit])
    }
}
