import SwiftUI
import CoreData
import UniformTypeIdentifiers

struct TransactionListView: View {
    @Environment(\.managedObjectContext) private var viewContext

    @State private var searchText = ""
    @State private var outstandingOnly = false
    @State private var receivingPayment: Item?

    @FetchRequest(fetchRequest: Item.transactionRequest, animation: .default)
    private var items: FetchedResults<Item>
    @State private var showingAddItemView = false
    @State private var importing = false
    @State private var showImporter = false
    @State private var showExporter = false
    @State private var exportDocument = CSVDocument(text: "")
    @State private var showAlert = false
    @State private var alertTitle: String = ""
    @State private var alertMessage: String = ""
    @State private var showDuplicateSettings = false
    @State private var duplicateCriteria = CSVManager.DuplicateCriteria.default

    var body: some View {
        let query = RecordSearch(searchText)
        let filtered = items.filter { item in
            if outstandingOnly && !item.isOutstanding { return false }
            if query.text.isEmpty { return true }
            return query.matches(
                item.amount, fields: item.title, item.category.nonblank(or: "Uncategorized"), item.notes,
                item.currency, item.type, item.type == "Outcome" ? "Expense" : nil,
                item.repaymentStatus?.rawValue
            ) || query.matches(item.remainingAmount)
        }
        let sortedGroupedItems = groupItemsByDate(items: filtered).sorted { $0.key > $1.key }
        RecordBrowser(
            records: filtered, name: "Transaction", icon: "list.bullet.rectangle",
            search: $searchText, emptyMessage: outstandingOnly ? "No outstanding payments" : nil,
            add: { showingAddItemView = true }
        ) { selection in
            List(selection: selection) {
                ForEach(sortedGroupedItems, id: \.0) { (date, items) in
                    Section(header: Text(date, style: .date)) {
                        ForEach(items) { item in
                            NavigationLink(value: item.objectID) {
                                HStack {
                                    VStack(alignment: .leading) {
                                        let title = item.title.nonblank(or: "")
                                        let category = item.category.nonblank(or: "Uncategorized")
                                        let subtitle = title.isEmpty ? item.notes.nonblank(or: "") : category
                                        Text(title.isEmpty ? category : title)
                                            .font(.headline).lineLimit(2)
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
                                        Text(
                                            displayAmount(
                                                item.remainingAmount, currency: item.currency,
                                                income: item.type == "Income")
                                        )
                                        .monospacedDigit()
                                        .fontWeight(.medium)
                                        .lineLimit(1).minimumScaleFactor(0.8).layoutPriority(1)
                                        if let repayments = item.repayments, repayments.count > 0 {
                                            Text(displayAmount(item.amount, currency: item.currency))
                                                .font(.caption).monospacedDigit().strikethrough()
                                                .foregroundStyle(.secondary)
                                        }
                                        Text(item.timestamp ?? Date(), style: .time)
                                            .font(.caption)
                                            .foregroundStyle(.secondary)
                                    }
                                }
                            }
                            .contextMenu {
                                if item.canRecordRepayment {
                                    Button {
                                        receivingPayment = item
                                    } label: {
                                        Label(item.repaymentAction, systemImage: "arrow.uturn.backward")
                                    }
                                }
                                Button(role: .destructive) {
                                    delete([item])
                                } label: {
                                    Label("Delete", systemImage: "trash")
                                }
                            }
                        }
                        .onDelete(perform: { indexSet in
                            delete(indexSet.map { items[$0] })
                        })
                    }
                }
            }
            .safeAreaInset(edge: .top, spacing: 0) {
                if outstandingOnly || items.contains(where: \.isReimbursable) {
                    Picker("Transactions", selection: $outstandingOnly) {
                        Text("All").tag(false)
                        Text("Outstanding").tag(true)
                    }
                    .pickerStyle(.segmented)
                    .labelsHidden()
                    .padding(.horizontal, 12)
                    .padding(.bottom, 8)
                    .background(.bar)
                }
            }
            .safeAreaInset(edge: .bottom) {
                if importing {
                    ProgressView("Importing transactions…")
                        .padding()
                        .frame(maxWidth: .infinity)
                        .background(.regularMaterial)
                }
            }
            .navigationTitle("Transactions")
            .toolbar {
                #if os(iOS)
                ToolbarItem(placement: .navigationBarLeading) {
                    NavigationLink(destination: CategoryManagementView()) {
                        Label("Manage Categories", systemImage: "list.bullet")
                    }
                }
                ToolbarItem(placement: .navigationBarTrailing) {
                    transferMenu
                }
                ToolbarItem(placement: .navigationBarTrailing) {
                    Button(action: { showingAddItemView.toggle() }) {
                        Label("Add Transaction", systemImage: "plus")
                    }
                    .accessibilityIdentifier("transaction.add")
                    .help("Add Transaction")
                }
                #else
                ToolbarItem {
                    NavigationLink(destination: CategoryManagementView()) {
                        Label("Manage Categories", systemImage: "list.bullet")
                    }
                }
                ToolbarItem {
                    transferMenu
                }
                ToolbarItem {
                    Button(action: { showingAddItemView.toggle() }) {
                        Label("Add Transaction", systemImage: "plus")
                    }
                    .accessibilityIdentifier("transaction.add")
                    .help("Add Transaction")
                }
                #endif
            }
            .sheet(isPresented: $showingAddItemView) {
                AddItemView()
            }
            .sheet(item: $receivingPayment) { item in
                RepaymentForm(item: item)
            }
            .fileImporter(isPresented: $showImporter, allowedContentTypes: [.commaSeparatedText, .plainText]) { result in
                switch result {
                case .success(let url):
                    importCSV(.file(url))
                case .failure(let error):
                    alertTitle = "Import Error"
                    alertMessage = error.localizedDescription
                    showAlert = true
                }
            }
            .fileExporter(isPresented: $showExporter, document: exportDocument, contentType: .commaSeparatedText,
                          defaultFilename: defaultExportFilename()) { result in
                if case .failure(let error) = result {
                    alertTitle = "Export Error"
                    alertMessage = error.localizedDescription
                    showAlert = true
                }
            }
            .alert(isPresented: $showAlert) {
                Alert(title: Text(alertTitle), message: Text(alertMessage), dismissButton: .default(Text("OK")))
            }
            .sheet(isPresented: $showDuplicateSettings) {
                DuplicateSettingsView(criteria: $duplicateCriteria)
            }
        } detail: { item in
            ItemDetailView(item: item)
        }
        .disabled(importing)
    }

