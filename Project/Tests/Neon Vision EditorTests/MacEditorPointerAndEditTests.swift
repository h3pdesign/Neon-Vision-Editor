#if os(macOS)
import AppKit
import SwiftUI
import XCTest
@testable import Neon_Vision_Editor

/// Double-click selection (#1312), a steady view while editing (#1310) and
/// spell checking (#1309) in the Mac editor.
@MainActor
final class MacEditorPointerAndEditTests: XCTestCase {
    @MainActor
    private final class Harness {
        let document: FileBackedTextDocument
        let scrollView = VirtualEditorScrollView(frame: NSRect(x: 0, y: 0, width: 600, height: 400))
        let window: NSWindow
        let id = UUID()
        var revision = 0

        var canvas: VirtualEditorCanvas { scrollView.documentView as! VirtualEditorCanvas }

        init(_ text: String, caret: Int = 0) {
            document = FileBackedTextDocument(content: text)
            window = NSWindow(contentRect: scrollView.frame, styleMask: [.titled], backing: .buffered, defer: false)
            window.isReleasedWhenClosed = false
            window.contentView = scrollView
            configure(caret: caret)
            window.makeFirstResponder(canvas)
            settle()
        }

        func configure(caret: Int? = nil) {
            scrollView.configure(
                document: document, documentID: id, resourceID: "pointer-edit", displayName: "Notes.txt",
                contentRevision: revision, externalContentRevision: 0, caret: caret,
                language: "plain", colorScheme: .light, fontSize: 14, fontName: "", lineHeightMultiplier: 1,
                isReadOnly: false, translucentBackgroundEnabled: false, showsLineNumbers: true,
                highlightCurrentLine: false, lineWrapEnabled: true, showsInvisibleCharacters: false,
                showsIndentationGuides: false, showsScopeGuides: false, highlightsScopeBackground: false,
                highlightsMatchingBrackets: false, autoIndentEnabled: true, autoCloseBracketsEnabled: false,
                isSplitPaneResizeInProgress: false, onFontSizeChange: nil,
                onTextMutation: { [weak self] mutation in
                    guard let self else { return false }
                    do {
                        if let viewport = mutation.viewport {
                            try self.document.replace(in: viewport, utf16Range: mutation.range, with: mutation.replacement)
                        } else {
                            try self.document.replace(utf16Range: mutation.range, with: mutation.replacement)
                        }
                        self.revision += 1
                        return true
                    } catch { return false }
                }
            )
        }

        func settle() {
            scrollView.layoutSubtreeIfNeeded()
            RunLoop.main.run(until: Date().addingTimeInterval(0.05))
        }

        /// The glyph box of a document range, in window coordinates.
        func rect(_ range: NSRange) -> NSRect {
            window.convertFromScreen(canvas.firstRect(forCharacterRange: range, actualRange: nil))
        }

        func mouse(_ type: NSEvent.EventType, at point: NSPoint, clicks: Int) {
            let event = NSEvent.mouseEvent(
                with: type, location: point, modifierFlags: [], timestamp: 0, windowNumber: window.windowNumber,
                context: nil, eventNumber: 0, clickCount: clicks, pressure: 1
            )!
            switch type {
            case .leftMouseDown: canvas.mouseDown(with: event)
            case .leftMouseDragged: canvas.mouseDragged(with: event)
            default: canvas.mouseUp(with: event)
            }
        }

        func doubleClick(at point: NSPoint, travel: CGFloat = 0) {
            mouse(.leftMouseDown, at: point, clicks: 1)
            mouse(.leftMouseUp, at: point, clicks: 1)
            mouse(.leftMouseDown, at: point, clicks: 2)
            if travel != 0 { mouse(.leftMouseDragged, at: NSPoint(x: point.x + travel, y: point.y), clicks: 2) }
            mouse(.leftMouseUp, at: point, clicks: 2)
        }
    }

