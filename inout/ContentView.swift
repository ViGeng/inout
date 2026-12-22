import CoreData
import SwiftUI

struct ContentView: View {
    private enum AppTab: Hashable {
        case dashboard, transactions, assets, search
    }

    #if os(iOS)
    @ObservedObject private var inbox = TransactionInbox.shared
    #endif

    @State private var selectedTab: AppTab = .transactions
    @State private var search = ""
    @AppStorage(ExchangeRateHistory.storageKey) private var savedRates = Data()
    @State private var sampleRates = Data()

    private var rateData: Binding<Data> {
        PersistenceController.isSampleSession ? $sampleRates : $savedRates
    }

    #if os(macOS)
    @State private var sidebarLimit: CGFloat = 520
    #endif

    var body: some View {
        #if os(macOS)
        tabs
            .frame(minWidth: 800, minHeight: 510)
            .environment(\.sidebarLimit, sidebarLimit)
            .onGeometryChange(for: CGFloat.self) { proxy in
                // The editor needs room even when the sidebar is dragged wider.
                min(520, max(300, proxy.size.width - 500))
            } action: { limit in
                sidebarLimit = limit
            }
        #else
        Group {
            if PersistenceController.isSampleSession {
                VStack(spacing: 0) {
                    SampleNotice().background(.background)
                    Divider()
                    tabs
                }
            } else {
                tabs
            }
        }
        #if os(iOS)
        .modifier(
            TransactionPresentation(waiting: selectedTab != .transactions && !inbox.pending.isEmpty) {
                selectedTab = .transactions
            })
        #endif
        #endif
    }

    @ViewBuilder private var tabs: some View {
        #if os(iOS)
        if #available(iOS 26, *), UIDevice.current.userInterfaceIdiom == .phone {
            TabView(selection: $selectedTab) {
                Tab("Dashboard", systemImage: "chart.pie", value: AppTab.dashboard) {
                    DashboardView(rateData: rateData)
                }
                Tab("Transactions", systemImage: "list.bullet", value: AppTab.transactions) {
                    TransactionsView()
                }
                Tab("Assets", systemImage: "chart.line.uptrend.xyaxis", value: AppTab.assets) {
                    AssetsView()
                }
                Tab(value: AppTab.search, role: .search) {
                    GlobalSearchView(text: $search, rateData: rateData.wrappedValue)
                        .searchable(text: $search, prompt: "Search In-out")
                }
            }
            .tabViewSearchActivation(.searchTabSelection)
        } else {
            standardTabs
        }
        #else
        standardTabs
        #endif
    }

    private var standardTabs: some View {
        TabView(selection: $selectedTab) {
            DashboardView(rateData: rateData)
                .tabItem {
                    Label("Dashboard", systemImage: "chart.pie")
                }
                .tag(AppTab.dashboard)

            TransactionsView()
                .tabItem {
                    Label("Transactions", systemImage: "list.bullet")
                }
                .tag(AppTab.transactions)

            AssetsView()
                .tabItem {
                    Label("Assets", systemImage: "chart.line.uptrend.xyaxis")
                }
                .tag(AppTab.assets)
        }
    }
}

extension View {
    @ViewBuilder func pageSearch(
        text: Binding<String>, placement: SearchFieldPlacement = .automatic, prompt: LocalizedStringKey = "Search"
    ) -> some View {
        #if os(iOS)
        if #available(iOS 26, *), UIDevice.current.userInterfaceIdiom == .phone {
            self
        } else {
            searchable(text: text, placement: placement, prompt: prompt)
        }
        #else
        searchable(text: text, placement: placement, prompt: prompt)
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
