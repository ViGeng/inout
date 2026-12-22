#if os(iOS)
import AppIntents
import Combine
import CoreData
import SwiftUI

// A detached tab can outlive its window. Only the visible window may present a shortcut.
private struct WindowAnchor: UIViewRepresentable {
    final class Reference {
        weak var view: UIView?
    }

    let reference: Reference

    func makeUIView(context: Context) -> UIView {
        let view = UIView()
        view.isUserInteractionEnabled = false
        reference.view = view
        return view
    }

    func updateUIView(_ uiView: UIView, context: Context) {}
}

struct TransactionPresentation: ViewModifier {
    @Environment(\.scenePhase) private var phase
    @State private var anchor = WindowAnchor.Reference()
    let waiting: Bool
    let present: @MainActor () -> Void

    func body(content: Content) -> some View {
        let ready = waiting && phase == .active
        content.background(WindowAnchor(reference: anchor).frame(width: 0, height: 0))
            .task(id: ready) { @MainActor in
                guard ready else { return }
                while !Task.isCancelled {
                    if let view = anchor.view, let window = view.window, window.isKeyWindow,
                        window.windowScene?.activationState == .foregroundActive,
                        let root = window.rootViewController, let rootView = root.viewIfLoaded,
                        view.isDescendant(of: rootView), root.presentedViewController == nil
                    {
                        present()
                        return
                    }
                    do {
                        try await Task.sleep(for: .milliseconds(200))
                    } catch { return }
                }
            }
    }
}

/// The app can receive an intent before its first window is ready.
@MainActor
final class TransactionInbox: ObservableObject {
    static let shared = TransactionInbox()
    @Published private(set) var pending: [TransactionInput] = []

    private var offeredDraft: UUID?

    func enqueue(_ input: TransactionInput) {
        pending.append(input)
    }

    func presentNext(in browser: inout TransactionBrowser, context: NSManagedObjectContext) {
        guard let input = pending.first, !browser.composing else { return }
        if browser.draft != nil {
            browser.add()
            return
        }
        let request: NSFetchRequest<Category> = Category.fetchRequest()
        request.predicate = NSPredicate(format: "type == %@", input.kind.rawValue)
        let names = (try? context.fetch(request))?.compactMap(\.name) ?? []
        let prepared = input.prepare(
            currencies: CurrencyConverter.supportedCurrencies, defaultCurrency: CurrencyConverter.defaultCurrency,
            categoryNames: names)
        browser.add(prepared)
        offeredDraft = browser.draft?.id
    }

    // Only the matching editor can acknowledge this request, even if it appears twice.
    func didPresent(_ draft: TransactionDraft) {
        guard offeredDraft == draft.id else { return }
        offeredDraft = nil
        pending.removeFirst()
    }
}

struct NewExpenseIntent: AppIntent {
    static let title: LocalizedStringResource = "New Expense"
    static let description = IntentDescription("Open an expense for review. In-out saves it only when you tap Save.")
    static let authenticationPolicy: IntentAuthenticationPolicy = .requiresAuthentication
    @available(iOS 26, *)
    static var supportedModes: IntentModes { .foreground }
    @available(iOS, deprecated: 26.0)
    static var openAppWhenRun: Bool { true }

    @Parameter(title: "Amount") var amount: String?
    @Parameter(title: "Currency") var currency: String?
    @Parameter(title: "Category") var category: String?
    @Parameter(title: "Note") var note: String?

    @MainActor
    func perform() async throws -> some IntentResult {
        TransactionInbox.shared.enqueue(
            TransactionInput(
                kind: .expense, amount: amount, currency: currency, category: category, note: note))
        return .result()
    }
}

struct NewIncomeIntent: AppIntent {
    static let title: LocalizedStringResource = "New Income"
    static let description = IntentDescription(
        "Open an income entry for review. In-out saves it only when you tap Save.")
    static let authenticationPolicy: IntentAuthenticationPolicy = .requiresAuthentication
    @available(iOS 26, *)
    static var supportedModes: IntentModes { .foreground }
    @available(iOS, deprecated: 26.0)
    static var openAppWhenRun: Bool { true }

    @Parameter(title: "Amount") var amount: String?
    @Parameter(title: "Currency") var currency: String?
    @Parameter(title: "Category") var category: String?
    @Parameter(title: "Note") var note: String?

    @MainActor
    func perform() async throws -> some IntentResult {
        TransactionInbox.shared.enqueue(
            TransactionInput(
                kind: .income, amount: amount, currency: currency, category: category, note: note))
        return .result()
    }
}

struct InoutShortcuts: AppShortcutsProvider {
    static var appShortcuts: [AppShortcut] {
        AppShortcut(
            intent: NewExpenseIntent(), phrases: ["New expense in \(.applicationName)"],
            shortTitle: "New Expense", systemImageName: "arrow.up.right.circle")
        AppShortcut(
            intent: NewIncomeIntent(), phrases: ["New income in \(.applicationName)"],
            shortTitle: "New Income", systemImageName: "arrow.down.left.circle")
    }
}
#endif
