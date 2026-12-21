import CoreData
import Foundation

enum RepaymentStatus: String {
    case outstanding = "Outstanding"
    case settled = "Settled"
    case partiallyRefunded = "Partially Refunded"
    case refunded = "Refunded"
}

enum PaymentError: LocalizedError {
    case positiveAmount, exceedsBalance, invalidDate, lockedTerms, unavailable

    var errorDescription: String? {
        switch self {
        case .positiveAmount:
            return "Enter an amount greater than zero."
        case .exceedsBalance:
            return "The total returned cannot exceed the original payment."
        case .invalidDate:
            return "The return date cannot be earlier than the original payment."
        case .lockedTerms:
            return "Remove the recorded refunds or repayments before changing the transaction type or currency."
        case .unavailable:
            return "Only expenses greater than zero can receive a refund or repayment."
        }
    }
}

extension Item {
    static let reimbursableType = "Reimbursable"

    static var transactionRequest: NSFetchRequest<Item> {
        let request = Item.fetchRequest()
        request.sortDescriptors = [NSSortDescriptor(keyPath: \Item.timestamp, ascending: false)]
        request.relationshipKeyPathsForPrefetching = ["repayments"]
        return request
    }

    static func categoryType(for type: String) -> String {
        type == reimbursableType ? "Outcome" : type
    }

    var displayType: String {
        let categoryType = Self.categoryType(for: type ?? "Outcome")
        return categoryType == "Outcome" ? "Expense" : categoryType
    }

    var isReimbursable: Bool { type == Self.reimbursableType }

    var supportsRepayments: Bool {
        (isReimbursable || type == "Outcome" || type == nil)
            && amount?.compare(NSDecimalNumber.zero) == .orderedDescending
    }

    var repaymentHistory: [Repayment] {
        (repayments?.allObjects as? [Repayment] ?? []).sorted {
            ($0.timestamp ?? .distantPast) < ($1.timestamp ?? .distantPast)
        }
    }

    var repaidAmount: NSDecimalNumber {
        guard let repayments, repayments.count > 0, let payments = repayments as? Set<Repayment> else { return .zero }
        return payments.reduce(.zero) { $0.adding($1.amount ?? .zero) }
    }

    // The same balance represents a receivable for a deposit and net spending for a purchase.
    var remainingAmount: NSDecimalNumber {
        (amount ?? .zero).subtracting(repaidAmount)
    }

    var canRecordRepayment: Bool {
        supportsRepayments && remainingAmount.compare(NSDecimalNumber.zero) == .orderedDescending
    }

    var repaymentStatus: RepaymentStatus? {
        if isReimbursable { return canRecordRepayment ? .outstanding : .settled }
        guard supportsRepayments, let repayments, repayments.count > 0 else { return nil }
        return canRecordRepayment ? .partiallyRefunded : .refunded
    }

    var isOutstanding: Bool { isReimbursable && canRecordRepayment }

    static func outstandingTotals(_ items: some Sequence<Item>) -> [String: NSDecimalNumber] {
        var totals: [String: NSDecimalNumber] = [:]
        for item in items where item.isOutstanding {
            let currency = item.currency.nonblank(or: "Unknown")
            totals[currency] = (totals[currency] ?? .zero).adding(item.remainingAmount)
        }
        return totals
    }

    static func validatePayment(
        type: String, amount: NSDecimalNumber, currency: String, date: Date, editing item: Item? = nil
    ) throws {
        if type == reimbursableType && amount.compare(NSDecimalNumber.zero) != .orderedDescending {
            throw PaymentError.positiveAmount
        }
        guard let item, let first = item.repaymentHistory.first else { return }
        guard type == (item.type ?? "Outcome"), currency == item.currency else { throw PaymentError.lockedTerms }
        guard amount.compare(item.repaidAmount) != .orderedAscending else { throw PaymentError.exceedsBalance }
        guard let firstDate = first.timestamp, firstDate >= Calendar.current.startOfDay(for: date) else {
            throw PaymentError.invalidDate
        }
    }

    func addRepayment(amount: NSDecimalNumber, date: Date) throws {
        guard supportsRepayments, let context = managedObjectContext, !isDeleted else {
            throw PaymentError.unavailable
        }
        guard amount.compare(NSDecimalNumber.zero) == .orderedDescending else { throw PaymentError.positiveAmount }
        guard amount.compare(remainingAmount) != .orderedDescending else { throw PaymentError.exceedsBalance }
        guard let timestamp, date >= Calendar.current.startOfDay(for: timestamp) else { throw PaymentError.invalidDate }
        let payment = Repayment(context: context)
        payment.amount = amount
        payment.timestamp = date
        payment.item = self
    }
}
