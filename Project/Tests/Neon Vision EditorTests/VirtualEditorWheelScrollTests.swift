#if os(macOS)
import AppKit
import XCTest
@testable import Neon_Vision_Editor

@MainActor
final class VirtualEditorWheelScrollTests: XCTestCase {
    /// One wheel notch must move the editor as far as WebKit moves the
    /// Markdown preview (40 points), not NSScrollView's default 10.
    func testEditorScrollViewUsesPreviewWheelStep() {
        XCTAssertEqual(VirtualEditorWheelScrollPolicy.pointsPerLine, 40)
        let scrollView = VirtualEditorScrollView(frame: NSRect(x: 0, y: 0, width: 400, height: 300))
        XCTAssertEqual(scrollView.verticalLineScroll, VirtualEditorWheelScrollPolicy.pointsPerLine)
        XCTAssertEqual(scrollView.horizontalLineScroll, VirtualEditorWheelScrollPolicy.pointsPerLine)
    }
}
#endif
