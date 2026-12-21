import XCTest
#if os(iOS)
import UIKit
#endif

extension XCUIApplication {
    @MainActor
    static func isolated() -> XCUIApplication {
        let app = XCUIApplication()
        app.launchArguments += ["-inoutUITesting", "-AppleLanguages", "(en)", "-AppleLocale", "en_US"]
        return app
    }
}

final class inoutUITests: XCTestCase {
    override func setUpWithError() throws {
        continueAfterFailure = false
    }

    #if os(macOS)
    @MainActor
    func testMacSampleEditorStaysBesideList() {
        let app = XCUIApplication()
        app.launchArguments = ["-inoutSamples", "-AppleLanguages", "(en)", "-AppleLocale", "en_IE"]
        app.launch()
        let window = app.windows.firstMatch
        let count = window.staticTexts["sample.count"]
        XCTAssertTrue(count.waitForExistence(timeout: 8))
        XCTAssertEqual(count.value as? String ?? count.label, "1,000 transactions")

        for name in ["Schedules", "transaction.add"] {
            let control = window.descendants(matching: .any)[name].firstMatch
            XCTAssertTrue(control.waitForExistence(timeout: 5), "Missing \(name)")
            control.click()
        }

        let amount = window.textFields["entry.amount"]
        XCTAssertTrue(amount.waitForExistence(timeout: 5))
        XCTAssertFalse(window.sheets.firstMatch.exists)
        let search = window.searchFields.firstMatch
        XCTAssertTrue(search.isHittable)
        XCTAssertGreaterThan(amount.frame.minX, search.frame.maxX)
        amount.click()
        amount.typeText("9.99")
        XCTAssertTrue(window.buttons["Save"].isHittable)

        let attachment = XCTAttachment(screenshot: window.screenshot())
        attachment.name = "Transactions Editor"
        attachment.lifetime = .keepAlways
        add(attachment)

        window.buttons["Cancel"].click()
        XCTAssertTrue(amount.waitForNonExistence(timeout: 5))
        XCTAssertEqual(count.value as? String ?? count.label, "1,000 transactions")
    }
    #elseif os(iOS)
    @MainActor
    private func tap(_ element: XCUIElement) {
        XCTAssertTrue(element.waitForExistence(timeout: 8), "Missing \(element)")
        element.tap()
    }

    @MainActor
    private func saveAmount(_ app: XCUIApplication, amount: String) {
        let value = app.textFields["entry.amount"]
        tap(value)
        value.typeText(amount)
        tap(app.buttons["Save"])
        XCTAssertTrue(value.waitForNonExistence(timeout: 5))
    }

    @MainActor
    private func capture(_ app: XCUIApplication, named name: String) {
        let image = XCTAttachment(screenshot: app.screenshot())
        image.name = name
        image.lifetime = .keepAlways
        add(image)
    }

    @MainActor
    func testExpenseCanBeMarkedReimbursableAfterSaving() throws {
        try XCTSkipUnless(UIDevice.current.userInterfaceIdiom == .phone)
        let app = XCUIApplication.isolated()
        app.launch()
        tap(app.buttons["transaction.add"])
        let flag = app.switches["entry.reimbursable"].firstMatch
        // SwiftUI exposes the whole row as a switch, but only the trailing control responds to taps.
        var control: XCUICoordinate { flag.coordinate(withNormalizedOffset: CGVector(dx: 0.9, dy: 0.5)) }
        let expense = app.segmentedControls.buttons["Expense"]
        XCTAssertTrue(flag.waitForExistence(timeout: 5))
        XCTAssertTrue(expense.isSelected)
        XCTAssertFalse(app.segmentedControls.buttons["Reimbursable"].exists)
        XCTAssertEqual(flag.value as? String, "0")
        tap(app.segmentedControls.buttons["Income"])
        XCTAssertTrue(flag.waitForNonExistence(timeout: 5))
        tap(expense)
        tap(app.buttons["entry.category"])
        tap(app.buttons["Transport"])
        saveAmount(app, amount: "40")

        let rows = app.buttons.matching(NSPredicate(format: "label CONTAINS 'Transport'"))
        tap(rows.firstMatch)
        let action = app.buttons["repayment.add"]
        XCTAssertEqual(action.label, "Record Refund")
        tap(app.buttons["Edit"])
        XCTAssertTrue(flag.waitForExistence(timeout: 5))
        control.tap()
        XCTAssertEqual(flag.value as? String, "1")
        XCTAssertTrue(expense.isSelected)
        capture(app, named: "Reimbursable expense")
        tap(app.buttons["Save"])
        XCTAssertTrue(flag.waitForNonExistence(timeout: 5))
        XCTAssertEqual(action.label, "Record Repayment")
        XCTAssertTrue(app.staticTexts["Expense"].exists)
        tap(app.navigationBars.buttons.firstMatch)
        XCTAssertTrue(rows.firstMatch.waitForExistence(timeout: 5))
        XCTAssertEqual(rows.count, 1)
        XCTAssertTrue(rows.firstMatch.label.contains("Outstanding"))
        tap(app.segmentedControls.buttons["Outstanding"])
        XCTAssertTrue(rows.firstMatch.waitForExistence(timeout: 5))
        tap(app.buttons["transaction.add"])
        XCTAssertTrue(flag.waitForExistence(timeout: 5))
        XCTAssertTrue(expense.isSelected)
        XCTAssertEqual(flag.value as? String, "1")
        XCTAssertFalse(app.buttons["entry.repeat"].isEnabled)
        control.tap()
        XCTAssertEqual(flag.value as? String, "0")
        XCTAssertTrue(app.buttons["entry.repeat"].isEnabled)
    }

