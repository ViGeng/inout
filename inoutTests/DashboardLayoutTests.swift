#if os(macOS)
import AppKit
import XCTest

final class DashboardLayoutTests: XCTestCase {
    @MainActor
    func testSwitchingTabsKeepsSearchAndTabsInPlace() async throws {
        let window = try XCTUnwrap(NSApp.windows.first { $0.isVisible && $0.toolbar != nil })
        let frame = window.frame
        defer { window.setFrame(frame, display: true) }
        window.setContentSize(NSSize(width: 800, height: 610))
        try await Task.sleep(for: .milliseconds(500))
        let root = try XCTUnwrap(window.contentView?.superview)

        func views(_ view: NSView) -> [NSView] {
            [view] + view.subviews.flatMap { views($0) }
        }

        func tabs() throws -> NSSegmentedControl {
            // The toolbar is above the transaction filters, which also have three segments.
            let controls = views(root).compactMap { $0 as? NSSegmentedControl }
                .filter { $0.segmentCount == 3 && !$0.isHiddenOrHasHiddenAncestor }
            let topmost = controls.max {
                $0.convert($0.bounds, to: nil).midY < $1.convert($1.bounds, to: nil).midY
            }
            return try XCTUnwrap(topmost)
        }

        func searchFrame() throws -> NSRect {
            let field = try XCTUnwrap(views(root).compactMap { $0 as? NSSearchField }.first)
            return field.convert(field.bounds, to: nil)
        }

        let initial = try tabs()
        XCTAssertEqual(initial.selectedSegment, 1)
        XCTAssertEqual(initial.label(forSegment: initial.selectedSegment), "Transactions")
        let tabFrame = initial.convert(initial.bounds, to: nil)
        let fieldFrame = try searchFrame()
        XCTAssertLessThan(fieldFrame.midX, window.frame.width / 2)

        for index in [0, 2, 1] {
            let control = try tabs()
            control.selectedSegment = index
            XCTAssertTrue(control.sendAction(control.action, to: control.target))
            try await Task.sleep(for: .milliseconds(500))

            let active = try tabs()
            XCTAssertEqual(active.selectedSegment, index)
            XCTAssertEqual(active.convert(active.bounds, to: nil), tabFrame)
            XCTAssertEqual(try searchFrame(), fieldFrame)
        }
    }
}
#endif
