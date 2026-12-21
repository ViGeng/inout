import CoreData
import Testing
@testable import `inout`

struct MigrationTests {
    @MainActor
    @Test(arguments: [
        "LegacyTransactions", "LegacyPhotos", "LegacySubscriptions", "LegacyRecurringIncome",
        "LegacyRepayments", "LegacyAssets", "LegacyLedger", "LegacyCombined",
    ])
    func upgradePreservesRecordsAndBackup(_ version: String) throws {
        let directory = try #require(Bundle.main.url(forResource: "inout", withExtension: "momd"))
        let source = try #require(NSManagedObjectModel(contentsOf: directory.appendingPathComponent("\(version).mom")))
        let destination = PersistenceController.shared.container.managedObjectModel
        #expect(destination.entitiesByName["Subscription"]?.attributesByName["lastGeneratedDate"] != nil)

        let folder = FileManager.default.temporaryDirectory.appendingPathComponent(UUID().uuidString)
        try FileManager.default.createDirectory(at: folder, withIntermediateDirectories: true)
        defer { try? FileManager.default.removeItem(at: folder) }
        let url = folder.appendingPathComponent("records.sqlite")
        let old = NSPersistentStoreCoordinator(managedObjectModel: source)
        let store = try old.addPersistentStore(type: .sqlite, at: url)
        let writer = source.entitiesByName["LedgerEvent"] == nil
            ? NSManagedObjectContext(concurrencyType: .mainQueueConcurrencyType)
            : LedgerContext(concurrencyType: .mainQueueConcurrencyType)
        writer.persistentStoreCoordinator = old
        let item = NSEntityDescription.insertNewObject(forEntityName: "Item", into: writer)
        item.setValue("Rent", forKey: "title")
        let amount = NSDecimalNumber(string: "584.37")
        item.setValue(amount, forKey: "amount")
        if source.entitiesByName["Photo"] != nil {
            let photo = NSEntityDescription.insertNewObject(forEntityName: "Photo", into: writer)
            photo.setValue("receipt.jpg", forKey: "filename")
            photo.setValue(item, forKey: "item")
        }
        if source.entitiesByName["Subscription"] != nil {
            let plan = NSEntityDescription.insertNewObject(forEntityName: "Subscription", into: writer)
            plan.setValue("Membership", forKey: "title")
            plan.setValue("month", forKey: "cycleUnit")
        }
        let hasRepayment = source.entitiesByName["Repayment"] != nil
        if hasRepayment {
            item.setValue(Item.reimbursableType, forKey: "type")
            let payment = NSEntityDescription.insertNewObject(forEntityName: "Repayment", into: writer)
            payment.setValue(NSDecimalNumber(string: "84.37"), forKey: "amount")
            payment.setValue(Date(), forKey: "timestamp")
            payment.setValue(item, forKey: "item")
        }
        let hasAssets = source.entitiesByName["Valuation"] != nil
        if hasAssets {
            let bank = NSEntityDescription.insertNewObject(forEntityName: "AssetAccount", into: writer)
            bank.setValue("Bank", forKey: "name")
            let cash = NSEntityDescription.insertNewObject(forEntityName: "Holding", into: writer)
            cash.setValue(bank, forKey: "account")
            let value = NSEntityDescription.insertNewObject(forEntityName: "Valuation", into: writer)
            value.setValue(cash, forKey: "holding")
            value.setValue(amount, forKey: "amount")
            value.setValue(Date(), forKey: "timestamp")
        }
        try writer.save()
        let existingID = source.entitiesByName["LedgerEvent"] == nil ? nil : item.value(forKey: "ledgerID") as? UUID
        writer.reset()
        try old.remove(store)

        let current = NSPersistentStoreCoordinator(managedObjectModel: destination)
        let snapshotURL = try StoreRecovery.backupIfNeeded(at: url, coordinator: current)
        let backup = try #require(snapshotURL)
        let upgraded = try current.addPersistentStore(type: .sqlite, at: url, options: [
            NSMigratePersistentStoresAutomaticallyOption: true,
            NSInferMappingModelAutomaticallyOption: true
        ])
        let reader = LedgerContext(concurrencyType: .mainQueueConcurrencyType)
        reader.persistentStoreCoordinator = current
        try reader.bootstrapIfNeeded()
        try reader.bootstrapIfNeeded()
        #expect(try reader.count(for: LedgerEvent.events()) == 1)
        try reader.rebuildProjections()
        reader.reset()
        let items = try reader.fetch(NSFetchRequest<Item>(entityName: "Item"))
        #expect(items.count == 1)
        #expect(items.first?.origin == .unknown)
        #expect(items.first?.sourceLedgerID == nil)
        if let existingID { #expect(items.first?.ledgerID == existingID) }
        if hasAssets {
            let balance = try #require(reader.fetch(NSFetchRequest<Valuation>(entityName: "Valuation")).first)
            #expect(balance.holding?.account?.name == "Bank")
            #expect(balance.amount == amount)
        }
        #expect(items.first?.title == "Rent")
        #expect(items.first?.amount == amount)
        #expect(items.first?.isReimbursable == hasRepayment)
        #expect(items.first?.repaymentHistory.isEmpty == !hasRepayment)
        if hasRepayment {
            #expect(items.first?.remainingAmount == 500)
        }
        #expect(try reader.count(for: LedgerEvent.events()) == 1)
        if source.entitiesByName["Photo"] != nil {
            #expect((items.first?.photos?.firstObject as? Photo)?.filename == "receipt.jpg")
        }
        if source.entitiesByName["Subscription"] != nil {
            let plans = try reader.fetch(NSFetchRequest<NSManagedObject>(entityName: "Subscription"))
            #expect(plans.first?.value(forKey: "title") as? String == "Membership")
            #expect(plans.first?.value(forKey: "cycleUnit") as? String == "month")
        }
        reader.reset()
        try current.remove(upgraded)

        let snapshot = try old.addPersistentStore(type: .sqlite, at: backup, options: [
            NSReadOnlyPersistentStoreOption: true, NSMigratePersistentStoresAutomaticallyOption: false
        ])
        let original = try writer.fetch(NSFetchRequest<NSManagedObject>(entityName: "Item"))
        #expect(original.first?.value(forKey: "amount") as? NSDecimalNumber == amount)
        writer.reset()
        try old.remove(snapshot)
    }
}
