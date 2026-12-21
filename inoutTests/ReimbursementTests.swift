import CoreData
import XCTest

@testable import `inout`

final class ReimbursementTests: XCTestCase {
    private let start = Date(timeIntervalSince1970: 1_767_268_800)
    private let day: TimeInterval = 86_400

    private func deposit(in context: NSManagedObjectContext, currency: String = "EUR") -> Item {
        let item = Item(context: context)
        item.category = "Rent"
        item.amount = NSDecimalNumber(string: "120.15")
        item.type = Item.reimbursableType
        item.timestamp = start
        item.currency = currency
        return item
    }

    func testPartialAndFullRepaymentAndCorrections() throws {
        let controller = PersistenceController(inMemory: true)
        let context = controller.container.viewContext
        let item = deposit(in: context)
        try context.save()
        let id = item.objectID
        XCTAssertTrue(item.isOutstanding)
        XCTAssertEqual(item.remainingAmount, item.amount)
        XCTAssertTrue(MonthlySummary.group([item]).isEmpty)

        try item.addRepayment(amount: NSDecimalNumber(string: "20.05"), date: start + day)
        try context.save()
        XCTAssertEqual(item.remainingAmount, NSDecimalNumber(string: "100.10"))
        try item.addRepayment(amount: item.remainingAmount, date: start + 40 * day)
        try context.save()
        context.reset()

        let settled = try XCTUnwrap(context.existingObject(with: id) as? Item)
        XCTAssertFalse(settled.isOutstanding)
        XCTAssertEqual(settled.repaidAmount, settled.amount)
        XCTAssertEqual(settled.repaymentHistory.count, 2)
        XCTAssertTrue(Item.outstandingTotals([settled]).isEmpty)
        XCTAssertTrue(MonthlySummary.group([settled]).isEmpty)
        XCTAssertThrowsError(try settled.addRepayment(amount: 1, date: start + day))

        context.delete(try XCTUnwrap(settled.repaymentHistory.first))
        try context.save()
        XCTAssertEqual(settled.remainingAmount, NSDecimalNumber(string: "20.05"))
        context.delete(settled)
        try context.save()
        XCTAssertEqual(try context.count(for: Repayment.fetchRequest()), 0)
    }

    func testBalancesStaySeparateFromSpendingAndOtherCurrencies() throws {
        let controller = PersistenceController(inMemory: true)
        let context = controller.container.viewContext
        let first = deposit(in: context)
        let second = deposit(in: context)
        let third = deposit(in: context, currency: "USD")
        let expense = deposit(in: context)
        expense.type = "Outcome"
        expense.amount = 7
        let income = deposit(in: context)
        income.type = "Income"
        income.amount = 9
        try first.addRepayment(amount: 40, date: start)
        let items = [first, second, third, expense, income]
        let totals = Item.outstandingTotals(items)
        XCTAssertEqual(totals, ["EUR": NSDecimalNumber(string: "200.30"), "USD": NSDecimalNumber(string: "120.15")])
        let summary = try XCTUnwrap(MonthlySummary.group(items, target: "EUR").first)
        XCTAssertEqual(summary.income, 9)
        XCTAssertEqual(summary.expenses, 7)
        XCTAssertEqual(summary.balance, 2)
        XCTAssertEqual(summary.categoryExpenses, ["Rent": 7])
        XCTAssertFalse(expense.isOutstanding)
        XCTAssertThrowsError(try income.addRepayment(amount: 1, date: start))
    }

    func testRefundsReduceTheOriginalPurchaseMonthAndCanBeUndone() throws {
        let controller = PersistenceController(inMemory: true)
        let context = controller.container.viewContext
        let purchase = deposit(in: context)
        purchase.amount = 100
        purchase.type = "Outcome"
        let photo = Photo(context: context)
        photo.filename = "receipt.jpg"
        photo.item = purchase
        try context.save()
        XCTAssertNil(purchase.repaymentStatus)
        try purchase.addRepayment(amount: 30, date: start + 40 * day)
        try context.save()
        XCTAssertEqual(purchase.repaymentStatus, .partiallyRefunded)
        XCTAssertEqual(purchase.amount, 100)
        XCTAssertThrowsError(
            try Item.validatePayment(
                type: Item.reimbursableType, amount: 100, currency: "EUR", date: start, editing: purchase))
        XCTAssertFalse(purchase.isOutstanding)
        XCTAssertTrue(Item.outstandingTotals([purchase]).isEmpty)
        let months = MonthlySummary.group([purchase], target: "EUR")
        XCTAssertEqual(months.count, 1)
        let month = try XCTUnwrap(months.first)
        XCTAssertTrue(Calendar.current.isDate(month.month, equalTo: start, toGranularity: .month))
        XCTAssertEqual(month.expenses, 70)
        XCTAssertEqual(month.income, 0)
        XCTAssertEqual(month.categoryExpenses, ["Rent": 70])
        XCTAssertThrowsError(try purchase.addRepayment(amount: 71, date: start + 41 * day))

        try purchase.addRepayment(amount: 70, date: start + 42 * day)
        try context.save()
        XCTAssertEqual(purchase.repaymentStatus, .refunded)
        XCTAssertFalse(purchase.canRecordRepayment)
        let full = try XCTUnwrap(MonthlySummary.group([purchase], target: "EUR").first)
        XCTAssertEqual(full.expenses, 0)
        XCTAssertTrue(full.categoryExpenses.isEmpty)
        XCTAssertEqual(purchase.photos?.count, 1)
        XCTAssertEqual(try context.count(for: Item.fetchRequest()), 1)
        context.delete(try XCTUnwrap(purchase.repaymentHistory.last))
        try context.save()
        XCTAssertEqual(purchase.repaymentStatus, .partiallyRefunded)
        XCTAssertEqual(purchase.remainingAmount, 70)
    }

