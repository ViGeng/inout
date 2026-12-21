import CoreData
import Foundation

enum SampleData {
    static func seed(in context: NSManagedObjectContext) throws {
        try Category.seedDefaults(in: context)
        try seedHoldings(in: context)
        // Include a known manual entry alongside schedules and imports with no source metadata.
        let purchase = Item(context: context)
        purchase.markOneTime()
        purchase.type = "Outcome"
        purchase.currency = "EUR"
        purchase.amount = NSDecimalNumber(string: "12.50")
        purchase.category = "Groceries"
        purchase.notes = "Lunch at the market"
        purchase.timestamp = Calendar.current.date(from: DateComponents(year: 2026, month: 11, day: 30, hour: 12))
        try seedSchedules(in: context)
        guard let url = Bundle.main.url(forResource: "Scenarios", withExtension: "csv") else {
            throw CocoaError(.fileNoSuchFile)
        }
        try load(String(contentsOf: url, encoding: .utf8), into: context)
        let remaining = 1000 - (try context.count(for: Item.fetchRequest()))
        guard remaining >= 0 else { throw CocoaError(.fileReadCorruptFile) }
        try load(activityCSV(count: remaining, stress: false), into: context)
    }

    private static func load(_ csv: String, into context: NSManagedObjectContext) throws {
        let result = try CSVManager.importItemsFromCSV(csv, into: context)
        guard result.skipped == 0, result.duplicates == 0 else { throw CocoaError(.fileReadCorruptFile) }
    }

    private static func seedSchedules(in context: NSManagedObjectContext) throws {
        let dates = DateFormatter()
        dates.locale = Locale(identifier: "en_US_POSIX")
        dates.dateFormat = "yyyy-MM-dd"

        func date(_ text: String) throws -> Date {
            guard let date = dates.date(from: text) else { throw CocoaError(.fileReadCorruptFile) }
            return date
        }

        func schedule(
            _ title: String, _ amount: String, _ currency: String, _ type: String, _ category: String,
            every count: Int16, _ unit: String, from start: Date, through end: Date? = nil
        ) throws {
            guard let value = AmountParser.parse(amount) else { throw CocoaError(.fileReadCorruptFile) }
            let plan = Subscription(context: context)
            plan.title = title
            plan.amount = value
            plan.currency = currency
            plan.type = type
            plan.category = category
            plan.cycleCount = count
            plan.cycleUnit = unit
            plan.startDate = start
            plan.endDate = end
        }

        try schedule(
            "Museum pass", "15", "EUR", "Outcome", "Entertainment",
            every: 1, "month", from: date("2020-01-31"), through: date("2020-03-31"))
        try schedule(
            "Annual membership", "89", "EUR", "Outcome", "Sports",
            every: 1, "year", from: date("2024-02-29"), through: date("2026-02-28"))
        try schedule(
            "Monthly pay", "3450", "EUR", "Income", "Salary",
            every: 1, "month", from: date("2024-12-25"), through: date("2026-11-30"))
        try schedule(
            "Apartment rent", "1280", "EUR", "Outcome", "Rent",
            every: 1, "month", from: date("2024-12-01"), through: date("2026-11-30"))
        try schedule(
            "Quarterly dividend", "122.45", "USD", "Income", "Investment",
            every: 3, "month", from: date("2024-12-31"), through: date("2026-11-30"))
        try schedule(
            "Electricity bill", "97.30", "EUR", "Outcome", "Utilities",
            every: 2, "month", from: date("2025-01-31"), through: date("2026-11-30"))
        try schedule(
            "Vegetable box", "19.95", "EUR", "Outcome", "Groceries",
            every: 1, "week", from: date("2026-05-08"), through: date("2026-10-30"))
        try schedule(
            "Language tutoring", "125", "GBP", "Income", "Freelance",
            every: 2, "week", from: date("2025-11-15"), through: date("2026-03-31"))
        try schedule(
            "Shanghai meal allowance", "125", "CNY", "Income", "Travel",
            every: 1, "day", from: date("2026-04-28"), through: date("2026-05-04"))
        // Future plans show upcoming and final payments without changing the historical sample.
        let cutoff = try date("2026-11-30")
        let anchor = max(Date(), cutoff)
        guard let nextWeek = Calendar.current.date(byAdding: .day, value: 7, to: anchor),
            let nextMonth = Calendar.current.date(byAdding: .month, value: 1, to: anchor)
        else { throw CocoaError(.validationDateTooSoon) }
        try schedule(
            "Music subscription", "9.99", "EUR", "Outcome", "Entertainment",
            every: 1, "month", from: nextWeek)
        try schedule(
            "Final bike instalment", "125", "EUR", "Outcome", "Transport",
            every: 1, "month", from: nextMonth, through: nextMonth)
        try SubscriptionManager.generateTransactions(in: context, now: cutoff)
    }

