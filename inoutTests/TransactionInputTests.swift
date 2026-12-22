import CoreData
import XCTest

import class `inout`.Category

@testable import `inout`

final class TransactionInputTests: XCTestCase {
    private func fields(_ input: TransactionInput) -> TransactionInput.Prepared {
        input.prepare(currencies: ["EUR", "USD"], defaultCurrency: "EUR", categoryNames: ["Rent", "Home", "HOME"])
    }

    func testBlankInputUsesTheExplicitDefaultAndKeepsIncomeAndExpenseDistinct() {
        for kind in [TransactionInput.Kind.expense, .income] {
            let input = TransactionInput(kind: kind)
            XCTAssertEqual(fields(input), .init(kind: kind, amount: "", currency: "EUR", category: "", note: ""))
            let empty = input.prepare(currencies: [], defaultCurrency: "EUR", categoryNames: [])
            XCTAssertEqual(empty.currency, "")
        }
        XCTAssertEqual(TransactionInput.Kind.expense.rawValue, "Outcome")
        XCTAssertEqual(TransactionInput.Kind.income.rawValue, "Income")
    }

    func testOnlyUniqueLocalNamesMatchAndNotesStayVerbatim() {
        let note = "  Tickets, 2 × 6.25\n  🎟️ "
        let input = TransactionInput(
            kind: .expense, amount: " 12,50 ", currency: " usd ", category: " rEnT ", note: note)
        XCTAssertEqual(
            fields(input), .init(kind: .expense, amount: "12,50", currency: "USD", category: "Rent", note: note))
        for category in ["New category", "Re", "home", " ", ""] {
            var changed = input
            changed.category = category
            XCTAssertEqual(fields(changed).category, "")
        }
    }

    func testInvalidFieldsRequireCorrectionWithoutCreatingOrModifyingRecords() throws {
        let context = PersistenceController(inMemory: true).container.ledgerContext
        let input = TransactionInput(kind: .income, amount: "1,200.20", currency: "XYZ", category: "New", note: "Pay")
        let draft = TransactionDraft(prepared: fields(input))
        XCTAssertEqual(draft.amount, "")
        XCTAssertEqual(draft.currency, "")
        XCTAssertEqual(draft.category, "")
        XCTAssertEqual(draft.notes, "Pay")
        XCTAssertThrowsError(try draft.save(in: context))
        draft.amount = "1200.20"
        XCTAssertThrowsError(try draft.save(in: context))
        XCTAssertFalse(context.hasChanges)
        XCTAssertEqual(try context.count(for: Category.fetchRequest()), 0)
        XCTAssertEqual(try context.count(for: Item.fetchRequest()), 0)
        XCTAssertEqual(try context.count(for: LedgerEvent.events()), 0)
    }

    func testCancellationNeverCreatesAnItemAndManualSaveUsesEditedFieldsOnce() throws {
        let context = PersistenceController(inMemory: true).container.ledgerContext
        let input = TransactionInput(kind: .income, amount: "12,50", currency: "EUR", note: "Draft")
        var browser = TransactionBrowser()
        browser.switchTo(.schedules)
        browser.add(fields(input))
        XCTAssertTrue(browser.composing)
        XCTAssertNil(browser.draft?.cycleUnit)
        XCTAssertEqual(browser.scope, .activity)
        browser.cancel()
        XCTAssertNil(browser.draft)
        XCTAssertFalse(context.hasChanges)
        XCTAssertEqual(try context.count(for: Item.fetchRequest()), 0)
        XCTAssertEqual(try context.count(for: LedgerEvent.events()), 0)

        browser.switchTo(.outstanding)
        browser.add(fields(input))
        let draft = try XCTUnwrap(browser.draft)
        draft.notes = "Edited before saving"
        let item = try XCTUnwrap(try draft.save(in: context) as? Item)
        XCTAssertEqual(item.type, "Income")
        XCTAssertEqual(item.amount, NSDecimalNumber(string: "12.5"))
        XCTAssertEqual(item.notes, "Edited before saving")
        XCTAssertEqual(item.origin, .oneTime)
        XCTAssertEqual(try context.count(for: Subscription.fetchRequest()), 0)
        XCTAssertEqual(try context.count(for: Item.fetchRequest()), 1)
        XCTAssertEqual(try context.count(for: LedgerEvent.events()), 1)
    }
}

