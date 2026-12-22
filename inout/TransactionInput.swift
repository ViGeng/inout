import Foundation

struct TransactionInput: Equatable, Sendable {
    enum Kind: String, Sendable {
        case expense = "Outcome"
        case income = "Income"
    }

    struct Prepared: Equatable, Sendable {
        let kind: Kind
        let amount: String
        let currency: String
        let category: String
        let note: String
    }

    let kind: Kind
    var amount: String?
    var currency: String?
    var category: String?
    var note: String?

    /// The caller supplies only the local category names for this transaction kind.
    func prepare(currencies: [String], defaultCurrency: String, categoryNames: [String]) -> Prepared {
        let text = amount?.trimmingCharacters(in: .whitespacesAndNewlines) ?? ""
        let code = currency?.trimmingCharacters(in: .whitespacesAndNewlines).uppercased() ?? ""
        let selected = code.isEmpty ? defaultCurrency : code
        let name = category?.trimmingCharacters(in: .whitespacesAndNewlines) ?? ""
        let matches = Set(
            categoryNames.filter {
                $0.trimmingCharacters(in: .whitespacesAndNewlines).caseInsensitiveCompare(name) == .orderedSame
            })
        return Prepared(
            kind: kind,
            amount: AmountParser.parse(text) == nil ? "" : text,
            currency: currencies.contains(selected) ? selected : "",
            category: !name.isEmpty && matches.count == 1 ? matches.first ?? "" : "",
            note: note ?? ""
        )
    }
}
