import Foundation
import CoreData

final class PhotoManager {
    static let shared = PhotoManager()
    private let directory: URL

    init(directory: URL = FileManager.default.urls(for: .applicationSupportDirectory, in: .userDomainMask)[0].appendingPathComponent("Photos")) {
        self.directory = directory
    }

    func getPhoto(for photo: Photo) -> PlatformImage? {
        guard let filename = photo.filename else { return nil }
        return PlatformImage(contentsOfFile: directory.appendingPathComponent(filename).path)
    }

    func save(_ item: Item, adding images: [Data], removing photos: [Photo] = [],
              in context: NSManagedObjectContext) throws {
        let removed = photos.compactMap(\.filename)
        var created: [URL] = []
        do {
            if !images.isEmpty {
                try FileManager.default.createDirectory(at: directory, withIntermediateDirectories: true)
            }
            for image in images {
                guard let data = PlatformImage.fromData(image)?.toJPEGData() else {
                    throw CocoaError(.fileReadCorruptFile)
                }
                let url = directory.appendingPathComponent(UUID().uuidString + ".jpg")
                try data.write(to: url, options: .atomic)
                created.append(url)
                let photo = Photo(context: context)
                photo.filename = url.lastPathComponent
                photo.creationDate = Date()
                item.addToPhotos(photo)
            }
            photos.forEach(context.delete)
            try context.save()
        } catch {
            context.rollback()
            for url in created { try? FileManager.default.removeItem(at: url) }
            throw error
        }
        removeUnusedFiles(removed, in: context)
    }

    func delete(_ items: [Item], in context: NSManagedObjectContext) throws {
        let filenames = items.flatMap { ($0.photos?.array as? [Photo] ?? []).compactMap(\.filename) }
        items.forEach(context.delete)
        try context.saveWithHaptics()
        removeUnusedFiles(filenames, in: context)
    }

    private func removeUnusedFiles(_ filenames: [String], in context: NSManagedObjectContext) {
        guard !filenames.isEmpty else { return }
        let request: NSFetchRequest<Photo> = Photo.fetchRequest()
        request.predicate = NSPredicate(format: "filename IN %@", filenames)
        guard let remaining = try? context.fetch(request) else { return }
        for name in Set(filenames).subtracting(remaining.compactMap(\.filename)) {
            let url = directory.appendingPathComponent(name)
            guard url.lastPathComponent == name, name.hasSuffix(".jpg") else { continue }
            try? FileManager.default.removeItem(at: url)
        }
    }
}
