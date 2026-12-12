import SwiftUI
import CoreData
import UniformTypeIdentifiers

struct TransactionListView: View {
    @Environment(\.managedObjectContext) private var viewContext

    @State private var searchText = ""

    @FetchRequest(
        sortDescriptors: [NSSortDescriptor(keyPath: \Item.timestamp, ascending: false)],
        animation: .default)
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
        let filtered = items.filter {
            query.matches($0.amount, fields: $0.title, $0.category.nonblank(or: "Uncategorized"), $0.notes, $0.currency, $0.type, $0.type == "Outcome" ? "Expense" : nil)
        }
        let sortedGroupedItems = groupItemsByDate(items: filtered).sorted { $0.key > $1.key }
        RecordBrowser(records: filtered, name: "Transaction", icon: "list.bullet.rectangle",
                      search: $searchText, add: { showingAddItemView = true }) { selection in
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
                                    }
                                    Spacer()
                                    VStack(alignment: .trailing) {
                                        Text(displayAmount(item.amount, currency: item.currency, income: item.type == "Income"))
                                            .monospacedDigit()
                                            .fontWeight(.medium)
                                            .lineLimit(1).minimumScaleFactor(0.8).layoutPriority(1)
                                        Text(item.timestamp ?? Date(), style: .time)
                                            .font(.caption)
                                            .foregroundStyle(.secondary)
                                    }
                                }
                            }
                            .contextMenu {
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
                    } label: {
                        Label("Import and Export", systemImage: "square.and.arrow.down.on.square")
                    }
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
                    } label: {
                        Label("Import and Export", systemImage: "square.and.arrow.down.on.square")
                    }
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
            .fileImporter(isPresented: $showImporter, allowedContentTypes: [.commaSeparatedText, .plainText]) { result in
                switch result {
                case .success(let url):
                    importCSV(from: url)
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
    private func prepareExport() {
        let csv = CSVManager.exportItemsToCSV(Array(items))
        exportDocument = CSVDocument(text: csv)
        showExporter = true
    }

    private func importCSV(from url: URL) {
        guard !importing, let coordinator = viewContext.persistentStoreCoordinator else { return }
        importing = true
        Task { @MainActor in
            defer { importing = false }
            do {
                let result = try await CSVManager.importFile(url, coordinator: coordinator, criteria: duplicateCriteria)
                alertTitle = "Import Complete"
                alertMessage = "Imported: \(result.imported)\nSkipped: \(result.skipped)\nDuplicates: \(result.duplicates)"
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
