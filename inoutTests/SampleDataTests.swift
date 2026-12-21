import CoreData
import XCTest

@testable import `inout`

final class SampleDataTests: XCTestCase {
    func testDefaultSampleCoversCashFlowReturnsAndImportBoundaries() throws {
        let session = PersistenceController.sampleSession()
        XCTAssertNil(session.loadError)
        let items = try session.container.viewContext.fetch(Item.transactionRequest)
        XCTAssertEqual(items.count, 1000)
        XCTAssertEqual(Set(items.map(\.origin)), Set(TransactionOrigin.allCases))
        XCTAssertEqual(Set(items.compactMap(\.type)), ["Income", "Outcome", "Reimbursable"])
        XCTAssertEqual(Set(items.compactMap(\.currency)), ["EUR", "USD", "GBP", "CNY", "TRY", "JPY"])
        XCTAssertGreaterThanOrEqual(Set(items.compactMap(\.category)).count, 20)
        XCTAssertGreaterThanOrEqual(Set(items.compactMap(\.title)).count, 75)
        XCTAssertGreaterThanOrEqual(Set(items.compactMap(\.amount)).count, 700)
        XCTAssertTrue(items.contains { $0.notes?.contains("\n") == true })
        XCTAssertEqual(items.filter { $0.title == "Platform ticket" }.count, 2)
        let summaries = MonthlySummary.group(items, target: "EUR")
        let trend = MonthlySummary.trend(summaries, currency: "EUR")
        XCTAssertEqual(trend.count, 6)
        XCTAssertTrue(trend.allSatisfy { $0.income.intValue > 0 && $0.expenses.intValue > 0 })
        XCTAssertTrue(trend.contains { $0.balance.intValue < 0 })
        XCTAssertTrue(trend.contains { $0.balance.intValue > 0 })
        XCTAssertTrue(summaries.contains { $0.currency == "JPY" && $0.expenses == 2400 })
        XCTAssertEqual(Item.outstandingTotals(items), ["EUR": 125, "USD": 30])
        XCTAssertEqual(items.first { $0.title == "Studio deposit" }?.repaymentHistory.count, 2)
        XCTAssertEqual(items.first { $0.title == "Raincoat" }?.repaymentStatus, .partiallyRefunded)
        XCTAssertEqual(items.first { $0.title == "Raincoat" }?.remainingAmount, 49)
        XCTAssertEqual(items.first { $0.title == "Headphones" }?.repaymentStatus, .refunded)
        XCTAssertTrue(items.contains { $0.repaymentStatus == .settled })
        XCTAssertTrue(items.contains { $0.amount == NSDecimalNumber(string: "0.01") })
        XCTAssertTrue(items.contains { ($0.amount?.intValue ?? 0) < 0 })
        XCTAssertTrue(items.contains { $0.title == nil && $0.category == nil })

        let target = PersistenceController(inMemory: true).container.ledgerContext
        let result = try CSVManager.importItemsFromCSV(CSVManager.exportItemsToCSV(items), into: target)
        XCTAssertEqual(result.imported, 1000)
        XCTAssertEqual(result.duplicates, 0)
        XCTAssertEqual(result.skipped, 0)
        let restored = try target.fetch(Item.transactionRequest)
        XCTAssertTrue(restored.allSatisfy { $0.origin == .unknown && $0.sourceLedgerID == nil })
        XCTAssertEqual(Item.outstandingTotals(restored), Item.outstandingTotals(items))
        XCTAssertEqual(MonthlySummary.group(restored, target: "EUR").map(\.balance), summaries.map(\.balance))
    }

    func testSchedulesIncludeLeapDaysShortTripsAndMultiWeekIntervals() throws {
        let context = PersistenceController.sampleSession().container.ledgerContext
        let plans = try context.fetch(Subscription.fetchRequest())
        XCTAssertEqual(Set(plans.compactMap(\.cycleUnit)), ["day", "week", "month", "year"])
        XCTAssertEqual(Set(plans.compactMap(\.type)), ["Income", "Outcome"])
        let statuses = plans.map { renewalStatus(for: $0) }
        XCTAssertTrue(statuses.contains("Ended"))
        XCTAssertTrue(statuses.contains { $0.hasPrefix("Next:") })
        XCTAssertTrue(statuses.contains { $0.hasPrefix("Final:") })
        let items = try context.fetch(Item.transactionRequest)
        func dates(_ title: String) -> [Date] {
            items.filter { $0.title == title }.compactMap(\.timestamp).sorted()
        }
        let calendar = Calendar(identifier: .gregorian)
        let daily = dates("Shanghai meal allowance")
        XCTAssertEqual(daily.count, 7)
        XCTAssertEqual(daily.map { calendar.component(.day, from: $0) }, [28, 29, 30, 1, 2, 3, 4])
        let lessons = dates("Language tutoring")
        XCTAssertGreaterThan(lessons.count, 5)
        for (start, end) in zip(lessons, lessons.dropFirst()) {
            XCTAssertEqual(calendar.dateComponents([.day], from: start, to: end).day, 14)
        }
        XCTAssertEqual(dates("Annual membership").map { calendar.component(.day, from: $0) }, [29, 28, 28])
        XCTAssertEqual(dates("Quarterly dividend").count, 8)
        XCTAssertEqual(dates("Monthly pay").count, 24)
    }

