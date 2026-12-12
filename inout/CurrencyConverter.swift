import Foundation

struct CurrencyConverter {

    static let localCurrencyCode: String = Locale.current.currency?.identifier ?? "USD"

    static let supportedCurrencies = ["USD", "EUR", "CNY", "TRY", "GBP"]
    static let defaultCurrency = supportedCurrencies.contains(localCurrencyCode) ? localCurrencyCode : "USD"

    static func options(including current: String) -> [String] {
        current.isEmpty || supportedCurrencies.contains(current) ? supportedCurrencies : supportedCurrencies + [current]
    }

    // Keep exchange rates in decimal notation to avoid binary rounding.
    // You can modify these rates as needed.
    // Example: if localCurrencyCode is "USD", then 1 EUR = 1.08 USD
    static let exchangeRates: [String: [String: String]] = [
        "USD": [
            "EUR": "0.92", // 1 USD = 0.92 EUR
            "GBP": "0.79", // 1 USD = 0.79 GBP
            "CNY": "7.25", // 1 USD = 7.25 CNY
            "TRY": "32.5", // 1 USD = 32.5 TRY
            "USD": "1.0"
        ],
        "EUR": [
            "USD": "1.08", // 1 EUR = 1.08 USD
            "GBP": "0.86", // 1 EUR = 0.86 GBP
            "CNY": "7.87", // 1 EUR = 7.87 CNY
            "TRY": "35.3", // 1 EUR = 35.3 TRY
            "EUR": "1.0"
        ],
        "GBP": [
            "USD": "1.27", // 1 GBP = 1.27 USD
            "EUR": "1.16", // 1 GBP = 1.16 EUR
            "CNY": "9.15", // 1 GBP = 9.15 CNY
            "TRY": "41.0", // 1 GBP = 41.0 TRY
            "GBP": "1.0"
        ],
        "CNY": [
            "USD": "0.14", // 1 CNY = 0.14 USD
            "EUR": "0.13", // 1 CNY = 0.13 EUR
            "GBP": "0.11", // 1 CNY = 0.11 GBP
            "TRY": "4.48", // 1 CNY = 4.48 TRY
            "CNY": "1.0"
        ],
        "TRY": [
            "USD": "0.031", // 1 TRY = 0.031 USD
            "EUR": "0.028", // 1 TRY = 0.028 EUR
            "GBP": "0.024", // 1 TRY = 0.024 GBP
            "CNY": "0.22", // 1 TRY = 0.22 CNY
            "TRY": "1.0"
        ]
    ]

    static func summaryAmount(_ amount: NSDecimalNumber, from currency: String?,
                              to target: String, on date: Date, history: ExchangeRateHistory) -> (amount: NSDecimalNumber, currency: String) {
        let source = currency?.trimmingCharacters(in: .whitespacesAndNewlines).uppercased() ?? ""
        guard source != target, let rate = history.rate(from: source, to: target, on: date) else {
            return (amount, source.isEmpty ? "Unknown" : source)
        }
        return (amount.multiplying(by: rate), target)
    }
}
