import SwiftUI
import CoreData

struct AddItemView: View {
    @Environment(\.managedObjectContext) private var viewContext
    @Environment(\.presentationMode) var presentationMode

    @State private var amount: String = ""
    @State private var currency = CurrencyConverter.defaultCurrency
    @State private var type: String = "Outcome"
    @State private var category: String = ""
    @State private var notes: String = ""
    @State private var date: Date = Date()
    @State private var selectedPhotoData: [Data] = []
    @State private var showingAlert = false
    @State private var alertMessage = ""

    var body: some View {
        NavigationStack {
            ItemFormView(
                amount: $amount,
                currency: $currency,
                type: $type,
                category: $category,
                notes: $notes,
                date: $date,
                selectedPhotoData: $selectedPhotoData
            )
            .navigationTitle("Add Transaction")
            .toolbar {
                ToolbarItem(placement: .cancellationAction) {
                    Button("Cancel") {
                        presentationMode.wrappedValue.dismiss()
                    }
                }
                ToolbarItem(placement: .confirmationAction) {
                    Button("Save") {
                        if let value = AmountParser.parse(amount) {
                            saveItem(amount: value)
                        } else {
                            alertMessage = "Please ensure the amount is a valid number."
                            showingAlert = true
                        }
                    }
                }
            }
            .alert(isPresented: $showingAlert) {
                Alert(
                    title: Text("Save Error"),
                    message: Text(alertMessage),
                    dismissButton: .default(Text("OK"))
                )
            }
            .padding(.bottom, 4)
        }
        #if os(macOS)
        .frame(minWidth: 480, idealWidth: 520, minHeight: 390)
        #endif
    }

    private func saveItem(amount: NSDecimalNumber) {
        do {
            try Item.validatePayment(type: type, amount: amount, currency: currency, date: date)
            let newItem = Item(context: viewContext)
            newItem.timestamp = date
            newItem.amount = amount
            newItem.currency = currency
            newItem.type = type
            newItem.category = category
            newItem.notes = notes.isEmpty ? nil : notes

            try PhotoManager.shared.save(newItem, adding: selectedPhotoData, in: viewContext)
            HapticManager.shared.playSuccess()
            presentationMode.wrappedValue.dismiss()
        } catch {
            alertMessage = error.localizedDescription
            showingAlert = true
        }
    }
}
