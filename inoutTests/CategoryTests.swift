import CoreData
import XCTest
@testable import `inout`
import class `inout`.Category

final class CategoryTests: XCTestCase {
    func testDefaultCategoriesAreUniqueAndFilteredByType() throws {
        let pc = PersistenceController(inMemory: true)
        let ctx = pc.container.viewContext
        try Category.seedDefaults(in: ctx)
        try Category.seedDefaults(in: ctx)
        let request: NSFetchRequest<Category> = Category.fetchRequest()
        let categories = try ctx.fetch(request)
        XCTAssertEqual(categories.count, 8)
        XCTAssertEqual(Category.names(in: categories, for: "Income", including: "Custom"),
                       ["Custom", "Freelance", "Investment", "Salary"])
        XCTAssertEqual(Category.names(in: categories, for: "Outcome", including: "Rent"),
                       ["Entertainment", "Groceries", "Rent", "Transport", "Utilities"])
        XCTAssertTrue(Category.names(in: [], for: "Income", including: "").isEmpty)
    }
}
