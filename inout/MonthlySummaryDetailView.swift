import SwiftUI

struct MonthlySummaryDetailView: View {
    let summary: MonthlySummary

    var body: some View {
        let expenses = summary.categoryExpenses.sorted { $0.value.compare($1.value) == .orderedDescending }
        let total = summary.positiveCategoryTotal
        List {
            Section {
                if expenses.isEmpty {
                    Text("No expenses this month").foregroundColor(.secondary)
                }
                ForEach(expenses, id: \.key) { category, amount in
                    let share = total > 0 ? max(0, amount.doubleValue) / total : 0
                    VStack(alignment: .leading, spacing: 8) {
                        HStack(alignment: .firstTextBaseline) {
                            Text(category)
                            Spacer()
                            Text("\(decimalFormatter.string(from: amount) ?? "0") \(summary.currency)")
                                .fontWeight(.semibold)
                                .monospacedDigit()
                        }
                        if share > 0 {
                            HStack {
                                GeometryReader { proxy in
                                    Capsule().fill(Color.secondary.opacity(0.15))
                                        .overlay(alignment: .leading) {
                                            Capsule().fill(Color.blue).frame(width: proxy.size.width * share)
                                        }
                                }
                                .frame(height: 8)
                                Text(share, format: .percent.precision(.fractionLength(1)))
                                    .font(.caption).monospacedDigit()
                                    .foregroundColor(.secondary)
                            }
                        }
                    }
                    .accessibilityElement(children: .combine)
                    .padding(.vertical, 4)
                }
            } header: {
                Text("Expenses · \(summary.currency)")
            } footer: {
                if expenses.contains(where: { $0.value.doubleValue < 0 }) {
                    Text("Shares use positive category totals only. Credits are included in net expenses.")
                }
            }
        }
        .navigationTitle(summary.month.formatted(.dateTime.month(.wide).year()))
    }
}