    @MainActor
    func testPhoneSearchGroupsResultsAcrossTheLedger() throws {
        guard #available(iOS 26, *) else { throw XCTSkip("This test requires the search tab.") }
        try XCTSkipUnless(UIDevice.current.userInterfaceIdiom == .phone)
        let app = XCUIApplication()
        app.launchArguments = ["-inoutSamples", "-AppleLanguages", "(en)", "-AppleLocale", "en_IE"]
        app.launch()
        let search = app.tabBars.buttons["Search"]
        XCTAssertTrue(search.waitForExistence(timeout: 8))
        XCTAssertTrue(app.tabBars.buttons["Transactions"].isSelected)
        XCTAssertGreaterThan(search.frame.midX, app.tabBars.buttons["Assets"].frame.midX)
        XCTAssertGreaterThan(search.frame.midY, app.frame.height * 0.8)
        XCTAssertFalse(app.searchFields.firstMatch.exists)
        capture(app, named: "Transactions on launch")
        tap(search)
        let field = app.searchFields.firstMatch
        XCTAssertTrue(field.waitForExistence(timeout: 5))
        field.typeText("EUR")
        let firstGroup = app.staticTexts["search.group.Transactions"]
        XCTAssertTrue(firstGroup.waitForExistence(timeout: 5))
        XCTAssertLessThanOrEqual(app.staticTexts["sample.banner"].frame.maxY, firstGroup.frame.minY)
        capture(app, named: "Search results")
        for group in ["Transactions", "Schedules", "Months", "Assets"] {
            let header = app.staticTexts["search.group.\(group)"]
            if !header.exists || !header.isHittable { app.swipeUp() }
            XCTAssertTrue(header.waitForExistence(timeout: 5), "The \(group) section is missing.")
        }
        let bank = app.buttons.matching(NSPredicate(format: "label CONTAINS 'Sample bank'")).firstMatch
        capture(app, named: "Search by currency")
        tap(bank)
        XCTAssertTrue(app.buttons["assets.addHolding"].waitForExistence(timeout: 5))
    }

    @MainActor
    func testSampleImportResetsOnRelaunch() {
        let app = XCUIApplication()
        app.launchArguments = ["-inoutSamples", "-AppleLanguages", "(en)", "-AppleLocale", "en_IE"]
        app.launch()
        XCTAssertTrue(app.staticTexts["sample.banner"].waitForExistence(timeout: 8))
        let count = app.staticTexts["sample.count"]
        XCTAssertEqual(count.label, "1,000 transactions")
        tap(app.buttons["Import and Export"])
        tap(app.buttons["Household"])
        let alert = app.alerts["Import Complete"]
        let report = alert.staticTexts.matching(NSPredicate(format: "label CONTAINS 'Imported: 12'")).firstMatch
        XCTAssertTrue(report.waitForExistence(timeout: 5))
        XCTAssertTrue(report.label.contains("Import took"), report.label)
        tap(alert.buttons["OK"])
        XCTAssertEqual(count.label, "1,012 transactions")
        tap(app.segmentedControls.buttons["Outstanding"])
        let deposit = app.buttons.matching(NSPredicate(format: "label CONTAINS 'Rental deposit'")).firstMatch
        XCTAssertTrue(deposit.waitForExistence(timeout: 5))
        XCTAssertTrue(deposit.label.contains("175 EUR"), deposit.label)
        app.terminate()
        app.launch()
        XCTAssertTrue(app.staticTexts["sample.banner"].waitForExistence(timeout: 8))
        XCTAssertEqual(count.label, "1,000 transactions")
        tap(app.segmentedControls.buttons["Outstanding"])
        XCTAssertFalse(deposit.exists)
    }