    func testSampleSessionUsesFreshMemoryAndReplaysAssetsAndRecurringCharges() throws {
        let session = PersistenceController.sampleSession()
        XCTAssertNil(session.loadError)
        let stores = session.container.persistentStoreCoordinator.persistentStores
        XCTAssertEqual(stores.map(\.type), [NSInMemoryStoreType])
        let context = session.container.ledgerContext
        try SubscriptionManager.generateTransactions(in: context)
        try context.rebuildProjections()
        try SubscriptionManager.generateTransactions(in: context)
        let transactions = try context.fetch(Item.transactionRequest)
        XCTAssertEqual(transactions.count, 1000)
        let plans = try context.fetch(Subscription.fetchRequest())
        let passID = try XCTUnwrap(plans.first { $0.title == "Museum pass" }?.ledgerID)
        let fees = transactions.filter { $0.sourceLedgerID == passID }
        XCTAssertTrue(fees.allSatisfy { $0.origin == .schedule && $0.title == "Museum pass" })
        XCTAssertEqual(fees.compactMap(\.amount), [15, 15, 15])
        let calendar = Calendar(identifier: .gregorian)
        XCTAssertEqual(fees.compactMap(\.timestamp).map { calendar.component(.day, from: $0) }, [31, 29, 31])
        let values = try context.fetch(Valuation.fetchRequest())
        XCTAssertEqual(AssetPortfolio(values, currency: "EUR").balances.map(\.amount), [1000, 1500, 1200])
        XCTAssertEqual(AssetPortfolio(values, currency: "USD").total, 400)

        _ = try CSVManager.importItemsFromCSV(sample("Household"), into: context)
        XCTAssertEqual(try context.count(for: Item.fetchRequest()), 1012)
        let next = PersistenceController.sampleSession().container.ledgerContext
        let fresh = try next.fetch(Item.transactionRequest)
        XCTAssertEqual(fresh.count, 1000)
        XCTAssertFalse(fresh.contains { $0.title == "Rental deposit" })
        XCTAssertEqual(Item.outstandingTotals(fresh), Item.outstandingTotals(transactions))
    }

    @MainActor
    func testVolumeImportAndRepeat() async throws {
        let context = PersistenceController.sampleSession().container.ledgerContext
        let before = try context.count(for: LedgerEvent.events())
        let originalIDs = Set(try context.fetch(Item.transactionRequest).map(\.objectID))
        let coordinator = try XCTUnwrap(context.persistentStoreCoordinator)
        let source = CSVManager.ImportSource.generated { SampleData.volumeCSV() }
        let result = try await CSVManager.importCSV(source, coordinator: coordinator, criteria: .default)
        XCTAssertEqual(result.imported, 10_000)
        XCTAssertEqual(result.skipped, 0)
        XCTAssertEqual(result.duplicates, 0)
        let repeated = try await CSVManager.importCSV(source, coordinator: coordinator, criteria: .default)
        XCTAssertEqual(repeated.duplicates, 10_000)
        XCTAssertEqual(try context.count(for: LedgerEvent.events()), before + 1)
        XCTAssertEqual(try context.count(for: Item.fetchRequest()), 11_000)
        let items = try context.fetch(Item.transactionRequest).filter { !originalIDs.contains($0.objectID) }
        XCTAssertEqual(items.count, 10_000)
        XCTAssertGreaterThan(Set(items.compactMap(\.amount)).count, 3000)
        XCTAssertGreaterThan(Set(items.compactMap(\.category)).count, 12)
        XCTAssertTrue(items.contains(where: \.isOutstanding))
        XCTAssertTrue(items.contains { $0.repaymentStatus == .refunded })
        XCTAssertTrue(items.contains { $0.repaymentStatus == .partiallyRefunded })
        let months = MonthlySummary.group(items, target: "EUR")
        XCTAssertEqual(months.filter { $0.currency == "EUR" }.count, 24)
        XCTAssertTrue(months.allSatisfy { $0.income.intValue > 0 && $0.expenses.intValue > 0 })
    }

    private func sample(_ name: String) throws -> String {
        let url = try XCTUnwrap(Bundle.main.url(forResource: name, withExtension: "csv"))
        return try String(contentsOf: url, encoding: .utf8)
    }

