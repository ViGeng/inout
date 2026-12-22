import CoreData
import SwiftUI

struct TransactionsView: View {
    @Environment(\.managedObjectContext) private var viewContext
    @FetchRequest(fetchRequest: Item.transactionRequest, animation: .default)
    private var items: FetchedResults<Item>
    @FetchRequest(sortDescriptors: [NSSortDescriptor(keyPath: \Subscription.startDate, ascending: false)])
    private var schedules: FetchedResults<Subscription>

    @State private var browser = TransactionBrowser()
    @State private var receivingPayment: Item?
    @State private var importing = false
    @State private var deletionError: String?

    #if os(iOS)
        @ObservedObject private var inbox = TransactionInbox.shared
        @Environment(\.horizontalSizeClass) private var sizeClass
        @State private var fitsColumns = true
        private var shortcutWaiting: Bool {
            !inbox.pending.isEmpty && !browser.composing && !importing && receivingPayment == nil
                && deletionError == nil
        }
        private var split: Bool {
            UIDevice.current.userInterfaceIdiom == .pad && sizeClass == .regular && fitsColumns
        }
    #else
        private let split = true
    #endif

    var body: some View {
        let transactions = browser.transactions(in: items)
        let plans = browser.plans(in: schedules)
        let current = selectedID(transactions, plans)
        Group {
            if split {
                NavigationSplitView {
                    #if os(macOS)
                        SearchableSidebar(search: $browser.search) {
                            sidebar(transactions, plans, current: current)
                        }
                    #else
                        sidebar(transactions, plans, current: current)
                            .searchable(text: $browser.search)
                            .navigationSplitViewColumnWidth(min: 290, ideal: 330, max: 410)
                    #endif
                } detail: {
                    if browser.composing {
                        editor
                    } else if let current {
                        detail(current)
                            .id(current)
                            .formStyle(.grouped)
                            .textSelection(.enabled)
                    } else {
                        emptyState
                    }
                }
                #if os(iOS)
                    .navigationSplitViewStyle(.balanced)
                #endif
            } else {
                NavigationStack(path: $browser.path) {
                    sidebar(transactions, plans, current: nil)
                        #if os(iOS)
                            .pageSearch(text: $browser.search, placement: .navigationBarDrawer(displayMode: .always))
                        #endif
                        .navigationDestination(for: NSManagedObjectID.self) { detail($0) }
                }
            }
        }
        #if os(iOS)
            .modifier(
                TransactionPresentation(waiting: shortcutWaiting) {
                    inbox.presentNext(in: &browser, context: viewContext)
                }
            )
            .onGeometryChange(for: Bool.self) {
                $0.size.width >= 700
            } action: {
                fitsColumns = $0
            }
            .onChange(of: split) { expanded in
                if expanded, let id = browser.path.last, let record = try? viewContext.existingObject(with: id) {
                    browser.path = []
                    browser.reveal(record)
                }
            }
        #endif
        .disabled(importing)
        .sheet(isPresented: .constant(!split && browser.composing)) {
            editor.interactiveDismissDisabled()
        }
        .sheet(item: $receivingPayment) { item in RepaymentForm(item: item) }
        .alert(
            "Delete Error",
            isPresented: Binding(
                get: { deletionError != nil }, set: { if !$0 { deletionError = nil } }
            )
        ) {
            Button("OK", role: .cancel) {}
        } message: {
            Text(deletionError ?? "")
        }
    }

    private func selectedID(_ transactions: [Item], _ plans: [Subscription]) -> NSManagedObjectID? {
        guard split && !browser.composing else { return nil }
        if let id = browser.selection,
            transactions.contains(where: { $0.objectID == id }) || plans.contains(where: { $0.objectID == id })
        {
            return id
        }
        return transactions.first?.objectID ?? plans.first?.objectID
    }

    @ViewBuilder private var editor: some View {
        if let draft = browser.draft {
            TransactionEditor(draft: draft, inline: split, onCancel: { browser.cancel() }) { record in
                browser.cancel()
                browser.reveal(record)
            }
            .id(draft.id)
            #if os(iOS)
                .onAppear { inbox.didPresent(draft) }
            #endif
        }
    }

    private func detail(_ id: NSManagedObjectID) -> some View {
        TransactionDestination(id: id, schedules: schedules) { browser.follow($0, split: split) }
    }

    private func sidebar(_ transactions: [Item], _ plans: [Subscription], current: NSManagedObjectID?) -> some View {
        let selection = Binding<NSManagedObjectID?>(
            get: { current },
            set: { if let id = $0 { browser.select(id) } }
        )
        let empty = transactions.isEmpty && plans.isEmpty
        return VStack(spacing: 0) {
            filters
            if browser.draft != nil {
                draftRow
            }
            ScrollViewReader { reader in
                List(selection: split ? selection : nil) {
                    if browser.scope == .schedules {
                        scheduleRows(plans)
                    } else {
                        transactionRows(transactions)
                    }
                }
                .overlay {
                    if !split && empty { emptyState }
                }
                .onChange(of: current) { id in
                    if let id { reader.scrollTo(id) }
                }
            }
            if importing {
                ProgressView("Importing transactions…").padding()
            }
        }
        .navigationTitle("Transactions")
        .modifier(TransactionTransfers(items: items, importing: $importing))
        .toolbar {
            ToolbarItem(placement: .automatic) {
                NavigationLink(destination: CategoryManagementView()) {
                    Label("Manage Categories", systemImage: "list.bullet")
                }
            }
            ToolbarItem {
                Button {
                    browser.add()
                } label: {
                    Label("Add Transaction", systemImage: "plus")
                }
                .accessibilityIdentifier("transaction.add")
                .help("Add Transaction")
            }
        }
    }

