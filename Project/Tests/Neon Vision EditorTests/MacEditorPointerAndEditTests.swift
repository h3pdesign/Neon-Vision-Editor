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

    func testShiftArrowAfterDraggingBackwardsKeepsTheDoubleClickedWord() {
        let source = "alpha bravo charlie\n"
        let harness = Harness(source)
        let box = harness.rect((source as NSString).range(of: "bravo"))
        harness.doubleClick(at: NSPoint(x: box.minX + 20, y: box.midY), travel: -60)
        XCTAssertEqual(harness.canvas.selectedRange(), NSRange(location: 0, length: 11))
        harness.canvas.keyDown(with: NSEvent.keyEvent(
            with: .keyDown, location: .zero, modifierFlags: .shift, timestamp: 0, windowNumber: harness.window.windowNumber,
            context: nil, characters: "\u{F703}", charactersIgnoringModifiers: "\u{F703}", isARepeat: false, keyCode: 124
        )!)
        XCTAssertEqual(harness.canvas.selectedRange(), NSRange(location: 1, length: 10))
    }

    /// Covers the document end, where the scroll extent grows after a draw.
    func testUndoAndEditsNearTheEndKeepTheEditedLineWhereItIs() {
        let long = String(repeating: "wrapping words fill this paragraph ", count: 12)
        let source = (0..<1_600).map { $0 % 5 == 0 && $0 > 1_100 ? "\($0) \(long)" : "line \($0)" }.joined(separator: "\n")
        let harness = Harness(source)
        for line in [420, 1_300, 1_560] {
            NotificationCenter.default.post(name: .moveCursorToLine, object: line + 2, userInfo: [
                EditorCommandUserInfo.documentID: harness.id.uuidString
            ])
            harness.settle()
            let caret = harness.canvas.selectedRange().location
            let offset = 187 - harness.rect(NSRange(location: caret, length: 0)).minY
            harness.scrollView.contentView.scroll(to: NSPoint(x: 0, y: harness.scrollView.contentView.bounds.minY + offset))
            harness.settle()
            let before = harness.rect(NSRange(location: caret, length: 0)).minY
            XCTAssertTrue((0...400).contains(before), "line \(line) should start on screen")
            func check(_ step: String) {
                harness.configure()
                harness.settle()
                harness.canvas.display()
                harness.settle()
                XCTAssertEqual(harness.rect(NSRange(location: caret, length: 0)).minY, before, accuracy: 1, "line \(line) \(step)")
            }
            harness.canvas.insertText("word", replacementRange: NSRange(location: NSNotFound, length: 0))
            check("typed")
            harness.canvas.undo(nil)
            check("undone")
            harness.canvas.redo(nil)
            check("redone")
        }
    }

    func testSpellCheckSelectsMisspellingsAndAppliesTheCorrection() async throws {
        let source = "This sentence is fine. This wurd is not."
        let harness = Harness(source)
        let text = source as NSString
        let expected = text.range(of: "wurd")
        func next(from start: Int, chunk: Int = 32_768) async -> NSRange? {
            await VirtualEditorCanvas.nextMisspelledRange(in: harness.document, from: start, chunkLength: chunk)
        }
        let found = await next(from: 0, chunk: 10)
        try XCTSkipIf(found == nil, "No English dictionary on this Mac")
        XCTAssertEqual(found, expected)
        let wrapped = await next(from: text.length)
        XCTAssertEqual(wrapped, expected)
        // A caret inside a correct word does not report half of it.
        for start in text.range(of: "sentence").location..<expected.location {
            let range = await next(from: start)
            XCTAssertEqual(range, expected, "from \(start)")
        }

        harness.canvas.checkSpelling(nil)
        let deadline = Date().addingTimeInterval(5)
        while harness.canvas.selectedRange() != expected, Date() < deadline { try await Task.sleep(for: .milliseconds(10)) }
        XCTAssertEqual(harness.canvas.selectedRange(), expected)
        harness.canvas.changeSpelling(NSTextField(string: "word"))
        XCTAssertEqual(harness.document.string(), "This sentence is fine. This word is not.")
        let remaining = await next(from: 10)
        XCTAssertNil(remaining)
    }

    func testWordsIgnoredInOneDocumentAreStillReportedInAnother() {
        let first = UUID(), second = UUID()
        XCTAssertEqual(SpellDocumentTags.tag(for: first), SpellDocumentTags.tag(for: first))
        XCTAssertNotEqual(SpellDocumentTags.tag(for: first), SpellDocumentTags.tag(for: second))
    }
}
#endif
