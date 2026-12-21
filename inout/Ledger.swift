import CoreData
import Foundation

@objc(LedgerEvent)
final class LedgerEvent: NSManagedObject {
    @NSManaged var sequence: Int64
    @NSManaged var recordedAt: Date
    @NSManaged var version: Int16
    @NSManaged var payload: Data

    override func validateForUpdate() throws { throw LedgerError.immutable }
    override func validateForDelete() throws { throw LedgerError.immutable }

    static func events(ascending: Bool = true) -> NSFetchRequest<LedgerEvent> {
        let request = NSFetchRequest<LedgerEvent>(entityName: "LedgerEvent")
        request.sortDescriptors = [NSSortDescriptor(key: "sequence", ascending: ascending)]
        request.fetchBatchSize = 128
        return request
    }
}

private enum LedgerError: LocalizedError {
    case immutable, invalid, newerVersion, pendingChanges

    var errorDescription: String? {
        switch self {
        case .immutable: return "Existing ledger events cannot be changed."
        case .invalid: return "The ledger contains an invalid entry or a missing reference."
        case .newerVersion: return "A newer version of inout is required to read this ledger."
        case .pendingChanges: return "Save pending changes before rebuilding the ledger."
        }
    }
}

// Each save records only the affected rows. Relationships use stable IDs, never store-specific object IDs.
private struct Changes: Codable {
    let records: [Record]
    let removed: [UUID]

    struct Record: Codable {
        let id: UUID
        let entity: String
        var fields: [String: Value] = [:]
        var links: [String: UUID] = [:]
        var ordered: [String: [UUID]] = [:]
    }

    enum Value: Codable {
        case amount(String)
        case text(String)
        case date(Date)
        case count(Int16)
    }

    static func identifier(_ object: NSManagedObject) throws -> UUID {
        guard let id = object.value(forKey: "ledgerID") as? UUID else { throw LedgerError.invalid }
        return id
    }

    static func capture(_ object: NSManagedObject) throws -> Record {
        guard let name = object.entity.name else { throw LedgerError.invalid }
        var record = Record(id: try identifier(object), entity: name)
        for (key, attribute) in object.entity.attributesByName where key != "ledgerID" {
            guard let value = object.value(forKey: key) else { continue }
            switch (attribute.attributeType, value) {
            case (.UUIDAttributeType, let id as UUID): record.fields[key] = .text(id.uuidString)
            case (.stringAttributeType, let text as String): record.fields[key] = .text(text)
            case (.decimalAttributeType, let number as NSDecimalNumber):
                record.fields[key] = .amount(number.stringValue)
            case (.dateAttributeType, let date as Date): record.fields[key] = .date(date)
            case (.integer16AttributeType, let number as NSNumber): record.fields[key] = .count(number.int16Value)
            default: throw LedgerError.invalid
            }
        }
        // Unordered collections are supplied by their inverse. Photos also need the original display order.
        for (key, relationship) in object.entity.relationshipsByName {
            if relationship.isOrdered, let children = object.value(forKey: key) as? NSOrderedSet {
                record.ordered[key] = try children.map { child in
                    guard let row = child as? NSManagedObject else { throw LedgerError.invalid }
                    return try identifier(row)
                }
            } else if !relationship.isToMany, relationship.inverseRelationship?.isOrdered != true,
                let parent = object.value(forKey: key) as? NSManagedObject
            {
                record.links[key] = try identifier(parent)
            }
        }
        return record
    }
}

final class LedgerContainer: NSPersistentCloudKitContainer, @unchecked Sendable {
    private(set) lazy var ledgerContext: LedgerContext = {
        let context = LedgerContext(concurrencyType: .mainQueueConcurrencyType)
        context.persistentStoreCoordinator = persistentStoreCoordinator
        context.automaticallyMergesChangesFromParent = true
        return context
    }()

    override var viewContext: NSManagedObjectContext { ledgerContext }

    override func newBackgroundContext() -> NSManagedObjectContext {
        let context = LedgerContext(concurrencyType: .privateQueueConcurrencyType)
        context.persistentStoreCoordinator = persistentStoreCoordinator
        return context
    }
}

final class LedgerContext: NSManagedObjectContext, @unchecked Sendable {
    // The background importer and the UI must not reserve the same sequence number.
    private static let writer = NSLock()
    private static let version: Int16 = 1

    private func lastSequence() throws -> Int64 {
        let request = LedgerEvent.events(ascending: false)
        request.fetchLimit = 1
        request.propertiesToFetch = ["sequence", "version"]
        guard let latest = try fetch(request).first else { return 0 }
        guard latest.version == Self.version else { throw LedgerError.newerVersion }
        guard latest.sequence > 0, latest.sequence < Int64.max else { throw LedgerError.invalid }
        return latest.sequence
    }

    private func projectionEntities() throws -> [String] {
        guard let model = persistentStoreCoordinator?.managedObjectModel else { throw LedgerError.invalid }
        return model.entities.compactMap { entity in
            entity.attributesByName["ledgerID"] == nil ? nil : entity.name
        }
    }

