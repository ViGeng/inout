import SwiftUI
import CoreData
import PhotosUI

// Wrapper to make photo data identifiable for the sheet view
struct IdentifiableData: Identifiable {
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
    @Binding var selectedPhotoData: [Data]

    @State private var selectedPhotos: [PhotosPickerItem] = []
    
    // State for photo management
    @State private var photosToDelete = Set<Data>()
    @State private var photoToView: IdentifiableData? = nil

    var body: some View {
        Form {
            Section {
                EntryFields(
                    existingTitle: existingTitle, amount: $amount, currency: $currency,
                    type: $type, category: $category, notes: $notes, allowsReimbursement: true)
                DatePicker("Date", selection: $date)
                if type == Item.reimbursableType {
                    Text("Track money you expect back. The payment and repayments stay out of income and expenses.")
                        .font(.caption)
                        .foregroundStyle(.secondary)
                }
            }

            Section(header: Text("Photos")) {
                if PersistenceController.isSampleSession {
                    Text("Photo attachments are disabled in sample sessions.")
                        .foregroundStyle(.secondary)
                } else {
                    PhotosPicker(selection: $selectedPhotos, maxSelectionCount: 5, matching: .images) {
                        Label("Add Photos", systemImage: "photo")
                    }
                }

                if !selectedPhotoData.isEmpty {
                    ScrollView(.horizontal, showsIndicators: false) {
                        HStack {
                            ForEach(selectedPhotoData, id: \.self) { data in
                                if let pimg = PlatformImage.fromData(data) {
                                    photoThumbnail(data: data, platformImage: pimg)
                                }
                            }
                        }
                    }
                }
            }
        }
        .formStyle(.grouped)
        #if os(iOS)
        .navigationBarTitleDisplayMode(.inline)
        #endif
        .onChange(of: selectedPhotos) { newItems in
            for item in newItems {
                item.loadTransferable(type: Data.self) { result in
                    DispatchQueue.main.async {
                        switch result {
                        case .success(let data?):
                            if !selectedPhotoData.contains(data) {
                                self.selectedPhotoData.append(data)
                            }
                        case .success(nil):
                            break
                        case .failure(let error):
                            print("Error loading photo: \(error)")
                        }
                    }
                }
            }
        }
        .toolbar {
            if !photosToDelete.isEmpty {
                #if os(iOS)
                ToolbarItemGroup(placement: .bottomBar) {
                    Spacer()
                    Button(action: deleteSelectedPhotos) {
                        Image(systemName: "trash")
                    }
                }
                #else
                ToolbarItem {
                    Button(action: deleteSelectedPhotos) {
                        Label("Delete Selected Photos", systemImage: "trash")
                    }
                }
                #endif
            }
        }
        .sheet(item: $photoToView) { identifiableData in
            if let pimg = PlatformImage.fromData(identifiableData.data) {
                Image(platformImage: pimg)
                    .resizable()
                    .scaledToFit()
                    .ignoresSafeArea()
                    .onTapGesture {
                        photoToView = nil // Dismiss on tap
                    }
            }
        }
    }
    
    @ViewBuilder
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
            selectedPhotoData.removeAll { photosToDelete.contains($0) }
            photosToDelete.removeAll()
            HapticManager.shared.playSuccess()
        }
    }
}
