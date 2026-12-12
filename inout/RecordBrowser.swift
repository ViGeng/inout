import SwiftUI
import CoreData

/// The Mac keeps the list visible while smaller screens push a detail view.
struct RecordBrowser<Record: NSManagedObject, Sidebar: View, Detail: View>: View {
    let records: [Record]
    let name: String
    let icon: String
    @Binding var search: String
    let add: () -> Void
    @ViewBuilder let sidebar: (Binding<NSManagedObjectID?>?) -> Sidebar
    @ViewBuilder let detail: (Record) -> Detail

    @State private var selection: NSManagedObjectID?

    var body: some View {
        #if os(macOS)
        NavigationSplitView {
            VStack(spacing: 0) {
                SearchBar(text: $search)
                    .padding(.horizontal, 12)
                    .padding(.vertical, 8)
                sidebar($selection)
            }
            .navigationSplitViewColumnWidth(min: 300, ideal: 350, max: 520)
        } detail: {
            if let selection, let record = records.first(where: { $0.objectID == selection }) {
                detail(record)
                    .id(selection)
                    .formStyle(.grouped)
                    .textSelection(.enabled)
            } else {
                placeholder
            }
        }
        .onChange(of: records) { visible in
            if let selection, !visible.contains(where: { $0.objectID == selection }) {
                self.selection = nil
            }
        }
        #else
        NavigationStack {
            sidebar(nil)
                .overlay {
                    if records.isEmpty { placeholder }
                }
                .searchable(text: $search, placement: .navigationBarDrawer(displayMode: .always))
                .navigationDestination(for: NSManagedObjectID.self) { id in
                    if let record = records.first(where: { $0.objectID == id }) {
                        detail(record)
                    }
                }
        }
        #endif
    }

    private var placeholder: some View {
        VStack(spacing: 12) {
            if records.isEmpty && !search.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty {
                Image(systemName: "magnifyingglass").font(.largeTitle).foregroundStyle(.secondary)
                Text("No matching \(name.lowercased())s").font(.title2.bold())
                Button("Clear Search") { search = "" }
            } else {
                Image(systemName: icon).font(.largeTitle).foregroundStyle(.secondary)
                Text(records.isEmpty ? "No \(name.lowercased())s yet" : "Select a \(name.lowercased())")
                    .font(.title2.bold())
                Button("Add \(name)", action: add).buttonStyle(.borderedProminent)
            }
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity)
    }
}
