import CoreData
import SwiftUI

struct AssetHoldingForm: View {
    private static let categories = ["Cash", "Stocks", "ETFs", "Gold", "Crypto", "Bonds", "Other"]

    let account: AssetAccount
    let holding: Holding?
    @Environment(\.managedObjectContext) private var context
    @Environment(\.dismiss) private var dismiss
    @State private var name: String
    @State private var category: String
    @State private var currency: String
    @State private var amount: String
    @State private var date = Date()
    @State private var confirmingDelete = false
    @State private var saveFailed = false

    init(account: AssetAccount, holding: Holding?) {
        self.account = account
        self.holding = holding
        _name = State(initialValue: holding?.name ?? "")
        _category = State(initialValue: holding?.category ?? "Cash")
        _currency = State(initialValue: holding?.currency ?? CurrencyConverter.defaultCurrency)
        _amount = State(initialValue: holding?.valueHistory.first.map { displayAmount($0.amount, currency: nil) } ?? "")
    }

    private var validAmount: NSDecimalNumber? {
        guard let value = AmountParser.parse(amount),
            value.compare(NSDecimalNumber.zero) != .orderedAscending
        else { return nil }
        return value
    }

    var body: some View {
        NavigationStack {
            Form {
                Section(account.name ?? "Account") {
                    TextField("Holding name", text: $name)
                        .accessibilityIdentifier("assets.holdingName")
                    Picker("Category", selection: $category) {
                        ForEach(Self.categories, id: \.self) { Text($0).tag($0) }
                    }
                    if holding == nil {
                        Picker("Currency", selection: $currency) {
                            ForEach(CurrencyConverter.supportedCurrencies, id: \.self) { Text($0).tag($0) }
                        }
                    }
                }
                Section {
                    HStack {
                        Text("Value")
                        TextField("Value", text: $amount)
                            .labelsHidden()
                            .multilineTextAlignment(.trailing)
                            .monospacedDigit()
                            #if os(iOS)
                                .keyboardType(.decimalPad)
                            #endif
                            .accessibilityIdentifier("assets.amount")
                        Text(currency).foregroundStyle(.secondary)
                    }
                    DatePicker("Date", selection: $date, in: ...Date(), displayedComponents: .date)
                } footer: {
                    if validAmount == nil && !amount.isEmpty {
                        Text("Enter a value of zero or more.").foregroundStyle(.red)
                    } else if holding != nil {
                        Text(
                            "Saving on an existing date corrects that day's value. Record zero to close a position and keep its history."
                        )
                    }
                }
                if let holding {
                    Section("Value history") {
                        ForEach(holding.valueHistory) { entry in
                            if let day = entry.timestamp {
                                Button {
                                    date = day
                                    amount = displayAmount(entry.amount, currency: nil)
                                } label: {
                                    LabeledContent(
                                        day.formatted(date: .abbreviated, time: .omitted),
                                        value: displayAmount(entry.amount, currency: currency)
                                    )
                                    .monospacedDigit()
                                }
                                .accessibilityHint("Edit this date's value.")
                            }
                        }
                    }
                    Button("Delete Holding", role: .destructive) { confirmingDelete = true }
                        .alert("Delete holding?", isPresented: $confirmingDelete) {
                            Button("Cancel", role: .cancel) {}
                            Button("Delete", role: .destructive) {
                                context.delete(holding)
                                commit()
                            }
                        } message: {
                            Text("This removes the holding and its entire value history from your portfolio.")
                        }
                }
            }
            .formStyle(.grouped)
            .navigationTitle(holding == nil ? "New Holding" : "Update Holding")
            .toolbar {
                ToolbarItem(placement: .cancellationAction) { Button("Cancel") { dismiss() } }
                ToolbarItem(placement: .confirmationAction) {
                    Button("Save", action: save)
                        .disabled(name.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty || validAmount == nil)
                }
            }
            .alert("Could not save your holding changes.", isPresented: $saveFailed) {}
        }
        #if os(macOS)
            .frame(minWidth: 430, minHeight: 420)
        #endif
    }

    private func save() {
        guard let validAmount else { return }
        let position = holding ?? Holding(context: context)
        position.account = account
        position.name = name.trimmingCharacters(in: .whitespacesAndNewlines)
        position.currency = currency
        position.category = category
        do {
            try position.recordValue(validAmount, on: date)
            commit()
        } catch {
            context.rollback()
            saveFailed = true
        }
    }

    private func commit() {
        do {
            try context.saveWithHaptics()
            dismiss()
        } catch { saveFailed = true }
    }
}
