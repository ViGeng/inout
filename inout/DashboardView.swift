import CoreData
import SwiftUI

struct DashboardView: View {
    @FetchRequest(fetchRequest: Item.transactionRequest, animation: .default)
    private var items: FetchedResults<Item>

    @State private var searchText = ""
    #if os(macOS)
    @State private var selectedMonth: MonthlySummary.ID?
    #endif

    @AppStorage(ExchangeRateHistory.storageKey) private var savedRates = Data()
    @State private var sampleRates = Data()
    @State private var showingRates = false

    private var currencies: [String] {
        let imported = items.compactMap { $0.currency?.trimmingCharacters(in: .whitespacesAndNewlines).uppercased() }
        return Set(CurrencyConverter.supportedCurrencies + imported).filter { !$0.isEmpty }.sorted()
    }

    private func filteredSummaries(_ all: [MonthlySummary]) -> [MonthlySummary] {
        guard !searchText.isEmpty else { return all }
        return all.filter { summary in
            let values = [
                monthYearFormatter.string(from: summary.month),
                String(Calendar.current.component(.year, from: summary.month)),
                summary.currency,
                decimalFormatter.string(from: summary.income) ?? "",
                decimalFormatter.string(from: summary.expenses) ?? "",
                decimalFormatter.string(from: summary.balance) ?? "",
            ]
            return values.contains { $0.localizedCaseInsensitiveContains(searchText) }
        }
    }

    var body: some View {
        let rateData = PersistenceController.isSampleSession ? $sampleRates : $savedRates
        let history = try? ExchangeRateHistory(data: rateData.wrappedValue)
        let summaries = MonthlySummary.group(items, history: history ?? ExchangeRateHistory())
        let visible = filteredSummaries(summaries)
        let outstanding = Item.outstandingTotals(items)
        Group {
            #if os(macOS)
            let selected = visible.first { $0.id == selectedMonth } ?? visible.first
            let selection = Binding(get: { selected?.id }, set: { selectedMonth = $0 })
            NavigationSplitView {
                SearchableSidebar(search: $searchText, prompt: "Search months") {
                    List(selection: selection) {
                        monthSections(visible)
                    }
                    .navigationTitle("Dashboard")
                }
            } detail: {
                VStack(spacing: 0) {
                    if history == nil { rateWarning }
                    if selected != nil || (!outstanding.isEmpty && searchText.isEmpty) {
                        Form {
                            outstandingSection(outstanding)
                            if let selected {
                                MonthlyTrendView(summaries: summaries.filter { $0.currency == selected.currency })
                                MonthlyExpensesSection(summary: selected)
                            }
                        }
                        .formStyle(.grouped)
                    } else {
                        placeholder(isEmpty: summaries.isEmpty)
                    }
                }
                .toolbar { ratesButton }
            }
            #else
            NavigationStack {
                VStack {
                    if history == nil { rateWarning }
                    List {
                        if searchText.isEmpty { outstandingSection(outstanding) }
                        if summaries.isEmpty {
                            if outstanding.isEmpty {
                                Text("Add a transaction to see monthly trends.").foregroundColor(.secondary)
                            }
                        } else if searchText.isEmpty {
                            MonthlyTrendView(summaries: summaries)
                        } else if visible.isEmpty {
                            Text("No matching months").foregroundColor(.secondary)
                        }
                        monthSections(visible)
                    }
                }
                .navigationTitle("Dashboard")
                .searchable(text: $searchText, prompt: "Search months")
                .toolbar { ratesButton }
            }
            #endif
        }
        .sheet(isPresented: $showingRates) {
            ExchangeRatesView(data: rateData, currencies: currencies)
        }
    }

    @ViewBuilder
    private func outstandingSection(_ totals: [String: NSDecimalNumber]) -> some View {
        if !totals.isEmpty {
            Section("Outstanding reimbursements") {
                ForEach(totals.keys.sorted(), id: \.self) { currency in
                    LabeledContent(currency, value: displayAmount(totals[currency], currency: nil))
                        .monospacedDigit()
                }
            }
        }
    }

    private func monthSections(_ summaries: [MonthlySummary]) -> some View {
        let groups = Dictionary(grouping: summaries) { Calendar.current.component(.year, from: $0.month) }
        return ForEach(groups.keys.sorted(by: >), id: \.self) { year in
            Section(header: Text(String(year)).font(.headline)) {
                ForEach(groups[year] ?? []) { summary in
                    #if os(macOS)
                    MonthlySummaryRow(summary: summary)
                        .tag(summary.id)
                        .accessibilityIdentifier("dashboard.month")
                    #else
                    NavigationLink(destination: MonthlySummaryDetailView(summary: summary)) {
                        MonthlySummaryRow(summary: summary)
                    }
                    .accessibilityIdentifier("dashboard.month")
                    #endif
                }
            }
        }
    }

    #if os(macOS)
    private func placeholder(isEmpty: Bool) -> some View {
        VStack(spacing: 12) {
            Image(systemName: isEmpty ? "chart.bar" : "magnifyingglass")
                .font(.largeTitle).foregroundStyle(.secondary)
            if isEmpty {
                Text("Add a transaction to see monthly trends.").foregroundStyle(.secondary)
            } else {
                Text("No matching months").font(.title2.bold())
                Button("Clear Search") { searchText = "" }
            }
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity)
    }
    #endif

    private var rateWarning: some View {
        Text("Saved rates are unavailable. Showing built-in rates.").foregroundColor(.orange)
    }

    private var ratesButton: some ToolbarContent {
        ToolbarItem(placement: .primaryAction) {
            Button {
                showingRates = true
            } label: {
                Label("Exchange Rates", systemImage: "arrow.left.arrow.right.circle")
            }
            .help("Exchange Rates")
        }
    }
}

private struct MonthlySummaryRow: View {
    let summary: MonthlySummary

    private func amount(_ value: NSDecimalNumber) -> String {
        "\(decimalFormatter.string(from: value) ?? "0") \(summary.currency)"
    }

    var body: some View {
        VStack(alignment: .leading, spacing: 5) {
            HStack(alignment: .firstTextBaseline) {
                Text(summary.month, formatter: monthYearFormatter).font(.headline)
                Spacer()
                Text(amount(summary.balance)).font(.headline)
                    .foregroundStyle(summary.balance.doubleValue < 0 ? Color.red : Color.primary)
            }
            ViewThatFits(in: .horizontal) {
                HStack(spacing: 16) {
                    Text("Income \(amount(summary.income))")
                    Text("Expenses \(amount(summary.expenses))")
                }
                VStack(alignment: .leading, spacing: 2) {
                    Text("Income \(amount(summary.income))")
                    Text("Expenses \(amount(summary.expenses))")
                }
            }
            .font(.subheadline)
            .foregroundStyle(.secondary)
            if summary.currency != CurrencyConverter.localCurrencyCode {
                Text("No exchange rate · shown separately").font(.caption).foregroundStyle(.secondary)
            }
        }
        .monospacedDigit()
        .padding(.vertical, 4)
    }
}
