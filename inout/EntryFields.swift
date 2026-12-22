import SwiftUI

struct EntryFields: View {
    // Only records with a pre-existing title need a title editor.
    var existingTitle: Binding<String>? = nil
    @Binding var amount: String
    @Binding var currency: String
    @Binding var type: String
    @Binding var category: String
    @Binding var notes: String
    var allowsReimbursement = false
    var hasRepayments = false

    private var reimbursable: Binding<Bool> {
        Binding(
            get: { type == Item.reimbursableType },
            set: { type = $0 ? Item.reimbursableType : "Outcome" })
    }

    var body: some View {
        TransactionTypePicker(type: $type, category: $category)
            .disabled(hasRepayments)
        CategoryPicker(type: Item.categoryType(for: type), category: $category)
            .pickerStyle(.menu)
            .accessibilityIdentifier("entry.category")
        TransactionAmountRow(amount: $amount, currency: $currency, currencyLocked: hasRepayments)
        if let existingTitle {
            TextField("Title", text: existingTitle)
                .accessibilityIdentifier("entry.title")
        }
        TextField("Notes", text: $notes, axis: .vertical)
            .lineLimit(1...4)
            .accessibilityIdentifier("entry.notes")
        if allowsReimbursement && Item.categoryType(for: type) == "Outcome" {
            Toggle("Reimbursable", isOn: reimbursable)
                .disabled(hasRepayments)
                .accessibilityIdentifier("entry.reimbursable")
        }
    }
}

private struct TransactionAmountRow: View {
    @Binding var amount: String
    @Binding var currency: String
    let currencyLocked: Bool

    private var placeholder: String {
        0.formatted(.number.precision(.fractionLength(2)))
    }

    var body: some View {
        HStack(spacing: 12) {
            Text("Amount")
                .accessibilityHidden(true)
            TextField("Amount", text: $amount, prompt: Text(placeholder))
                .labelsHidden()
                .multilineTextAlignment(.trailing)
                .monospacedDigit()
                #if os(iOS)
                .keyboardType(.decimalPad)
                #endif
                .accessibilityIdentifier("entry.amount")
            Picker("Currency", selection: $currency) {
                if currency.isEmpty { Text("Choose").tag("") }
                ForEach(CurrencyConverter.options(including: currency), id: \.self) { code in
                    Text(Self.currencyLabel(code)).tag(code)
                }
            }
            .labelsHidden()
            .pickerStyle(.menu)
            .fixedSize()
            .disabled(currencyLocked)
            .accessibilityIdentifier("entry.currency")
        }
    }

    private static func currencyLabel(_ code: String) -> String {
        let symbols = ["USD": "$", "EUR": "€", "CNY": "¥", "TRY": "₺", "GBP": "£"]
        return symbols[code].map { "\($0) \(code)" } ?? code
    }
}
