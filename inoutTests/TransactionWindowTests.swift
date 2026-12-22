#if os(macOS)
import AppKit
import SwiftUI
import XCTest

@testable import `inout`

@MainActor
final class TransactionWindowTests: XCTestCase {
    func testSchedulesAndEditorShareTheSampleWindow() async throws {
        let sample = PersistenceController.sampleSession()
        XCTAssertNil(sample.loadError)
        let content = ContentView().environment(\.managedObjectContext, sample.container.viewContext)
        let window = NSWindow(contentViewController: NSHostingController(rootView: content))
        window.isReleasedWhenClosed = false
        defer { window.close() }
        window.appearance = NSAppearance(named: .darkAqua)
        window.setContentSize(NSSize(width: 980, height: 680))
        window.center()
        window.makeKeyAndOrderFront(nil)
        let root = try XCTUnwrap(window.contentView?.superview)

        func views(_ view: NSView) -> [NSView] {
            [view] + view.subviews.flatMap(views)
        }

        func waitFor<T>(_ find: () -> T?) async throws -> T {
            let deadline = ContinuousClock.now + .seconds(5)
            while ContinuousClock.now < deadline {
                if let result = find() { return result }
                try await Task.sleep(for: .milliseconds(50))
            }
            return try XCTUnwrap(find())
        }

        func select(_ title: String, at index: Int) async throws {
            let control = try await waitFor {
                views(root).compactMap { $0 as? NSSegmentedControl }.first {
                    $0.segmentCount == 3 && $0.label(forSegment: index) == title
                }
            }
            control.selectedSegment = index
            XCTAssertTrue(control.sendAction(control.action, to: control.target))
        }

        try await select("Schedules", at: 2)
        let table = try await waitFor {
            views(root).compactMap { $0 as? NSTableView }.first { $0.numberOfRows == 11 && $0.selectedRow == 0 }
        }

        // SwiftUI hosts its toolbar action in a view, leaving the item's AppKit action nil.
        let button = try XCTUnwrap(window.toolbar?.items.first { $0.label == "Add Transaction" }?.view)
        XCTAssertTrue(button.window === window)
        let center = button.convert(NSPoint(x: button.bounds.midX, y: button.bounds.midY), to: nil)
        for type in [NSEvent.EventType.leftMouseDown, .leftMouseUp] {
            let event = NSEvent.mouseEvent(
                with: type, location: center, modifierFlags: [], timestamp: ProcessInfo.processInfo.systemUptime,
                windowNumber: window.windowNumber, context: nil, eventNumber: 1, clickCount: 1, pressure: 1)
            // The test window can receive clicks directly even when the host app is inactive.
            window.sendEvent(try XCTUnwrap(event))
        }
        let editor = try await waitFor {
            views(root).compactMap { $0 as? NSTextField }.first { $0.isEditable && !($0 is NSSearchField) }
        }
        XCTAssertNil(window.attachedSheet)
        XCTAssertEqual(table.numberOfRows, 11)
        XCTAssertGreaterThan(editor.convert(editor.bounds, to: nil).minX, table.convert(table.bounds, to: nil).maxX)
    }
}
#endif
