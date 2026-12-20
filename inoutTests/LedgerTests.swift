import CoreData
import XCTest

@testable import `inout`

final class LedgerTests: XCTestCase {
    func testRefundCorrectionsAndOrderedPhotosSurviveReplay() throws {
        let context = PersistenceController(inMemory: true).container.ledgerContext
        let date = Date(timeIntervalSinceReferenceDate: 750_000_000.125)
        let item = Item(context: context)
        item.timestamp = date
        item.type = "Outcome"
        item.amount = NSDecimalNumber(string: "123.456789012345678")
        item.notes = "Initial purchase"
        for name in ["second.jpg", "first.jpg"] {
            let photo = Photo(context: context)
            photo.filename = name
            item.addToPhotos(photo)
        }
        try context.save()
        let id = try XCTUnwrap(item.ledgerID)
        let first = try XCTUnwrap(context.fetch(LedgerEvent.events()).first?.payload)
        item.notes = nil
        try item.addRepayment(amount: 100, date: date)
        try context.save()
        context.delete(try XCTUnwrap(item.repaymentHistory.first))
        try item.addRepayment(amount: 5, date: date)
        try context.save()
        try context.save()
        let events = try context.fetch(LedgerEvent.events())
        XCTAssertEqual(events.map(\.sequence), [1, 2, 3])
        XCTAssertEqual(events.first?.payload, first)

        try context.rebuildProjections()
        context.reset()
        let restored = try XCTUnwrap(context.fetch(Item.fetchRequest()).first)
        XCTAssertEqual(restored.ledgerID, id)
        XCTAssertNil(restored.notes)
        XCTAssertEqual(restored.timestamp, date)
        XCTAssertEqual(restored.remainingAmount, NSDecimalNumber(string: "118.456789012345678"))
        XCTAssertEqual(restored.repaymentHistory.count, 1)
        XCTAssertEqual((restored.photos?.array as? [Photo])?.compactMap(\.filename), ["second.jpg", "first.jpg"])

        context.delete(restored)
        try context.save()
        try context.rebuildProjections()
        XCTAssertEqual(try context.count(for: Item.fetchRequest()), 0)
        XCTAssertEqual(try context.count(for: Repayment.fetchRequest()), 0)
        XCTAssertEqual(try context.count(for: Photo.fetchRequest()), 0)
        XCTAssertEqual(try context.fetch(LedgerEvent.events()).map(\.sequence), [1, 2, 3, 4])
    }

    func testHistoryCannotBeRewrittenAndFailedSavesDoNotAppend() throws {
        let context = PersistenceController(inMemory: true).container.ledgerContext
        let item = Item(context: context)
        item.title = "Original"
        try context.save()
        let event = try XCTUnwrap(context.fetch(LedgerEvent.events()).first)
        let original = event.payload
        event.payload = Data()
        XCTAssertThrowsError(try context.save())
        XCTAssertEqual(event.payload, original)
        context.delete(event)
        XCTAssertThrowsError(try context.save())
        item.ledgerID = UUID()
        XCTAssertThrowsError(try context.save())
        item.title = "Invalid edit"
        let invalid = Repayment(context: context)
        invalid.item = item
        invalid.amount = 10
        XCTAssertThrowsError(try context.save())
        XCTAssertFalse(context.hasChanges)
        XCTAssertEqual(item.title, "Original")
        XCTAssertEqual(try context.count(for: LedgerEvent.events()), 1)
        XCTAssertEqual(try context.count(for: Repayment.fetchRequest()), 0)
    }

    func testIncompatibleHistoryNeverReplacesExistingData() throws {
        let context = PersistenceController(inMemory: true).container.ledgerContext
        let item = Item(context: context)
        item.title = "Original"
        try context.save()
        let writer = NSManagedObjectContext(concurrencyType: .mainQueueConcurrencyType)
        writer.persistentStoreCoordinator = context.persistentStoreCoordinator
        let newer = LedgerEvent(context: writer)
        newer.sequence = 2
        newer.recordedAt = Date()
        newer.version = 2
        newer.payload = Data()
        try writer.save()

        XCTAssertThrowsError(try context.bootstrapIfNeeded())
        XCTAssertThrowsError(try context.rebuildProjections())
        item.title = "Uncommitted"
        XCTAssertThrowsError(try context.save())
        XCTAssertEqual(try context.fetch(Item.fetchRequest()).first?.title, "Original")
        XCTAssertEqual(try context.count(for: LedgerEvent.events()), 2)
    }

    func testRecurringStateSurvivesReplay() throws {
        let context = PersistenceController(inMemory: true).container.ledgerContext
        let date = Date(timeIntervalSinceReferenceDate: 700_000_000)
        let plan = Subscription(context: context)
        plan.type = "Income"
        plan.startDate = date
        plan.cycleUnit = "month"
        plan.cycleCount = 2
        plan.amount = 42
        try SubscriptionManager.generateTransactions(in: context, now: date)
        try context.rebuildProjections()
        try SubscriptionManager.generateTransactions(in: context, now: date)
        XCTAssertEqual(try context.count(for: Item.fetchRequest()), 1)
        XCTAssertEqual(try context.fetch(Subscription.fetchRequest()).first?.cycleCount, 2)
        XCTAssertEqual(try context.count(for: LedgerEvent.events()), 1)
    }

    func testRebuildRestoresAssetHistory() throws {
        let context = PersistenceController(inMemory: true).container.ledgerContext
        let account = AssetAccount(context: context)
        account.name = "Bank"
        let holding = Holding(context: context)
        holding.account = account
        holding.name = "Savings"
        holding.currency = "EUR"
        let date = Date(timeIntervalSinceReferenceDate: 700_000_000)
        try holding.recordValue(25, on: date)
        try context.save()
        try holding.recordValue(35, on: date)
        try holding.recordValue(60, on: date.addingTimeInterval(172_800))
        try context.save()

        try context.rebuildProjections()
        let saved = try XCTUnwrap(context.fetch(Holding.fetchRequest()).first)
        XCTAssertEqual(saved.account?.name, "Bank")
        XCTAssertEqual(saved.valueHistory.compactMap(\.amount), [60, 35])
        XCTAssertEqual(try context.count(for: LedgerEvent.events()), 2)
        context.delete(try XCTUnwrap(saved.account))
        try context.save()
        try context.rebuildProjections()
        XCTAssertEqual(try context.count(for: Holding.fetchRequest()), 0)
        XCTAssertEqual(try context.count(for: Valuation.fetchRequest()), 0)
    }
}