#if os(iOS)
@MainActor
final class TransactionIntentTests: XCTestCase {
    func testColdRequestAndRepeatedForegroundRequestsWaitForTheCurrentDraft() async throws {
        let context = PersistenceController(inMemory: true).container.viewContext
        let inbox = TransactionInbox()
        let input = TransactionInput(kind: .income, amount: "12.30", currency: "eur", category: "Salary")
        inbox.enqueue(input)
        var browser = TransactionBrowser()
        browser.add()
        let manual = try XCTUnwrap(browser.draft)
        manual.notes = "Do not replace"
        browser.switchTo(.schedules)
        inbox.presentNext(in: &browser, context: context)
        XCTAssertTrue(browser.draft === manual)
        XCTAssertTrue(browser.composing)
        XCTAssertEqual(manual.notes, "Do not replace")
        XCTAssertEqual(inbox.pending, [input])

        browser.cancel()
        inbox.presentNext(in: &browser, context: context)
        let first = try XCTUnwrap(browser.draft)
        XCTAssertEqual(inbox.pending, [input])
        inbox.didPresent(manual)
        XCTAssertEqual(inbox.pending, [input])
        inbox.didPresent(first)
        XCTAssertTrue(inbox.pending.isEmpty)
        XCTAssertEqual(first.type, "Income")
        XCTAssertEqual(first.currency, "EUR")
        XCTAssertEqual(first.category, "")
        inbox.enqueue(input)
        inbox.didPresent(first)
        XCTAssertEqual(inbox.pending, [input])
        inbox.enqueue(.init(kind: .expense))
        inbox.presentNext(in: &browser, context: context)
        XCTAssertTrue(browser.draft === first)
        XCTAssertEqual(inbox.pending.count, 2)
        browser.cancel()
        inbox.presentNext(in: &browser, context: context)
        XCTAssertFalse(browser.draft === first)
        XCTAssertEqual(browser.draft?.amount, "12.30")
        inbox.didPresent(try XCTUnwrap(browser.draft))
        browser.cancel()
        inbox.presentNext(in: &browser, context: context)
        XCTAssertEqual(browser.draft?.type, "Outcome")
        inbox.didPresent(try XCTUnwrap(browser.draft))
        XCTAssertTrue(inbox.pending.isEmpty)
        browser.cancel()
        XCTAssertFalse(context.hasChanges)
        XCTAssertEqual(try context.count(for: Category.fetchRequest()), 0)
        XCTAssertEqual(try context.count(for: LedgerEvent.events()), 0)
    }

    func testAWindowThatDisappearsBeforePresentationCannotConsumeTheRequest() throws {
        let context = PersistenceController(inMemory: true).container.viewContext
        let inbox = TransactionInbox()
        let input = TransactionInput(kind: .expense, amount: "12")
        inbox.enqueue(input)
        var old = TransactionBrowser()
        inbox.presentNext(in: &old, context: context)
        var current = TransactionBrowser()
        inbox.presentNext(in: &current, context: context)
        inbox.didPresent(try XCTUnwrap(old.draft))
        XCTAssertEqual(inbox.pending, [input])
        inbox.didPresent(try XCTUnwrap(current.draft))
        XCTAssertTrue(inbox.pending.isEmpty)
        XCTAssertFalse(context.hasChanges)
    }

    func testCategoryMatchingUsesTheSelectedKindAndOnlyReadsExistingNames() async throws {
        let context = PersistenceController(inMemory: true).container.viewContext
        try Category.seedDefaults(in: context)
        let inbox = TransactionInbox()
        var browser = TransactionBrowser()
        for kind in [TransactionInput.Kind.expense, .income] {
            inbox.enqueue(.init(kind: kind, category: "salary"))
            inbox.presentNext(in: &browser, context: context)
            XCTAssertEqual(browser.draft?.category, kind == .income ? "Salary" : "")
            inbox.didPresent(try XCTUnwrap(browser.draft))
            browser.cancel()
        }
        XCTAssertFalse(context.hasChanges)
        XCTAssertEqual(try context.count(for: Category.fetchRequest()), 8)
        XCTAssertEqual(try context.count(for: Item.fetchRequest()), 0)
    }
}
#endif
