import SwiftUI
import CoreData

struct TransactionTypePicker: View {
    @Binding var type: String
    @Binding var category: String
    var allowsReimbursement = false

    var body: some View {
        // Only a user change should clear the category, never loading an existing record.
        let selection = Binding(
            get: { type },
            set: { newType in
                if Item.categoryType(for: type) != Item.categoryType(for: newType) {
                    category = ""
                }
                type = newType
            })
        Picker("Type", selection: selection) {
            Text("Income").tag("Income")
            Text("Expense").tag("Outcome")
            if allowsReimbursement {
                Text("Reimbursable").tag(Item.reimbursableType)
            }
        }
        .pickerStyle(.segmented)
    }
}

struct CategoryPicker: View {
    let type: String
    @Binding var category: String
    @FetchRequest(sortDescriptors: [NSSortDescriptor(keyPath: \Category.name, ascending: true)])
    private var categories: FetchedResults<Category>

    var body: some View {
        let options = Category.names(in: categories, for: type, including: category)
        Picker("Category", selection: $category) {
            Text("Uncategorized").tag("")
            ForEach(options, id: \.self) { Text($0).tag($0) }
        }
    }
}

extension Category {
    static func names(in categories: some Sequence<Category>, for type: String, including current: String) -> [String] {
        var names = Set(categories.compactMap { $0.type == type ? $0.name : nil })
        names.insert(current)
        names.remove("")
        return names.sorted()
    }

    static func seedDefaults(in context: NSManagedObjectContext) throws {
        let request: NSFetchRequest<Category> = Category.fetchRequest()
        guard try context.count(for: request) == 0 else { return }
        let defaults = [
            "Income": ["Salary", "Freelance", "Investment"],
            "Outcome": ["Rent", "Groceries", "Transport", "Utilities", "Entertainment"]
        ]
        for (type, names) in defaults {
            for name in names {
                let category = Category(context: context)
                category.type = type
                category.name = name
            }
        }
        try context.save()
    }
}
