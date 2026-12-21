#if os(iOS)
import CoreData
import SwiftUI

@available(iOS 26, *)
struct GlobalSearchView: View {
    @Binding var text: String
    let rateData: Data
    @FetchRequest(fetchRequest: Item.transactionRequest) private var items: FetchedResults<Item>
    @FetchRequest(sortDescriptors: [NSSortDescriptor(keyPath: \Subscription.startDate, ascending: false)])
    private var schedules: FetchedResults<Subscription>
    @FetchRequest(sortDescriptors: [NSSortDescriptor(keyPath: \AssetAccount.name, ascending: true)])
    private var accounts: FetchedResults<AssetAccount>
    @State private var browser = TransactionBrowser()

    var body: some View {
        // Only the list reads the search text so typing doesn't recalculate monthly totals.
        let history = try? ExchangeRateHistory(data: rateData)
        let summaries = MonthlySummary.group(items, history: history ?? ExchangeRateHistory())
        NavigationStack(path: $browser.path) {
            SearchResultsList(
                text: $text, items: items, schedules: schedules, summaries: summaries, accounts: accounts
            )
            .navigationTitle("Search")
            .navigationBarTitleDisplayMode(.inline)
            .safeAreaInset(edge: .top) {
                if history == nil {
                    Text("Saved rates are unavailable. Monthly totals use built-in rates.")
                        .font(.footnote).foregroundStyle(.orange)
                }
            }
            .navigationDestination(for: NSManagedObjectID.self) { id in
                TransactionDestination(id: id, schedules: schedules) { browser.follow($0, split: false) }
            }
        }
    }
}

@available(iOS 26, *)
private struct SearchResultsList: View {
    @Binding var text: String
    let items: FetchedResults<Item>
    let schedules: FetchedResults<Subscription>
    let summaries: [MonthlySummary]
    let accounts: FetchedResults<AssetAccount>

    var body: some View {
        let query = RecordSearch(text)
        let results = GlobalSearchResults(
            query: query, items: items, schedules: schedules, summaries: summaries, accounts: accounts)
        if query.text.isEmpty {
            ContentUnavailableView(
                "Search In-out", systemImage: "magnifyingglass",
                description: Text("Enter a name, amount or currency to search your ledger."))
        } else if results.isEmpty {
            ContentUnavailableView.search(text: query.text)
        } else {
            List {
                SearchSection(title: "Transactions", results: results.transactions) { item in
                    NavigationLink(value: item.objectID) { TransactionRow(item: item, showsDate: true) }
                }
                SearchSection(title: "Schedules", results: results.schedules) { schedule in
                    NavigationLink(value: schedule.objectID) { ScheduleRow(schedule: schedule) }
                }
                SearchSection(title: "Months", results: results.months) { month in
                    NavigationLink {
                        MonthlySummaryDetailView(summary: month)
                    } label: {
                        MonthlySummaryRow(summary: month, showsYear: true)
                    }
                }
                SearchSection(title: "Assets", results: results.assets) { account in
                    let name = account.name ?? "Account"
                    NavigationLink {
                        AssetOverview(account: account).navigationTitle(name)
                    } label: {
                        let holdings = query.matchingHoldings(in: account).compactMap(\.name).sorted()
                        VStack(alignment: .leading) {
                            Text(name).font(.headline)
                            if !holdings.isEmpty {
                                Text(holdings.joined(separator: ", "))
                                    .lineLimit(2).font(.subheadline).foregroundStyle(.secondary)
                            }
                        }
                    }
                }
            }
            .id(query.text)
            .scrollDismissesKeyboard(.immediately)
        }
    }
}

private struct SearchSection<Result: Identifiable, Row: View>: View {
    let title: String
    let results: [Result]
    @ViewBuilder let row: (Result) -> Row
    @State private var expanded = false

    var body: some View {
        if !results.isEmpty {
            Section {
                ForEach(expanded ? results[...] : results.prefix(3), content: row)
                if results.count > 3 {
                    Button(expanded ? "Show fewer" : "Show all \(results.count)") { expanded.toggle() }
                }
            } header: {
                Text(title).accessibilityIdentifier("search.group.\(title)")
            }
        }
    }
}
#endif