    func bootstrapIfNeeded() throws {
        guard try lastSequence() == 0 else { return }
        for entity in try projectionEntities() {
            for object in try fetch(NSFetchRequest<NSManagedObject>(entityName: entity)) {
                object.setValue(UUID(), forKey: "ledgerID")
            }
        }
        if hasChanges { try save() }
    }

    override func save() throws {
        processPendingChanges()
        guard hasChanges else { return }
        do {
            let removed = deletedObjects
            let rows = insertedObjects.union(updatedObjects).subtracting(removed)
            guard !rows.union(removed).contains(where: { $0 is LedgerEvent }) else { throw LedgerError.immutable }
            for row in insertedObjects where !row.isDeleted {
                guard row.entity.attributesByName["ledgerID"] != nil else { throw LedgerError.invalid }
                if row.value(forKey: "ledgerID") == nil { row.setValue(UUID(), forKey: "ledgerID") }
            }
            for row in updatedObjects where row.changedValues()["ledgerID"] != nil {
                if row.committedValues(forKeys: ["ledgerID"])["ledgerID"] is UUID { throw LedgerError.immutable }
            }
            let changes = try Changes(records: rows.map(Changes.capture), removed: removed.map(Changes.identifier))
            let data = try JSONEncoder().encode(changes)
            Self.writer.lock()
            defer { Self.writer.unlock() }
            let next = try lastSequence() + 1
            // During an upgrade, both the source model and the destination model describe LedgerEvent.
            guard let entity = NSEntityDescription.entity(forEntityName: "LedgerEvent", in: self) else {
                throw LedgerError.invalid
            }
            let event = LedgerEvent(entity: entity, insertInto: self)
            event.sequence = next
            event.recordedAt = Date()
            event.version = Self.version
            event.payload = data
            try super.save()
        } catch {
            rollback()
            throw error
        }
    }
}

extension LedgerContext {
    // Rebuild offline, before handing the context to a view. An unsuccessful replay leaves the old rows intact.
    func rebuildProjections() throws {
        guard !hasChanges else { throw LedgerError.pendingChanges }
        Self.writer.lock()
        defer { Self.writer.unlock() }
        let entities = try projectionEntities()
        let events = try fetch(LedgerEvent.events())
        guard !events.isEmpty else { throw LedgerError.invalid }
        var state: [UUID: Changes.Record] = [:]
        for (index, event) in events.enumerated() {
            guard event.version == Self.version else { throw LedgerError.newerVersion }
            guard event.sequence == Int64(index) + 1 else { throw LedgerError.invalid }
            let changes = try JSONDecoder().decode(Changes.self, from: event.payload)
            for record in changes.records {
                guard entities.contains(record.entity),
                    state[record.id].map({ $0.entity == record.entity }) ?? true
                else { throw LedgerError.invalid }
                state[record.id] = record
            }
            for id in changes.removed {
                guard state.removeValue(forKey: id) != nil else { throw LedgerError.invalid }
            }
        }

        do {
            for entity in entities {
                try fetch(NSFetchRequest<NSManagedObject>(entityName: entity)).forEach(delete)
            }
            processPendingChanges()
            // Allocate the whole graph before resolving references to other records in the same event.
            let rows = try state.mapValues { record in
                let row = NSEntityDescription.insertNewObject(forEntityName: record.entity, into: self)
                row.setValue(record.id, forKey: "ledgerID")
                for (key, attribute) in row.entity.attributesByName where key != "ledgerID" {
                    switch (attribute.attributeType, record.fields[key]) {
                    case (_, nil) where attribute.isOptional: row.setValue(nil, forKey: key)
                    case (.UUIDAttributeType, .text(let text)):
                        guard let id = UUID(uuidString: text) else { throw LedgerError.invalid }
                        row.setValue(id, forKey: key)
                    case (.stringAttributeType, .text(let text)): row.setValue(text, forKey: key)
                    case (.dateAttributeType, .date(let date)): row.setValue(date, forKey: key)
                    case (.integer16AttributeType, .count(let count)): row.setValue(count, forKey: key)
                    case (.decimalAttributeType, .amount(let text)):
                        let number = NSDecimalNumber(string: text, locale: Locale(identifier: "en_US_POSIX"))
                        guard number != .notANumber else { throw LedgerError.invalid }
                        row.setValue(number, forKey: key)
                    default: throw LedgerError.invalid
                    }
                }
                return row
            }
            for (id, record) in state {
                guard let row = rows[id] else { throw LedgerError.invalid }
                for (key, reference) in record.links {
                    guard let link = row.entity.relationshipsByName[key], !link.isToMany,
                        let target = rows[reference], target.entity == link.destinationEntity
                    else { throw LedgerError.invalid }
                    row.setValue(target, forKey: key)
                }
                for (key, references) in record.ordered {
                    guard let link = row.entity.relationshipsByName[key], link.isOrdered else {
                        throw LedgerError.invalid
                    }
                    let children = try references.map { reference in
                        guard let child = rows[reference], child.entity == link.destinationEntity else {
                            throw LedgerError.invalid
                        }
                        return child
                    }
                    row.setValue(NSOrderedSet(array: children), forKey: key)
                }
            }
            try super.save()
        } catch {
            rollback()
            throw error
        }
    }
}
