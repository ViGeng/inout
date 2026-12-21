import CoreData
import SwiftUI

struct EditSubscriptionView: View {
    @Environment(\.managedObjectContext) private var viewContext
    @Environment(\.presentationMode) var presentationMode
    @ObservedObject var subscription: Subscription

    @State private var title: String = ""
    @State private var amount: String = ""
    @State private var currency = CurrencyConverter.defaultCurrency
    @State private var cycleUnit: SubscriptionSchedule.Unit? = .month
    @State private var cycleCount: Int = 1
    @State private var startDate: Date = Date()
    @State private var endDate: Date? = nil
    @State private var notes: String = ""
    @State private var category: String = ""
    @State private var type: String = "Outcome"

    @State private var saveFailed = false

    var body: some View {
        NavigationStack {
            SubscriptionFormView(
                existingTitle: subscription.title.nonblank(or: "").isEmpty ? nil : $title,
                amount: $amount,
                currency: $currency,
                cycleUnit: $cycleUnit,
                cycleCount: $cycleCount,
                startDate: $startDate,
                endDate: $endDate,
                notes: $notes,
                category: $category,
                type: $type
            )
            .navigationTitle("Edit Schedule")
            .alert("Could not save this schedule. Please try again.", isPresented: $saveFailed) {
                Button("OK", role: .cancel) {}
            }
            .toolbar {
                ToolbarItem(placement: .cancellationAction) {
                    Button("Cancel") { presentationMode.wrappedValue.dismiss() }
                }
                ToolbarItem(placement: .confirmationAction) {
                    Button("Save") {
                        if let value = AmountParser.parse(amount), let cycleUnit {
                            save(amount: value, unit: cycleUnit)
                        }
                    }
                    .disabled(cycleUnit == nil || AmountParser.parse(amount) == nil)
                }
            }
            .onAppear(perform: populate)
        }
        #if os(macOS)
            .frame(minWidth: 480, idealWidth: 520, minHeight: 550)
        #endif
    }

    private func populate() {
        title = subscription.title ?? ""
        amount = subscription.amount.map { displayAmount($0, currency: nil) } ?? ""
        if let code = subscription.currency, !code.isEmpty { currency = code }
        cycleUnit = SubscriptionSchedule.Unit(subscription.cycleUnit) ?? .month
        cycleCount = max(1, Int(subscription.cycleCount))
        startDate = subscription.startDate ?? Date()
        endDate = subscription.endDate
        notes = subscription.notes ?? ""
        category = subscription.category ?? ""
        type = subscription.type ?? "Outcome"
    }

    private func save(amount: NSDecimalNumber, unit: SubscriptionSchedule.Unit) {
        subscription.title = title.isEmpty ? nil : title
        subscription.amount = amount
        subscription.currency = currency
        subscription.cycleUnit = unit.rawValue
        subscription.cycleCount = Int16(cycleCount)
        subscription.startDate = startDate
        subscription.endDate = endDate
        subscription.notes = notes.isEmpty ? nil : notes
        subscription.category = category
        subscription.type = type
        SubscriptionManager.generateTransactions(for: subscription)
        do {
            try viewContext.saveWithHaptics()
            presentationMode.wrappedValue.dismiss()
        } catch {
            saveFailed = true
        }
    }
}
