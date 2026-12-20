import Charts
import CoreData
import SwiftUI

struct AssetOverview: View {
    private let account: AssetAccount?
    @FetchRequest private var holdings: FetchedResults<Holding>
    @FetchRequest private var values: FetchedResults<Valuation>
    @State private var selectedCurrency = CurrencyConverter.defaultCurrency
    @State private var editing: Holding?
    @State private var showingEditor = false

    init(account: AssetAccount? = nil) {
        self.account = account
        _holdings = FetchRequest(
            sortDescriptors: [NSSortDescriptor(keyPath: \Holding.name, ascending: true)],
            predicate: account.map { NSPredicate(format: "account == %@", $0) }
        )
        _values = FetchRequest(
            sortDescriptors: [NSSortDescriptor(keyPath: \Valuation.timestamp, ascending: true)],
            predicate: account.map { NSPredicate(format: "holding.account == %@", $0) }
        )
    }

    var body: some View {
        if let account {
            Form { sections }
                .formStyle(.grouped)
                .sheet(isPresented: $showingEditor) {
                    AssetHoldingForm(account: account, holding: editing)
                }
        } else {
            sections
        }
    }

    @ViewBuilder
    private var sections: some View {
        let options = Set(holdings.compactMap(\.currency)).sorted()
        let currency = options.contains(selectedCurrency) ? selectedCurrency : options.first
        if let account {
            Section(account.name ?? "Holdings") {
                Button {
                    editing = nil
                    showingEditor = true
                } label: {
                    Label("Add Holding", systemImage: "plus.circle")
                }
                .accessibilityIdentifier("assets.addHolding")
                ForEach(holdings) { holding in
                    Button {
                        editing = holding
                        showingEditor = true
                    } label: {
                        holdingRow(holding)
                    }
                    .buttonStyle(.plain)
                    .accessibilityHint("Update the value or view its history.")
                }
            }
        }
        if let currency {
            let portfolio = AssetPortfolio(values, currency: currency)
            Section {
                HStack {
                    Text(displayAmount(portfolio.total as NSDecimalNumber, currency: currency))
                        .font(.title2.bold()).monospacedDigit()
                        .lineLimit(1).minimumScaleFactor(0.7)
                    Spacer()
                    if options.count > 1 {
                        Picker("Currency", selection: Binding(get: { currency }, set: { selectedCurrency = $0 })) {
                            ForEach(options, id: \.self) { Text($0).tag($0) }
                        }
                        .pickerStyle(.menu)
                        .labelsHidden()
                    }
                }
                growth(portfolio)
            } header: {
                Text(account == nil ? "Portfolio value" : "Account value")
            } footer: {
                if options.count > 1 {
                    Text("Each currency has its own total, history and allocation.")
                }
            }
            allocation(portfolio)
        } else if account == nil {
            Text("Select an account to add your first holding.").foregroundStyle(.secondary)
        }
    }

    private func holdingRow(_ holding: Holding) -> some View {
        let latest = holding.valueHistory.first
        return HStack {
            VStack(alignment: .leading, spacing: 4) {
                Text(holding.name ?? "Holding").font(.headline)
                Text(holding.category ?? "Other").font(.caption).foregroundStyle(.secondary)
            }
            Spacer()
            VStack(alignment: .trailing, spacing: 4) {
                Text(displayAmount(latest?.amount, currency: holding.currency)).monospacedDigit()
                if let date = latest?.timestamp {
                    Text(date, style: .date).font(.caption).foregroundStyle(.secondary)
                }
            }
            Image(systemName: "chevron.right").font(.caption.bold()).foregroundStyle(.tertiary)
        }
        .contentShape(Rectangle())
        .padding(.vertical, 3)
    }

    @ViewBuilder
    private func growth(_ portfolio: AssetPortfolio) -> some View {
        if let first = portfolio.balances.first, let last = portfolio.balances.last {
            if first.date != last.date {
                VStack(alignment: .leading, spacing: 12) {
                    let change = displayAmount(
                        portfolio.change as NSDecimalNumber, currency: portfolio.currency, income: true)
                    Text("\(change) since \(first.date.formatted(date: .abbreviated, time: .omitted))")
                        .foregroundStyle(portfolio.change < 0 ? Color.red : Color.primary)
                    Chart(portfolio.balances) { point in
                        LineMark(
                            x: .value("Date", point.date),
                            y: .value("Value", (point.amount as NSDecimalNumber).doubleValue)
                        )
                        .interpolationMethod(.stepEnd)
                        .symbol(.circle)
                    }
                    .frame(height: 150)
                    .accessibilityLabel("Recorded values in \(portfolio.currency)")
                    Text("Changes include deposits and withdrawals.").font(.caption).foregroundStyle(.secondary)
                }
            } else {
                Text("Record a value on another date to see growth over time.").foregroundStyle(.secondary)
            }
        }
    }

    @ViewBuilder
    private func allocation(_ portfolio: AssetPortfolio) -> some View {
        if portfolio.total > 0 {
            let categories = portfolio.allocation.sorted {
                $0.value == $1.value ? $0.key < $1.key : $0.value > $1.value
            }
            Section("Allocation by category · \(portfolio.currency)") {
                ForEach(categories, id: \.key) { category, amount in
                    let share = ((amount / portfolio.total) as NSDecimalNumber).doubleValue
                    VStack(alignment: .leading, spacing: 6) {
                        LabeledContent(category, value: displayAmount(amount as NSDecimalNumber, currency: nil))
                        HStack {
                            ProgressView(value: share).progressViewStyle(.linear)
                            Text(share, format: .percent.precision(.fractionLength(1)))
                                .font(.caption).foregroundStyle(.secondary)
                        }
                    }
                    .monospacedDigit()
                    .accessibilityElement(children: .combine)
                }
            }
        }
    }
}
