import SwiftUI
import CoreData

struct CategoryManagementView: View {
    @Environment(\.managedObjectContext) private var viewContext
    @FetchRequest(
        sortDescriptors: [NSSortDescriptor(keyPath: \Category.name, ascending: true)],
        animation: .default) private var categories: FetchedResults<Category>

    @State private var newCategoryName: String = ""
    @State private var newCategoryType: String = "Outcome"

    @State private var saveFailed = false

    private var trimmedName: String { newCategoryName.trimmingCharacters(in: .whitespacesAndNewlines) }

    private var canAdd: Bool {
        !trimmedName.isEmpty && !categories.contains {
            $0.type == newCategoryType && $0.name?.caseInsensitiveCompare(trimmedName) == .orderedSame
        }
    }

    private let types = ["Income", "Outcome"]

    var body: some View {
        VStack {
            Form {
                Section(header: Text("Add New Category")) {
                    TextField("Name", text: $newCategoryName)
                    Picker("Type", selection: $newCategoryType) {
                        ForEach(types, id: \.self) {
                            Text($0 == "Outcome" ? "Expense" : $0).tag($0)
                        }
                    }
                    .pickerStyle(SegmentedPickerStyle())
                    Button(action: addCategory) {
                        Text("Add Category")
                    }
                    .disabled(!canAdd)
                }

                Section(header: Text("Income Categories")) {
                    ForEach(categories.filter { $0.type == "Income" }) { category in
                        Text(category.name ?? "Unnamed Category")
                    }
                    .onDelete(perform: deleteIncomeCategories)
                }

                Section(header: Text("Expense Categories")) {
                    ForEach(categories.filter { $0.type == "Outcome" }) { category in
                        Text(category.name ?? "Unnamed Category")
                    }
                    .onDelete(perform: deleteOutcomeCategories)
                }
            }
        }
        .formStyle(.grouped)
        .navigationTitle("Manage Categories")
        .alert("Could not save categories. Please try again.", isPresented: $saveFailed) {
            Button("OK", role: .cancel) {}
        }
    }

    private func addCategory() {
        withAnimation {
            let newCategory = Category(context: viewContext)
            newCategory.name = trimmedName
            newCategory.type = newCategoryType

            do {
                try viewContext.saveWithHaptics()
                newCategoryName = ""
            } catch {
                saveFailed = true
            }
        }
    }

    private func deleteIncomeCategories(offsets: IndexSet) {
        withAnimation {
            let incomeCategories = categories.filter { $0.type == "Income" }
            offsets.map { incomeCategories[$0] }.forEach(viewContext.delete)

            do {
                try viewContext.saveWithHaptics()
            } catch {
                saveFailed = true
            }
        }
    }

    private func deleteOutcomeCategories(offsets: IndexSet) {
        withAnimation {
            let outcomeCategories = categories.filter { $0.type == "Outcome" }
            offsets.map { outcomeCategories[$0] }.forEach(viewContext.delete)

            do {
                try viewContext.saveWithHaptics()
            } catch {
                saveFailed = true
            }
        }
    }
}
