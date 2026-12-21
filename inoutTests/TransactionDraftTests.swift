import CoreData
import XCTest

@testable import `inout`

final class TransactionDraftTests: XCTestCase {
    func testSwitchingBackToNeverSavesOnlyTheEnteredTransaction() throws {
        let context = PersistenceController(inMemory: true).container.ledgerContext
        let draft = TransactionDraft()
        XCTAssertNil(draft.cycleUnit)
        draft.amount = "12,50"
        draft.currency = "EUR"
        draft.category = "Groceries"
        draft.notes = "Lunch"
        draft.cycleUnit = .week
        draft.cycleCount = 2
        draft.cycleUnit = nil
        XCTAssertFalse(context.hasChanges)

        let item = try XCTUnwrap(try draft.save(in: context) as? Item)
        XCTAssertEqual(item.origin, .oneTime)
        XCTAssertEqual(item.amount, NSDecimalNumber(string: "12.50"))
        XCTAssertEqual(item.currency, "EUR")
        XCTAssertEqual(item.category, "Groceries")
        XCTAssertEqual(item.notes, "Lunch")
        XCTAssertEqual(try context.count(for: Subscription.fetchRequest()), 0)
        XCTAssertEqual(try context.count(for: Item.fetchRequest()), 1)
    }

    func testSwitchingBackToMonthlyKeepsIntervalAndEndDate() throws {
        let context = PersistenceController(inMemory: true).container.ledgerContext
        let draft = TransactionDraft(repeating: true)
        XCTAssertEqual(draft.cycleUnit, .month)
        draft.amount = "15"
        draft.date = Date(timeIntervalSinceReferenceDate: 700_000_000)
        draft.cycleCount = 2
        draft.endDate = try XCTUnwrap(Calendar.current.date(byAdding: .month, value: 4, to: draft.date))
        draft.cycleUnit = nil
        draft.cycleUnit = .month

        let plan = try XCTUnwrap(try draft.save(in: context) as? Subscription)
        XCTAssertEqual(plan.cycleCount, 2)
        XCTAssertEqual(plan.lastGeneratedDate, draft.endDate)
        let items = try context.fetch(Item.transactionRequest)
        XCTAssertEqual(items.count, 3)
        XCTAssertTrue(items.allSatisfy { $0.amount == 15 && $0.sourceLedgerID == plan.ledgerID })
        XCTAssertEqual(try context.count(for: LedgerEvent.events()), 1)
    }

    func testRejectedPaymentsLeaveTheDraftAvailableForCorrection() throws {
        let context = PersistenceController(inMemory: true).container.ledgerContext
        let draft = TransactionDraft(reimbursable: true)
        draft.notes = "Deposit"
        XCTAssertThrowsError(try draft.save(in: context))
        draft.amount = "-1"
        XCTAssertThrowsError(try draft.save(in: context))
        draft.amount = "100"
        draft.cycleUnit = .day
        XCTAssertThrowsError(try draft.save(in: context))
        XCTAssertFalse(context.hasChanges)
        XCTAssertEqual(try context.count(for: LedgerEvent.events()), 0)

        draft.cycleUnit = nil
        let item = try XCTUnwrap(try draft.save(in: context) as? Item)
        XCTAssertTrue(item.isOutstanding)
        XCTAssertEqual(item.notes, "Deposit")
    }

    func testSavingCannotDropPendingOrAttachedPhotos() throws {
        let context = PersistenceController(inMemory: true).container.ledgerContext
        let draft = TransactionDraft()
        draft.amount = "10"
        draft.photos.pending = 1
        XCTAssertThrowsError(try draft.save(in: context))
        draft.photos.pending = 0
        draft.photos.data = [Data([1, 2, 3])]
        draft.cycleUnit = .year
        XCTAssertThrowsError(try draft.save(in: context))
        XCTAssertEqual(draft.photos.data, [Data([1, 2, 3])])
        XCTAssertFalse(context.hasChanges)
        XCTAssertEqual(try context.count(for: LedgerEvent.events()), 0)
    }
}
