import CoreData
import XCTest
@testable import `inout`

final class MonthlySummaryTests: XCTestCase {
    func testUnavailableRatesStaySeparateAndCategoriesReconcile() throws {
        let pc = PersistenceController(inMemory: true)
        let ctx = pc.container.viewContext
        let csv = """
        Income,100,EUR,Income,Salary,,2025-01-02
        Lunch,10.50,USD,Outcome,Food,,2025-01-03
        Snack,2,EUR,Outcome,,,2025-01-04
        Book,1000,JPY,Outcome,Books,,2025-01-05
        Train,20,EUR,Outcome,Travel,,2025-02-02
        """
        _ = try CSVManager.importItemsFromCSV(csv, into: ctx)
        let request: NSFetchRequest<Item> = Item.fetchRequest()
        let summaries = MonthlySummary.group(try ctx.fetch(request), target: "EUR")
        XCTAssertEqual(summaries.map(\.currency), ["EUR", "EUR", "JPY"])
        XCTAssertEqual(summaries.first?.expenses, NSDecimalNumber(string: "20"))
        let january = summaries.dropFirst().first
        XCTAssertEqual(january?.categoryExpenses["Food"], NSDecimalNumber(string: "9.66"))
        XCTAssertEqual(january?.categoryExpenses["Uncategorized"], NSDecimalNumber(string: "2"))
        XCTAssertEqual(january?.expenses, NSDecimalNumber(string: "11.66"))
        XCTAssertEqual(january?.balance, NSDecimalNumber(string: "88.34"))
        XCTAssertEqual(summaries.last?.expenses, NSDecimalNumber(string: "1000"))
    }

    func testFormsKeepImportedCurrencies() {
        XCTAssertTrue(CurrencyConverter.options(including: "JPY").contains("JPY"))
        XCTAssertEqual(CurrencyConverter.options(including: "EUR").filter { $0 == "EUR" }.count, 1)
        XCTAssertTrue(CurrencyConverter.supportedCurrencies.contains(CurrencyConverter.defaultCurrency))
    }

    func testTrendKeepsMissingMonthsAndCurrenciesSeparate() throws {
        let pc = PersistenceController(inMemory: true)
        let ctx = pc.container.viewContext
        let rows = """
        Coffee,3,EUR,Outcome,Food,,2025-12-11
        Salary,15,EUR,Income,Salary,,2026-02-04
        Book,10,EUR,Outcome,Books,,2026-02-05
        Refund,-2,EUR,Outcome,Travel,,2026-02-06
        Foreign,20,JPY,Outcome,Travel,,2026-03-04
        """
        _ = try CSVManager.importItemsFromCSV(rows, into: ctx)
        let request: NSFetchRequest<Item> = Item.fetchRequest()
        let summaries = MonthlySummary.group(try ctx.fetch(request), target: "EUR")
        let trend = MonthlySummary.trend(summaries, currency: "EUR")
        XCTAssertEqual(trend.map { Calendar.current.component(.month, from: $0.month) }, [9, 10, 11, 12, 1, 2])
        XCTAssertEqual(trend.map { $0.expenses.intValue }, [0, 0, 0, 3, 0, 8])
        XCTAssertEqual(trend.last?.income.intValue, 15)
        XCTAssertEqual(trend.last?.positiveCategoryTotal, 10)
        XCTAssertTrue(MonthlySummary.trend(summaries, currency: "GBP").isEmpty)
    }
}
