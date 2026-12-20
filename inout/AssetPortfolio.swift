import CoreData
import Foundation

private enum ValuationError: Error { case invalidEntry }

extension Holding {
    var valueHistory: [Valuation] {
        (valuations?.allObjects as? [Valuation] ?? []).sorted {
            ($0.timestamp ?? .distantPast) > ($1.timestamp ?? .distantPast)
        }
    }

    func recordValue(_ amount: NSDecimalNumber, on date: Date, calendar: Calendar = .current) throws {
        guard let context = managedObjectContext, !isDeleted,
            amount != .notANumber, amount.compare(NSDecimalNumber.zero) != .orderedAscending,
            calendar.startOfDay(for: date) <= Date()
        else {
            throw ValuationError.invalidEntry
        }

        // Each holding has one closing value per calendar day.
        let day = calendar.startOfDay(for: date)
        let value = valueHistory.first { $0.timestamp == day } ?? Valuation(context: context)
        value.holding = self
        value.timestamp = day
        value.amount = amount
    }
}

struct AssetPortfolio {
    struct Balance: Identifiable {
        let date: Date
        let amount: Decimal
        var id: Date { date }
    }

    let currency: String
    private(set) var balances: [Balance] = []
    private(set) var allocation: [String: Decimal] = [:]
    var total: Decimal { balances.last?.amount ?? 0 }
    var change: Decimal { total - (balances.first?.amount ?? 0) }

    init(_ valuations: some Sequence<Valuation>, currency: String) {
        self.currency = currency
        let selected = valuations.filter { $0.holding?.currency == currency }
            .sorted { ($0.timestamp ?? .distantPast) < ($1.timestamp ?? .distantPast) }
        var latest: [Holding: Decimal] = [:]
        var balance = Decimal.zero
        for value in selected {
            guard let holding = value.holding, let date = value.timestamp,
                let amount = value.amount?.decimalValue
            else { continue }

            // Only the changed holding contributes a delta. All other balances carry forward.
            balance += amount - (latest.updateValue(amount, forKey: holding) ?? 0)
            if balances.last?.date == date { balances.removeLast() }
            balances.append(Balance(date: date, amount: balance))
        }
        for (holding, amount) in latest where amount > 0 {
            allocation[holding.category.nonblank(or: "Other"), default: 0] += amount
        }
    }
}
