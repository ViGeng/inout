import Foundation

struct MonthlySpending: Equatable, Encodable {
    let month: Date
    let timeZone: String
    let netExpenses: [String: Decimal]
}

struct MonthlySpendingQuery {
    enum QueryError: Error { case invalidMonth }

    private let target: String
    private let history: ExchangeRateHistory
    private let fetch: (Range<Date>) throws -> [MonthlySummary.Entry]

    init(
        target: String, history: ExchangeRateHistory,
        fetch: @escaping (Range<Date>) throws -> [MonthlySummary.Entry]
    ) {
        self.target = target
        self.history = history
        self.fetch = fetch
    }

    func summary(containing date: Date, timeZone: TimeZone) throws -> MonthlySpending {
        var calendar = Calendar(identifier: .gregorian)
        calendar.timeZone = timeZone
        guard let interval = calendar.dateInterval(of: .month, for: date) else {
            throw QueryError.invalidMonth
        }

        let range = interval.start..<interval.end
        let purchases = try fetch(range).lazy.filter { range.contains($0.date) && $0.kind == .expense }
        let summaries = MonthlySummary.aggregate(purchases, calendar: calendar, target: target, history: history)
        return MonthlySpending(
            month: interval.start,
            timeZone: timeZone.identifier,
            netExpenses: Dictionary(uniqueKeysWithValues: summaries.map { ($0.currency, $0.expenses.decimalValue) })
        )
    }
}
