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

    func matches(_ item: Item) -> Bool {
        if text.isEmpty { return true }
        return matches(
            item.amount, fields: item.title, item.category.nonblank(or: "Uncategorized"), item.notes,
            item.currency, item.type, item.displayType, item.repaymentStatus?.rawValue
        ) || matches(item.remainingAmount)
    }

    func matches(_ schedule: Subscription) -> Bool {
        if text.isEmpty { return true }
        return matches(
            schedule.amount, fields: schedule.title, schedule.category.nonblank(or: "Uncategorized"), schedule.notes,
            schedule.currency, schedule.cycleUnit, schedule.type, schedule.type == "Outcome" ? "Expense" : nil)
    }

    func matches(_ month: MonthlySummary) -> Bool {
        if text.isEmpty { return true }
        return matches(
            month.balance, fields: month.month.formatted(.dateTime.month(.wide).year()), month.currency,
            decimalFormatter.string(from: month.income), decimalFormatter.string(from: month.expenses),
            decimalFormatter.string(from: month.balance)
        ) || matches(month.income) || matches(month.expenses)
    }

    func matches(_ account: AssetAccount) -> Bool {
        matches(nil, fields: account.name) || !matchingHoldings(in: account).isEmpty
    }

    func matchingHoldings(in account: AssetAccount) -> [Holding] {
        let holdings = account.holdings?.allObjects as? [Holding] ?? []
        return holdings.filter { matches(nil, fields: $0.name, $0.category, $0.currency) }
    }
}

struct GlobalSearchResults {
    let transactions: [Item]
    let schedules: [Subscription]
    let months: [MonthlySummary]
    let assets: [AssetAccount]

    var isEmpty: Bool { transactions.isEmpty && schedules.isEmpty && months.isEmpty && assets.isEmpty }

    init(
        query: RecordSearch, items: some Sequence<Item>, schedules: some Sequence<Subscription>,
        summaries: [MonthlySummary], accounts: some Sequence<AssetAccount>
    ) {
        let blank = query.text.isEmpty
        transactions = blank ? [] : items.filter(query.matches)
        self.schedules = blank ? [] : schedules.filter(query.matches)
        months = blank ? [] : summaries.filter(query.matches)
        assets = blank ? [] : accounts.filter(query.matches)
    }
}

extension Optional where Wrapped == String {
    func nonblank(or fallback: String) -> String {
        guard let text = self?.trimmingCharacters(in: .whitespacesAndNewlines), !text.isEmpty else { return fallback }
        return text
    }
}
