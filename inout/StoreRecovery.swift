import CoreData

enum StoreRecovery {
    // Core Data snapshots SQLite and its write-ahead log consistently before any migration.
    static func backupIfNeeded(at url: URL, coordinator: NSPersistentStoreCoordinator) throws -> URL? {
        let metadata = try NSPersistentStoreCoordinator.metadataForPersistentStore(
            ofType: NSSQLiteStoreType, at: url, options: [NSReadOnlyPersistentStoreOption: true])
        guard !coordinator.managedObjectModel.isConfiguration(withName: nil, compatibleWithStoreMetadata: metadata)
        else { return nil }

        let folder = url.deletingLastPathComponent().appendingPathComponent("Migration Backups", isDirectory: true)
        try FileManager.default.createDirectory(at: folder, withIntermediateDirectories: true)
        let backup = folder.appendingPathComponent("inout-\(UUID().uuidString).sqlite")
        try coordinator.replacePersistentStore(at: backup, destinationOptions: nil,
                                               withPersistentStoreFrom: url, sourceOptions: nil, ofType: NSSQLiteStoreType)
        let copy = try NSPersistentStoreCoordinator.metadataForPersistentStore(
            ofType: NSSQLiteStoreType, at: backup, options: [NSReadOnlyPersistentStoreOption: true])
        guard let hashes = metadata[NSStoreModelVersionHashesKey] as? [String: Data],
              hashes == copy[NSStoreModelVersionHashesKey] as? [String: Data] else {
            throw CocoaError(.fileReadCorruptFile)
        }
        return backup
    }
}
