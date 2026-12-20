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

    var body: some View {
        TransactionTypePicker(type: $type, category: $category, allowsReimbursement: allowsReimbursement)
        CategoryPicker(type: Item.categoryType(for: type), category: $category)
            .pickerStyle(.menu)
            .accessibilityIdentifier("entry.category")
        TransactionAmountRow(amount: $amount, currency: $currency)
        if let existingTitle {
            TextField("Title", text: existingTitle)
                .accessibilityIdentifier("entry.title")
        }
        TextField("Notes", text: $notes, axis: .vertical)
            .lineLimit(1...4)
            .accessibilityIdentifier("entry.notes")
    }
}

private struct TransactionAmountRow: View {
    @Binding var amount: String
    @Binding var currency: String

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
                ForEach(CurrencyConverter.options(including: currency), id: \.self) { code in
                    Text(Self.currencyLabel(code)).tag(code)
                }
            }
            .labelsHidden()
            .pickerStyle(.menu)
            .fixedSize()
            .accessibilityIdentifier("entry.currency")
        }
    }

    private static func currencyLabel(_ code: String) -> String {
        let symbols = ["USD": "$", "EUR": "€", "CNY": "¥", "TRY": "₺", "GBP": "£"]
        return symbols[code].map { "\($0) \(code)" } ?? code
    }
}
