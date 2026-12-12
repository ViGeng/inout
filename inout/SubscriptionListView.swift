import SwiftUI
import CoreData

struct SubscriptionListView: View {
    @Environment(\.managedObjectContext) private var viewContext

    @State private var searchText = ""

    @FetchRequest(
        sortDescriptors: [NSSortDescriptor(keyPath: \Subscription.startDate, ascending: false)],
        animation: .default)
    private var subs: FetchedResults<Subscription>

    @State private var showingAdd = false
    @State private var deleteFailed = false

    var body: some View {
        let query = RecordSearch(searchText)
        let filtered = subs.filter {
            query.matches($0.amount, fields: $0.title, $0.category.nonblank(or: "Uncategorized"), $0.notes, $0.currency, $0.cycleUnit, $0.type, $0.type == "Outcome" ? "Expense" : nil)
        }
        RecordBrowser(records: filtered, name: "Recurring Transaction", icon: "repeat",
                      search: $searchText, add: { showingAdd = true }) { selection in
            List(selection: selection) {
                ForEach(filtered) { s in
                    NavigationLink(value: s.objectID) {
                        HStack {
                            VStack(alignment: .leading) {
                                Text(s.title.nonblank(or: s.category.nonblank(or: "Uncategorized")))
                                    .font(.headline).lineLimit(2)
                                Text(summaryLine(for: s)).lineLimit(1)
                                    .font(.caption)
                                    .foregroundStyle(.secondary)
                            }
                            Spacer()
                            VStack(alignment: .trailing) {
                                Text(displayAmount(s.amount, currency: s.currency, income: s.type == "Income"))
                                    .monospacedDigit()
                                    .fontWeight(.medium)
                                    .lineLimit(1).minimumScaleFactor(0.8).layoutPriority(1)
                                Text(renewalStatus(for: s))
                                    .font(.caption)
                                    .foregroundColor(.secondary)
                            }
                        }
                    }
                    .contextMenu {
                        Button(role: .destructive) { delete([s]) } label: {
                            Label("Delete", systemImage: "trash")
                        }
                    }
                }
                .onDelete { offsets in delete(offsets.map { filtered[$0] }) }
            }
            .navigationTitle("Recurring")
            .toolbar {
                ToolbarItem(placement: .primaryAction) {
                    Button { showingAdd = true } label: {
                        Label("Add Recurring Transaction", systemImage: "plus")
                    }
                    .accessibilityIdentifier("recurring.add")
                    .help("Add Recurring Transaction")
                }
            }
            .alert("Could not delete this schedule. Please try again.", isPresented: $deleteFailed) {
                Button("OK", role: .cancel) {}
            }
            .sheet(isPresented: $showingAdd) { AddSubscriptionView() }
        } detail: { subscription in
            SubscriptionDetailView(subscription: subscription)
        }
    }

    private func summaryLine(for s: Subscription) -> String {
        let frequency = describeSubscriptionCycle(count: Int(s.cycleCount), unit: s.cycleUnit ?? "Month")
        let note = s.notes.nonblank(or: "")
        let detail = s.title.nonblank(or: "").isEmpty ? note : s.category.nonblank(or: "")
        return detail.isEmpty ? frequency.capitalized : "\(frequency.capitalized) · \(detail)"
    }

    private func delete(_ subscriptions: [Subscription]) {
        withAnimation {
            subscriptions.forEach(viewContext.delete)
            do { try viewContext.saveWithHaptics() } catch { deleteFailed = true }
        }
    }
}