    private static func seedHoldings(in context: NSManagedObjectContext) throws {
        let calendar = Calendar(identifier: .gregorian)
        guard let january = calendar.date(from: DateComponents(year: 2020, month: 1, day: 31)),
            let february = calendar.date(byAdding: .month, value: 1, to: january),
            let march = calendar.date(byAdding: .month, value: 2, to: january)
        else { throw CocoaError(.validationDateTooSoon) }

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
    }

    static func volumeCSV() -> String {
        activityCSV(count: 10_000, stress: true)
    }

    private static func activityCSV(count: Int, stress: Bool) -> String {
        // A fixed sequence keeps searches and repeat imports reproducible across launches.
        var state = stress ? 97 : 31
        func pick(_ upperBound: Int) -> Int {
            state = (state * 48_271) % 2_147_483_647
            return state % upperBound
        }

        let purchases: [(category: String, currency: String, cents: ClosedRange<Int>, titles: [String])] = [
            ("Groceries", "EUR", 750...8900, ["Farmers market", "Corner shop", "Green grocer", "Supermarket"]),
            ("Groceries", "EUR", 150...1800, ["Bakery", "Fruit stall", "Tea shop", "Fish market"]),
            ("Transport", "EUR", 220...2400, ["City tram", "Bike rental", "Regional train", "Car sharing"]),
            ("Dining", "EUR", 350...3700, ["Noodle bar", "Canteen", "Pizza night", "Sunday brunch"]),
            ("Dining", "EUR", 120...850, ["Espresso", "Croissant", "Bubble tea", "Ice cream"]),
            ("Health", "EUR", 490...5200, ["Pharmacy", "Dental visit", "Eye test", "Physiotherapy"]),
            ("Home", "EUR", 250...5100, ["Hardware store", "Houseplants", "Laundry", "Kitchen supplies"]),
            ("Entertainment", "EUR", 550...4950, ["Cinema", "Jazz club", "Theatre", "Concert ticket"]),
            ("Education", "GBP", 490...3700, ["Bookshop", "Online course", "Study guide", "Workbook"]),
            ("Software", "USD", 129...3200, ["Cloud backup", "Photo editor", "Design tools", "Web hosting"]),
            ("Sports", "EUR", 450...3950, ["Climbing gym", "Swimming pool", "Tennis court", "Yoga class"]),
            ("Clothing", "EUR", 799...9800, ["Running shoes", "Tailor", "Scarf", "Secondhand shop"]),
            ("Gifts", "EUR", 350...6900, ["Birthday gift", "Flowers", "Gift wrap", "Postcards"]),
            ("Pets", "EUR", 390...5950, ["Cat food", "Vet visit", "Pet supplies", "Dog walking"]),
            ("Hobbies", "EUR", 175...4600, ["Guitar strings", "Art supplies", "Photo prints", "Pottery studio"]),
            ("Travel", "EUR", 500...7200, ["Train reservation", "Luggage storage", "Airport bus", "Hostel"]),
        ]
        var csv = CSVManager.Columns.withRepayments.joined(separator: ",") + "\n"
        for _ in 0..<count {
            // The stress import uses separate dates so its first run adds exactly 10,000 rows.
            let month = (stress ? 2022 * 12 : 2024 * 12 + 11) + pick(24)
            let prefix = String(format: "%04d-%02d-", month / 12, month % 12 + 1)
            let day = 2 + pick(25)
            let date = prefix + String(format: "%02dT%02d:%02d:00Z", day, 7 + pick(15), pick(60))
            let returned = prefix + String(format: "%02d", day + 2)
            let purchase = purchases[pick(purchases.count)]
            let title = purchase.titles[pick(purchase.titles.count)]
            let cents = purchase.cents.lowerBound + pick(purchase.cents.count)
            let amount = String(format: "%d.%02d", cents / 100, cents % 100)
            let payment = "\(title),\(amount),\(purchase.currency),Outcome,\(purchase.category),,\(date),"
            switch pick(100) {
            case 0..<4:
                csv += "Translation fee,\(45 + pick(250)),USD,Income,Freelance,,\(date),\n"
            case 4..<7:
                csv += "Savings interest,\(amount),EUR,Income,Investment,,\(date),\n"
            case 7..<10:
                let history = stress && pick(2) == 0 ? "" : "\(returned)=\(amount)"
                csv += "Client visit,\(amount),EUR,Reimbursable,Travel,,\(date),\(history)\n"
            case 10..<13:
                csv += "\(payment)\(returned)=\(amount)\n"
            case 13..<16:
                csv += "\(payment)\(returned)=1\n"
            default:
                csv += payment + "\n"
            }
        }
        return csv
    }
}
