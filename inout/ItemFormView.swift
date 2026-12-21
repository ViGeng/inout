import PhotosUI
import SwiftUI

private struct IdentifiableData: Identifiable {
    let id = UUID()
    let data: Data
}

struct ItemFormView: View {
    var existingTitle: Binding<String>? = nil
    @Binding var amount: String
    @Binding var currency: String
    @Binding var type: String
    @Binding var category: String
    @Binding var notes: String
    @Binding var date: Date
    @Binding var photos: TransactionPhotos
    let hasRepayments: Bool

    var body: some View {
        Form {
            Section {
                EntryFields(
                    existingTitle: existingTitle, amount: $amount, currency: $currency,
                    type: $type, category: $category, notes: $notes,
                    allowsReimbursement: true, hasRepayments: hasRepayments)
                DatePicker("Date", selection: $date)
            } footer: {
                if hasRepayments {
                    Text("Recorded refunds or repayments lock the type, currency and reimbursement setting.")
                } else if type == Item.reimbursableType {
                    Text("This expense and its repayments stay out of monthly totals.")
                }
            }

            PhotoSection(photos: $photos)
        }
        .formStyle(.grouped)
        #if os(iOS)
            .navigationBarTitleDisplayMode(.inline)
        #endif
    }
}

struct TransactionPhotos {
    var data: [Data] = []
    var pending = 0
    var loadFailed = false
}

struct PhotoSection: View {
    @Binding var photos: TransactionPhotos
    @State private var selectedPhotos: [PhotosPickerItem] = []
    @State private var photosToDelete = Set<Data>()
    @State private var photoToView: IdentifiableData?

    var body: some View {
        Section("Photos") {
            if PersistenceController.isSampleSession {
                Text("Photo attachments are disabled in sample sessions.")
                    .foregroundStyle(.secondary)
            } else {
                PhotosPicker(selection: $selectedPhotos, maxSelectionCount: 5, matching: .images) {
                    Label("Add Photos", systemImage: "photo")
                }
                .disabled(photos.pending > 0)
                .onChange(of: selectedPhotos, perform: loadPhotos)
            }
            if photos.pending > 0 {
                ProgressView("Loading photos…")
            }
            if !photos.data.isEmpty {
                ScrollView(.horizontal, showsIndicators: false) {
                    HStack {
                        ForEach(photos.data, id: \.self) { data in
                            if let image = PlatformImage.fromData(data) {
                                photoThumbnail(data: data, platformImage: image)
                            }
                        }
                    }
                }
            }
            if !photosToDelete.isEmpty {
                Button(role: .destructive, action: deleteSelectedPhotos) {
                    Label("Delete Selected Photos", systemImage: "trash")
                }
            }
        }
        .alert("Some photos could not be loaded. Please select them again.", isPresented: $photos.loadFailed) {
            Button("OK", role: .cancel) {}
        }
        .sheet(item: $photoToView) { identifiableData in
            if let pimg = PlatformImage.fromData(identifiableData.data) {
                Image(platformImage: pimg)
                    .resizable()
                    .scaledToFit()
                    .ignoresSafeArea()
                    .onTapGesture { photoToView = nil }
            }
        }
    }

    private func loadPhotos(_ items: [PhotosPickerItem]) {
        guard !items.isEmpty else { return }
        selectedPhotos = []
        photos.pending += items.count
        for item in items {
            item.loadTransferable(type: Data.self) { result in
                DispatchQueue.main.async {
                    photos.pending -= 1
                    guard let data = try? result.get() else {
                        photos.loadFailed = true
                        return
                    }
                    if !photos.data.contains(data) { photos.data.append(data) }
                }
            }
        }
    }

    private func photoThumbnail(data: Data, platformImage: PlatformImage) -> some View {
        Image(platformImage: platformImage)
            .resizable()
            .scaledToFill()
            .frame(width: 100, height: 100)
            .cornerRadius(10)
            .clipped()
            .overlay(
                Group {
                    if photosToDelete.contains(data) {
                        ZStack {
                            Color.black.opacity(0.4)
                            Image(systemName: "checkmark.circle.fill")
                                .font(.title)
                                .foregroundColor(.white)
                        }
                        .cornerRadius(10)
                    }
                }
            )
            .onTapGesture {
                withAnimation {
                    if photosToDelete.contains(data) {
                        photosToDelete.remove(data)
                    } else {
                        photosToDelete.insert(data)
                    }
                    HapticManager.shared.playSelection()
                }
            }
            .onLongPressGesture {
                HapticManager.shared.playPeek()
                photoToView = IdentifiableData(data: data)
            }
    }

    private func deleteSelectedPhotos() {
        withAnimation {
            photos.data.removeAll { photosToDelete.contains($0) }
            photosToDelete.removeAll()
            HapticManager.shared.playSuccess()
        }
    }
}
