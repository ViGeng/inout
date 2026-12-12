import Foundation

enum AmountParser {
    // Decimal keyboards may emit a comma. Reject grouping and partial number parses.
    static func parse(_ text: String) -> NSDecimalNumber? {
        let value = text.trimmingCharacters(in: .whitespacesAndNewlines)
            .replacingOccurrences(of: ",", with: ".")
        guard value.range(of: #"^[+-]?(?:[0-9]+(?:\.[0-9]+)?|\.[0-9]+)$"#, options: .regularExpression) != nil,
              value.filter(\.isNumber).drop(while: { $0 == "0" }).count <= 38 else { return nil }
        let number = NSDecimalNumber(string: value, locale: Locale(identifier: "en_US_POSIX"))
        return number == .notANumber ? nil : number
    }
}