    @MainActor
    func testTransactionUpdatesDashboardAndResetsBetweenLaunches() {
        let app = XCUIApplication.isolated()
        app.launch()
        let empty = app.staticTexts["Add a transaction to see monthly trends."]
        XCTAssertTrue(app.staticTexts["No transactions yet"].waitForExistence(timeout: 5))
        XCTAssertTrue(app.tabBars.buttons["Transactions"].isSelected)
        tap(app.buttons["transaction.add"])
        tap(app.buttons["Save"])
        tap(app.alerts["Save Error"].buttons["OK"])
        XCTAssertFalse(app.textFields["entry.title"].exists)
        tap(app.buttons["entry.category"])
        tap(app.buttons["Groceries"])
        let notes = app.descendants(matching: .any)["entry.notes"].firstMatch
        tap(notes)
        notes.typeText("Lunch")
        saveAmount(app, amount: "12")
        let row = app.buttons.matching(NSPredicate(format: "label CONTAINS %@", "Lunch")).firstMatch
        XCTAssertTrue(row.waitForExistence(timeout: 5))
        XCTAssertTrue(row.label.contains("Groceries"), row.label)
        XCTAssertTrue(row.label.contains("12 USD"), row.label)
        tap(app.buttons["transaction.origin"])
        tap(app.buttons["From schedule"])
        XCTAssertTrue(row.waitForNonExistence(timeout: 5))
        tap(app.buttons["transaction.origin"])
        tap(app.buttons["One-time"])
        XCTAssertTrue(row.waitForExistence(timeout: 5))
        tap(app.tabBars.buttons["Dashboard"])
        XCTAssertTrue(app.staticTexts["Monthly cash flow"].waitForExistence(timeout: 5))
        let month = app.buttons["dashboard.month"]
        if !month.waitForExistence(timeout: 2) || !month.isHittable {
            app.swipeUp()
        }
        XCTAssertTrue(month.waitForExistence(timeout: 5))
        XCTAssertTrue(month.label.contains("-12 USD"), month.label)
        month.tap()
        let category = app.descendants(matching: .any)
            .matching(NSPredicate(format: "label CONTAINS %@", "Groceries")).firstMatch
        XCTAssertTrue(category.waitForExistence(timeout: 5))
        XCTAssertTrue(category.label.contains("12 USD"), category.label)
        XCTAssertTrue(category.label.contains("100.0%"), category.label)
        app.terminate()
        app.launch()
        XCTAssertTrue(app.staticTexts["No transactions yet"].waitForExistence(timeout: 8))
        tap(app.tabBars.buttons["Dashboard"])
        XCTAssertTrue(empty.waitForExistence(timeout: 8))
    }

    @MainActor
    func testAssetAccountAndHoldingAppearInPortfolio() {
        let app = XCUIApplication.isolated()
        app.launch()
        tap(app.tabBars.buttons["Assets"])
        tap(app.buttons["assets.addAccount"])
        let accountName = app.textFields["assets.accountName"]
        tap(accountName)
        accountName.typeText("Test bank")
        tap(app.buttons["Save"])
        tap(app.buttons["Test bank"])
        tap(app.buttons["assets.addHolding"])
        let name = app.textFields["assets.holdingName"]
        tap(name)
        name.typeText("Savings")
        let amount = app.textFields["assets.amount"]
        tap(amount)
        amount.typeText("125.50")
        tap(app.buttons["Save"])
        let row = app.buttons.matching(NSPredicate(format: "label CONTAINS %@", "Savings")).firstMatch
        XCTAssertTrue(row.waitForExistence(timeout: 5))
        XCTAssertTrue(row.label.contains("125.50 USD"), row.label)
        tap(app.navigationBars.buttons.firstMatch)
        XCTAssertTrue(app.staticTexts["125.50 USD"].waitForExistence(timeout: 5))
    }

    @MainActor
    func testIncomeWithCurrencyAndNoNotes() {
        let app = XCUIApplication.isolated()
        app.launch()
        tap(app.buttons["transaction.add"])
        tap(app.segmentedControls.buttons["Income"])
        XCTAssertFalse(app.textFields["entry.title"].exists)
        tap(app.buttons["entry.category"])
        tap(app.buttons["Salary"])
        tap(app.buttons["entry.currency"])
        tap(app.buttons["€ EUR"])
        saveAmount(app, amount: "25.50")
        let row = app.buttons.matching(NSPredicate(format: "label CONTAINS %@", "Salary")).firstMatch
        XCTAssertTrue(row.waitForExistence(timeout: 5))
        XCTAssertTrue(row.label.contains("+25.50 EUR"), row.label)
        XCTAssertFalse(row.label.contains("Untitled"))
    }

