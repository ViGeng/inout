#if os(iOS)
import SwiftUI
import XCTest

@testable import `inout`

@MainActor
final class TransactionIntentPresentationTests: XCTestCase {
    func testColdRequestOpensTheEditorWithoutReplacingItOnTheNextRequest() async throws {
        try await checkPresentation(whileShowingSheet: false)
    }

    func testAnExistingSheetDelaysTheRequestUntilDismissal() async throws {
        try await checkPresentation(whileShowingSheet: true)
    }

    private func checkPresentation(whileShowingSheet: Bool) async throws {
        try XCTSkipUnless(UIDevice.current.userInterfaceIdiom == .phone)
        let scene = try XCTUnwrap(
            UIApplication.shared.connectedScenes.compactMap { $0 as? UIWindowScene }
                .first { $0.activationState == .foregroundActive && $0.keyWindow != nil })
        let original = try XCTUnwrap(scene.keyWindow)
        let window = UIWindow(windowScene: scene)
        window.rootViewController = UIViewController()
        window.makeKeyAndVisible()
        XCTAssertTrue(window.isKeyWindow)
        let store = PersistenceController(inMemory: true)
        let context = store.container.viewContext
        let inbox = TransactionInbox.shared
        defer {
            var browser = TransactionBrowser()
            while !inbox.pending.isEmpty {
                browser.cancel()
                inbox.presentNext(in: &browser, context: context)
                guard let draft = browser.draft else { break }
                inbox.didPresent(draft)
            }
            window.isHidden = true
            original.makeKey()
        }

        // Deliver the first request before creating the view that will present it.
        let expense = NewExpenseIntent()
        expense.amount = "12,50"
        expense.note = "Test lunch"
        expense.category = "Groceries"
        expense.currency = "eur"
        _ = try await expense.perform()
        XCTAssertEqual(
            inbox.pending,
            [
                .init(
                    kind: .expense, amount: "12,50", currency: "eur", category: "Groceries", note: "Test lunch")
            ])

        let root = UIHostingController(
            rootView: ContentView().environment(\.managedObjectContext, context).environment(\.scenePhase, .active))
        window.rootViewController = root
        if whileShowingSheet {
            let existingSheet = UIViewController()
            root.present(existingSheet, animated: false)
            try await Task.sleep(for: .milliseconds(350))
            XCTAssertTrue(root.presentedViewController === existingSheet)
            XCTAssertEqual(inbox.pending.count, 1)
            await withCheckedContinuation { dismissed in
                existingSheet.dismiss(animated: false) { dismissed.resume() }
            }
        }
        for _ in 0..<100 where root.presentedViewController == nil || !inbox.pending.isEmpty {
            try await Task.sleep(for: .milliseconds(50))
        }
        let editor = try XCTUnwrap(
            root.presentedViewController, "The inbox still holds \(inbox.pending.count) requests.")
        XCTAssertTrue(inbox.pending.isEmpty)
        _ = try await NewIncomeIntent().perform()
        try await Task.sleep(for: .milliseconds(250))
        XCTAssertTrue(root.presentedViewController === editor)
        XCTAssertEqual(inbox.pending, [.init(kind: .income)])
        XCTAssertFalse(context.hasChanges)
        XCTAssertEqual(try context.count(for: Item.fetchRequest()), 0)
        await withCheckedContinuation { dismissed in
            root.dismiss(animated: false) { dismissed.resume() }
        }
    }
}
#endif
