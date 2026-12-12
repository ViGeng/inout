import XCTest
@testable import `inout`

final class RecordSearchTests: XCTestCase {
    func testLocalizedDisplayPreservesPrecisionAndSign() {
        let german = Locale(identifier: "de_DE")
        XCTAssertEqual(displayAmount(NSDecimalNumber(string: "12.5"), currency: "EUR", locale: german), "12,50 EUR")
        XCTAssertEqual(displayAmount(NSDecimalNumber(string: "1.235"), currency: "EUR", locale: german), "1,235 EUR")
        XCTAssertEqual(displayAmount(20, currency: "EUR", income: true), "+20 EUR")
        XCTAssertEqual(displayAmount(-20, currency: "EUR", income: true), "-20 EUR")
    }

    func testMatchesTypedAmountsAndPartialQueries() {
        let amount = NSDecimalNumber(string: "12.5")
        for query in ["12,50", " 12.50 ", "12,", "12", "012.500"] {
            XCTAssertTrue(RecordSearch(query).matches(amount), query)
        }
        XCTAssertFalse(RecordSearch("12,05").matches(amount))
        XCTAssertFalse(RecordSearch("12,50").matches(NSDecimalNumber(string: "12.56")))
        XCTAssertTrue(RecordSearch("-0,75").matches(NSDecimalNumber(string: "-0.75")))
    }

    func testSearchTrimsSpacesAndPreservesTextPunctuation() {
        XCTAssertTrue(RecordSearch("  ").matches(nil))
        XCTAssertTrue(RecordSearch("  RAIL  ").matches(nil, fields: nil, "Monthly rail pass"))
        XCTAssertTrue(RecordSearch("a,b").matches(nil, fields: "A,B"))
        XCTAssertFalse(RecordSearch("a,b").matches(nil, fields: "A.B"))
        XCTAssertEqual(Optional("  ").nonblank(or: "Uncategorized"), "Uncategorized")
    }
}
