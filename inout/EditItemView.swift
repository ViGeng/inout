import CoreData
import SwiftUI

struct EditItemView: View {
    @Environment(\.managedObjectContext) private var viewContext
    @Environment(\.presentationMode) var presentationMode
    @ObservedObject var item: Item

    // State for the form fields
    @State private var title: String = ""
    @State private var amountString: String = ""
    @State private var currency = CurrencyConverter.defaultCurrency
    @State private var type = "Outcome"
    @State private var category: String = ""
    @State private var notes: String = ""
    @State private var date: Date = Date()
    @State private var photos = TransactionPhotos()
    @State private var existingPhotos: [(photo: Photo, data: Data)] = []

    // Alert state
    @State private var showingAlert = false
    @State private var alertMessage = ""

    var body: some View {
        NavigationStack {
            ItemFormView(
                existingTitle: item.title.nonblank(or: "").isEmpty ? nil : $title,
                amount: $amountString,
                currency: $currency,
                type: $type,
                category: $category,
                notes: $notes,
                date: $date,
                photos: $photos,
                hasRepayments: (item.repayments?.count ?? 0) > 0
            )
            .navigationTitle("Edit Transaction")
            .toolbar {
                ToolbarItem(placement: .cancellationAction) {
                    Button("Cancel") {
                        presentationMode.wrappedValue.dismiss()
                    }
                }
                ToolbarItem(placement: .confirmationAction) {
                    Button("Save") {
                        if let value = AmountParser.parse(amountString) {
                            saveItem(amount: value)
                        } else {
                            alertMessage = "Please ensure the amount is a valid number."
                            showingAlert = true
                        }
                    }
                    .disabled(photos.pending > 0)
                }
            }
            .onAppear(perform: populateStateFromItem)
            .alert(isPresented: $showingAlert) {
                Alert(
                    title: Text("Save Error"),
                    message: Text(alertMessage),
                    dismissButton: .default(Text("OK"))
                )
            }
        }
        #if os(macOS)
            .frame(minWidth: 480, idealWidth: 520, minHeight: 420)
        #endif
    }

    private func populateStateFromItem() {
        title = item.title ?? ""
        amountString = item.amount.map { displayAmount($0, currency: nil) } ?? ""
        if let code = item.currency, !code.isEmpty { currency = code }
        type = item.type ?? "Outcome"
        category = item.category ?? ""
        notes = item.notes ?? ""
        date = item.timestamp ?? Date()

        if let photos = item.photos?.array as? [Photo] {
            existingPhotos = photos.compactMap { photo in
                guard let data = PhotoManager.shared.getPhoto(for: photo)?.toJPEGData() else { return nil }
                return (photo, data)
            }
            self.photos.data = existingPhotos.map(\.data)
        }
    }

    private func saveItem(amount: NSDecimalNumber) {
        do {
            try Item.validatePayment(type: type, amount: amount, currency: currency, date: date, editing: item)
            item.amount = amount
            item.title = title.isEmpty ? nil : title
            item.currency = currency
            item.type = type
            item.category = category
            item.notes = notes.isEmpty ? nil : notes
            item.timestamp = date

            let removed = existingPhotos.filter { !photos.data.contains($0.data) }.map(\.photo)
            let originalData = Set(existingPhotos.map(\.data))
            let added = photos.data.filter { !originalData.contains($0) }
            try PhotoManager.shared.save(item, adding: added, removing: removed, in: viewContext)
            HapticManager.shared.playSuccess()
            presentationMode.wrappedValue.dismiss()
        } catch {
            alertMessage = error.localizedDescription
            showingAlert = true
        }
    }
}
