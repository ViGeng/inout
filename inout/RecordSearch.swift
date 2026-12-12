import Foundation

struct RecordSearch {
    let text: String
    private let amountText: String
    private let amount: NSDecimalNumber?

    init(_ query: String) {
        text = query.trimmingCharacters(in: .whitespacesAndNewlines)
        amountText = text.replacingOccurrences(of: ",", with: ".")
        amount = AmountParser.parse(text)
    }

    func matches(_ value: NSDecimalNumber?, fields: String?...) -> Bool {
        if text.isEmpty { return true }
        if fields.contains(where: { $0?.localizedCaseInsensitiveContains(text) == true }) { return true }
        guard let value else { return false }
        return value == amount || value.stringValue.contains(amountText)
    }
}

extension Optional where Wrapped == String {
    func nonblank(or fallback: String) -> String {
        guard let text = self?.trimmingCharacters(in: .whitespacesAndNewlines), !text.isEmpty else { return fallback }
        return text
    }
}
