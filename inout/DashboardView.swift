import SwiftUI
import CoreData

struct DashboardView: View {
    @FetchRequest(
        sortDescriptors: [NSSortDescriptor(keyPath: \Item.timestamp, ascending: false)],
        animation: .default)
    private var items: FetchedResults<Item>

    @State private var searchText = ""

    @AppStorage(ExchangeRateHistory.storageKey) private var rateData = Data()
    @State private var showingRates = false

    private var currencies: [String] {
        let imported = items.compactMap { $0.currency?.trimmingCharacters(in: .whitespacesAndNewlines).uppercased() }
        return Set(CurrencyConverter.supportedCurrencies + imported).filter { !$0.isEmpty }.sorted()
    }

    private func filteredSummaries(_ all: [MonthlySummary]) -> [Int: [MonthlySummary]] {
        let summaries = all.filter { summary in
            if searchText.isEmpty { return true }
            let values = [
                monthYearFormatter.string(from: summary.month),
                String(Calendar.current.component(.year, from: summary.month)),
                summary.currency,
                decimalFormatter.string(from: summary.income) ?? "",
                decimalFormatter.string(from: summary.expenses) ?? "",
                decimalFormatter.string(from: summary.balance) ?? ""
            ]
            return values.contains { $0.localizedCaseInsensitiveContains(searchText) }
        }
        return Dictionary(grouping: summaries) { Calendar.current.component(.year, from: $0.month) }
    }

    var body: some View {
        let history = try? ExchangeRateHistory(data: rateData)
        let summaries = MonthlySummary.group(items, history: history ?? ExchangeRateHistory())
        let groups = filteredSummaries(summaries)
        NavigationStack {
            VStack {
                if history == nil {
                    Text("Saved rates are unavailable. Showing built-in rates.").foregroundColor(.orange)
                }
                List {
                    if summaries.isEmpty {
                        Text("Add a transaction to see monthly trends.").foregroundColor(.secondary)
                    } else if searchText.isEmpty {
                        MonthlyTrendView(summaries: summaries)
                    } else if groups.isEmpty {
                        Text("No matching months").foregroundColor(.secondary)
                    }
                    ForEach(groups.keys.sorted(by: >), id: \.self) { year in
                        Section(header: Text(String(year)).font(.headline)) {
                            ForEach(groups[year] ?? []) { summary in
                                NavigationLink(destination: MonthlySummaryDetailView(summary: summary)) {
                                    MonthlySummaryRow(summary: summary)
                                }
                                .accessibilityIdentifier("dashboard.month")
                            }
                        }
                    }
                }
            }
            .navigationTitle("Dashboard")
            .searchable(text: $searchText, prompt: "Search months")
            .toolbar {
                ToolbarItem(placement: .primaryAction) {
                    Button { showingRates = true } label: {
                        Label("Exchange Rates", systemImage: "arrow.left.arrow.right.circle")
                    }
                }
            }
            .sheet(isPresented: $showingRates) {
                ExchangeRatesView(data: $rateData, currencies: currencies)
            }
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