    func testInvalidRepaymentsAndEditsLeaveTheHistoryIntact() throws {
        let controller = PersistenceController(inMemory: true)
        let context = controller.container.viewContext
        let item = deposit(in: context)
        func validate(
            _ amount: NSDecimalNumber, type: String = Item.reimbursableType, currency: String = "EUR",
            date: Date? = nil
        ) throws {
            try Item.validatePayment(
                type: type, amount: amount, currency: currency, date: date ?? start, editing: item)
        }
        XCTAssertThrowsError(try validate(0))
        XCTAssertThrowsError(try validate(-1))
        XCTAssertNoThrow(try validate(120, type: "Outcome"))
        try item.addRepayment(amount: 50, date: start + day)
        XCTAssertThrowsError(try item.addRepayment(amount: 0, date: start))
        XCTAssertThrowsError(try item.addRepayment(amount: -1, date: start))
        XCTAssertThrowsError(try item.addRepayment(amount: NSDecimalNumber(string: "70.16"), date: start))
        XCTAssertThrowsError(try item.addRepayment(amount: 1, date: start - day))
        XCTAssertThrowsError(try validate(49))
        XCTAssertThrowsError(try validate(60, type: "Income"))
        XCTAssertThrowsError(try validate(60, type: "Outcome"))
        XCTAssertThrowsError(try validate(60, currency: "USD"))
        XCTAssertThrowsError(try validate(60, date: start + 2 * day))
        XCTAssertNoThrow(try validate(60))
        XCTAssertEqual(item.repaidAmount, 50)
        XCTAssertEqual(item.repaymentHistory.count, 1)
    }

    func testRefundUsesPurchaseRateAndLeavesCreditsAlone() throws {
        let context = PersistenceController(inMemory: true).container.viewContext
        let item = deposit(in: context, currency: "USD")
        item.type = "Outcome"
        item.amount = 100
        var rates = ExchangeRateHistory()
        rates.set(2, from: "USD", to: "EUR", starting: start)
        rates.set(3, from: "USD", to: "EUR", starting: start + day)
        try item.addRepayment(amount: 30, date: start + 40 * day)
        let credit = deposit(in: context, currency: "USD")
        credit.type = "Outcome"
        credit.amount = -10
        XCTAssertFalse(credit.canRecordRepayment)
        let summary = MonthlySummary.group([item, credit], target: "EUR", history: rates)
        XCTAssertEqual(summary.count, 1)
        XCTAssertEqual(summary.first?.expenses, 120)
        XCTAssertEqual(summary.first?.categoryExpenses["Rent"], 120)
    }

    func testCSVPreservesRepaymentHistoryAndExpenseCategories() throws {
        let controller = PersistenceController(inMemory: true)
        let context = controller.container.viewContext
        let deposit = deposit(in: context)
        try deposit.addRepayment(amount: 7, date: start + day)
        try deposit.addRepayment(amount: NSDecimalNumber(string: "0.15"), date: start + 2 * day)
        let regular = self.deposit(in: context)
        regular.type = "Outcome"
        try regular.addRepayment(amount: 30, date: start + day)
        let settled = self.deposit(in: context, currency: "GBP")
        try settled.addRepayment(amount: settled.remainingAmount, date: start + day)
        let csv = CSVManager.exportItemsToCSV([deposit, regular, settled])
        let restored = PersistenceController(inMemory: true)
        let target = restored.container.viewContext
        let result = try CSVManager.importItemsFromCSV(csv, into: target)
        XCTAssertEqual(result.imported, 3)
        XCTAssertEqual(try CSVManager.importItemsFromCSV(csv, into: target).duplicates, 3)
        let items = try target.fetch(Item.fetchRequest())
        let open = try XCTUnwrap(items.first(where: \.isOutstanding))
        XCTAssertEqual(open.remainingAmount, 113)
        XCTAssertEqual(open.repaymentHistory.compactMap(\.timestamp), [start + day, start + 2 * day])
        XCTAssertEqual(items.first { $0.currency == "GBP" }?.repaidAmount, settled.amount)
        XCTAssertEqual(items.first { $0.type == "Outcome" }?.repaymentStatus, .partiallyRefunded)
        XCTAssertEqual(try target.fetch(NSFetchRequest<NSManagedObject>(entityName: "Category")).count, 1)
    }

    func testInvalidCSVHistorySkipsWholeRowWithoutLeavingOrphans() throws {
        let controller = PersistenceController(inMemory: true)
        let context = controller.container.viewContext
        let csv = """
            A,10,EUR,Reimbursable,Rent,,2026-01-02,2026-01-03=4|2026-01-04=7
            B,10,EUR,Reimbursable,Rent,,2026-01-02,2026-01-01=4
            C,10,EUR,Income,Salary,,2026-01-02,2026-01-02=3
            D,0,EUR,Reimbursable,Rent,,2026-01-02,
            E,10,EUR,Reimbursable,Rent,,2026-01-02,broken
            F,10,EUR,Reimbursable,Rent,,2026-01-02
            """
        let result = try CSVManager.importItemsFromCSV(csv, into: context)
        XCTAssertEqual(result.skipped, 5)
        XCTAssertEqual(result.imported, 1)
        XCTAssertEqual(try context.count(for: Repayment.fetchRequest()), 0)
        XCTAssertEqual(try context.fetch(Item.fetchRequest()).first?.title, "F")
    }
}
