import CoreData
import SwiftUI
import UniformTypeIdentifiers

struct TransactionTransfers: ViewModifier {
    let items: FetchedResults<Item>
    @Binding var importing: Bool
    @Environment(\.managedObjectContext) private var viewContext
    @State private var showImporter = false
    @State private var showExporter = false
    @State private var exportDocument = CSVDocument(text: "")
    @State private var showAlert = false
    @State private var alertTitle = ""
    @State private var alertMessage = ""
    @State private var showDuplicateSettings = false
    @State private var duplicateCriteria = CSVManager.DuplicateCriteria.default

    func body(content: Content) -> some View {
        content
            .toolbar { ToolbarItem { transferMenu } }
            .sheet(isPresented: $showDuplicateSettings) { DuplicateSettingsView(criteria: $duplicateCriteria) }
            .fileImporter(isPresented: $showImporter, allowedContentTypes: [.commaSeparatedText, .plainText]) {
                result in
                switch result {
                case .success(let url): importCSV(.file(url))
                case .failure(let error): report(error, title: "Import Error")
                }
            }
            .fileExporter(
                isPresented: $showExporter, document: exportDocument, contentType: .commaSeparatedText,
                defaultFilename: defaultExportFilename()
            ) { result in
                if case .failure(let error) = result { report(error, title: "Export Error") }
            }
            .alert(isPresented: $showAlert) {
                Alert(title: Text(alertTitle), message: Text(alertMessage), dismissButton: .default(Text("OK")))
            }
    }

    private func report(_ error: Error, title: String) {
        alertTitle = title
        alertMessage = error.localizedDescription
        showAlert = true
    }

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
                alertMessage =
                    "Imported: \(result.imported)\nSkipped: \(result.skipped)\nDuplicates: \(result.duplicates)"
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
            let str = String(data: data, encoding: .utf8) ?? String(data: data, encoding: .ascii)
        {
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