    @MainActor
    func testWidePadKeepsTheDraftBesideTheList() throws {
        try XCTSkipUnless(UIDevice.current.userInterfaceIdiom == .pad)
        let app = XCUIApplication.isolated()
        app.launch()
        let schedules = app.segmentedControls.buttons["Schedules"]
        tap(schedules)
        tap(app.buttons["transaction.add"])
        let amount = app.textFields["entry.amount"]
        tap(amount)
        amount.typeText("19")
        XCTAssertTrue(schedules.isHittable)
        XCTAssertGreaterThan(amount.frame.minX, schedules.frame.maxX)
        XCTAssertFalse(app.sheets.firstMatch.exists)
        tap(app.segmentedControls.buttons["Activity"])
        tap(app.buttons["transaction.draft"])
        XCTAssertTrue(amount.waitForExistence(timeout: 4))
        XCTAssertEqual(amount.value as? String, "19")
        tap(app.buttons["Cancel"])
        XCTAssertFalse(app.buttons["transaction.draft"].exists)
    }

    @MainActor
    func testRecurringExpensesAndIncomeGenerateOnce() {
        let app = XCUIApplication.isolated()
        app.launch()
        XCTAssertFalse(app.tabBars.buttons["Recurring"].exists)
        tap(app.segmentedControls.buttons["Schedules"])
        XCTAssertTrue(app.staticTexts["No schedules yet"].waitForExistence(timeout: 5))
        tap(app.buttons["transaction.add"])
        XCTAssertTrue(app.textFields["entry.amount"].waitForExistence(timeout: 5))
        XCTAssertFalse(app.switches["entry.reimbursable"].firstMatch.exists)
        XCTAssertFalse(app.textFields["entry.title"].exists)
        tap(app.buttons["entry.category"])
        tap(app.buttons["Entertainment"])
        let notes = app.descendants(matching: .any)["entry.notes"].firstMatch
        tap(notes)
        notes.typeText("Streaming")
        saveAmount(app, amount: "9")

        tap(app.segmentedControls.buttons["Activity"])
        tap(app.buttons["transaction.add"])
        tap(app.segmentedControls.buttons["Income"])
        tap(app.buttons["entry.category"])
        tap(app.buttons["Salary"])
        tap(app.buttons["entry.repeat"])
        tap(app.buttons["Monthly"])
        saveAmount(app, amount: "3500")
        let salaries = app.buttons.matching(NSPredicate(format: "label CONTAINS %@", "Salary"))
        XCTAssertTrue(salaries.firstMatch.waitForExistence(timeout: 5))
        XCTAssertTrue(salaries.firstMatch.label.contains("Monthly"), salaries.firstMatch.label)

        tap(app.segmentedControls.buttons["Activity"])
        tap(app.buttons["transaction.origin"])
        tap(app.buttons["From schedule"])
        let rows = app.buttons.matching(NSPredicate(format: "label CONTAINS %@", "Streaming"))
        XCTAssertTrue(rows.firstMatch.waitForExistence(timeout: 5))
        XCTAssertEqual(rows.count, 1)
        XCTAssertTrue(rows.firstMatch.label.contains("Entertainment"), rows.firstMatch.label)
        XCTAssertTrue(rows.firstMatch.label.contains("9 USD"), rows.firstMatch.label)
        XCTAssertEqual(salaries.count, 1)
        XCTAssertTrue(salaries.firstMatch.label.contains("+3500 USD"), salaries.firstMatch.label)

        let search = app.searchFields.firstMatch
        if #available(iOS 26, *), UIDevice.current.userInterfaceIdiom == .phone {
            tap(app.tabBars.buttons["Search"])
            XCTAssertTrue(search.waitForExistence(timeout: 5))
            search.typeText("Streaming")
        } else {
            tap(search)
            search.typeText("Dinner")
            tap(app.buttons["Clear Search"])
        }
        XCTAssertTrue(rows.firstMatch.waitForExistence(timeout: 5))

        tap(rows.firstMatch)
        tap(app.buttons["transaction.schedule"])
        tap(app.buttons["schedule.transaction"])
        XCTAssertTrue(app.buttons["transaction.schedule"].waitForExistence(timeout: 5))
    }
    #endif

    @MainActor
    func testLaunchPerformance() {
        measure(metrics: [XCTApplicationLaunchMetric()]) {
            XCUIApplication.isolated().launch()
        }
    }
}