    func testHouseholdTotalsSurviveReplayAndCSVTransfer() throws {
        let context = PersistenceController(inMemory: true).container.ledgerContext
        let csv = try sample("Household")
        let result = try CSVManager.importItemsFromCSV(csv, into: context)
        XCTAssertEqual(result.imported, 12)
        XCTAssertEqual(result.duplicates, 0)
        XCTAssertEqual(result.skipped, 0)
        XCTAssertEqual(try CSVManager.importItemsFromCSV(csv, into: context).duplicates, 12)
        XCTAssertEqual(try context.count(for: LedgerEvent.events()), 1)

        try context.rebuildProjections()
        context.reset()
        let items = try context.fetch(Item.transactionRequest)
        XCTAssertEqual(items.count, 12)
        XCTAssertEqual(try context.count(for: Repayment.fetchRequest()), 6)
        XCTAssertEqual(Item.outstandingTotals(items), ["EUR": 175, "USD": 60])
        XCTAssertEqual(items.first { $0.title == "Jacket" }?.repaymentStatus, .partiallyRefunded)
        XCTAssertEqual(items.first { $0.title == "Shoes" }?.repaymentStatus, .refunded)
        XCTAssertEqual(items.first { $0.title == "Conference" }?.repaymentStatus, .settled)
        let summaries = MonthlySummary.group(items, target: "EUR")
        XCTAssertEqual(summaries.map(\.currency), ["EUR", "JPY", "EUR", "EUR"])
        XCTAssertEqual(summaries.map(\.income), [3000, 0, 0, 2800])
        XCTAssertEqual(summaries.map(\.expenses), [950, 1200, 18, 900])
        XCTAssertEqual(summaries.map(\.balance), [2050, -1200, -18, 1900])
        XCTAssertEqual(summaries.first?.categoryExpenses, ["Rent": 910, "Clothing": 40])
        let trend = MonthlySummary.trend(summaries, currency: "EUR")
        XCTAssertEqual(trend.map(\.balance), [0, 0, 1900, -18, 0, 2050])

        let exported = CSVManager.exportItemsToCSV(items)
        let restored = PersistenceController(inMemory: true).container.ledgerContext
        XCTAssertEqual(try CSVManager.importItemsFromCSV(exported, into: restored).imported, 12)
        XCTAssertEqual(CSVManager.exportItemsToCSV(try restored.fetch(Item.transactionRequest)), exported)
    }

    func testImportChecksRejectBadRowsAndKeepValidNeighbors() throws {
        let context = PersistenceController(inMemory: true).container.ledgerContext
        let csv = try sample("ImportChecks")
        let result = try CSVManager.importItemsFromCSV(csv, into: context)
        XCTAssertEqual(result.imported, 4)
        XCTAssertEqual(result.skipped, 7)
        XCTAssertEqual(result.duplicates, 1)
        let items = try context.fetch(Item.transactionRequest)
        let cafe = try XCTUnwrap(items.first { $0.title == "Café, 東京" })
        XCTAssertEqual(cafe.amount, NSDecimalNumber(string: "12.34"))
        XCTAssertEqual(cafe.notes, "First line\nHe said \"hello\".")
        XCTAssertEqual(items.filter { $0.title == "Bus" }.count, 2)
        XCTAssertEqual(items.first { $0.title == "Deposit" }?.remainingAmount, 7)
        XCTAssertEqual(try context.count(for: Repayment.fetchRequest()), 1)
        let categories = try context.fetch(Category.fetchRequest())
        XCTAssertEqual(categories.compactMap(\.name).sorted(), ["Food", "Rent", "Transport"])
        let repeated = try CSVManager.importItemsFromCSV(csv, into: context)
        XCTAssertEqual(repeated.imported, 0)
        XCTAssertEqual(repeated.skipped, 7)
        XCTAssertEqual(repeated.duplicates, 5)
        XCTAssertFalse(context.hasChanges)
        XCTAssertEqual(try context.count(for: LedgerEvent.events()), 1)
    }

    func testRejectedHistoryLeavesNoPendingWrites() throws {
        let context = PersistenceController(inMemory: true).container.ledgerContext
        let csv = "Deposit,10,EUR,Reimbursable,Rent,,2024-02-29,2024-03-01=4|2024-03-02=7"
        let result = try CSVManager.importItemsFromCSV(csv, into: context)
        XCTAssertEqual(result.skipped, 1)
        XCTAssertFalse(context.hasChanges)
        XCTAssertEqual(try context.count(for: Repayment.fetchRequest()), 0)
        XCTAssertEqual(try context.count(for: LedgerEvent.events()), 0)

        let draft = Item(context: context)
        draft.title = "Unsaved"
        XCTAssertEqual(try CSVManager.importItemsFromCSV(csv, into: context).skipped, 1)
        XCTAssertTrue(draft.isInserted)
        XCTAssertEqual(context.insertedObjects, [draft])
        XCTAssertEqual(try context.count(for: LedgerEvent.events()), 0)
    }
}
