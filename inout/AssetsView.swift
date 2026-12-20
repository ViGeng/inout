import CoreData
import SwiftUI

struct AssetsView: View {
    private enum Destination: Hashable {
        case portfolio
        case account(NSManagedObjectID)
    }

    @Environment(\.managedObjectContext) private var context
    @FetchRequest(sortDescriptors: [NSSortDescriptor(keyPath: \AssetAccount.name, ascending: true)])
    private var accounts: FetchedResults<AssetAccount>
    @State private var selection: Destination? = .portfolio
    @State private var search = ""
    @State private var editing: AssetAccount?
    @State private var showingEditor = false
    @State private var accountName = ""
    @State private var removing: AssetAccount?
    @State private var saveFailed = false
    @State private var deleteFailed = false

    private var visible: [AssetAccount] {
        let query = RecordSearch(search)
        return accounts.filter { account in
            if query.matches(nil, fields: account.name) { return true }
            let holdings = account.holdings?.allObjects as? [Holding] ?? []
            return holdings.contains { query.matches(nil, fields: $0.name, $0.category, $0.currency) }
        }
    }

    var body: some View {
        Group {
            #if os(macOS)
                NavigationSplitView {
                    SearchableSidebar(search: $search, prompt: "Search accounts and holdings") {
                        List(selection: $selection) {
                            Label("All accounts", systemImage: "chart.line.uptrend.xyaxis")
                                .tag(Destination.portfolio)
                            accountRows
                        }
                        .navigationTitle("Assets")
                        .toolbar { addAccountButton }
                    }
                } detail: {
                    if case .account(let id) = selection, let account = accounts.first(where: { $0.objectID == id }) {
                        AssetOverview(account: account).id(id)
                    } else if accounts.isEmpty {
                        Button("Add Account") { edit(nil) }.buttonStyle(.borderedProminent)
                    } else {
                        Form { AssetOverview() }.formStyle(.grouped)
                    }
                }
            #else
                NavigationStack {
                    List {
                        if !accounts.isEmpty && search.isEmpty { AssetOverview() }
                        accountRows
                    }
                    .navigationTitle("Assets")
                    .searchable(text: $search, prompt: "Search accounts and holdings")
                    .toolbar { addAccountButton }
                }
            #endif
        }
        .sheet(isPresented: $showingEditor) {
            NavigationStack {
                Form {
                    TextField("Account name", text: $accountName)
                        .accessibilityIdentifier("assets.accountName")
                }
                .formStyle(.grouped)
                .navigationTitle(editing == nil ? "New Account" : "Rename Account")
                .toolbar {
                    ToolbarItem(placement: .cancellationAction) {
                        Button("Cancel") { showingEditor = false }
                    }
                    ToolbarItem(placement: .confirmationAction) {
                        Button("Save", action: saveAccount)
                            .disabled(accountName.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty)
                    }
                }
                .alert("Could not save your account.", isPresented: $saveFailed) {}
            }
            #if os(macOS)
                .frame(minWidth: 380, minHeight: 160)
            #endif
        }
        .alert(item: $removing) { account in
            Alert(
                title: Text("Delete \(account.name ?? "account")?"),
                message: Text("This removes all its holdings and value history from your portfolio."),
                primaryButton: .destructive(Text("Delete")) {
                    context.delete(account)
                    do {
                        try context.saveWithHaptics()
                        if selection == .account(account.objectID) { selection = .portfolio }
                    } catch { deleteFailed = true }
                },
                secondaryButton: .cancel())
        }
        .alert("Could not remove your account.", isPresented: $deleteFailed) {}
    }

    private var accountRows: some View {
        let matches = visible
        return Section("Accounts") {
            if accounts.isEmpty {
                Button("Add Account") { edit(nil) }
            } else if matches.isEmpty {
                Text("No matching accounts").foregroundStyle(.secondary)
            }
            ForEach(matches) { account in
                let label = Label(account.name ?? "Account", systemImage: "building.columns")
                Group {
                    #if os(macOS)
                        label.tag(Destination.account(account.objectID))
                    #else
                        NavigationLink {
                            AssetOverview(account: account)
                                .navigationTitle(account.name ?? "Account")
                        } label: {
                            label
                        }
                    #endif
                }
                .contextMenu {
                    Button("Rename Account") { edit(account) }
                    Button("Delete Account", role: .destructive) { removing = account }
                }
            }
        }
    }

    private var addAccountButton: some ToolbarContent {
        ToolbarItem(placement: .primaryAction) {
            Button {
                edit(nil)
            } label: {
                Label("Add Account", systemImage: "plus")
            }
            .help("Add Account")
            .accessibilityIdentifier("assets.addAccount")
        }
    }

    private func edit(_ account: AssetAccount?) {
        editing = account
        accountName = account?.name ?? ""
        showingEditor = true
    }

    private func saveAccount() {
        let name = accountName.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !name.isEmpty else { return }
        let account = editing ?? AssetAccount(context: context)
        account.name = name
        do {
            try context.saveWithHaptics()
            search = ""
            selection = .account(account.objectID)
            showingEditor = false
        } catch { saveFailed = true }
    }
}