    private var filters: some View {
        VStack(spacing: 6) {
            Picker("View", selection: Binding(get: { browser.scope }, set: { browser.switchTo($0) })) {
                ForEach(TransactionScope.allCases, id: \.self) { scope in
                    Text(scope.rawValue).tag(scope)
                }
            }
            .pickerStyle(.segmented)
            .labelsHidden()
            .accessibilityIdentifier("transaction.scope")
            if browser.scope == .activity {
                Menu {
                    Button("All sources") { browser.origin = nil }
                    ForEach(TransactionOrigin.allCases, id: \.self) { origin in
                        Button(origin.label) { browser.origin = origin }
                    }
                } label: {
                    Label(browser.origin?.label ?? "All sources", systemImage: "line.3.horizontal.decrease.circle")
                        .labelStyle(.titleAndIcon)
                }
                #if os(macOS)
                    .menuStyle(.borderlessButton)
                #endif
                .fixedSize()
                .accessibilityIdentifier("transaction.origin")
                .frame(maxWidth: .infinity, alignment: .trailing)
            }
        }
        .padding(.horizontal, 12)
        .padding(.vertical, 6)
    }

    private var draftRow: some View {
        Button {
            browser.add()
        } label: {
            HStack {
                Label("New Transaction", systemImage: "square.and.pencil").fontWeight(.medium)
                Spacer()
                Text("Draft").font(.caption).foregroundStyle(.secondary)
            }
            .padding(10)
            .background(
                browser.composing ? Color.accentColor.opacity(0.16) : .clear,
                in: RoundedRectangle(cornerRadius: 9)
            )
            .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .padding(.horizontal, 10)
        .padding(.bottom, 4)
        .accessibilityIdentifier("transaction.draft")
    }

    private var emptyState: some View {
        VStack(spacing: 12) {
            if !RecordSearch(browser.search).text.isEmpty {
                Image(systemName: "magnifyingglass").font(.largeTitle).foregroundStyle(.secondary)
                Text("No matching results").font(.title2.bold())
                Button("Clear Search") { browser.search = "" }
            } else if browser.scope == .outstanding {
                Image(systemName: "checkmark.circle").font(.largeTitle).foregroundStyle(.secondary)
                Text("No outstanding payments").font(.title2.bold())
            } else if browser.scope == .activity && browser.origin != nil {
                Text("No matching transactions").font(.title2.bold())
                Button("Clear Filter") { browser.origin = nil }
            } else {
                let plan = browser.scope == .schedules
                Image(systemName: plan ? "repeat" : "list.bullet.rectangle").font(.largeTitle).foregroundStyle(
                    .secondary)
                Text(plan ? "No schedules yet" : "No transactions yet").font(.title2.bold())
                Button(plan ? "Add Schedule" : "Add Transaction") { browser.add() }.buttonStyle(.borderedProminent)
            }
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity)
    }

    private func transactionRows(_ transactions: [Item]) -> some View {
        let groups = groupItemsByDate(items: transactions).sorted { $0.key > $1.key }
        return ForEach(groups, id: \.key) { date, rows in
            Section(header: Text(date, style: .date)) {
                ForEach(rows, id: \.objectID) { item in
                    NavigationLink(value: item.objectID) { TransactionRow(item: item) }
                        .contextMenu {
                            if item.canRecordRepayment {
                                Button {
                                    receivingPayment = item
                                } label: {
                                    Label(item.repaymentAction, systemImage: "arrow.uturn.backward")
                                }
                            }
                            Button("Delete", role: .destructive) { delete([item]) }
                        }
                }
                .onDelete { offsets in delete(offsets.map { rows[$0] }) }
            }
        }
    }

    private func scheduleRows(_ plans: [Subscription]) -> some View {
        ForEach(plans, id: \.objectID) { schedule in
            NavigationLink(value: schedule.objectID) { ScheduleRow(schedule: schedule) }
                .contextMenu {
                    Button("Delete", role: .destructive) { delete([schedule]) }
                }
        }
        .onDelete { offsets in delete(offsets.map { plans[$0] }) }
    }

    private func delete(_ transactions: [Item]) {
        do {
            try PhotoManager.shared.delete(transactions, in: viewContext)
        } catch { deletionError = error.localizedDescription }
    }

    private func delete(_ plans: [Subscription]) {
        plans.forEach(viewContext.delete)
        do {
            try viewContext.saveWithHaptics()
        } catch { deletionError = error.localizedDescription }
    }
}

struct TransactionDestination: View {
    @Environment(\.managedObjectContext) private var context
    let id: NSManagedObjectID
    let schedules: FetchedResults<Subscription>
    let follow: (NSManagedObject) -> Void

    var body: some View {
        if let record = try? context.existingObject(with: id), !record.isDeleted {
            if let item = record as? Item {
                ItemDetailView(item: item, schedule: source(of: item), showSchedule: follow)
            } else if let schedule = record as? Subscription {
                SubscriptionDetailView(subscription: schedule, showTransaction: follow)
            }
        }
    }

    private func source(of item: Item) -> Subscription? {
        guard item.origin == .schedule, let id = item.sourceLedgerID else { return nil }
        return schedules.first { $0.ledgerID == id }
    }
}
