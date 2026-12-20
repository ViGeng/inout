import XCTest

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

    #if os(iOS)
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
    func testSampleImportResetsOnRelaunch() {
        let app = XCUIApplication()
        app.launchArguments = ["-inoutSamples", "-AppleLanguages", "(en)", "-AppleLocale", "en_IE"]
        app.launch()
        XCTAssertTrue(app.staticTexts["sample.banner"].waitForExistence(timeout: 8))
        let count = app.staticTexts["sample.count"]
        XCTAssertEqual(count.label, "1,000 transactions")
        tap(app.tabBars.buttons["Transactions"])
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
        tap(app.tabBars.buttons["Transactions"])
        tap(app.segmentedControls.buttons["Outstanding"])
        XCTAssertFalse(deposit.exists)
    }

    @MainActor
    func testTransactionUpdatesDashboardAndResetsBetweenLaunches() {
        let app = XCUIApplication.isolated()
        app.launch()
        let empty = app.staticTexts["Add a transaction to see monthly trends."]
        XCTAssertTrue(empty.waitForExistence(timeout: 8))
        tap(app.tabBars.buttons["Transactions"])
        XCTAssertTrue(app.staticTexts["No transactions yet"].waitForExistence(timeout: 5))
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
        tap(app.tabBars.buttons["Transactions"])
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
    func testRecurringExpensesAndIncomeGenerateOnce() {
        let app = XCUIApplication.isolated()
        app.launch()
        tap(app.tabBars.buttons["Recurring"])
        XCTAssertTrue(app.staticTexts["No recurring transactions yet"].waitForExistence(timeout: 5))
        tap(app.buttons["recurring.add"])
        XCTAssertFalse(app.textFields["entry.title"].exists)
        tap(app.buttons["entry.category"])
        tap(app.buttons["Entertainment"])
        let notes = app.descendants(matching: .any)["entry.notes"].firstMatch
        tap(notes)
        notes.typeText("Streaming")
        saveAmount(app, amount: "9")

        tap(app.buttons["recurring.add"])
        tap(app.segmentedControls.buttons["Income"])
        tap(app.buttons["entry.category"])
        tap(app.buttons["Salary"])
        saveAmount(app, amount: "3500")
        let salaries = app.buttons.matching(NSPredicate(format: "label CONTAINS %@", "Salary"))
        XCTAssertTrue(salaries.firstMatch.waitForExistence(timeout: 5))
        XCTAssertTrue(salaries.firstMatch.label.contains("Monthly"), salaries.firstMatch.label)

        tap(app.tabBars.buttons["Transactions"])
        let rows = app.buttons.matching(NSPredicate(format: "label CONTAINS %@", "Streaming"))
        XCTAssertTrue(rows.firstMatch.waitForExistence(timeout: 5))
        XCTAssertEqual(rows.count, 1)
        XCTAssertTrue(rows.firstMatch.label.contains("Entertainment"), rows.firstMatch.label)
        XCTAssertTrue(rows.firstMatch.label.contains("9 USD"), rows.firstMatch.label)
        XCTAssertEqual(salaries.count, 1)
        XCTAssertTrue(salaries.firstMatch.label.contains("+3500 USD"), salaries.firstMatch.label)

        let search = app.searchFields.firstMatch
        tap(search)
        search.typeText("Dinner")
        tap(app.buttons["Clear Search"])
        XCTAssertTrue(rows.firstMatch.waitForExistence(timeout: 5))
    }
    #endif

    @MainActor
    func testLaunchPerformance() {
        measure(metrics: [XCTApplicationLaunchMetric()]) {
            XCUIApplication.isolated().launch()
        }
    }
}
