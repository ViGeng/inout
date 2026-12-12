import CoreData
import XCTest
@testable import `inout`

final class StoreRecoveryTests: XCTestCase {
    private func model(withNotes: Bool) -> NSManagedObjectModel {
        let entity = NSEntityDescription()
        entity.name = "Receipt"
        entity.managedObjectClassName = "NSManagedObject"
        for name in withNotes ? ["title", "notes"] : ["title"] {
            let field = NSAttributeDescription()
            field.name = name
            field.attributeType = .stringAttributeType
            field.isOptional = true
            entity.properties.append(field)
        }
        let model = NSManagedObjectModel()
        model.entities = [entity]
        return model
    }

    func testSnapshotPreservesDataAndCompatibleStoreIsSkipped() throws {
        let folder = FileManager.default.temporaryDirectory.appendingPathComponent(UUID().uuidString)
        try FileManager.default.createDirectory(at: folder, withIntermediateDirectories: true)
        defer { try? FileManager.default.removeItem(at: folder) }
        let source = folder.appendingPathComponent("source.sqlite")
        let old = NSPersistentStoreCoordinator(managedObjectModel: model(withNotes: false))
        let store = try old.addPersistentStore(type: .sqlite, at: source)
        let context = NSManagedObjectContext(concurrencyType: .mainQueueConcurrencyType)
        context.persistentStoreCoordinator = old
        let receipt = NSEntityDescription.insertNewObject(forEntityName: "Receipt", into: context)
        receipt.setValue("Lunch", forKey: "title")
        try context.save()
        context.reset()
        try old.remove(store)
        let skipped = try StoreRecovery.backupIfNeeded(at: source, coordinator: old)
        XCTAssertNil(skipped)
        let new = NSPersistentStoreCoordinator(managedObjectModel: model(withNotes: true))
        let backup = try StoreRecovery.backupIfNeeded(at: source, coordinator: new)
        XCTAssertTrue(backup != nil)
        guard let backup else { return }
        for url in [source, backup] {
            let reopened = try old.addPersistentStore(type: .sqlite, at: url)
            let rows = try context.fetch(NSFetchRequest<NSManagedObject>(entityName: "Receipt"))
            XCTAssertEqual(rows.compactMap { $0.value(forKey: "title") as? String }, ["Lunch"])
            context.reset()
            try old.remove(reopened)
        }
    }
}
