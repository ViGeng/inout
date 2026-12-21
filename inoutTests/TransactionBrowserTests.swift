import CoreData
import XCTest

@testable import `inout`

final class TransactionBrowserTests: XCTestCase {
    func testExpenseSearchIncludesReimbursableExpenses() throws {
        let context = PersistenceController(inMemory: true).container.ledgerContext
        let expense = Item(context: context)
        expense.type = "Outcome"
        let trip = Item(context: context)
        trip.type = Item.reimbursableType
        trip.amount = 40
        let income = Item(context: context)
        income.type = "Income"
        let items = [expense, trip, income]

        var browser = TransactionBrowser()
        browser.search = "expense"
        XCTAssertEqual(browser.transactions(in: items), [expense, trip])
        browser.search = "reimbursable"
        XCTAssertEqual(browser.transactions(in: items), [trip])
        browser.switchTo(.outstanding)
        browser.search = "expense"
        XCTAssertEqual(browser.transactions(in: items), [trip])
    }

    func testSwitchingScopeAndViewingRecordsPreservesOneDraft() throws {
        var browser = TransactionBrowser()
        browser.switchTo(.schedules)
        browser.add()
        let draft = try XCTUnwrap(browser.draft)
        XCTAssertEqual(draft.cycleUnit, .month)
        draft.notes = "Streaming"
        draft.amount = "9.99"
        browser.switchTo(.activity)
        XCTAssertFalse(browser.composing)
        browser.add()
        XCTAssertTrue(browser.draft === draft)
        XCTAssertEqual(browser.draft?.notes, "Streaming")
        XCTAssertEqual(browser.draft?.amount, "9.99")
        browser.cancel()
        XCTAssertNil(browser.draft)
        browser.switchTo(.outstanding)
        browser.add()
        XCTAssertEqual(browser.draft?.type, Item.reimbursableType)
        XCTAssertNil(browser.draft?.cycleUnit)
    }

    func testSourceFiltersDoNotHideOutstandingPaymentsOrSchedules() throws {
        let context = PersistenceController(inMemory: true).container.ledgerContext
        let trip = Item(context: context)
        trip.type = Item.reimbursableType
        trip.amount = 40
        trip.markOneTime()
        let imported = Item(context: context)
        let pass = Subscription(context: context)
        pass.title = "Museum pass"
        let entry = Item(context: context)
        entry.link(to: pass)
        try context.save()
        let entries = [trip, imported, entry]
        var browser = TransactionBrowser()
        browser.origin = .oneTime
        XCTAssertEqual(browser.transactions(in: entries), [trip])
        browser.origin = .unknown
        XCTAssertEqual(browser.transactions(in: entries), [imported])
        browser.origin = .schedule
        XCTAssertEqual(browser.transactions(in: entries), [entry])
        browser.switchTo(.outstanding)
        XCTAssertEqual(browser.transactions(in: entries), [trip])
        browser.switchTo(.schedules)
        XCTAssertTrue(browser.transactions(in: entries).isEmpty)
        XCTAssertEqual(browser.plans(in: [pass]), [pass])
    }

    func testFollowingALinkUsesTheVisibleColumnOrReturnsToAnExistingDetail() throws {
        let context = PersistenceController(inMemory: true).container.ledgerContext
        let schedule = Subscription(context: context)
        let entry = Item(context: context)
        entry.link(to: schedule)
        try context.save()
        var browser = TransactionBrowser()
        browser.search = "No matches"
        browser.origin = .oneTime
        browser.follow(schedule, split: true)
        XCTAssertEqual(browser.scope, .schedules)
        XCTAssertEqual(browser.selection, schedule.objectID)
        browser.follow(entry, split: true)
        XCTAssertEqual(browser.scope, .activity)
        XCTAssertEqual(browser.selection, entry.objectID)
        XCTAssertEqual(browser.transactions(in: [entry]), [entry])
        browser.follow(entry, split: false)
        browser.follow(schedule, split: false)
        browser.follow(entry, split: false)
        XCTAssertEqual(browser.path, [entry.objectID])
    }
}