    private func delete(_ items: [Item]) {
        withAnimation {
            do {
                try PhotoManager.shared.delete(items, in: viewContext)
            } catch {
                alertTitle = "Delete Error"
                alertMessage = error.localizedDescription
                showAlert = true
            }
        }
    }
}

// MARK: - Import/Export helpers

extension TransactionListView {
    private var transferMenu: some View {
        Menu {
            Button(action: prepareExport) {
                Label("Export CSV", systemImage: "square.and.arrow.up")
            }
            Button(action: { showImporter = true }) {
                Label("Import CSV", systemImage: "square.and.arrow.down")
            }
            Button(action: { showDuplicateSettings = true }) {
                Label("Import Settings", systemImage: "gear")
            }
            if PersistenceController.isSampleSession {
                Section("Sample imports") {
                    if let url = Bundle.main.url(forResource: "Household", withExtension: "csv") {
                        Button("Household") { importCSV(.file(url)) }
                    }
                    if let url = Bundle.main.url(forResource: "ImportChecks", withExtension: "csv") {
                        Button("Import checks") { importCSV(.file(url)) }
                    }
                    Button("10,000 transactions") {
                        importCSV(.generated { SampleData.volumeCSV() })
                    }
                }
            }
        } label: {
            Label("Import and Export", systemImage: "square.and.arrow.down.on.square")
        }
    }

    private func prepareExport() {
        let csv = CSVManager.exportItemsToCSV(Array(items))
        exportDocument = CSVDocument(text: csv)
        showExporter = true
    }

    private func importCSV(_ source: CSVManager.ImportSource) {
        guard !importing, let coordinator = viewContext.persistentStoreCoordinator else { return }
        importing = true
        Task { @MainActor in
            defer { importing = false }
            do {
                let start = ProcessInfo.processInfo.systemUptime
                let result = try await CSVManager.importCSV(
                    source, coordinator: coordinator, criteria: duplicateCriteria)
                alertTitle = "Import Complete"
                alertMessage = "Imported: \(result.imported)\nSkipped: \(result.skipped)\nDuplicates: \(result.duplicates)"
                if PersistenceController.isSampleSession {
                    let elapsed = ProcessInfo.processInfo.systemUptime - start
                    alertMessage += String(format: "\nImport took %.3f seconds.", elapsed)
                }
            } catch {
                alertTitle = "Import Error"
                alertMessage = error.localizedDescription
            }
            showAlert = true
        }
    }

    private func defaultExportFilename() -> String {
        let df = DateFormatter()
        df.dateFormat = "yyyyMMdd-HHmmss"
        return "transactions-\(df.string(from: Date())).csv"
    }
}

// MARK: - CSVDocument

struct CSVDocument: FileDocument {
    static var readableContentTypes: [UTType] { [.commaSeparatedText, .plainText] }
    static var writableContentTypes: [UTType] { [.commaSeparatedText, .plainText] }

    var text: String

    init(text: String) { self.text = text }

    init(configuration: ReadConfiguration) throws {
        if let data = configuration.file.regularFileContents,
           let str = String(data: data, encoding: .utf8) ?? String(data: data, encoding: .ascii) {
            text = str
        } else {
            text = ""
        }
    }

    func fileWrapper(configuration: WriteConfiguration) throws -> FileWrapper {
        let data = text.data(using: .utf8) ?? Data()
        return .init(regularFileWithContents: data)
    }
}
