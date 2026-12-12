import SwiftUI
import Charts

struct MonthlyTrendView: View {
    let summaries: [MonthlySummary]
    @State private var selected = CurrencyConverter.localCurrencyCode

    var body: some View {
        let options = Set(summaries.map(\.currency)).sorted()
        let currency = options.contains(selected) ? selected : options.first ?? selected
        let months = MonthlySummary.trend(summaries, currency: currency)
        VStack(alignment: .leading, spacing: 12) {
            HStack {
                Text("Monthly cash flow").font(.headline)
                Spacer()
                if options.count > 1 {
                    Picker("Currency", selection: Binding(get: { currency }, set: { selected = $0 })) {
                        ForEach(options, id: \.self) { Text($0).tag($0) }
                    }
                    .labelsHidden()
                    .pickerStyle(.menu)
                } else {
                    Text(currency).font(.subheadline).foregroundColor(.secondary)
                }
            }
            if let first = months.first, let last = months.last {
                Text("\(first.month.formatted(.dateTime.month(.abbreviated).year())) – \(last.month.formatted(.dateTime.month(.abbreviated).year()))")
                    .font(.caption).foregroundColor(.secondary)
            }
            Chart(months) { month in
                let label = month.month.formatted(.dateTime.month(.abbreviated))
                BarMark(x: .value("Month", label), y: .value("Income", month.income.doubleValue))
                    .position(by: .value("Type", "Income"))
                    .foregroundStyle(by: .value("Type", "Income"))
                BarMark(x: .value("Month", label), y: .value("Expenses", month.expenses.doubleValue))
                    .position(by: .value("Type", "Expenses"))
                    .foregroundStyle(by: .value("Type", "Expenses"))
            }
            .chartForegroundStyleScale(["Income": Color.green, "Expenses": Color.blue])
            .chartLegend(position: .bottom, alignment: .leading)
            .frame(height: 185)
            .accessibilityLabel("Monthly income and expenses in \(currency)")
        }
        .padding(.vertical, 8)
    }
}
