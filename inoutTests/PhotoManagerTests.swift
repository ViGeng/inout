import CoreData
import XCTest
@testable import `inout`

final class PhotoManagerTests: XCTestCase {
    func testFailedEditKeepsRecordAndFileThenDeleteCleansUp() throws {
        let pc = PersistenceController(inMemory: true)
        let ctx = pc.container.viewContext
        let folder = FileManager.default.temporaryDirectory.appendingPathComponent(UUID().uuidString)
        try FileManager.default.createDirectory(at: folder, withIntermediateDirectories: true)
        defer { try? FileManager.default.removeItem(at: folder) }
        let manager = PhotoManager(directory: folder)
        let file = folder.appendingPathComponent("receipt.jpg")
        try Data([1, 2, 3]).write(to: file)
        let item = Item(context: ctx)
        item.title = "Original"
        let photo = Photo(context: ctx)
        photo.filename = file.lastPathComponent
        item.addToPhotos(photo)
        try ctx.save()

        item.title = "Modified"
        var failed = false
        do {
            try manager.save(item, adding: [Data()], removing: [photo], in: ctx)
        } catch {
            failed = true
        }
        XCTAssertTrue(failed)
        XCTAssertEqual(item.title, "Original")
        XCTAssertEqual(item.photos?.count, 1)
        XCTAssertTrue(FileManager.default.fileExists(atPath: file.path))

        try manager.delete([item], in: ctx)
        XCTAssertTrue(!FileManager.default.fileExists(atPath: file.path))
        let request: NSFetchRequest<Photo> = Photo.fetchRequest()
        let photos = try ctx.fetch(request)
        XCTAssertTrue(photos.isEmpty)
    }
}
