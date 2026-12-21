import SwiftUI

struct TransactionRow: View {
    @ObservedObject var item: Item
    var showsDate = false

    var body: some View {
        let title = item.title.nonblank(or: "")
        let category = item.category.nonblank(or: "Uncategorized")
        let subtitle = title.isEmpty ? item.notes.nonblank(or: "") : category
        HStack {
            VStack(alignment: .leading, spacing: 3) {
                HStack(spacing: 5) {
                    Text(title.isEmpty ? category : title)
                        .font(.headline).lineLimit(2)
                    if item.origin == .schedule {
                        Image(systemName: "repeat")
                            .font(.caption.weight(.semibold))
                            .foregroundStyle(.secondary)
                            .accessibilityLabel("From schedule")
                            .help("From schedule")
                    }
                }
                if !subtitle.isEmpty {
                    Text(subtitle)
                        .foregroundStyle(.secondary)
                        .font(.subheadline).lineLimit(1)
                }
                if let status = item.repaymentStatus {
                    Text(status.rawValue)
                        .font(.caption).foregroundStyle(.secondary)
                }
            }
            Spacer()
            VStack(alignment: .trailing) {
                Text(displayAmount(item.remainingAmount, currency: item.currency, income: item.type == "Income"))
                    .monospacedDigit().fontWeight(.medium)
                    .lineLimit(1).minimumScaleFactor(0.8).layoutPriority(1)
                if let repayments = item.repayments, repayments.count > 0 {
                    Text(displayAmount(item.amount, currency: item.currency))
                        .font(.caption).monospacedDigit().strikethrough()
                        .foregroundStyle(.secondary)
                }
                Text(item.timestamp ?? Date(), style: showsDate ? .date : .time)
                    .font(.caption).foregroundStyle(.secondary)
            }
        }
    }
}

struct ScheduleRow: View {
    @ObservedObject var schedule: Subscription

    var body: some View {
        HStack {
            VStack(alignment: .leading, spacing: 3) {
                Text(schedule.displayName).font(.headline).lineLimit(2)
                Text(summary).lineLimit(1)
                    .font(.caption).foregroundStyle(.secondary)
            }
            Spacer()
            VStack(alignment: .trailing) {
                Text(displayAmount(schedule.amount, currency: schedule.currency, income: schedule.type == "Income"))
                    .monospacedDigit().fontWeight(.medium)
                    .lineLimit(1).minimumScaleFactor(0.8).layoutPriority(1)
                Text(renewalStatus(for: schedule))
                    .font(.caption).foregroundStyle(.secondary)
            }
        }
    }

    private var summary: String {
        let frequency = describeSubscriptionCycle(count: Int(schedule.cycleCount), unit: schedule.cycleUnit ?? "Month")
        let detail =
            schedule.title.nonblank(or: "").isEmpty
            ? schedule.notes.nonblank(or: "") : schedule.category.nonblank(or: "")
        return detail.isEmpty ? frequency.capitalized : "\(frequency.capitalized) · \(detail)"
    }
}

extension Subscription {
    var displayName: String {
        title.nonblank(or: category.nonblank(or: "Uncategorized"))
    }
}
