import CoreData
import Foundation

enum TransactionOrigin: String, CaseIterable {
    case oneTime, schedule, unknown
}

protocol TransactionSource: NSManagedObject {
    static var transactionOrigin: TransactionOrigin { get }
    var ledgerID: UUID? { get set }
}

extension Subscription: TransactionSource {
    static let transactionOrigin = TransactionOrigin.schedule
}

extension Item {
    var origin: TransactionOrigin {
        sourceKind.flatMap(TransactionOrigin.init(rawValue:)) ?? .unknown
    }

    static func transactions<Source: TransactionSource>(from source: Source) -> NSFetchRequest<Item> {
        let request = transactionRequest
        guard let id = source.ledgerID else {
            request.predicate = NSPredicate(value: false)
            return request
        }
        request.predicate = NSPredicate(
            format: "sourceKind == %@ AND sourceLedgerID == %@", Source.transactionOrigin.rawValue, id as NSUUID)
        return request
    }

    func markOneTime() {
        sourceKind = TransactionOrigin.oneTime.rawValue
        sourceLedgerID = nil
    }

    // The source can be new in this save. Its ID stays on the transaction after deletion.
    func link<Source: TransactionSource>(to source: Source) {
        if source.ledgerID == nil { source.ledgerID = UUID() }
        sourceKind = Source.transactionOrigin.rawValue
        sourceLedgerID = source.ledgerID
    }
}
