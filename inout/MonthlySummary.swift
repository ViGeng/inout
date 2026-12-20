import Foundation

struct MonthlySummary: Identifiable {
    struct ID: Hashable {
        let month: Date
        let currency: String
    }

    let id: ID
    var month: Date { id.month }
    var currency: String { id.currency }
    var income = NSDecimalNumber.zero
    var expenses = NSDecimalNumber.zero
    var balance: NSDecimalNumber { income.subtracting(expenses) }
    var categoryExpenses: [String: NSDecimalNumber] = [:]

    static func group(_ items: some Sequence<Item>, target: String = CurrencyConverter.localCurrencyCode,
                      history: ExchangeRateHistory = ExchangeRateHistory()) -> [MonthlySummary] {
        let calendar = Calendar.current
        var summaries: [ID: MonthlySummary] = [:]
        for item in items where !item.isReimbursable {
            guard let date = item.timestamp,
                  let month = calendar.dateInterval(of: .month, for: date)?.start else { continue }
            let value = CurrencyConverter.summaryAmount(
                item.remainingAmount, from: item.currency, to: target, on: date, history: history
            )
            let id = ID(month: month, currency: value.currency)
            summaries[id, default: MonthlySummary(id: id)].add(value.amount, type: item.type, category: item.category)
        }
        return summaries.values.sorted {
            $0.month == $1.month ? $0.currency < $1.currency : $0.month > $1.month
        }
    }

    static func trend(_ summaries: [MonthlySummary], currency: String) -> [MonthlySummary] {
        let matching = summaries.filter { $0.currency == currency }
        guard let latest = matching.map(\.month).max() else { return [] }
        return (-5...0).compactMap { offset in
            guard let date = Calendar.current.date(byAdding: .month, value: offset, to: latest) else { return nil }
            return matching.first { $0.month == date } ?? MonthlySummary(id: ID(month: date, currency: currency))
        }
    }

    var positiveCategoryTotal: Double {
        categoryExpenses.values.reduce(0) { $0 + max(0, $1.doubleValue) }
    }

    private mutating func add(_ amount: NSDecimalNumber, type: String?, category: String?) {
        if type == "Income" {
            income = income.adding(amount)
        } else {
            guard amount != .zero else { return }
            expenses = expenses.adding(amount)
            let name = category?.trimmingCharacters(in: .whitespacesAndNewlines) ?? ""
            let key = name.isEmpty ? "Uncategorized" : name
            categoryExpenses[key] = (categoryExpenses[key] ?? .zero).adding(amount)
        }
    }
}
