import CoreData
import Foundation

enum SampleData {
    static func seed(in context: NSManagedObjectContext) throws {
        try Category.seedDefaults(in: context)
        let calendar = Calendar(identifier: .gregorian)
        guard let january = calendar.date(from: DateComponents(year: 2020, month: 1, day: 31)),
            let february = calendar.date(byAdding: .month, value: 1, to: january),
            let march = calendar.date(byAdding: .month, value: 2, to: january)
        else { throw CocoaError(.validationDateTooSoon) }

        let pass = Subscription(context: context)
        pass.title = "Museum pass"
        pass.type = "Outcome"
        pass.category = "Entertainment"
        pass.currency = "EUR"
        pass.amount = 15
        pass.cycleUnit = "month"
        pass.cycleCount = 1
        pass.startDate = january
        pass.endDate = march

        let account = AssetAccount(context: context)
        account.name = "Sample bank"
        func holding(_ name: String, currency: String) -> Holding {
            let holding = Holding(context: context)
            holding.account = account
            holding.name = name
            holding.category = "Cash"
            holding.currency = currency
            return holding
        }
        let savings = holding("Savings", currency: "EUR")
        try savings.recordValue(1000, on: january)
        try savings.recordValue(1200, on: march)
        let reserve = holding("Reserve", currency: "EUR")
        try reserve.recordValue(500, on: february)
        try reserve.recordValue(0, on: march)
        try holding("Travel", currency: "USD").recordValue(400, on: january)
        try SubscriptionManager.generateTransactions(in: context, now: march)
    }

    static func volumeCSV() -> String {
        var csv = CSVManager.Columns.withRepayments.joined(separator: ",") + "\n"
        for index in 0..<2500 {
            let month = index % 24
            let date = String(format: "%04d-%02d-%02d", 2024 + month / 12, 1 + month % 12, 1 + index / 24 % 28)
            csv += "Pay \(index),100,EUR,Income,Salary,,\(date),\n"
            csv += "Lunch \(index),12.50,EUR,Outcome,Food,,\(date),\(date)=2.50\n"
            csv += "Trip \(index),40,EUR,Reimbursable,Travel,,\(date),\(date)=15\n"
            csv += "Bus \(index),2,EUR,Outcome,Transport,,\(date),\n"
        }
        return csv
    }
}
