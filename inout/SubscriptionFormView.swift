import SwiftUI

struct SubscriptionFormView: View {
    var existingTitle: Binding<String>? = nil
    @Binding var amount: String
    @Binding var currency: String
    @Binding var cycleUnit: SubscriptionSchedule.Unit?
    @Binding var cycleCount: Int
    @Binding var startDate: Date
    @Binding var endDate: Date?
    @Binding var notes: String
    @Binding var category: String
    @Binding var type: String

    var body: some View {
        Form {
            Section {
                EntryFields(
                    existingTitle: existingTitle, amount: $amount, currency: $currency,
                    type: $type, category: $category, notes: $notes)
            }
            ScheduleFields(cycleUnit: $cycleUnit, cycleCount: $cycleCount, startDate: $startDate, endDate: $endDate)
        }
        .formStyle(.grouped)
        #if os(iOS)
            .navigationBarTitleDisplayMode(.inline)
        #endif
    }
}

struct ScheduleFields: View {
    @Binding var cycleUnit: SubscriptionSchedule.Unit?
    @Binding var cycleCount: Int
    @Binding var startDate: Date
    @Binding var endDate: Date?
    var allowsOneTime = false
    var repeatRestriction: String?

    private var hasEndDate: Binding<Bool> {
        Binding(get: { endDate != nil }, set: { endDate = $0 ? startDate : nil })
    }

    var body: some View {
        Section {
            if cycleUnit == nil {
                DatePicker("Date", selection: $startDate)
            } else {
                DatePicker("Start date", selection: $startDate, displayedComponents: .date)
            }
            Picker("Repeat", selection: $cycleUnit) {
                if allowsOneTime {
                    Text("Never").tag(SubscriptionSchedule.Unit?.none)
                }
                ForEach(SubscriptionSchedule.Unit.allCases, id: \.self) { unit in
                    Text(describeSubscriptionCycle(count: 1, unit: unit.rawValue).capitalized).tag(Optional(unit))
                }
            }
            .pickerStyle(.menu)
            .accessibilityIdentifier("entry.repeat")
            .disabled(repeatRestriction != nil)
            if let cycleUnit {
                Stepper(value: $cycleCount, in: 1...120) {
                    let unit = cycleUnit.rawValue.lowercased()
                    Text(cycleCount == 1 ? "Every \(unit)" : "Every \(cycleCount) \(unit)s")
                }
                Toggle("Set end date", isOn: hasEndDate)
                if endDate != nil {
                    let end = Binding(get: { endDate ?? startDate }, set: { endDate = $0 })
                    DatePicker("End date", selection: end, in: startDate..., displayedComponents: .date)
                }
            }
        } footer: {
            if let repeatRestriction {
                Text(repeatRestriction)
            } else if cycleUnit != nil {
                Text("Saving adds entries due through today. The end date is included.")
            }
        }
        .onChange(of: startDate) { newDate in
            if let endDate, endDate < newDate { self.endDate = newDate }
        }
    }
}
