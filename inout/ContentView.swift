import SwiftUI
import CoreData

struct ContentView: View {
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
        #endif
    }
}

#Preview {
    ContentView().environment(\.managedObjectContext, PersistenceController.preview.container.viewContext)
}
