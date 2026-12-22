import Foundation

struct ExchangeRateHistory: Codable {
    static let storageKey = "exchangeRateHistory.v1"

    struct Entry: Identifiable, Codable {
        let id: UUID
        let source: String
        let target: String
        let effectiveDate: Date
        let rate: Decimal
    }

    private(set) var entries: [Entry] = []

    init() {}

    init(data: Data) throws {
        if !data.isEmpty { self = try JSONDecoder().decode(Self.self, from: data) }
    }

    mutating func set(
        _ rate: Decimal, from source: String, to target: String, starting date: Date,
        calendar: Calendar = .current
    ) {
        guard rate > 0, !rate.isNaN, source != target else { return }
        let day = calendar.startOfDay(for: date)
        entries.removeAll { $0.source == source && $0.target == target && $0.effectiveDate == day }
        entries.append(Entry(id: UUID(), source: source, target: target, effectiveDate: day, rate: rate))
        entries.sort { $0.effectiveDate > $1.effectiveDate }
    }

    mutating func remove(_ entry: Entry) {
        entries.removeAll { $0.id == entry.id }
    }

    func rate(from source: String, to target: String, on date: Date) -> NSDecimalNumber? {
        if let entry = entries.first(where: {
            $0.source == source && $0.target == target && $0.effectiveDate <= date
        }) {
            return NSDecimalNumber(decimal: entry.rate)
        }
        guard let value = CurrencyConverter.exchangeRates[source]?[target] else { return nil }
        return NSDecimalNumber(string: value)
    }
}
