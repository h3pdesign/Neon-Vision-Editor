import XCTest
#if os(macOS)
import AppKit
#endif
@testable import Neon_Vision_Editor

/// Up and Down Arrow with Line Wrap on: by line number, or by visual row.
@MainActor
final class WrappedLineArrowNavigationTests: XCTestCase {
    func testDefaultMovesByLineNumber() throws {
        let suiteName = "WrappedLineArrowNavigation-\(UUID().uuidString)"
        let defaults = try XCTUnwrap(UserDefaults(suiteName: suiteName))
        defer { defaults.removePersistentDomain(forName: suiteName) }
        XCTAssertEqual(WrappedLineArrowNavigation.current(defaults), .lineNumber)
        defaults.set("visualRow", forKey: SettingsPreferenceKey.wrappedLineArrowNavigation)
        XCTAssertEqual(WrappedLineArrowNavigation.current(defaults), .visualRow)
        defaults.set("unknown", forKey: SettingsPreferenceKey.wrappedLineArrowNavigation)
        XCTAssertEqual(WrappedLineArrowNavigation.current(defaults), .lineNumber)
    }

    func testTargetKeepsColumnAndStopsBeforeLineBreak() {
        XCTAssertEqual(LogicalLineVerticalMove.targetOffset(lineStart: 10, lineText: "abcdef\n", goalColumn: 3), 13)
        XCTAssertEqual(LogicalLineVerticalMove.targetOffset(lineStart: 10, lineText: "ab\r\n", goalColumn: 8), 12)
        XCTAssertEqual(LogicalLineVerticalMove.targetOffset(lineStart: 10, lineText: "", goalColumn: 8), 10)
        // Column 1 falls inside the emoji's surrogate pair.
        XCTAssertEqual(LogicalLineVerticalMove.targetOffset(lineStart: 0, lineText: "😀x", goalColumn: 1), 0)
    }

    func testGoalColumnSurvivesAShortLineInARun() {
        let afterShortLine = LogicalLineVerticalMove(caret: 22, goalColumn: 12)
        XCTAssertEqual(LogicalLineVerticalMove.goalColumn(after: afterShortLine, caret: 22, column: 2), 12)
        // The caret moved some other way since: start from where it is.
        XCTAssertEqual(LogicalLineVerticalMove.goalColumn(after: afterShortLine, caret: 30, column: 5), 5)
        XCTAssertEqual(LogicalLineVerticalMove.goalColumn(after: nil, caret: 22, column: 2), 2)
    }

#if os(iOS)
    func testIPadHardwareArrowsMoveByLineNumberWhenWrapped() throws {
        guard KeyboardCommandView.supportsHardwareKeyboardCommands else {
            throw XCTSkip("No hardware keyboard commands on this device")
        }
        let key = SettingsPreferenceKey.wrappedLineArrowNavigation
        let previous = UserDefaults.standard.object(forKey: key)
        defer {
            if let previous { UserDefaults.standard.set(previous, forKey: key) }
            else { UserDefaults.standard.removeObject(forKey: key) }
        }
        let long = String(repeating: "wrap me ", count: 60)
        let editor = EditorInputTextView(frame: CGRect(x: 0, y: 0, width: 200, height: 400), textContainer: nil)
        editor.text = "short\n\(long)\nend"
        let endStart = 6 + (long as NSString).length + 1
        func arrow(_ input: String, _ flags: UIKeyModifierFlags = []) -> UIKeyCommand? {
            (editor.keyCommands ?? []).first {
                $0.input == input && $0.modifierFlags == flags && $0.wantsPriorityOverSystemBehavior
            }
        }

        UserDefaults.standard.set(WrappedLineArrowNavigation.lineNumber.rawValue, forKey: key)
        let down = try XCTUnwrap(arrow(UIKeyCommand.inputDownArrow))
        editor.selectedRange = NSRange(location: 2, length: 0)
        editor.perform(down.action)
        editor.perform(down.action)
        XCTAssertEqual(editor.selectedRange, NSRange(location: endStart + 2, length: 0))
        let shiftUp = try XCTUnwrap(arrow(UIKeyCommand.inputUpArrow, .shift))
        editor.perform(shiftUp.action)
        XCTAssertEqual(editor.selectedRange, NSRange(location: 8, length: endStart - 6))

        UserDefaults.standard.set(WrappedLineArrowNavigation.visualRow.rawValue, forKey: key)
        XCTAssertNil(arrow(UIKeyCommand.inputDownArrow), "UIKit's own row movement runs")
    }
#endif

#if os(macOS)
    func testMacEditorDownArrowFollowsTheSetting() throws {
        let key = SettingsPreferenceKey.wrappedLineArrowNavigation
        let previous = UserDefaults.standard.object(forKey: key)
        defer {
            if let previous { UserDefaults.standard.set(previous, forKey: key) }
            else { UserDefaults.standard.removeObject(forKey: key) }
        }
        let long = String(repeating: "wrap me ", count: 120)
        let source = "short\n\(long)\nend"
        let longStart = 6
        let endStart = longStart + (long as NSString).length + 1

        UserDefaults.standard.set(WrappedLineArrowNavigation.lineNumber.rawValue, forKey: key)
        var canvas = makeWrappedCanvas(source: source, caret: 2)
        canvas.doCommand(by: #selector(NSResponder.moveDown(_:)))
        XCTAssertEqual(canvas.selectedRange(), NSRange(location: longStart + 2, length: 0))
        canvas.doCommand(by: #selector(NSResponder.moveDown(_:)))
        XCTAssertEqual(canvas.selectedRange(), NSRange(location: endStart + 2, length: 0),
                       "Down skips the wrapped rows and lands on the next line number")
        canvas.doCommand(by: #selector(NSResponder.moveUp(_:)))
        XCTAssertEqual(canvas.selectedRange(), NSRange(location: longStart + 2, length: 0))

        UserDefaults.standard.set(WrappedLineArrowNavigation.visualRow.rawValue, forKey: key)
        canvas = makeWrappedCanvas(source: source, caret: 2)
        canvas.doCommand(by: #selector(NSResponder.moveDown(_:)))
        canvas.doCommand(by: #selector(NSResponder.moveDown(_:)))
        let location = canvas.selectedRange().location
        XCTAssertGreaterThan(location, longStart + 2)
        XCTAssertLessThan(location, endStart, "Down stops on the next row inside the wrapped line")
    }

    private func makeWrappedCanvas(source: String, caret: Int) -> VirtualEditorCanvas {
        let document = FileBackedTextDocument(content: source)
        let documentID = UUID()
        let canvas = VirtualEditorCanvas(frame: NSRect(x: 0, y: 0, width: 400, height: 600))
        _ = canvas.setViewportSize(CGSize(width: 400, height: 600))
        canvas.configure(
            document: document, documentID: documentID, resourceID: documentID.uuidString,
            displayName: "fixture", contentRevision: 0, externalContentRevision: 0,
            caret: caret, language: "plain", colorScheme: .dark,
            fontSize: 14, fontName: "", lineHeightMultiplier: 1, isReadOnly: false,
            translucentBackgroundEnabled: false, showsLineNumbers: true, highlightCurrentLine: false,
            lineWrapEnabled: true, showsInvisibleCharacters: false, showsIndentationGuides: false,
            showsScopeGuides: false, highlightsScopeBackground: false, highlightsMatchingBrackets: false,
            autoIndentEnabled: true, autoCloseBracketsEnabled: false,
            onFontSizeChange: nil,
            onTextMutation: { _ in false }
        )
        return canvas
    }
#endif
}
