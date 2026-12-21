import SwiftUI
import CoreData

struct ItemDetailView: View {
    @ObservedObject var item: Item
    let schedule: Subscription?
    let showSchedule: (Subscription) -> Void

    @State private var showingEditItemView = false
    @State private var selectedPhoto: Photo? = nil

    private var photoArray: [Photo] {
        if let photos = item.photos?.array as? [Photo] {
            return photos
        }
        return []
    }

    var body: some View {
        Form {
            Section(header: Text("Transaction Details")) {
                Grid(alignment: .leading, horizontalSpacing: 16, verticalSpacing: 12) {
                    if let title = item.title, !title.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty {
                        GridRow {
                            Text("Title")
                                .foregroundStyle(.secondary)
                            Text(title)
                        }
                    }
                    GridRow {
                        Text("Category")
                            .foregroundStyle(.secondary)
                        Text(item.category.nonblank(or: "Uncategorized"))
                    }
                    GridRow {
                        Text("Amount")
                            .foregroundStyle(.secondary)
                        Text(displayAmount(item.amount, currency: item.currency)).monospacedDigit()
                            .fontWeight(.medium)
                    }
                    GridRow {
                        Text("Type")
                            .foregroundStyle(.secondary)
                        Text(item.type == "Outcome" ? "Expense" : item.type ?? "N/A")
                    }
                    GridRow {
                        Text("Date")
                            .foregroundStyle(.secondary)
                        Text(item.timestamp ?? Date(), formatter: itemFormatter)
                    }

                    if let notes = item.notes, !notes.isEmpty {
                        GridRow(alignment: .top) {
                            Text("Notes")
                                .foregroundStyle(.secondary)
                            Text(notes)
                                .lineLimit(nil)
                                .fixedSize(horizontal: false, vertical: true)
                        }
                    }
                }
            }

            if item.origin == .schedule {
                Section("Source") {
                    if let schedule {
                        Button {
                            showSchedule(schedule)
                        } label: {
                            HStack {
                                Label(schedule.displayName, systemImage: "repeat")
                                Spacer()
                                Text("View Schedule")
                                Image(systemName: "chevron.right").font(.caption)
                            }
                            .contentShape(Rectangle())
                        }
                        .buttonStyle(.borderless)
                        .accessibilityIdentifier("transaction.schedule")
                    } else {
                        Label("The original schedule was deleted.", systemImage: "repeat")
                            .foregroundStyle(.secondary)
                    }
                }
            }

            if item.supportsRepayments {
                RepaymentSection(item: item)
            }

            if !photoArray.isEmpty {
                Section(header: Text("Photos")) {
                    ScrollView(.horizontal, showsIndicators: false) {
                        HStack {
                            ForEach(photoArray) { photo in
                                if let pimg = PhotoManager.shared.getPhoto(for: photo) {
                                    Image(platformImage: pimg)
                                        .resizable()
                                        .scaledToFill()
                                        .frame(width: 100, height: 100)
                                        .cornerRadius(10)
                                        .clipped()
                                        .onTapGesture {
                                            HapticManager.shared.playPeek()
                                            selectedPhoto = photo
                                        }
                                }
                            }
                        }
                    }
                }
            }
        }
        .navigationTitle("Details")
        .toolbar {
            ToolbarItem {
                Button("Edit") {
                    showingEditItemView.toggle()
                }
            }
        }
        .sheet(isPresented: $showingEditItemView) {
            EditItemView(item: item)
        }
        .sheet(item: $selectedPhoto) { photo in
            if let pimg = PhotoManager.shared.getPhoto(for: photo) {
                Image(platformImage: pimg)
                    .resizable()
                    .scaledToFit()
                    .ignoresSafeArea()
                    .onTapGesture {
                        selectedPhoto = nil
                    }
            }
        }
    }
}