    func testDoubleClickAnywhereOnAWordSelectsIt() {
        let source = "alpha bravo charlie\ndelta echo foxtrot\n"
        let harness = Harness(source)
        let text = source as NSString
        for word in ["alpha", "bravo", "charlie", "delta", "echo", "foxtrot"] {
            let range = text.range(of: word)
            for index in range.location..<NSMaxRange(range) {
                let box = harness.rect(NSRange(location: index, length: 1))
                let center = harness.rect(range)
                for x in [0.2, 0.8] {
                    for y in [0.2, 0.5, 0.8] {
                        harness.doubleClick(at: NSPoint(
                            x: box.minX + 8.4 * x, y: center.minY + center.height * y
                        ))
                        XCTAssertEqual(harness.canvas.selectedRange(), range, "\(word) character \(index) at \(x), \(y)")
                    }
                }
            }
        }
    }

    func testPointerTravelDuringDoubleClickKeepsTheWholeWord() {
        let source = "alpha bravo charlie\n"
        let harness = Harness(source)
        let bravo = (source as NSString).range(of: "bravo")
        let box = harness.rect(bravo)
        let start = NSPoint(x: box.minX + 20, y: box.midY)
        harness.doubleClick(at: start, travel: -6)
        XCTAssertEqual(harness.canvas.selectedRange(), bravo)
        harness.doubleClick(at: start, travel: 50)
        XCTAssertEqual(harness.canvas.selectedRange(), NSRange(location: 6, length: 13))
        harness.doubleClick(at: start, travel: -60)
        XCTAssertEqual(harness.canvas.selectedRange(), NSRange(location: 0, length: 11))
    }

    func testDeletingKeepsTheEditedLineWhereItIs() {
        // Long paragraphs only in the first part, so the average row count
        // differs between the text windows loaded before and after an edit.
        let long = String(repeating: "wrapping words fill this paragraph ", count: 12)
        let source = (0..<1_600).map { $0 % 5 == 0 && $0 < 900 ? "\($0) \(long)" : "line \($0)" }.joined(separator: "\n")
        let harness = Harness(source)
        let text = source as NSString
        for line in [40, 420, 910, 1_300] {
            let target = text.range(of: "line \(line + 1)\n")
            NotificationCenter.default.post(name: .moveCursorToLine, object: line + 2, userInfo: [
                EditorCommandUserInfo.documentID: harness.id.uuidString
            ])
            harness.settle()
            let caret = harness.canvas.selectedRange().location
            // Put the caret line at an uneven height in the middle of the view.
            let offset = 187 - harness.rect(NSRange(location: caret, length: 0)).minY
            harness.scrollView.contentView.scroll(to: NSPoint(x: 0, y: harness.scrollView.contentView.bounds.minY + offset))
            harness.settle()
            let before = harness.rect(NSRange(location: caret, length: 0))
            XCTAssertTrue(harness.scrollView.frame.contains(before.origin), "line \(line) should start on screen")
            XCTAssertNotEqual(target.location, NSNotFound)
            harness.canvas.doCommand(by: #selector(NSResponder.moveRight(_:)))
            for _ in 0..<3 {
                harness.canvas.insertText("x", replacementRange: NSRange(location: NSNotFound, length: 0))
                harness.canvas.doCommand(by: #selector(NSResponder.deleteBackward(_:)))
                XCTAssertEqual(harness.rect(NSRange(location: caret, length: 0)).minY, before.minY, accuracy: 1, "line \(line)")
                harness.configure()
                harness.settle()
                XCTAssertEqual(harness.rect(NSRange(location: caret, length: 0)).minY, before.minY, accuracy: 1, "line \(line) settled")
            }
        }
    }

    func testSpellCheckSelectsMisspellingsAndAppliesTheCorrection() throws {
        let source = "This sentence is fine. This wurd is not."
        let harness = Harness(source)
        let expected = (source as NSString).range(of: "wurd")
        let found = harness.canvas.nextMisspelledRange(in: harness.document, from: 0, chunkLength: 10)
        try XCTSkipIf(found == nil, "No English dictionary on this Mac")
        XCTAssertEqual(found, expected)
        XCTAssertEqual(harness.canvas.nextMisspelledRange(in: harness.document, from: source.utf16.count), expected)

        harness.canvas.checkSpelling(nil)
        XCTAssertEqual(harness.canvas.selectedRange(), expected)
        harness.canvas.changeSpelling(NSTextField(string: "word"))
        XCTAssertEqual(harness.document.string(), "This sentence is fine. This word is not.")
        XCTAssertNil(harness.canvas.nextMisspelledRange(in: harness.document, from: 0))
    }
}
#endif
