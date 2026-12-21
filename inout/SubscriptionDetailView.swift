import SwiftUI
import CoreData

struct SubscriptionDetailView: View {
    @ObservedObject var subscription: Subscription
    let showTransaction: (Item) -> Void
    @State private var showingEdit = false

    var body: some View {
        Form {
            Section("Schedule") {
                Grid(alignment: .leading, horizontalSpacing: 16, verticalSpacing: 12) {
                    if let title = subscription.title, !title.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty {
                        GridRow {
                            Text("Title").foregroundStyle(.secondary)
                            Text(title)
                        }
                    }
                    GridRow {
                        Text("Category").foregroundStyle(.secondary)
                        Text(subscription.category.nonblank(or: "Uncategorized"))
                    }
                    GridRow {
                        Text("Amount").foregroundStyle(.secondary)
                        Text(displayAmount(subscription.amount, currency: subscription.currency)).monospacedDigit()
                    }
                    GridRow {
                        Text("Type").foregroundStyle(.secondary)
                        Text(subscription.type == "Outcome" ? "Expense" : subscription.type.nonblank(or: "Unknown"))
                    }
                    GridRow {
                        Text("Repeat").foregroundStyle(.secondary)
                        Text(cycleText.capitalized)
                    }
                    GridRow {
                        Text("From").foregroundStyle(.secondary)
                        Text(subscription.startDate ?? Date(), formatter: dateOnlyFormatter)
                    }
                    if let end = subscription.endDate {
                        GridRow {
                            Text("To").foregroundStyle(.secondary)
                            Text(end, formatter: dateOnlyFormatter)
                        }
                    }
                    GridRow {
                        Text("Status").foregroundStyle(.secondary)
                        Text(renewalStatus(for: subscription))
                    }
                    if let notes = subscription.notes, !notes.isEmpty {
                        GridRow(alignment: .top) {
                            Text("Notes").foregroundStyle(.secondary)
                            Text(notes)
                        }
                    }
                }
            }
            GeneratedTransactions(schedule: subscription, showTransaction: showTransaction)
        }
        .navigationTitle("Schedule")
        .toolbar {
            ToolbarItem { Button("Edit") { showingEdit = true } }
        }
        .sheet(isPresented: $showingEdit) { EditSubscriptionView(subscription: subscription) }
    }

    private var cycleText: String {
        describeSubscriptionCycle(count: Int(subscription.cycleCount), unit: subscription.cycleUnit ?? "month")
    }
}

private struct GeneratedTransactions: View {
    @FetchRequest private var items: FetchedResults<Item>
    let showTransaction: (Item) -> Void

    init(schedule: Subscription, showTransaction: @escaping (Item) -> Void) {
        _items = FetchRequest(fetchRequest: Item.transactions(from: schedule))
        self.showTransaction = showTransaction
    }

    var body: some View {
        Section("Linked transactions (\(items.count))") {
            if items.isEmpty {
                Text("No linked transactions.").foregroundStyle(.secondary)
            }
            ForEach(items) { item in
                Button {
                    showTransaction(item)
                } label: {
                    HStack {
                        if let date = item.timestamp { Text(date, style: .date) }
                        Spacer()
                        Text(displayAmount(item.amount, currency: item.currency, income: item.type == "Income"))
                            .monospacedDigit()
                        Image(systemName: "chevron.right").font(.caption)
                    }
                    .contentShape(Rectangle())
                }
                .buttonStyle(.borderless)
                .accessibilityIdentifier("schedule.transaction")
            }
        }
    }
}
