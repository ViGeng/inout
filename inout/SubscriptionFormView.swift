import SwiftUI

struct SubscriptionFormView: View {
    var existingTitle: Binding<String>? = nil
    @Binding var amount: String
    @Binding var currency: String
    @Binding var cycleUnit: String
    @Binding var cycleCount: Int
    @Binding var startDate: Date
    @Binding var endDate: Date?
    @Binding var notes: String
    @Binding var category: String
    @Binding var type: String

    private let units = SubscriptionSchedule.Unit.allCases.map(\.rawValue)

    var body: some View {
        // Control to manage optional end date without forcing a value
        let hasEndDate = Binding<Bool>(
            get: { endDate != nil },
            set: { newVal in
                if newVal {
                    if endDate == nil { endDate = startDate }
                } else {
                    endDate = nil
                }
            }
        )

        Form {
            Section {
                EntryFields(existingTitle: existingTitle, amount: $amount, currency: $currency,
                            type: $type, category: $category, notes: $notes)
            }

            Section {
                Stepper(value: $cycleCount, in: 1...120) {
                    Text(describeSubscriptionCycle(count: cycleCount, unit: cycleUnit).capitalized)
                }
                Picker("Repeat", selection: $cycleUnit) {
                    ForEach(units, id: \.self) { unit in
                        Text(unit.capitalized).tag(unit)
                    }
                }
                .pickerStyle(.segmented)
                DatePicker("Start date", selection: $startDate, displayedComponents: .date)
                Toggle("Set end date", isOn: hasEndDate)
                if endDate != nil {
                    DatePicker("End date", selection: Binding(
                        get: { endDate ?? startDate }, set: { endDate = $0 }
                    ), in: startDate..., displayedComponents: .date)
                }
            } header: {
                Text("Schedule")
            } footer: {
                Text("Saving adds entries due through today. The end date is included.")
            }
        }
        .formStyle(.grouped)
        #if os(iOS)
        .navigationBarTitleDisplayMode(.inline)
        #endif
        .onChange(of: startDate) { newDate in
            if let endDate, endDate < newDate { self.endDate = newDate }
        }
    }
}
