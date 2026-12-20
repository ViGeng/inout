import CoreData
import XCTest
@testable import `inout`

final class CSVFileImportTests: XCTestCase {
    @MainActor
    func testInvalidUTF8AfterValidRowDoesNotSaveAPartialBatch() async throws {
        let session = PersistenceController.sampleSession()
        let context = session.container.ledgerContext
        let originalCount = try context.count(for: Item.fetchRequest())
        let count = try context.count(for: LedgerEvent.events())
        let url = FileManager.default.temporaryDirectory.appendingPathComponent(UUID().uuidString)
        defer { try? FileManager.default.removeItem(at: url) }
        var data = Data("Lunch,12,EUR,Outcome,Food,,2024-01-01\n".utf8)
        data.append(0xFF)
        try data.write(to: url)

        do {
            _ = try await CSVManager.importCSV(
                .file(url), coordinator: session.container.persistentStoreCoordinator, criteria: .default)
            XCTFail("The importer accepted invalid UTF-8.")
        } catch let error as CocoaError {
            XCTAssertTrue([.fileReadCorruptFile, .fileReadInapplicableStringEncoding].contains(error.code))
        }
        XCTAssertEqual(try context.count(for: Item.fetchRequest()), originalCount)
        XCTAssertEqual(try context.count(for: LedgerEvent.events()), count)
    }

    @MainActor
    func testBackgroundImportAndRepeat() async throws {
        let pc = PersistenceController(inMemory: true)
        let coordinator = pc.container.persistentStoreCoordinator
        let url = FileManager.default.temporaryDirectory.appendingPathComponent(UUID().uuidString)
        defer { try? FileManager.default.removeItem(at: url) }

        let rows = (0..<2000).map { "Entry \($0),1.25,EUR,Outcome,Food,,2026-03-01" }
        try rows.joined(separator: "\n").write(to: url, atomically: true, encoding: .utf8)
        let first = try await CSVManager.importCSV(.file(url), coordinator: coordinator, criteria: .default)
        let second = try await CSVManager.importCSV(.file(url), coordinator: coordinator, criteria: .default)
        XCTAssertEqual(first.imported, rows.count)
        XCTAssertEqual(second.duplicates, rows.count)
        let request: NSFetchRequest<Item> = Item.fetchRequest()
        let count = try pc.container.viewContext.count(for: request)
        XCTAssertEqual(count, rows.count)
        XCTAssertEqual(try pc.container.viewContext.count(for: LedgerEvent.events()), 1)
        try pc.container.ledgerContext.rebuildProjections()
        XCTAssertEqual(try pc.container.viewContext.count(for: request), rows.count)
        XCTAssertEqual(try pc.container.viewContext.count(for: LedgerEvent.events()), 1)
    }
}
