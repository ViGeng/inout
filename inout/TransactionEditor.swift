import CoreData
import SwiftUI

/// The browser owns this draft so that resizing or changing the selection keeps uncommitted input.
final class TransactionDraft: ObservableObject, Identifiable {
    let id = UUID()
    @Published var amount: String
    @Published var currency: String
    @Published var type: String
    @Published var category: String
    @Published var notes: String
    @Published var date = Date()
    @Published var cycleUnit: SubscriptionSchedule.Unit?
    @Published var cycleCount = 1
    @Published var endDate: Date?
    @Published var photos = TransactionPhotos()

    init(repeating: Bool = false, reimbursable: Bool = false, prepared: TransactionInput.Prepared? = nil) {
        let fields =
            prepared
            ?? TransactionInput(kind: .expense).prepare(
                currencies: CurrencyConverter.supportedCurrencies, defaultCurrency: CurrencyConverter.defaultCurrency,
                categoryNames: [])
        amount = fields.amount
        currency = fields.currency
        category = fields.category
        notes = fields.note
        type = reimbursable ? Item.reimbursableType : fields.kind.rawValue
        cycleUnit = repeating && !reimbursable ? .month : nil
    }

    var repeatRestriction: String? {
        if type == Item.reimbursableType {
            return "Reimbursable expenses cannot repeat. They stay out of monthly totals."
        }
        if photos.pending > 0 || !photos.data.isEmpty {
            return "Remove the attached photos to repeat this transaction."
        }
        return nil
    }

    func save(in context: NSManagedObjectContext) throws -> NSManagedObject {
        guard let value = AmountParser.parse(amount) else {
            throw ValidationError("Please ensure the amount is a valid number.")
        }
        guard !currency.isEmpty else { throw ValidationError("Please select a currency.") }
        guard photos.pending == 0 else { throw ValidationError("Please wait for the photos to load.") }
        try Item.validatePayment(type: type, amount: value, currency: currency, date: date)

        if let cycleUnit {
            if let repeatRestriction { throw ValidationError(repeatRestriction) }
            guard let count = Int16(exactly: cycleCount), count > 0 else {
                throw ValidationError("The repeat interval must be a positive number.")
            }
            if let endDate, Calendar.current.compare(endDate, to: date, toGranularity: .day) == .orderedAscending {
                throw ValidationError("The end date must be on or after the start date.")
            }
            let plan = Subscription(context: context)
            plan.amount = value
            plan.currency = currency
            plan.type = type
            plan.category = category
            plan.notes = notes.isEmpty ? nil : notes
            plan.cycleUnit = cycleUnit.rawValue
            plan.cycleCount = count
            plan.startDate = date
            plan.endDate = endDate
            SubscriptionManager.generateTransactions(for: plan)
            try context.saveWithHaptics()
            return plan
        }

        let item = Item(context: context)
        item.markOneTime()
        item.timestamp = date
        item.amount = value
        item.currency = currency
        item.type = type
        item.category = category
        item.notes = notes.isEmpty ? nil : notes
        try PhotoManager.shared.save(item, adding: photos.data, in: context)
        HapticManager.shared.playSuccess()
        return item
    }

    private struct ValidationError: LocalizedError {
        let errorDescription: String?

        init(_ message: String) {
            errorDescription = message
        }
    }
}

struct TransactionEditor: View {
    @ObservedObject var draft: TransactionDraft
    let inline: Bool
    let onCancel: () -> Void
    let onSaved: (NSManagedObject) -> Void
    @Environment(\.managedObjectContext) private var context
    @State private var saveFailed = false
    @State private var errorMessage = ""

    var body: some View {
        if inline {
            VStack(spacing: 0) {
                Text("New Transaction")
                    .font(.title2.bold())
                    .accessibilityAddTraits(.isHeader)
                    .frame(maxWidth: .infinity, alignment: .leading)
                    .padding(.horizontal, 20)
                    .padding(.top)
                form
                Divider()
                HStack {
                    Spacer()
                    Button("Cancel", action: onCancel)
                        .buttonStyle(.bordered)
                        .keyboardShortcut(.cancelAction)
                    saveButton
                        .buttonStyle(.borderedProminent)
                        .keyboardShortcut("s", modifiers: .command)
                }
                .padding()
            }
            .frame(maxWidth: 680)
        } else {
            NavigationStack {
                form
                    .navigationTitle("New Transaction")
                    #if os(iOS)
                        .navigationBarTitleDisplayMode(.inline)
                    #endif
                    .toolbar {
                        ToolbarItem(placement: .cancellationAction) { Button("Cancel", action: onCancel) }
                        ToolbarItem(placement: .confirmationAction) { saveButton }
                    }
            }
        }
    }

    private var form: some View {
        Form {
            Section {
                EntryFields(
                    amount: $draft.amount, currency: $draft.currency, type: $draft.type,
                    category: $draft.category, notes: $draft.notes, allowsReimbursement: draft.cycleUnit == nil)
            }
            ScheduleFields(
                cycleUnit: $draft.cycleUnit, cycleCount: $draft.cycleCount,
                startDate: $draft.date, endDate: $draft.endDate,
                allowsOneTime: true, repeatRestriction: draft.repeatRestriction)
            if draft.cycleUnit == nil {
                PhotoSection(photos: $draft.photos)
            }
        }
        .formStyle(.grouped)
        .alert("Save Error", isPresented: $saveFailed) {
            Button("OK", role: .cancel) {}
        } message: {
            Text(errorMessage)
        }
    }

    private var saveButton: some View {
        Button("Save") {
            do {
                onSaved(try draft.save(in: context))
            } catch {
                errorMessage = error.localizedDescription
                saveFailed = true
            }
        }
        .disabled(draft.photos.pending > 0 || (draft.cycleUnit != nil && AmountParser.parse(draft.amount) == nil))
    }
}
