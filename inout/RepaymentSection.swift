import CoreData
import SwiftUI

extension Item {
    var repaymentAction: String { isReimbursable ? "Record Repayment" : "Record Refund" }
    fileprivate var balanceLabel: String { isReimbursable ? "Outstanding" : "Net expense" }
}

struct RepaymentSection: View {
    @ObservedObject var item: Item
    @Environment(\.managedObjectContext) private var context
    @State private var adding = false
    @State private var removing: Repayment?
    @State private var removalFailed = false

    var body: some View {
        let history = item.repaymentHistory
        Section(item.isReimbursable ? "Reimbursement" : "Refunds") {
            if !history.isEmpty {
                LabeledContent(
                    item.isReimbursable ? "Repaid" : "Refunded",
                    value: displayAmount(item.repaidAmount, currency: item.currency)
                )
            }
            if item.isReimbursable || !history.isEmpty {
                LabeledContent(
                    item.balanceLabel,
                    value: displayAmount(item.remainingAmount, currency: item.currency)
                )
                .fontWeight(.semibold)
            }
            if item.repaymentStatus == .partiallyRefunded {
                Text(RepaymentStatus.partiallyRefunded.rawValue).foregroundStyle(.secondary)
            }
            if item.canRecordRepayment {
                Button(item.repaymentAction) { adding = true }
                    .accessibilityIdentifier("repayment.add")
            } else if let status = item.repaymentStatus {
                Label(status.rawValue, systemImage: "checkmark.circle.fill")
                    .foregroundStyle(.green)
            }
        }
        .monospacedDigit()
        .sheet(isPresented: $adding) { RepaymentForm(item: item) }

        if !history.isEmpty {
            Section(item.isReimbursable ? "Repayment History" : "Refund History") {
                ForEach(history) { payment in
                    HStack {
                        if let date = payment.timestamp {
                            Text(date, style: .date)
                        }
                        Spacer()
                        Text(displayAmount(payment.amount, currency: item.currency)).monospacedDigit()
                        Button(role: .destructive) {
                            removing = payment
                        } label: {
                            Label(item.isReimbursable ? "Remove Repayment" : "Remove Refund", systemImage: "trash")
                                .labelStyle(.iconOnly)
                        }
                        .buttonStyle(.borderless)
                        .help(item.isReimbursable ? "Remove Repayment" : "Remove Refund")
                    }
                }
            }
            .alert(item: $removing) { payment in
                Alert(
                    title: Text(item.isReimbursable ? "Remove repayment?" : "Remove refund?"),
                    message: Text(
                        "This will restore \(displayAmount(payment.amount, currency: item.currency)) to the balance."),
                    primaryButton: .destructive(Text("Remove")) {
                        context.delete(payment)
                        do {
                            try context.saveWithHaptics()
                        } catch {
                            context.rollback()
                            removalFailed = true
                        }
                    },
                    secondaryButton: .cancel()
                )
            }
            .alert("Could not remove this entry.", isPresented: $removalFailed) {}
        }
    }
}

struct RepaymentForm: View {
    @ObservedObject var item: Item
    @Environment(\.managedObjectContext) private var context
    @Environment(\.dismiss) private var dismiss
    @State private var amount: String
    @State private var date = Date()
    @State private var errorMessage = ""
    @State private var showingError = false

    init(item: Item) {
        self.item = item
        _amount = State(initialValue: displayAmount(item.remainingAmount, currency: nil))
    }

    var body: some View {
        NavigationStack {
            Form {
                LabeledContent(
                    item.balanceLabel,
                    value: displayAmount(item.remainingAmount, currency: item.currency)
                )
                HStack {
                    Text("Amount")
                    TextField("Amount", text: $amount)
                        .labelsHidden()
                        .multilineTextAlignment(.trailing)
                        .monospacedDigit()
                        #if os(iOS)
                    .keyboardType(.decimalPad)
                        #endif
                        .accessibilityIdentifier("repayment.amount")
                    Text(item.currency ?? "").foregroundStyle(.secondary)
                }
                DatePicker("Date", selection: $date, in: ...Date(), displayedComponents: .date)
            }
            .formStyle(.grouped)
            .navigationTitle(item.repaymentAction)
            .toolbar {
                ToolbarItem(placement: .cancellationAction) {
                    Button("Cancel") { dismiss() }
                }
                ToolbarItem(placement: .confirmationAction) {
                    Button("Save", action: save)
                }
            }
            .alert("Could not save this entry", isPresented: $showingError) {
                Button("OK", role: .cancel) {}
            } message: {
                Text(errorMessage)
            }
        }
        #if os(macOS)
        .frame(minWidth: 380, minHeight: 230)
        #endif
    }

    private func save() {
        do {
            guard let value = AmountParser.parse(amount) else { throw PaymentError.positiveAmount }
            try item.addRepayment(amount: value, date: date)
            do {
                try context.saveWithHaptics()
            } catch {
                context.rollback()
                throw error
            }
            dismiss()
        } catch {
            errorMessage = error.localizedDescription
            showingError = true
        }
    }
}
