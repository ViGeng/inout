//
//  Persistence.swift
//  In-out
//
//  Created by Wei GENG on 23.06.25.
//

import CoreData
import Combine

final class PersistenceController: ObservableObject {
    static let isSampleSession =
        ProcessInfo.processInfo.arguments.contains("-inoutSamples")
        || Bundle.main.bundleIdentifier == "com.vigeng.inout.samples"

    static let shared: PersistenceController = {
        if isSampleSession { return sampleSession() }
        let process = ProcessInfo.processInfo
        let uiTesting = process.arguments.contains("-inoutUITesting")
        let testing = uiTesting || process.environment["XCTestConfigurationFilePath"] != nil
        let controller = PersistenceController(inMemory: testing)
        if uiTesting && controller.loadError == nil {
            do {
                try Category.seedDefaults(in: controller.container.viewContext)
            } catch {
                controller.loadError = error
            }
        }
        return controller
    }()

    static func sampleSession() -> PersistenceController {
        let controller = PersistenceController(inMemory: true)
        guard controller.loadError == nil else { return controller }
        do {
            try SampleData.seed(in: controller.container.viewContext)
        } catch {
            controller.loadError = error
        }
        return controller
    }

    @MainActor
    static let preview: PersistenceController = {
        let result = PersistenceController(inMemory: true)
        let viewContext = result.container.viewContext

        let incomeCategories = ["Salary", "Freelance"]
        for categoryName in incomeCategories {
            let newCategory = Category(context: viewContext)
            newCategory.name = categoryName
            newCategory.type = "Income"
        }

        let outcomeCategories = ["Groceries", "Transport", "Rent"]
        for categoryName in outcomeCategories {
            let newCategory = Category(context: viewContext)
            newCategory.name = categoryName
            newCategory.type = "Outcome"
        }

        for i in 0..<10 {
            let newItem = Item(context: viewContext)
            newItem.timestamp = Date()
            let isIncome = i % 3 == 0
            newItem.type = isIncome ? "Income" : "Outcome"
            newItem.title = isIncome ? "Sample Income" : "Sample Outcome"
            newItem.amount = isIncome ? NSDecimalNumber(string: "\(i * 100)") : NSDecimalNumber(string: "\(i * 10)")
            newItem.currency = "USD"
            newItem.category = isIncome ? incomeCategories[i % incomeCategories.count] : outcomeCategories[i % outcomeCategories.count]
            newItem.notes = "This is a sample note for item \(i)."
        }

        // Add transactions for last month
        for i in 0..<5 {
            let newItem = Item(context: viewContext)
            newItem.timestamp = Calendar.current.date(byAdding: .month, value: -1, to: Date())
            let isIncome = i % 2 == 0
            newItem.type = isIncome ? "Income" : "Outcome"
            newItem.title = isIncome ? "Last Month Income" : "Last Month Outcome"
            newItem.amount = isIncome ? NSDecimalNumber(string: "\(i * 150)") : NSDecimalNumber(string: "\(i * 20)")
            newItem.currency = "EUR"
            newItem.category = isIncome ? incomeCategories[i % incomeCategories.count] : outcomeCategories[i % outcomeCategories.count]
            newItem.notes = "This is a sample note for item \(i) from last month."
        }

        // Add transactions for July (two months ago)
        for i in 0..<5 {
            let newItem = Item(context: viewContext)
            newItem.timestamp = Calendar.current.date(byAdding: .month, value: -2, to: Date())
            let isIncome = i % 2 == 0
            newItem.type = isIncome ? "Income" : "Outcome"
            newItem.title = isIncome ? "July Income" : "July Outcome"
            newItem.amount = isIncome ? NSDecimalNumber(string: "\(i * 200)") : NSDecimalNumber(string: "\(i * 30)")
            newItem.currency = "GBP"
            newItem.category = isIncome ? incomeCategories[i % incomeCategories.count] : outcomeCategories[i % outcomeCategories.count]
            newItem.notes = "This is a sample note for item \(i) from July."
        }

        // Add transactions for last year
        for i in 0..<5 {
            let newItem = Item(context: viewContext)
            newItem.timestamp = Calendar.current.date(byAdding: .year, value: -1, to: Date())
            let isIncome = i % 2 == 0
            newItem.type = isIncome ? "Income" : "Outcome"
            newItem.title = isIncome ? "Last Year Income" : "Last Year Outcome"
            newItem.amount = isIncome ? NSDecimalNumber(string: "\(i * 250)") : NSDecimalNumber(string: "\(i * 40)")
            newItem.currency = "JPY"
            newItem.category = isIncome ? incomeCategories[i % incomeCategories.count] : outcomeCategories[i % outcomeCategories.count]
            newItem.notes = "This is a sample note for item \(i) from last year."
        }

        // Add transactions for two years ago
        for i in 0..<5 {
            let newItem = Item(context: viewContext)
            newItem.timestamp = Calendar.current.date(byAdding: .year, value: -2, to: Date())
            let isIncome = i % 2 == 0
            newItem.type = isIncome ? "Income" : "Outcome"
            newItem.title = isIncome ? "Two Years Ago Income" : "Two Years Ago Outcome"
            newItem.amount = isIncome ? NSDecimalNumber(string: "\(i * 300)") : NSDecimalNumber(string: "\(i * 50)")
            newItem.currency = "CNY"
            newItem.category = isIncome ? incomeCategories[i % incomeCategories.count] : outcomeCategories[i % outcomeCategories.count]
            newItem.notes = "This is a sample note for item \(i) from two years ago."
        }

        // Add transactions for three years ago
        for i in 0..<5 {
            let newItem = Item(context: viewContext)
            newItem.timestamp = Calendar.current.date(byAdding: .year, value: -3, to: Date())
            let isIncome = i % 2 == 0
            newItem.type = isIncome ? "Income" : "Outcome"
            newItem.title = isIncome ? "Three Years Ago Income" : "Three Years Ago Outcome"
            newItem.amount = isIncome ? NSDecimalNumber(string: "\(i * 350)") : NSDecimalNumber(string: "\(i * 60)")
            newItem.currency = "AUD"
            newItem.category = isIncome ? incomeCategories[i % incomeCategories.count] : outcomeCategories[i % outcomeCategories.count]
            newItem.notes = "This is a sample note for item \(i) from three years ago."
        }

    // Sample subscriptions
    let s1 = Subscription(context: viewContext)
    s1.title = "Apple Music"
    s1.amount = NSDecimalNumber(string: "9.99")
    s1.currency = "USD"
    s1.cycleUnit = "month"
    s1.cycleCount = 1
    s1.startDate = Calendar.current.date(byAdding: .month, value: -3, to: Date())
    s1.notes = "Family plan"

    let s2 = Subscription(context: viewContext)
    s2.title = "Amazon Prime"
    s2.amount = NSDecimalNumber(string: "139")
    s2.currency = "USD"
    s2.cycleUnit = "year"
    s2.cycleCount = 1
    s2.startDate = Calendar.current.date(byAdding: .year, value: -1, to: Date())
    s2.notes = "Annual billing"

        do {
            try viewContext.save()
        } catch {
            let nsError = error as NSError
            fatalError("Unresolved error \(nsError), \(nsError.userInfo)")
        }
        
        return result
    }()

