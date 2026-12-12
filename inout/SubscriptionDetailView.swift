import SwiftUI
import CoreData

struct SubscriptionDetailView: View {
    @ObservedObject var subscription: Subscription
    @State private var showingEdit = false

    var body: some View {
        Form {
            Section(header: Text("Recurring Transaction")) {
                Grid(alignment: .leading, horizontalSpacing: 16, verticalSpacing: 12) {
                    if let title = subscription.title, !title.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty {
                        GridRow { Text("Title").foregroundStyle(.secondary); Text(title) }
                    }
                    GridRow { Text("Category").foregroundStyle(.secondary); Text(subscription.category.nonblank(or: "Uncategorized")) }
                    GridRow { Text("Amount").foregroundStyle(.secondary); Text(displayAmount(subscription.amount, currency: subscription.currency)).monospacedDigit() }
                    GridRow { Text("Type").foregroundStyle(.secondary); Text(subscription.type == "Outcome" ? "Expense" : subscription.type.nonblank(or: "Unknown")) }
                    GridRow { Text("Repeat").foregroundStyle(.secondary); Text(cycleText.capitalized) }
                    GridRow { Text("From").foregroundStyle(.secondary); Text(subscription.startDate ?? Date(), formatter: dateOnlyFormatter) }
                    if let end = subscription.endDate { GridRow { Text("To").foregroundStyle(.secondary); Text(end, formatter: dateOnlyFormatter) } }
                    GridRow {
                        Text("Status").foregroundStyle(.secondary)
                        Text(renewalStatus(for: subscription))
                    }
                    if let notes = subscription.notes, !notes.isEmpty {
                        GridRow(alignment: .top) { Text("Notes").foregroundStyle(.secondary); Text(notes) }
                    }
                }
            }
        }
        .navigationTitle("Details")
        .toolbar {
            ToolbarItem { Button("Edit") { showingEdit = true } }
        }
        .sheet(isPresented: $showingEdit) { EditSubscriptionView(subscription: subscription) }
    }

    private var cycleText: String {
        describeSubscriptionCycle(count: Int(subscription.cycleCount), unit: subscription.cycleUnit ?? "month")
    }
}
