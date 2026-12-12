import SwiftUI

struct ExchangeRatesView: View {
    @Environment(\.dismiss) private var dismiss
    @Binding var data: Data
    let currencies: [String]
    private let target = CurrencyConverter.localCurrencyCode
    @State private var source = CurrencyConverter.localCurrencyCode == "USD" ? "EUR" : "USD"
    @State private var effectiveDate = Date()
    @State private var amount = ""
    @State private var saveFailed = false

    var body: some View {
        NavigationStack {
            if let history = try? ExchangeRateHistory(data: data) {
                editor(history)
                    .navigationTitle("Exchange Rates")
                    .toolbar {
                        ToolbarItem(placement: .confirmationAction) { Button("Done") { dismiss() } }
                    }
            } else {
                Text("Saved rates could not be read. Your settings have been preserved.")
                Button("Close") { dismiss() }
            }
        }
        .alert("Could not save your rates.", isPresented: $saveFailed) {
            Button("OK", role: .cancel) {}
        }
        #if os(macOS)
        .frame(minWidth: 450, minHeight: 450)
        #endif
    }

    private func editor(_ history: ExchangeRateHistory) -> some View {
        let rate = AmountParser.parse(amount)?.decimalValue
        return Form {
            Section {
                Picker("From", selection: $source) {
                    ForEach(currencies.filter { $0 != target }, id: \.self) { Text($0).tag($0) }
                }
                DatePicker("Effective from", selection: $effectiveDate, displayedComponents: .date)
                if let current = history.rate(from: source, to: target, on: effectiveDate) {
                    Text("Current rate for this date · \(current.stringValue) \(target)")
                        .foregroundColor(.secondary)
                }
                HStack {
                    Text("1 \(source) =")
                    TextField("Rate", text: $amount)
                        #if os(iOS)
                        .keyboardType(.decimalPad)
                        #endif
                    Text(target)
                }
                Button("Save Rate") {
                    guard let rate else { return }
                    var updated = history
                    updated.set(rate, from: source, to: target, starting: effectiveDate)
                    save(updated)
                }
                .disabled((rate ?? 0) <= 0)
            } footer: {
                Text("A rate applies from the selected date until the next rate for this currency pair. Saving on the same date replaces that rate. Earlier transactions use the built-in rate when available.")
            }

            Section("Saved rates") {
                if history.entries.isEmpty { Text("No custom rates").foregroundColor(.secondary) }
                ForEach(history.entries) { entry in
                    HStack {
                        VStack(alignment: .leading) {
                            Text("1 \(entry.source) = \(NSDecimalNumber(decimal: entry.rate).stringValue) \(entry.target)")
                            Text(entry.effectiveDate, style: .date).font(.caption).foregroundColor(.secondary)
                        }
                        Spacer()
                        Button(role: .destructive) {
                            var updated = history
                            updated.remove(entry)
                            save(updated)
                        } label: {
                            Label("Delete Rate", systemImage: "trash").labelStyle(.iconOnly)
                        }
                        .buttonStyle(.borderless)
                    }
                }
            }
        }
        .formStyle(.grouped)
        .onChange(of: source) { _ in amount = "" }
    }

    private func save(_ history: ExchangeRateHistory) {
        do {
            data = try JSONEncoder().encode(history)
            amount = ""
        } catch {
            saveFailed = true
        }
    }
}
