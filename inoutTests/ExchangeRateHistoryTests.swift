import CoreData
import XCTest
@testable import `inout`

final class ExchangeRateHistoryTests: XCTestCase {
    func testDatedRatesPersistReplaceAndDelete() throws {
        let start = Calendar.current.startOfDay(for: Date())
        let later = Calendar.current.date(byAdding: .day, value: 1, to: start)!
        var history = ExchangeRateHistory()
        history.set(2, from: "USD", to: "EUR", starting: later)
        history.set(3, from: "USD", to: "EUR", starting: start)
        history.set(4, from: "USD", to: "EUR", starting: later.addingTimeInterval(60))
        history.set(-1, from: "USD", to: "EUR", starting: later)
        history.set(0, from: "USD", to: "EUR", starting: later)
        history = try ExchangeRateHistory(data: JSONEncoder().encode(history))
        XCTAssertEqual(history.entries.count, 2)
        XCTAssertEqual(history.rate(from: "USD", to: "EUR", on: start.addingTimeInterval(-1)), NSDecimalNumber(string: "0.92"))
        XCTAssertEqual(history.rate(from: "USD", to: "EUR", on: start), NSDecimalNumber(string: "3"))
        XCTAssertEqual(history.rate(from: "USD", to: "EUR", on: later), NSDecimalNumber(string: "4"))
        XCTAssertEqual(history.rate(from: "EUR", to: "USD", on: later), NSDecimalNumber(string: "1.08"))
        if let latest = history.entries.first { history.remove(latest) }
        XCTAssertEqual(history.rate(from: "USD", to: "EUR", on: later), NSDecimalNumber(string: "3"))
    }

    func testMonthlyTotalsUseEachTransactionDateWithoutRewritingValues() throws {
        let pc = PersistenceController(inMemory: true)
        let ctx = pc.container.viewContext
        let rows = "Book,1000,JPY,Outcome,Books,,2025-03-01\nBook,1000,JPY,Outcome,Books,,2025-03-10\nBook,1000,JPY,Outcome,Books,,2025-03-20"
        _ = try CSVManager.importItemsFromCSV(rows, into: ctx)
        let request: NSFetchRequest<Item> = Item.fetchRequest()
        request.sortDescriptors = [NSSortDescriptor(key: "timestamp", ascending: true)]
        let items = try ctx.fetch(request)
        var history = ExchangeRateHistory()
        history.set(Decimal(string: "0.006")!, from: "JPY", to: "EUR", starting: items[1].timestamp!)
        history.set(Decimal(string: "0.007")!, from: "JPY", to: "EUR", starting: items[2].timestamp!)
        let totals = MonthlySummary.group(items, target: "EUR", history: history)
        XCTAssertEqual(totals.map(\.currency), ["EUR", "JPY"])
        XCTAssertEqual(totals.first?.expenses, NSDecimalNumber(string: "13"))
        XCTAssertEqual(totals.last?.expenses, NSDecimalNumber(string: "1000"))
        XCTAssertTrue(!ctx.hasChanges)
    }
}
