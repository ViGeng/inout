#if os(iOS)
import AppIntents
import Combine
import CoreData
import SwiftUI

/// A shortcut can arrive while a different tab is editing a record or showing a file picker.
struct TransactionPresentation: ViewModifier {
    @Environment(\.scenePhase) private var phase
    let waiting: Bool
    let present: @MainActor () -> Void

    func body(content: Content) -> some View {
        let ready = waiting && phase == .active
        content.task(id: ready) { @MainActor in
            guard ready else { return }
            while !Task.isCancelled {
                let scene = UIApplication.shared.connectedScenes.first { $0.activationState == .foregroundActive }
                if let root = (scene as? UIWindowScene)?.keyWindow?.rootViewController,
                    root.presentedViewController == nil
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