    // All test and preview stores must agree on one entity description per class.
    private static let model = NSPersistentCloudKitContainer(name: "inout").managedObjectModel
    private(set) var container = LedgerContainer(name: "inout", managedObjectModel: PersistenceController.model)
    @Published private(set) var loadError: Error?
    private(set) var backupURL: URL?
    private let inMemory: Bool

    init(inMemory: Bool = false) {
        self.inMemory = inMemory
        loadStore()
    }

    func loadStore() {
        guard loadError != nil || container.persistentStoreCoordinator.persistentStores.isEmpty else { return }
        if loadError != nil {
            container = LedgerContainer(name: "inout", managedObjectModel: Self.model)
        }
        if inMemory {
            let memory = NSPersistentStoreDescription()
            memory.type = NSInMemoryStoreType
            container.persistentStoreDescriptions = [memory]
        }
        guard let description = container.persistentStoreDescriptions.first else {
            loadError = CocoaError(.fileWriteNoPermission)
            return
        }
        description.shouldAddStoreAsynchronously = false
        description.shouldMigrateStoreAutomatically = true
        description.shouldInferMappingModelAutomatically = true
        let coordinator = container.persistentStoreCoordinator
        var isNewStore = false
        if description.type == NSSQLiteStoreType, let url = description.url {
            isNewStore = !FileManager.default.fileExists(atPath: url.path)
            if !isNewStore && backupURL == nil {
                do {
                    backupURL = try StoreRecovery.backupIfNeeded(at: url, coordinator: coordinator)
                } catch {
                    loadError = error
                    return
                }
            }
        }

        container.loadPersistentStores { [self] _, error in
            loadError = error
            guard error == nil else { return }
            do {
                try container.ledgerContext.bootstrapIfNeeded()
                if isNewStore { try Category.seedDefaults(in: container.viewContext) }
            } catch {
                container.viewContext.rollback()
                loadError = error
            }
        }
    }
}
