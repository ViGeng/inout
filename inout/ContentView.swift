import SwiftUI
import CoreData

struct ContentView: View {
    #if os(macOS)
    @State private var sidebarLimit: CGFloat = 520
    #endif

    var body: some View {
        TabView {
            DashboardView()
                .tabItem {
                    Label("Dashboard", systemImage: "chart.pie")
                }

            TransactionListView()
                .tabItem {
                    Label("Transactions", systemImage: "list.bullet")
                }

            SubscriptionListView()
                .tabItem {
                    Label("Recurring", systemImage: "repeat")
                }

            AssetsView()
                .tabItem {
                    Label("Assets", systemImage: "chart.line.uptrend.xyaxis")
                }
        }
        #if os(macOS)
        .frame(minWidth: 800, minHeight: 510)
        .environment(\.sidebarLimit, sidebarLimit)
        .onGeometryChange(for: CGFloat.self) { proxy in
            // The four tabs and the trailing toolbar button need room beside the sidebar.
            min(520, max(264, proxy.size.width - 536))
        } action: { limit in
            sidebarLimit = limit
        }
        #else
        .safeAreaInset(edge: .top, spacing: 0) {
            if PersistenceController.isSampleSession {
                SampleNotice()
            }
        }
        #endif
    }
}

struct SampleNotice: View {
    @FetchRequest(sortDescriptors: []) private var items: FetchedResults<Item>

    var body: some View {
        HStack(spacing: 10) {
            Image(systemName: "flask")
                .foregroundStyle(.secondary)
                .accessibilityHidden(true)
            VStack(alignment: .leading, spacing: 2) {
                Text("\(items.count.formatted()) transactions")
                    .fontWeight(.semibold)
                    .monospacedDigit()
                    .accessibilityIdentifier("sample.count")
                Text("Sample data resets on quit.")
                    .foregroundStyle(.secondary)
                    .accessibilityIdentifier("sample.banner")
            }
            Spacer()
        }
        .font(.caption)
        .padding(.horizontal, 16)
        .padding(.vertical, 8)
    }
}

#Preview {
    ContentView().environment(\.managedObjectContext, PersistenceController.preview.container.viewContext)
}
