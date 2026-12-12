import XCTest
@testable import `inout`

final class AmountParserTests: XCTestCase {
    func testAcceptsDecimalKeyboardsWithoutLosingCents() {
        for value in ["12,34", "12.34", "  012,340 "] {
            XCTAssertEqual(AmountParser.parse(value), NSDecimalNumber(string: "12.34"))
        }
        XCTAssertEqual(AmountParser.parse("-,75"), NSDecimalNumber(string: "-0.75"))
        XCTAssertEqual(AmountParser.parse("0"), NSDecimalNumber.zero)
    }

    func testRejectsPartialOrAmbiguousNumbers() {
        for value in ["", " ", "1.200,30", "1,2.3", "12EUR", "1e9", "NaN", "--2", ".", String(repeating: "9", count: 39)] {
            XCTAssertNil(AmountParser.parse(value))
        }
    }
}
