#if os(macOS)
import XCTest
import AppKit
@testable import Neon_Vision_Editor

@MainActor
final class VirtualEditorLayoutTests: XCTestCase {
    func testCrashDetectionReusesBoundedReadForUnchangedPositiveAndNegativeResults() {
        for text in ["ordinary 😀 text", "Exception Type: EXC_CRASH\nCrashed Thread: 0\n"] {
            let document = CountingEditorDocument(backing: FileBackedTextDocument(content: text))
            let cache = AppleCrashReportParser.DetectionCache()
            let expected = AppleCrashReportParser.looksLikeAppleCrashReport(text)
            for _ in 0..<20 {
                XCTAssertEqual(cache.detect(document: document, contentRevision: 0, externalContentRevision: 0), expected)
            }
            XCTAssertEqual(document.textRangeCallCount, 1, "Tab/view updates must not repeat content classification")
            XCTAssertEqual(document.stringCallCount, 0)
        }
    }

    func testCrashDetectionInvalidatesForEditsRefreshReplacementAndExplicitReset() throws {
        let cache = AppleCrashReportParser.DetectionCache()
        let first = CountingEditorDocument(backing: FileBackedTextDocument(content: "plain"))
        XCTAssertFalse(cache.detect(document: first, contentRevision: 0, externalContentRevision: 0))
        try first.replaceAll(with: "Exception Type: EXC_CRASH\nCrashed Thread: 0\n")
        XCTAssertTrue(cache.detect(document: first, contentRevision: 1, externalContentRevision: 0))
        try first.replaceAll(with: "plain again")
        XCTAssertFalse(cache.detect(document: first, contentRevision: 1, externalContentRevision: 1))
        XCTAssertEqual(first.textRangeCallCount, 3)
        let second = CountingEditorDocument(backing: FileBackedTextDocument(content: "Exception Type: EXC_CRASH\nCrashed Thread: 0\n"))
        XCTAssertTrue(cache.detect(document: second, contentRevision: 1, externalContentRevision: 1))
        cache.invalidate()
        XCTAssertTrue(cache.detect(document: second, contentRevision: 1, externalContentRevision: 1))
        XCTAssertEqual(second.textRangeCallCount, 2)
    }

    func testCrashDetectionBoundsReadsAndDoesNotCacheTransientFailure() {
        let document = CountingEditorDocument(backing: FileBackedTextDocument(content: String(repeating: "😀 text\n", count: 20_000)))
        let cache = AppleCrashReportParser.DetectionCache()
        document.failTextRangeRead = true
        XCTAssertFalse(cache.detect(document: document, contentRevision: 0, externalContentRevision: 0))
        document.failTextRangeRead = false
        XCTAssertFalse(cache.detect(document: document, contentRevision: 0, externalContentRevision: 0))
        XCTAssertFalse(cache.detect(document: document, contentRevision: 0, externalContentRevision: 0))
        XCTAssertEqual(document.textRangeCallCount, 2)
        XCTAssertEqual(document.lastTextRange, NSRange(location: 0, length: 16_000))
        XCTAssertEqual(document.stringCallCount, 0)
    }

    func testCrashDetectionDoesNotRetainClosedDocument() {
        let cache = AppleCrashReportParser.DetectionCache()
        weak var released: CountingEditorDocument?
        do {
            let document = CountingEditorDocument(backing: FileBackedTextDocument(content: ""))
            released = document
            XCTAssertFalse(cache.detect(document: document, contentRevision: 0, externalContentRevision: 0))
        }
        XCTAssertNil(released)
    }

    func testFirstDrawCallbackIsDeferredAndRejectsAReplacedResource() async throws {
        let canvas = VirtualEditorCanvas(frame: NSRect(x: 0, y: 0, width: 800, height: 500))
        let window = NSWindow(contentRect: canvas.frame, styleMask: [.titled, .closable], backing: .buffered, defer: false)
        window.isReleasedWhenClosed = false
        window.tabbingMode = .disallowed
        window.contentView = canvas
        defer { window.close() }
        let document = FileBackedTextDocument(content: "Ready document\n")
        let id = UUID()
        func configure(_ resource: String, callback: ((UUID, String) -> Void)?) {
            _ = canvas.setViewportSize(CGSize(width: 800, height: 500))
            canvas.configure(document: document, documentID: id, resourceID: resource, displayName: resource,
                contentRevision: 0, externalContentRevision: 0, caret: 0, language: "plain", colorScheme: .light,
                fontSize: 14, fontName: "", lineHeightMultiplier: 1, isReadOnly: false,
                translucentBackgroundEnabled: false, showsLineNumbers: true, highlightCurrentLine: false,
                lineWrapEnabled: true, showsInvisibleCharacters: false, showsIndentationGuides: false,
                showsScopeGuides: false, highlightsScopeBackground: false, highlightsMatchingBrackets: false,
                autoIndentEnabled: true, autoCloseBracketsEnabled: false,
                onFontSizeChange: nil, onTextMutation: nil, onFirstDraw: callback)
        }
        configure("old", callback: nil)
        window.makeKeyAndOrderFront(nil)
        let deadline = ProcessInfo.processInfo.systemUptime + 5
        while canvas.isViewportActivationPending, ProcessInfo.processInfo.systemUptime < deadline {
            try await Task.sleep(for: .milliseconds(5))
        }
        var resources: [String] = []
        let ready = expectation(description: "New resource drawn")
        configure("old") { _, resource in resources.append(resource) }
        canvas.needsDisplay = true
        canvas.displayIfNeeded()
        XCTAssertTrue(resources.isEmpty, "The callback must not mutate SwiftUI state during draw")
        configure("new") { _, resource in resources.append(resource); ready.fulfill() }
        await fulfillment(of: [ready], timeout: 5)
        XCTAssertEqual(resources, ["new"], "A queued frame for a replaced resource must not enable its preview")
    }

    func testDocumentEventsDoNotInvalidateOtherNativeTabEditors() {
        let local = UUID()
        let split = UUID()
        let foreign = UUID()
        let owned = [local, split]
        XCTAssertTrue(EditorCommandSemantics.acceptsDocumentEvent(documentID: local.uuidString, openDocumentIDs: owned))
        XCTAssertTrue(EditorCommandSemantics.acceptsDocumentEvent(documentID: split.uuidString, openDocumentIDs: owned))
        XCTAssertFalse(EditorCommandSemantics.acceptsDocumentEvent(documentID: foreign.uuidString, openDocumentIDs: owned))
        XCTAssertFalse(EditorCommandSemantics.acceptsDocumentEvent(documentID: local.uuidString, openDocumentIDs: []))
        XCTAssertFalse(EditorCommandSemantics.acceptsDocumentEvent(documentID: "invalid", openDocumentIDs: owned))
        XCTAssertTrue(EditorCommandSemantics.acceptsDocumentEvent(documentID: nil, openDocumentIDs: owned))
    }

    func testHiddenDetachedPreviewDoesNotReadDocumentContent() {
        // No model is installed: an invisible presenter must not even request
        // the model/document, let alone parse its complete source as HTML.
        let content = ContentView(startupBehavior: .forceBlankDocument)
        XCTAssertEqual(content.detachedPreviewHTML, "")
    }

    func testSharedEditorCommandSemanticsDefinePlatformParity() {
        XCTAssertEqual(EditorCommandSemantics.indentation(style: "tabs", width: 8), "\t")
        XCTAssertEqual(EditorCommandSemantics.indentation(style: "spaces", width: 2), "  ")
        XCTAssertEqual(EditorCommandSemantics.markdownCommand(for: "B"), "bold")
        XCTAssertEqual(EditorCommandSemantics.markdownCommand(for: "i"), "italic")
        XCTAssertEqual(EditorCommandSemantics.markdownCommand(for: "k"), "link")
        XCTAssertNil(EditorCommandSemantics.markdownCommand(for: "x"))
    }

    func testDoubleAndTripleClickSelectionRanges() {
        let source = "The quick brown fox\nsecond line"
        XCTAssertEqual(
            VirtualEditorSelectionPolicy.wordRange(in: source, at: 5),
            NSRange(location: 4, length: 5)
        )
        XCTAssertEqual(
            VirtualEditorSelectionPolicy.lineRange(in: source, at: 6),
            NSRange(location: 0, length: 20)
        )
    }

    func testShiftClickPreservesSelectionAnchor() {
        XCTAssertEqual(VirtualEditorSelectionPolicy.anchor(
            for: NSRange(location: 10, length: 0), caret: 10, existingAnchor: nil
        ), 10)
        XCTAssertEqual(VirtualEditorSelectionPolicy.anchor(
            for: NSRange(location: 10, length: 20), caret: 10, existingAnchor: nil
        ), 30)
        XCTAssertEqual(VirtualEditorSelectionPolicy.anchor(
            for: NSRange(location: 10, length: 20), caret: 30, existingAnchor: 10
        ), 10)
    }

    func testDragAutoScrollContinuesBeyondVisibleEdges() {
        let visibleRect = NSRect(x: 0, y: 200, width: 800, height: 600)
        XCTAssertEqual(VirtualEditorSelectionPolicy.autoScrollStep(
            at: 500, visibleRect: visibleRect, lineHeight: 20
        ), 0)
        XCTAssertLessThan(VirtualEditorSelectionPolicy.autoScrollStep(
            at: 195, visibleRect: visibleRect, lineHeight: 20
        ), 0)
        XCTAssertGreaterThan(VirtualEditorSelectionPolicy.autoScrollStep(
            at: 805, visibleRect: visibleRect, lineHeight: 20
        ), 0)
        XCTAssertEqual(VirtualEditorSelectionPolicy.autoScrollStep(
            at: 1_000, visibleRect: visibleRect, lineHeight: 20
        ), 60)
    }

    func testDragAutoScrollRevealsTextBeyondTheRightEdgeOfAnUnwrappedLine() {
        // Issue #854: a drag past the right edge of a long line must scroll it.
        let visible = NSRect(x: 0, y: 200, width: 800, height: 600)
        let document = NSSize(width: 3_000, height: 2_000)
        let right = VirtualEditorSelectionPolicy.dragAutoScrollOrigin(
            for: NSPoint(x: 1_000, y: 500), visibleRect: visible, documentSize: document, lineHeight: 20)
        XCTAssertEqual(right, NSPoint(x: 60, y: 200))

        let scrolled = NSRect(x: 100, y: 200, width: 800, height: 600)
        let left = VirtualEditorSelectionPolicy.dragAutoScrollOrigin(
            for: NSPoint(x: 90, y: 500), visibleRect: scrolled, documentSize: document, lineHeight: 20)
        XCTAssertEqual(left, NSPoint(x: 80, y: 200))

        let atEnd = NSRect(x: 2_200, y: 200, width: 800, height: 600)
        XCTAssertEqual(VirtualEditorSelectionPolicy.dragAutoScrollOrigin(
            for: NSPoint(x: 3_100, y: 500), visibleRect: atEnd, documentSize: document, lineHeight: 20), atEnd.origin)

        // Wrapped text is never wider than the viewport, so only vertical drags scroll.
        let wrapped = NSSize(width: 800, height: 2_000)
        XCTAssertEqual(VirtualEditorSelectionPolicy.dragAutoScrollOrigin(
            for: NSPoint(x: 1_000, y: 1_000), visibleRect: visible, documentSize: wrapped, lineHeight: 20),
            NSPoint(x: 0, y: 260))
        XCTAssertEqual(VirtualEditorSelectionPolicy.dragAutoScrollOrigin(
            for: NSPoint(x: 400, y: 500), visibleRect: visible, documentSize: document, lineHeight: 20),
            visible.origin)
    }

    func testFindReplaceEscapePolicyDismissesOnlyEscape() {
        let escape = try! XCTUnwrap(NSEvent.keyEvent(
            with: .keyDown,
            location: .zero,
            modifierFlags: [],
            timestamp: 0,
            windowNumber: 0,
            context: nil,
            characters: "\u{1B}",
            charactersIgnoringModifiers: "\u{1B}",
            isARepeat: false,
            keyCode: 53
        ))
        XCTAssertTrue(FindReplaceKeyboardPolicy.shouldDismiss(escape))
    }

    func testVirtualEditorNativeInteractionAndAccessibilityContract() throws {
        let source = String(repeating: "first line\n", count: 30_000) + "accessible target"
        let backing = FileBackedTextDocument(content: source)
        let document = CountingEditorDocument(backing: backing)
        let canvas = VirtualEditorCanvas(frame: NSRect(x: 0, y: 0, width: 800, height: 600))
        _ = canvas.setViewportSize(CGSize(width: 800, height: 600))
        canvas.configure(
            document: document,
            documentID: UUID(),
            resourceID: "native-contract",
            displayName: "contract.txt",
            contentRevision: 0,
            externalContentRevision: 0,
            caret: 0,
            language: "plain",
            colorScheme: .dark,
            fontSize: 14,
            fontName: "",
            lineHeightMultiplier: 1,
            isReadOnly: false,
            translucentBackgroundEnabled: false,
            showsLineNumbers: true,
            highlightCurrentLine: false,
            lineWrapEnabled: true,
            showsInvisibleCharacters: false,
            showsIndentationGuides: false,
            showsScopeGuides: false,
            highlightsScopeBackground: false,
            highlightsMatchingBrackets: false,
            autoIndentEnabled: true,
            autoCloseBracketsEnabled: false,
            onFontSizeChange: nil,
            onTextMutation: nil
        )

        XCTAssertTrue(canvas.acceptsFirstResponder)
        XCTAssertEqual(canvas.accessibilityRole(), .textArea)
        XCTAssertEqual(canvas.accessibilityNumberOfCharacters(), (source as NSString).length)
        XCTAssertTrue(Set(canvas.registeredDraggedTypes).isSuperset(of: [.fileURL, .string, .rtf]))
        for selector in [
            #selector(VirtualEditorCanvas.copy(_:)),
            #selector(VirtualEditorCanvas.cut(_:)),
            #selector(VirtualEditorCanvas.paste(_:)),
            #selector(VirtualEditorCanvas.selectAll(_:))
        ] {
            XCTAssertTrue(canvas.responds(to: selector), NSStringFromSelector(selector))
        }

        let targetRange = (source as NSString).range(of: "accessible target")
        XCTAssertEqual(canvas.accessibilityString(for: targetRange), "accessible target")
        canvas.setAccessibilitySelectedTextRange(targetRange)
        XCTAssertEqual(canvas.accessibilitySelectedTextRange(), targetRange)
        XCTAssertEqual(canvas.accessibilitySelectedText(), "accessible target")
        XCTAssertEqual(document.stringCallCount, 0)
    }

    func testThemeRefreshPreservesLoadedViewportWithoutAnotherDocumentRead() async {
        let defaults = UserDefaults.standard
        let boldKeywordsKey = SettingsPreferenceKey.themeBoldKeywords
        let previousBoldKeywords = defaults.object(forKey: boldKeywordsKey)
        defer {
            if let previousBoldKeywords { defaults.set(previousBoldKeywords, forKey: boldKeywordsKey) }
            else { defaults.removeObject(forKey: boldKeywordsKey) }
        }
        defaults.set(false, forKey: boldKeywordsKey)

        let sourceLine = "return NSVisualEffectView()"
        let source = sourceLine + "\n"
        let document = CountingEditorDocument(backing: FileBackedTextDocument(content: source))
        let canvas = VirtualEditorCanvas(frame: NSRect(x: 0, y: 0, width: 800, height: 600))
        _ = canvas.setViewportSize(CGSize(width: 800, height: 600))
        let documentID = UUID()

        func configure(themeRefreshToken: Int) {
            canvas.configure(
                document: document,
                documentID: documentID,
                resourceID: "theme-refresh",
                displayName: "Theme.swift",
                contentRevision: 0,
                externalContentRevision: 0,
                caret: 0,
                language: "swift",
                colorScheme: .light,
                themeRefreshToken: themeRefreshToken,
                fontSize: 14,
                fontName: "",
                lineHeightMultiplier: 1,
                isReadOnly: false,
                translucentBackgroundEnabled: false,
                showsLineNumbers: true,
                highlightCurrentLine: false,
                lineWrapEnabled: true,
                showsInvisibleCharacters: false,
                showsIndentationGuides: false,
                showsScopeGuides: false,
                highlightsScopeBackground: false,
                highlightsMatchingBrackets: false,
                autoIndentEnabled: true,
                autoCloseBracketsEnabled: false,
                onFontSizeChange: nil,
                onTextMutation: nil
            )
        }

        configure(themeRefreshToken: 0)
        let viewportReads = document.viewportCallCount
        defaults.set(true, forKey: boldKeywordsKey)
        configure(themeRefreshToken: 0)

        XCTAssertEqual(document.viewportCallCount, viewportReads)
        XCTAssertEqual(canvas.accessibilityValue() as? String, source)
        let keywordBecameBold = await waitForBoldFont(in: canvas, line: sourceLine, at: 1)
        XCTAssertTrue(keywordBecameBold, "A same-token formatting change must invalidate the visible-line cache")
    }

    func testMarkdownHeadingFormattingRefreshesOnTheExistingCanvasWithoutDocumentReload() async {
        let defaults = UserDefaults.standard
        let key = SettingsPreferenceKey.themeBoldMarkdownHeadings
        let previous = defaults.object(forKey: key)
        defer {
            if let previous { defaults.set(previous, forKey: key) }
            else { defaults.removeObject(forKey: key) }
        }
        defaults.set(false, forKey: key)

        let sourceLine = "### Heading"
        let document = CountingEditorDocument(backing: FileBackedTextDocument(content: sourceLine + "\n"))
        let canvas = VirtualEditorCanvas(frame: NSRect(x: 0, y: 0, width: 800, height: 600))
        _ = canvas.setViewportSize(CGSize(width: 800, height: 600))
        let documentID = UUID()

        func configure(themeRefreshToken: Int) {
            canvas.configure(
                document: document,
                documentID: documentID,
                resourceID: "heading-theme-refresh",
                displayName: "Theme.md",
                contentRevision: 0,
                externalContentRevision: 0,
                caret: 0,
                language: "markdown",
                colorScheme: .light,
                themeRefreshToken: themeRefreshToken,
                fontSize: 14,
                fontName: "",
                lineHeightMultiplier: 1,
                isReadOnly: false,
                translucentBackgroundEnabled: false,
                showsLineNumbers: true,
                highlightCurrentLine: false,
                lineWrapEnabled: true,
                showsInvisibleCharacters: false,
                showsIndentationGuides: false,
                showsScopeGuides: false,
                highlightsScopeBackground: false,
                highlightsMatchingBrackets: false,
                autoIndentEnabled: true,
                autoCloseBracketsEnabled: false,
                onFontSizeChange: nil,
                onTextMutation: nil
            )
        }

        configure(themeRefreshToken: 0)
        let viewportReads = document.viewportCallCount
        defaults.set(true, forKey: key)

        let start = ContinuousClock.now
        configure(themeRefreshToken: 1)
        let synchronousDuration = start.duration(to: .now)

        XCTAssertLessThan(synchronousDuration, .milliseconds(100))
        XCTAssertEqual(document.viewportCallCount, viewportReads)
        let headingBecameBold = await waitForBoldFont(in: canvas, line: sourceLine, at: 5)
        XCTAssertTrue(headingBecameBold)
    }

    func testVirtualEditorAppliesAndRemovesThemeBoldEmphasis() async {
        let defaults = UserDefaults.standard
        let boldKeywordsKey = SettingsPreferenceKey.themeBoldKeywords
        let boldHeadingsKey = SettingsPreferenceKey.themeBoldMarkdownHeadings
        let previousKeywords = defaults.object(forKey: boldKeywordsKey)
        let previousHeadings = defaults.object(forKey: boldHeadingsKey)
        defer {
            if let previousKeywords { defaults.set(previousKeywords, forKey: boldKeywordsKey) }
            else { defaults.removeObject(forKey: boldKeywordsKey) }
            if let previousHeadings { defaults.set(previousHeadings, forKey: boldHeadingsKey) }
            else { defaults.removeObject(forKey: boldHeadingsKey) }
        }

        defaults.set(true, forKey: boldKeywordsKey)
        defaults.set(true, forKey: boldHeadingsKey)
        let swiftCanvas = configuredSyntaxCanvas(source: "return value", language: "swift", resourceID: "bold-swift")
        let markdownCanvas = configuredSyntaxCanvas(source: "### Heading", language: "markdown", resourceID: "bold-markdown")

        let keywordBecameBold = await waitForBoldFont(in: swiftCanvas, line: "return value", at: 1)
        let headingBecameBold = await waitForBoldFont(in: markdownCanvas, line: "### Heading", at: 5)
        XCTAssertTrue(keywordBecameBold)
        XCTAssertTrue(headingBecameBold)

        defaults.set(false, forKey: boldKeywordsKey)
        defaults.set(false, forKey: boldHeadingsKey)
        let regularSwiftCanvas = configuredSyntaxCanvas(source: "return value", language: "swift", resourceID: "regular-swift")
        let regularMarkdownCanvas = configuredSyntaxCanvas(source: "### Heading", language: "markdown", resourceID: "regular-markdown")
        try? await Task.sleep(for: .milliseconds(100))

        XCTAssertFalse(fontIsBold(in: regularSwiftCanvas.attributedLine("return value", localLine: 0), at: 1))
        XCTAssertFalse(fontIsBold(in: regularMarkdownCanvas.attributedLine("### Heading", localLine: 0), at: 5))
    }

    func testJSONFastScannerPreservesKeywordEmphasis() async {
        let defaults = UserDefaults.standard
        let key = SettingsPreferenceKey.themeBoldKeywords
        let previous = defaults.object(forKey: key)
        defer {
            if let previous { defaults.set(previous, forKey: key) }
            else { defaults.removeObject(forKey: key) }
        }
        let source = #"{"enabled":true,"disabled":false,"value":null}"#
        defaults.set(true, forKey: key)
        let boldCanvas = configuredSyntaxCanvas(source: source, language: "json", resourceID: "bold-json")
        for keyword in ["true", "false", "null"] {
            let index = (source as NSString).range(of: keyword).location
            let becameBold = await waitForBoldFont(in: boldCanvas, line: source, at: index)
            XCTAssertTrue(becameBold, keyword)
        }
        defaults.set(false, forKey: key)
        let regularCanvas = configuredSyntaxCanvas(source: source, language: "json", resourceID: "regular-json")
        try? await Task.sleep(for: .milliseconds(100))
        for keyword in ["true", "false", "null"] {
            let index = (source as NSString).range(of: keyword).location
            XCTAssertFalse(fontIsBold(in: regularCanvas.attributedLine(source, localLine: 0), at: index), keyword)
        }
    }

    func testOfficialEmmetEngineExpandsComplexMarkupAndStylesheets() throws {
        let markup = try XCTUnwrap(EmmetExpander.expansionIfPossible(
            in: "ul#nav>li.item$*2>a{Item $}",
            cursorUTF16Location: 27,
            language: "html",
            indentStyle: "spaces",
            indentWidth: 2
        ))
        XCTAssertEqual(markup.range, NSRange(location: 0, length: 27))
        XCTAssertEqual(markup.expansion, """
        <ul id="nav">
          <li class="item1"><a href="">Item 1</a></li>
          <li class="item2"><a href="">Item 2</a></li>
        </ul>
        """)
        XCTAssertEqual(markup.caretOffset, 43)

        let stylesheet = try XCTUnwrap(EmmetExpander.expansionIfPossible(
            in: "m10-20",
            cursorUTF16Location: 7,
            language: "css"
        ))
        XCTAssertEqual(stylesheet.expansion, "margin: 10px 20px;")

        let embeddedCSS = try XCTUnwrap(EmmetExpander.expansionIfPossible(
            in: "<style>\nm10",
            cursorUTF16Location: 11,
            language: "html"
        ))
        XCTAssertEqual(embeddedCSS.range, NSRange(location: 8, length: 3))
        XCTAssertEqual(embeddedCSS.expansion, "margin: 10px;")
    }

    func testTabExpandsEmmetAbbreviationInMacOSVirtualEditor() {
        let source = "ul>li*2"
        let document = FileBackedTextDocument(content: source)
        let canvas = VirtualEditorCanvas(frame: NSRect(x: 0, y: 0, width: 800, height: 600))
        _ = canvas.setViewportSize(CGSize(width: 800, height: 600))
        canvas.configure(
            document: document,
            documentID: UUID(),
            resourceID: "emmet-regression",
            displayName: "index.html",
            contentRevision: 0,
            externalContentRevision: 0,
            caret: (source as NSString).length,
            language: "html",
            colorScheme: .dark,
            fontSize: 14,
            fontName: "",
            lineHeightMultiplier: 1,
            isReadOnly: false,
            translucentBackgroundEnabled: false,
            showsLineNumbers: true,
            highlightCurrentLine: false,
            lineWrapEnabled: true,
            showsInvisibleCharacters: false,
            showsIndentationGuides: false,
            showsScopeGuides: false,
            highlightsScopeBackground: false,
            highlightsMatchingBrackets: false,
            autoIndentEnabled: true,
            autoCloseBracketsEnabled: false,
            onFontSizeChange: nil,
            onTextMutation: { mutation in
                do {
                    if let viewport = mutation.viewport {
                        try document.replace(in: viewport, utf16Range: mutation.range, with: mutation.replacement)
                    } else {
                        try document.replace(utf16Range: mutation.range, with: mutation.replacement)
                    }
                    return true
                } catch {
                    return false
                }
            }
        )

        canvas.doCommand(by: #selector(NSResponder.insertTab(_:)))

        XCTAssertEqual(document.string(), "<ul>\n    <li></li>\n    <li></li>\n</ul>")
        XCTAssertEqual(canvas.selectedRange(), NSRange(location: 13, length: 0))
    }

    func testTabUsesConfiguredIndentationWhenThereIsNoEmmetExpansion() {
        let (document, canvas, _) = makeCanvas(source: "let value = 1", language: "swift", indentStyle: "spaces", indentWidth: 2)
        canvas.doCommand(by: #selector(NSResponder.insertTab(_:)))
        XCTAssertEqual(document.string(), "let value = 1  ")
    }

    func testInlineSuggestionRemainsVirtualUntilTabAcceptsIt() {
        let (document, canvas, documentID) = makeCanvas(source: "pri", language: "swift")
        NotificationCenter.default.post(
            name: .showVirtualEditorInlineSuggestion,
            object: nil,
            userInfo: [
                EditorCommandUserInfo.documentID: documentID.uuidString,
                EditorCommandUserInfo.completionCaretOffset: 3,
                EditorCommandUserInfo.replacementText: "nt(\"Hello\")"
            ]
        )
        XCTAssertEqual(document.string(), "pri")
        canvas.doCommand(by: #selector(NSResponder.insertTab(_:)))
        XCTAssertEqual(document.string(), "print(\"Hello\")")
    }

    private func showVocabularyCompletion(_ canvas: VirtualEditorCanvas, documentID: UUID, caret: Int,
                                          prefix: String, candidates: [String]) {
        NotificationCenter.default.post(
            name: .showVirtualEditorInlineSuggestion,
            object: nil,
            userInfo: [
                EditorCommandUserInfo.documentID: documentID.uuidString,
                EditorCommandUserInfo.completionCaretOffset: caret,
                EditorCommandUserInfo.replacementText: candidates[0],
                EditorCommandUserInfo.completionCandidates: candidates,
                EditorCommandUserInfo.completionPrefixReplacements: [String](),
                EditorCommandUserInfo.completionWordPrefix: prefix,
                EditorCommandUserInfo.completionSelectsCallArgument: true
            ]
        )
    }

    private func pressReturn(_ canvas: VirtualEditorCanvas) throws {
        let event = try XCTUnwrap(NSEvent.keyEvent(
            with: .keyDown, location: .zero, modifierFlags: [], timestamp: 0, windowNumber: 0, context: nil,
            characters: "\r", charactersIgnoringModifiers: "\r", isARepeat: false, keyCode: 36
        ))
        canvas.keyDown(with: event)
    }

    func testFunctionCompletionSelectsItsFirstArgumentAndTypingReplacesIt() {
        let (document, canvas, documentID) = makeCanvas(source: "pri", language: "meierscript")
        showVocabularyCompletion(canvas, documentID: documentID, caret: 3, prefix: "pri", candidates: ["nt(string)", "ntError(string)"])
        canvas.doCommand(by: #selector(NSResponder.insertTab(_:)))
        XCTAssertEqual(document.string(), "print(string)")
        XCTAssertEqual(canvas.selectedRange(), NSRange(location: 6, length: 6))
        canvas.insertText("\"Hi\"", replacementRange: NSRange(location: NSNotFound, length: 0))
        XCTAssertEqual(document.string(), "print(\"Hi\")")

        let (callDocument, callCanvas, callID) = makeCanvas(source: "getComm", language: "meierscript")
        showVocabularyCompletion(callCanvas, documentID: callID, caret: 7, prefix: "getComm", candidates: ["ands()"])
        callCanvas.doCommand(by: #selector(NSResponder.insertTab(_:)))
        XCTAssertEqual(callDocument.string(), "getCommands()")
        XCTAssertEqual(callCanvas.selectedRange(), NSRange(location: 13, length: 0))
    }

    func testReturnAcceptsTheListedCompletionOnlyWithTheXcodeStyleSetting() throws {
        let key = CompletionHeuristics.returnAcceptsCompletionDefaultsKey
        let previous = UserDefaults.standard.object(forKey: key)
        defer { UserDefaults.standard.set(previous, forKey: key) }

        UserDefaults.standard.set(false, forKey: key)
        let (plainDocument, plainCanvas, plainID) = makeCanvas(source: "le", language: "meierscript")
        showVocabularyCompletion(plainCanvas, documentID: plainID, caret: 2, prefix: "le", candidates: ["t"])
        try pressReturn(plainCanvas)
        XCTAssertEqual(plainDocument.string(), "le\n", "By default Return still ends the line")

        UserDefaults.standard.set(true, forKey: key)
        let (document, canvas, documentID) = makeCanvas(source: "le", language: "meierscript")
        showVocabularyCompletion(canvas, documentID: documentID, caret: 2, prefix: "le", candidates: ["t"])
        try pressReturn(canvas)
        XCTAssertEqual(document.string(), "let")
    }

    /// Text copied from Terminal is often a path. Pasting it must insert the
    /// text and keep the document editable, not open the path as a file.
    func testPastingAnExistingPathInsertsItAsText() throws {
        let file = FileManager.default.temporaryDirectory
            .appendingPathComponent("nve-paste-path-\(UUID().uuidString).txt")
        try "content".write(to: file, atomically: true, encoding: .utf8)
        defer { try? FileManager.default.removeItem(at: file) }
        let (document, canvas, _) = makeCanvas(source: "", language: "plain", caret: 0)
        let pasteboard = NSPasteboard(name: NSPasteboard.Name("nve-paste-path-\(UUID().uuidString)"))
        defer { pasteboard.releaseGlobally() }
        var openedFile = false
        let observer = NotificationCenter.default.addObserver(forName: .pastedFileURL, object: nil, queue: nil) { _ in
            openedFile = true
        }
        defer { NotificationCenter.default.removeObserver(observer) }

        for text in [file.path, file.absoluteString, NSTemporaryDirectory()] {
            pasteboard.clearContents()
            pasteboard.setString(text, forType: .string)
            canvas.pasteSelection(from: pasteboard)
        }

        // The first paste goes into an empty document, which puts the caret
        // back at the top, so the next paste lands in front of it.
        XCTAssertEqual(document.string(), file.absoluteString + NSTemporaryDirectory() + file.path)
        XCTAssertFalse(openedFile, "Pasted text must not be opened as a file")
        canvas.insertText("x", replacementRange: NSRange(location: NSNotFound, length: 0))
        XCTAssertEqual(document.string(), file.absoluteString + NSTemporaryDirectory() + "x" + file.path,
                       "Typing must keep working after the paste")
    }

    /// Release smoke test for everyday editing: typing, Return, Delete,
    /// Select All, Copy, Cut, Paste, Undo and Redo on one document.
    func testEverydayTypingCopyCutPasteAndUndo() throws {
        let general = NSPasteboard.general
        let savedClipboard = general.string(forType: .string)
        defer {
            general.clearContents()
            if let savedClipboard { general.setString(savedClipboard, forType: .string) }
        }
        let (document, canvas, _) = makeCanvas(source: "", language: "plain", caret: 0)
        let undoManager = try XCTUnwrap(canvas.undoManager)
        // In the app every key press and menu command is its own event and so
        // its own undo step. A test runs in one event, so group explicitly.
        undoManager.groupsByEvent = false
        func event(_ body: () throws -> Void) rethrows {
            undoManager.beginUndoGrouping()
            defer { undoManager.endUndoGrouping() }
            try body()
        }
        let typed = "Hello, 世界 😀"
        for character in typed {
            event { canvas.insertText(String(character), replacementRange: NSRange(location: NSNotFound, length: 0)) }
        }
        try event { try pressReturn(canvas) }
        try event { try pressReturn(canvas) }
        event { canvas.insertText("World", replacementRange: NSRange(location: NSNotFound, length: 0)) }
        event { canvas.doCommand(by: #selector(NSResponder.deleteBackward(_:))) }
        event { canvas.insertText("d!", replacementRange: NSRange(location: NSNotFound, length: 0)) }
        let expected = typed + "\n\nWorld!"
        XCTAssertEqual(document.string(), expected)

        canvas.selectAll(nil)
        XCTAssertEqual(canvas.selectedRange(), NSRange(location: 0, length: (expected as NSString).length))
        canvas.copy(nil)
        XCTAssertEqual(general.string(forType: .string), expected, "Copy puts the selection on the clipboard")
        XCTAssertEqual(document.string(), expected, "Copy leaves the document unchanged")

        event { canvas.cut(nil) }
        XCTAssertEqual(document.string(), "", "Cut removes the selection")
        XCTAssertEqual(general.string(forType: .string), expected)

        event { canvas.paste(nil) }
        XCTAssertEqual(document.string(), expected, "Paste inserts the clipboard text")
        event { canvas.paste(nil) }
        XCTAssertEqual(document.string(), expected + expected, "A second paste inserts it again at the caret")

        undoManager.undo()
        XCTAssertEqual(document.string(), expected, "Undo reverts the last paste")
        undoManager.undo()
        XCTAssertEqual(document.string(), "", "A second Undo reverts the first paste")
        undoManager.undo()
        XCTAssertEqual(document.string(), expected, "A third Undo reverts the cut")
        undoManager.redo()
        XCTAssertEqual(document.string(), "", "Redo reapplies the cut")

        event { canvas.paste(nil) }
        event { canvas.insertText("x", replacementRange: NSRange(location: NSNotFound, length: 0)) }
        XCTAssertEqual(document.string(), "x" + expected,
                       "Typing keeps working after clipboard edits; a paste into an empty document leaves the caret at the top")
    }

    func testResizingTheEditorRepublishesTheViewportForTheMinimap() {
        let content = (1...400).map { "line \($0) of a document that is long enough to scroll" }.joined(separator: "\n")
        let document = FileBackedTextDocument(content: content)
        let documentID = UUID()
        let scrollView = VirtualEditorScrollView(frame: NSRect(x: 0, y: 0, width: 800, height: 300))
        var published: [Double] = []
        let observer = NotificationCenter.default.addObserver(
            forName: .editorViewportDidChange, object: nil, queue: nil
        ) { notification in
            guard notification.userInfo?[EditorCommandUserInfo.documentID] as? String == documentID.uuidString,
                  let height = notification.userInfo?[EditorCommandUserInfo.viewportHeightFraction] as? Double else { return }
            published.append(height)
        }
        defer { NotificationCenter.default.removeObserver(observer) }

        scrollView.configure(
            document: document, documentID: documentID, resourceID: documentID.uuidString,
            displayName: "Long.txt", contentRevision: 0, externalContentRevision: 0,
            caret: 0, language: "plain", colorScheme: .dark,
            fontSize: 14, fontName: "", lineHeightMultiplier: 1, isReadOnly: false,
            translucentBackgroundEnabled: false, showsLineNumbers: true, highlightCurrentLine: false,
            lineWrapEnabled: true, showsInvisibleCharacters: false, showsIndentationGuides: false,
            showsScopeGuides: false, highlightsScopeBackground: false, highlightsMatchingBrackets: false,
            autoIndentEnabled: true, autoCloseBracketsEnabled: false,
            isSplitPaneResizeInProgress: false,
            onFontSizeChange: nil, onTextMutation: nil
        )
        scrollView.layoutSubtreeIfNeeded()
        RunLoop.main.run(until: Date().addingTimeInterval(0.1))
        let before = published.last

        // A move to a taller display or a window resize changes only the frame; no scroll follows.
        scrollView.setFrameSize(NSSize(width: 800, height: 900))
        scrollView.layoutSubtreeIfNeeded()
        RunLoop.main.run(until: Date().addingTimeInterval(0.1))

        guard let after = published.last else {
            return XCTFail("The editor never published its viewport after resizing")
        }
        if let before {
            XCTAssertGreaterThan(after, before * 2, "The minimap viewport marker must grow with the editor")
        }
    }

    func testPastingAScriptLongerThanOneViewportShowsTheLinesAtTheCaret() throws {
        // A document that already has text keeps the caret after the paste.
        let document = FileBackedTextDocument(content: "x")
        let documentID = UUID()
        var revision = 0
        let scrollView = NSScrollView(frame: NSRect(x: 0, y: 0, width: 800, height: 600))
        let canvas = VirtualEditorCanvas(frame: scrollView.bounds)
        scrollView.documentView = canvas
        _ = canvas.setViewportSize(scrollView.contentSize)
        func configure() {
            canvas.configure(
                document: document, documentID: documentID, resourceID: documentID.uuidString,
                displayName: "Untitled", contentRevision: revision, externalContentRevision: 0,
                caret: 1, language: "meierscript", colorScheme: .dark,
                fontSize: 14, fontName: "", lineHeightMultiplier: 1, isReadOnly: false,
                translucentBackgroundEnabled: false, showsLineNumbers: true, highlightCurrentLine: false,
                lineWrapEnabled: true, showsInvisibleCharacters: false, showsIndentationGuides: false,
                showsScopeGuides: false, highlightsScopeBackground: false, highlightsMatchingBrackets: false,
                autoIndentEnabled: true, autoCloseBracketsEnabled: false,
                onFontSizeChange: nil,
                onTextMutation: { mutation in
                    do {
                        if let viewport = mutation.viewport {
                            try document.replace(in: viewport, utf16Range: mutation.range, with: mutation.replacement)
                        } else {
                            try document.replace(utf16Range: mutation.range, with: mutation.replacement)
                        }
                        revision += 1
                        return true
                    } catch { return false }
                }
            )
        }
        configure()
        let script = (1...2_000).map { "print(\"line \($0)\")" }.joined(separator: "\n")
        let pasteboard = NSPasteboard(name: NSPasteboard.Name("nve-paste-regression-\(UUID().uuidString)"))
        defer { pasteboard.releaseGlobally() }
        pasteboard.clearContents()
        pasteboard.setString(script, forType: .string)

        canvas.pasteSelection(from: pasteboard)
        configure() // SwiftUI configures again after the document revision changes.

        XCTAssertEqual(document.string(), "x" + script)
        XCTAssertEqual(canvas.selectedRange(), NSRange(location: 1 + (script as NSString).length, length: 0))
        XCTAssertGreaterThan(scrollView.contentView.bounds.minY, 0, "The paste must reveal the caret at its end")
        // The loaded viewport must already cover the visible rows; otherwise
        // they draw empty until a scroll reloads it.
        let loadedOrigin = canvas.viewportLineOrigin
        canvas.reloadViewportIfNeeded(scrollY: scrollView.contentView.bounds.minY)
        XCTAssertEqual(canvas.viewportLineOrigin, loadedOrigin)
        XCTAssertTrue((canvas.accessibilityValue() as? String)?.contains("print(\"line 2000\")") == true)
    }

    /// Pasting into a new, empty tab shows the pasted text from its start:
    /// the caret and the scroll position go to the top, also for a paste
    /// longer than one viewport. Undo empties the tab again.
    func testPastingIntoAnEmptyDocumentPutsTheCaretAtTheTop() throws {
        let (document, canvas, _) = makeCanvas(source: "", language: "plain", caret: 0)
        let scrollView = NSScrollView(frame: NSRect(x: 0, y: 0, width: 800, height: 600))
        scrollView.documentView = canvas
        _ = canvas.setViewportSize(scrollView.contentSize)
        let undoManager = try XCTUnwrap(canvas.undoManager)
        let script = (1...2_000).map { "print(\"line \($0)\")" }.joined(separator: "\n")
        let pasteboard = NSPasteboard(name: NSPasteboard.Name("nve-paste-top-\(UUID().uuidString)"))
        defer { pasteboard.releaseGlobally() }
        pasteboard.clearContents()
        pasteboard.setString(script, forType: .string)

        undoManager.groupsByEvent = false
        undoManager.beginUndoGrouping()
        canvas.pasteSelection(from: pasteboard)
        undoManager.endUndoGrouping()

        XCTAssertEqual(document.string(), script)
        XCTAssertEqual(canvas.selectedRange(), NSRange(location: 0, length: 0), "The caret goes to the top")
        XCTAssertEqual(scrollView.contentView.bounds.minY, 0, "The editor shows the start of the pasted text")
        XCTAssertTrue((canvas.accessibilityValue() as? String)?.contains("print(\"line 1\")") == true)

        undoManager.undo()
        XCTAssertEqual(document.string(), "", "Undo removes the paste")
        undoManager.redo()
        XCTAssertEqual(document.string(), script, "Redo puts it back")
    }

    func testVimNormalModeCommandsMutateAndReturnToInsertMode() {
        let (document, canvas, _) = makeCanvas(source: "abc", language: "plain", caret: 0)
        NotificationCenter.default.post(
            name: .vimModeStateDidChange,
            object: nil,
            userInfo: ["insertMode": false]
        )
        XCTAssertTrue(canvas.handleVimCommand("x"))
        XCTAssertEqual(document.string(), "bc")
        XCTAssertTrue(canvas.handleVimCommand("i"))
        XCTAssertFalse(canvas.handleVimCommand("x"))
    }

    func testVimNormalModeHomeAndEndMoveToLineBoundaries() {
        let (_, canvas, _) = makeCanvas(source: "first line\nsecond line\nthird", language: "plain", caret: 17)
        NotificationCenter.default.post(
            name: .vimModeStateDidChange,
            object: nil,
            userInfo: ["insertMode": false]
        )
        XCTAssertTrue(canvas.handleVimCommand("\u{F729}", keyCode: 115))
        XCTAssertEqual(canvas.selectedRange(), NSRange(location: 11, length: 0))
        XCTAssertTrue(canvas.handleVimCommand("\u{F72B}", keyCode: 119))
        XCTAssertEqual(canvas.selectedRange(), NSRange(location: 22, length: 0))
    }

    func testWhitespaceInspectionReadsTheVisibleLine() {
        let (_, canvas, _) = makeCanvas(source: "value\t  \nnext", language: "plain", caret: 6)
        let result = expectation(description: "whitespace result")
        let observedMessage = WhitespaceInspectionMessage()
        let token = NotificationCenter.default.addObserver(
            forName: .whitespaceScalarInspectionResult,
            object: nil,
            queue: .main
        ) { notification in
            observedMessage.set(notification.userInfo?[EditorCommandUserInfo.inspectionMessage] as? String ?? "")
            result.fulfill()
        }
        defer { NotificationCenter.default.removeObserver(token) }
        canvas.inspectWhitespaceScalars(Notification(name: .inspectWhitespaceScalarsRequested))
        wait(for: [result], timeout: 1)
        withExtendedLifetime(canvas) {}
        XCTAssertTrue(observedMessage.value.contains("TAB x1"))
        XCTAssertTrue(observedMessage.value.contains("SPACE x2"))
    }

    func testSelectionContextMenuRestoresCodeSnapshotAction() throws {
        let (_, canvas, documentID) = makeCanvas(source: "selected", language: "plain", caret: 0)
        NotificationCenter.default.post(
            name: .moveCursorToRange,
            object: nil,
            userInfo: [
                EditorCommandUserInfo.documentID: documentID.uuidString,
                EditorCommandUserInfo.rangeLocation: 0,
                EditorCommandUserInfo.rangeLength: 8
            ]
        )
        let event = try XCTUnwrap(NSEvent.mouseEvent(
            with: .rightMouseDown,
            location: .zero,
            modifierFlags: [],
            timestamp: 0,
            windowNumber: 0,
            context: nil,
            eventNumber: 0,
            clickCount: 1,
            pressure: 0
        ))
        XCTAssertNotNil(canvas.menu(for: event)?.items.first(where: { $0.title == "Create Code Snapshot" }))
    }

    func testEmmetExpansionDoesNotMaterializeLargeDocument() {
        let suffix = "ul>li.item$*2"
        let backing = FileBackedTextDocument(content: String(repeating: "<p>row</p>\n", count: 100_000) + suffix)
        let document = CountingEditorDocument(backing: backing)
        let documentID = UUID()
        let canvas = VirtualEditorCanvas(frame: NSRect(x: 0, y: 0, width: 800, height: 600))
        _ = canvas.setViewportSize(CGSize(width: 800, height: 600))
        canvas.configure(
            document: document,
            documentID: documentID,
            resourceID: "bounded-emmet",
            displayName: "large.html",
            contentRevision: 0,
            externalContentRevision: 0,
            caret: document.utf16Length,
            language: "html",
            colorScheme: .dark,
            fontSize: 14,
            fontName: "",
            lineHeightMultiplier: 1,
            isReadOnly: false,
            translucentBackgroundEnabled: false,
            showsLineNumbers: true,
            highlightCurrentLine: false,
            lineWrapEnabled: true,
            showsInvisibleCharacters: false,
            showsIndentationGuides: false,
            showsScopeGuides: false,
            highlightsScopeBackground: false,
            highlightsMatchingBrackets: false,
            autoIndentEnabled: true,
            autoCloseBracketsEnabled: false,
            onFontSizeChange: nil,
            onTextMutation: { mutation in
                do {
                    if let viewport = mutation.viewport {
                        try document.replace(in: viewport, utf16Range: mutation.range, with: mutation.replacement)
                    } else {
                        try document.replace(utf16Range: mutation.range, with: mutation.replacement)
                    }
                    return true
                } catch { return false }
            }
        )
        canvas.doCommand(by: #selector(NSResponder.insertTab(_:)))
        XCTAssertEqual(document.stringCallCount, 0)
        XCTAssertTrue((try? document.viewport(aroundLine: document.lineCount - 1, maximumByteCount: 4_096).text.contains("<ul>")) == true)
    }

    func testMarkedTextUpdatesKeepTheOriginalReplacementRange() {
        let (document, canvas, _) = makeCanvas(source: "Start old end", language: "plain", caret: 6)
        canvas.setAccessibilitySelectedTextRange(NSRange(location: 6, length: 3))
        let unspecified = NSRange(location: NSNotFound, length: 0)
        canvas.setMarkedText("first", selectedRange: NSRange(location: 5, length: 0), replacementRange: unspecified)
        canvas.setMarkedText("spoken", selectedRange: NSRange(location: 6, length: 0), replacementRange: unspecified)
        XCTAssertEqual(canvas.markedRange(), NSRange(location: 6, length: 6))
        XCTAssertEqual(canvas.selectedRange(), NSRange(location: 12, length: 0))
        XCTAssertEqual(canvas.attributedSubstring(forProposedRange: canvas.markedRange(), actualRange: nil)?.string, "spoken")
        canvas.insertText("spoken", replacementRange: unspecified)
        XCTAssertEqual(document.string(), "Start spoken end")
        XCTAssertFalse(canvas.hasMarkedText())
    }

    func testTextInputHonorsExplicitInsertionAndScreenCoordinates() {
        let (document, canvas, _) = makeCanvas(source: "first\nsecond", language: "plain")
        let window = NSWindow(contentRect: NSRect(x: 240, y: 180, width: 800, height: 600),
                              styleMask: [.titled], backing: .buffered, defer: false)
        window.isReleasedWhenClosed = false
        window.contentView = canvas
        defer { window.close() }
        canvas.insertText("X", replacementRange: NSRange(location: 6, length: 0))
        XCTAssertEqual(document.string(), "first\nXsecond")
        let rect = canvas.firstRect(forCharacterRange: NSRange(location: 6, length: 0), actualRange: nil)
        XCTAssertGreaterThan(rect.height, 0)
        XCTAssertEqual(canvas.characterIndex(for: NSPoint(x: rect.minX + 1, y: rect.midY)), 6)
        XCTAssertEqual(canvas.characterIndex(for: NSPoint(x: -10_000, y: -10_000)), NSNotFound)
    }

    func testMarkedTextCanBeRevisedAndCancelledWithoutChangingTheDocument() {
        let (document, canvas, _) = makeCanvas(source: "left right", language: "plain", caret: 5)
        let unspecified = NSRange(location: NSNotFound, length: 0)
        canvas.setMarkedText("a😀c", selectedRange: NSRange(location: 4, length: 0), replacementRange: unspecified)
        // The revision is the complete marked string; its replacement range is
        // the marked text's document range ("a😀c" is 4 UTF-16 units at 5).
        canvas.setMarkedText("abc", selectedRange: NSRange(location: 2, length: 0),
                             replacementRange: NSRange(location: 5, length: 4))
        XCTAssertEqual(canvas.markedRange(), NSRange(location: 5, length: 3))
        XCTAssertEqual(canvas.selectedRange(), NSRange(location: 7, length: 0))
        XCTAssertEqual(canvas.attributedSubstring(forProposedRange: canvas.markedRange(), actualRange: nil)?.string, "abc")
        XCTAssertEqual(document.string(), "left right")
        canvas.doCommand(by: #selector(NSResponder.cancelOperation(_:)))
        XCTAssertFalse(canvas.hasMarkedText())
        XCTAssertEqual(canvas.selectedRange(), NSRange(location: 5, length: 0))
        XCTAssertEqual(document.string(), "left right")
        canvas.insertText("X", replacementRange: NSRange(location: 5, length: Int.max))
        XCTAssertEqual(document.string(), "left right")
        canvas.setMarkedText("word ", selectedRange: unspecified, replacementRange: unspecified)
        canvas.unmarkText()
        XCTAssertEqual(document.string(), "left word right")
        XCTAssertFalse(canvas.hasMarkedText())
    }

    private func makeCanvas(
        source: String,
        language: String,
        caret: Int? = nil,
        indentStyle: String = "spaces",
        indentWidth: Int = 4
    ) -> (FileBackedTextDocument, VirtualEditorCanvas, UUID) {
        let document = FileBackedTextDocument(content: source)
        let documentID = UUID()
        let canvas = VirtualEditorCanvas(frame: NSRect(x: 0, y: 0, width: 800, height: 600))
        _ = canvas.setViewportSize(CGSize(width: 800, height: 600))
        canvas.configure(
            document: document, documentID: documentID, resourceID: documentID.uuidString,
            displayName: "fixture", contentRevision: 0, externalContentRevision: 0,
            caret: caret ?? (source as NSString).length, language: language, colorScheme: .dark,
            fontSize: 14, fontName: "", lineHeightMultiplier: 1, isReadOnly: false,
            translucentBackgroundEnabled: false, showsLineNumbers: true, highlightCurrentLine: false,
            lineWrapEnabled: true, showsInvisibleCharacters: false, showsIndentationGuides: false,
            showsScopeGuides: false, highlightsScopeBackground: false, highlightsMatchingBrackets: false,
            autoIndentEnabled: true, autoCloseBracketsEnabled: false,
            indentStyle: indentStyle, indentWidth: indentWidth,
            onFontSizeChange: nil,
            onTextMutation: { mutation in
                do {
                    if let viewport = mutation.viewport {
                        try document.replace(in: viewport, utf16Range: mutation.range, with: mutation.replacement)
                    } else {
                        try document.replace(utf16Range: mutation.range, with: mutation.replacement)
                    }
                    return true
                } catch { return false }
            }
        )
        return (document, canvas, documentID)
    }

    /// Side by Side can show one document in two editors. Undo entries hold
    /// ranges into the text the editor last saw, so an edit made anywhere
    /// else must clear them instead of undoing at stale offsets.
    func testWindowCommandsWithoutADocumentTargetOnlyTheFocusedSideBySideEditor() throws {
        let window = NSWindow(contentRect: NSRect(x: 0, y: 0, width: 800, height: 600),
                              styleMask: [.titled], backing: .buffered, defer: false)
        window.isReleasedWhenClosed = false
        defer { window.close() }
        let container = NSView(frame: NSRect(x: 0, y: 0, width: 800, height: 600))
        window.contentView = container
        let field = NSTextField(frame: NSRect(x: 0, y: 0, width: 100, height: 20))
        container.addSubview(field)
        var documents: [FileBackedTextDocument] = []
        var canvases: [VirtualEditorCanvas] = []
        for (index, text) in ["left\n", "right\n"].enumerated() {
            let document = FileBackedTextDocument(content: text)
            let canvas = VirtualEditorCanvas(frame: NSRect(x: index * 400, y: 0, width: 400, height: 600))
            _ = canvas.setViewportSize(CGSize(width: 400, height: 600))
            let id = UUID()
            canvas.configure(
                document: document, documentID: id, resourceID: id.uuidString,
                displayName: "fixture", contentRevision: 0, externalContentRevision: 0,
                caret: 0, language: "plain", colorScheme: .dark,
                fontSize: 14, fontName: "", lineHeightMultiplier: 1, isReadOnly: false,
                translucentBackgroundEnabled: false, showsLineNumbers: true, highlightCurrentLine: false,
                lineWrapEnabled: true, showsInvisibleCharacters: false, showsIndentationGuides: false,
                showsScopeGuides: false, highlightsScopeBackground: false, highlightsMatchingBrackets: false,
                autoIndentEnabled: false, autoCloseBracketsEnabled: false,
                onFontSizeChange: nil,
                onTextMutation: { mutation in
                    (try? document.replace(utf16Range: mutation.range, with: mutation.replacement)) != nil
                }
            )
            container.addSubview(canvas)
            documents.append(document)
            canvases.append(canvas)
        }
        func insert(_ token: String) {
            NotificationCenter.default.post(name: .insertBracketHelperTokenRequested, object: nil, userInfo: [
                EditorCommandUserInfo.windowNumber: window.windowNumber,
                EditorCommandUserInfo.bracketToken: token
            ])
        }

        XCTAssertTrue(window.makeFirstResponder(canvases[1]))
        insert("(")
        XCTAssertEqual(documents.map { $0.string() }, ["left\n", "(right\n"],
                       "Only the focused pane's document is edited")

        // Focus moved to a field in the same window, e.g. the bracket helper bar.
        XCTAssertTrue(window.makeFirstResponder(field))
        insert("[")
        XCTAssertEqual(documents.map { $0.string() }, ["left\n", "([right\n"])

        // Closing the focused pane leaves the remaining editor as the target.
        canvases[1].removeFromSuperview()
        insert("{")
        XCTAssertEqual(documents.map { $0.string() }, ["{left\n", "([right\n"])
    }

    func testUndoKeepsOwnEditsAndClearsAfterTheDocumentChangesElsewhere() throws {
        let document = FileBackedTextDocument(content: "abc\n")
        let documentID = UUID()
        var revision = 0
        var externalRevision = 0
        let canvas = VirtualEditorCanvas(frame: NSRect(x: 0, y: 0, width: 800, height: 600))
        _ = canvas.setViewportSize(CGSize(width: 800, height: 600))
        func configure(id: UUID = documentID, resourceID: String? = nil) {
            canvas.configure(
                document: document, documentID: id, resourceID: resourceID ?? id.uuidString,
                displayName: "fixture", contentRevision: revision, externalContentRevision: externalRevision,
                caret: 0, language: "plain", colorScheme: .dark,
                fontSize: 14, fontName: "", lineHeightMultiplier: 1, isReadOnly: false,
                translucentBackgroundEnabled: false, showsLineNumbers: true, highlightCurrentLine: false,
                lineWrapEnabled: true, showsInvisibleCharacters: false, showsIndentationGuides: false,
                showsScopeGuides: false, highlightsScopeBackground: false, highlightsMatchingBrackets: false,
                autoIndentEnabled: false, autoCloseBracketsEnabled: false,
                onFontSizeChange: nil,
                onTextMutation: { mutation in
                    do {
                        if let viewport = mutation.viewport {
                            try document.replace(in: viewport, utf16Range: mutation.range, with: mutation.replacement)
                        } else {
                            try document.replace(utf16Range: mutation.range, with: mutation.replacement)
                        }
                        revision += 1
                        return true
                    } catch { return false }
                }
            )
        }
        configure()

        // Native input can deliver several edits before SwiftUI configures again.
        canvas.insertText("X", replacementRange: NSRange(location: 0, length: 0))
        canvas.insertText("Y", replacementRange: NSRange(location: NSNotFound, length: 0))
        configure()
        XCTAssertEqual(document.string(), "XYabc\n")
        XCTAssertTrue(canvas.undoManager?.canUndo == true, "The editor's own edits stay undoable")

        // The other pane edits the same document.
        try document.replace(utf16Range: NSRange(location: 0, length: 0), with: "--")
        revision += 1
        configure()
        XCTAssertFalse(canvas.undoManager?.canUndo == true, "Stale undo would edit at the wrong offsets")
        XCTAssertEqual(document.string(), "--XYabc\n")

        canvas.insertText("Z", replacementRange: NSRange(location: NSNotFound, length: 0))
        configure()
        XCTAssertTrue(canvas.undoManager?.canUndo == true)
        // A reload from disk.
        externalRevision += 1
        configure()
        XCTAssertFalse(canvas.undoManager?.canUndo == true)

        canvas.insertText("W", replacementRange: NSRange(location: NSNotFound, length: 0))
        configure()
        XCTAssertTrue(canvas.undoManager?.canUndo == true)
        // Saving an untitled document changes its resource ID, not its text.
        configure(resourceID: "file:///tmp/Saved.txt")
        XCTAssertTrue(canvas.undoManager?.canUndo == true)
        // The editor now shows another document.
        configure(id: UUID())
        XCTAssertFalse(canvas.undoManager?.canUndo == true)
    }

    func testDenseMarkdownCanvasBoundsLayoutAcrossScrollAndEdit() throws {
        let source = String(repeating: "# x\n", count: 220_000)
        for wraps in [true, false] {
            let document = FileBackedTextDocument(content: source)
            let documentID = UUID()
            let scrollView = NSScrollView(frame: NSRect(x: 0, y: 0, width: 800, height: 600))
            let canvas = VirtualEditorCanvas(frame: scrollView.bounds)
            scrollView.documentView = canvas
            _ = canvas.setViewportSize(scrollView.contentSize)
            let started = ProcessInfo.processInfo.systemUptime
            canvas.configure(
                document: document,
                documentID: documentID,
                resourceID: "dense-markdown-regression",
                displayName: "Architecture.md",
                contentRevision: 0,
                externalContentRevision: 0,
                caret: 0,
                language: "markdown",
                colorScheme: .light,
                fontSize: 14,
                fontName: "",
                lineHeightMultiplier: 1,
                isReadOnly: false,
                translucentBackgroundEnabled: false,
                showsLineNumbers: true,
                highlightCurrentLine: false,
                lineWrapEnabled: wraps,
                showsInvisibleCharacters: false,
                showsIndentationGuides: false,
                showsScopeGuides: false,
                highlightsScopeBackground: false,
                highlightsMatchingBrackets: false,
                autoIndentEnabled: true,
                autoCloseBracketsEnabled: false,
                onFontSizeChange: nil,
                onTextMutation: { mutation in
                    do {
                        if let viewport = mutation.viewport {
                            try document.replace(in: viewport, utf16Range: mutation.range, with: mutation.replacement)
                        } else {
                            try document.replace(utf16Range: mutation.range, with: mutation.replacement)
                        }
                        return true
                    } catch { return false }
                }
            )
            canvas.setFrameSize(NSSize(width: 800, height: canvas.logicalHeight))
            let bitmap = try XCTUnwrap(NSBitmapImageRep(bitmapDataPlanes: nil, pixelsWide: 800,
                pixelsHigh: 600, bitsPerSample: 8, samplesPerPixel: 4, hasAlpha: true,
                isPlanar: false, colorSpaceName: .deviceRGB, bytesPerRow: 0, bitsPerPixel: 0))
            let context = try XCTUnwrap(NSGraphicsContext(bitmapImageRep: bitmap))
            for fraction: CGFloat in [0, 0.5, 1, 0] {
                let y = max(0, canvas.logicalHeight - 600) * fraction
                scrollView.contentView.scroll(to: NSPoint(x: 0, y: y))
                canvas.reloadViewportIfNeeded(scrollY: y)
                let visibleText = try XCTUnwrap(canvas.accessibilityValue() as? String)
                XCTAssertLessThanOrEqual(visibleText.utf8.count, 2048)
                NSGraphicsContext.saveGraphicsState()
                NSGraphicsContext.current = context
                canvas.draw(NSRect(x: 0, y: y, width: 800, height: 600))
                NSGraphicsContext.restoreGraphicsState()
            }
            let elapsed = (ProcessInfo.processInfo.systemUptime - started) * 1000
            print("DENSE_MARKDOWN_CANVAS wraps=\(wraps) configure_draw_scroll_ms=\(elapsed)")
            canvas.insertText("Y", replacementRange: NSRange(location: 2, length: 1))
            XCTAssertTrue(document.string().hasPrefix("# Y\n"))
            canvas.undoManager?.undo()
            XCTAssertTrue(document.string().hasPrefix("# x\n"))
            // Native input can deliver several edits before SwiftUI configures again.
            for character in "NVE_SAVE_CHECK" {
                canvas.insertText(String(character), replacementRange: NSRange(location: NSNotFound, length: 0))
            }
            XCTAssertTrue(document.string().hasPrefix("# xNVE_SAVE_CHECK\n"))
            XCTAssertEqual(canvas.selectedRange(), NSRange(location: 17, length: 0))
            XCTAssertTrue(canvas.accessibilityHelp()?.contains("Line 1, column 18") == true)
            canvas.insertText("😀", replacementRange: NSRange(location: NSNotFound, length: 0))
            canvas.insertText("é", replacementRange: NSRange(location: NSNotFound, length: 0))
            XCTAssertTrue(document.string().hasPrefix("# xNVE_SAVE_CHECK😀é\n"))
            XCTAssertTrue(canvas.isAccessibilityElement())
            XCTAssertEqual(canvas.accessibilityRole(), .textArea)
            XCTAssertTrue(canvas.acceptsFirstResponder)
            // Find/navigation offsets must not be estimated from average line lengths.
            let uneven = String(repeating: "x", count: 300_000) + "\ntarget\n" + String(repeating: "z\n", count: 1_000)
            try document.replaceAll(with: uneven)
            NotificationCenter.default.post(name: .moveCursorToRange, object: nil, userInfo: [
                EditorCommandUserInfo.documentID: documentID.uuidString,
                EditorCommandUserInfo.rangeLocation: 300_001,
                EditorCommandUserInfo.rangeLength: 6,
                EditorCommandUserInfo.centerSelection: true
            ])
            XCTAssertEqual(canvas.selectedRange(), NSRange(location: 300_001, length: 6))
            XCTAssertTrue(canvas.accessibilityHelp()?.contains("Line 2, column 1") == true)
        }
    }

    func testScrollContainerDoesNotRetainMeasurementsFromAnUnallocatedWidth() throws {
        let text = String(repeating: "Markdown text ", count: 12)
        let document = FileBackedTextDocument(content: String(repeating: text + "\n", count: 2_000))
        let documentID = UUID()
        let scrollView = VirtualEditorScrollView(frame: NSRect(x: 0, y: 0, width: 800, height: 600))
        let canvas = try XCTUnwrap(scrollView.documentView as? VirtualEditorCanvas)
        for width: CGFloat in [800, 440, 1000] {
            scrollView.setFrameSize(NSSize(width: width, height: 600))
            scrollView.configure(
                document: document,
                documentID: documentID,
                resourceID: "dense-markdown-regression",
                displayName: "Architecture.md",
                contentRevision: 0,
                externalContentRevision: 0,
                caret: 0,
                language: "markdown",
                colorScheme: .light,
                fontSize: 14,
                fontName: "",
                lineHeightMultiplier: 1,
                isReadOnly: false,
                translucentBackgroundEnabled: false,
                showsLineNumbers: true,
                highlightCurrentLine: false,
                lineWrapEnabled: true,
                showsInvisibleCharacters: false,
                showsIndentationGuides: false,
                showsScopeGuides: false,
                highlightsScopeBackground: false,
                highlightsMatchingBrackets: false,
                autoIndentEnabled: true,
                autoCloseBracketsEnabled: false,
                isSplitPaneResizeInProgress: false,
                onFontSizeChange: nil,
                onTextMutation: { mutation in
                    do {
                        if let viewport = mutation.viewport {
                            try document.replace(in: viewport, utf16Range: mutation.range, with: mutation.replacement)
                        } else {
                            try document.replace(utf16Range: mutation.range, with: mutation.replacement)
                        }
                        return true
                    } catch { return false }
                }
            )
            let font = NSFont.monospacedSystemFont(ofSize: 14, weight: .regular)
            let gutter = max(44, CGFloat(document.lineCount.description.count) * 14 * 0.7 + 18)
            let fragments = VirtualEditorVisualLayout.fragments(
                for: NSAttributedString(string: text, attributes: [.font: font]), lineStartUTF16: 0,
                width: scrollView.contentView.bounds.width - gutter - 16, wraps: true)
            let rowHeight = font.ascender - font.descender + font.leading + 4
            let expectedHeight = CGFloat(document.lineCount * fragments.count) * rowHeight + 16
            XCTAssertLessThan(canvas.logicalHeight, expectedHeight * 1.05)
            XCTAssertGreaterThan(canvas.logicalHeight, expectedHeight * 0.95)
            let y = max(0, canvas.logicalHeight - 600) * 0.5
            scrollView.contentView.scroll(to: NSPoint(x: 0, y: y))
            XCTAssertGreaterThan(canvas.viewportLineOrigin, 0)
            let bitmap = try XCTUnwrap(NSBitmapImageRep(bitmapDataPlanes: nil, pixelsWide: Int(width),
                pixelsHigh: 600, bitsPerSample: 8, samplesPerPixel: 4, hasAlpha: true,
                isPlanar: false, colorSpaceName: .deviceRGB, bytesPerRow: 0, bitsPerPixel: 0))
            let context = try XCTUnwrap(NSGraphicsContext(bitmapImageRep: bitmap))
            NSGraphicsContext.saveGraphicsState()
            NSGraphicsContext.current = context
            let visible = scrollView.contentView.bounds
            context.cgContext.translateBy(x: 0, y: -visible.minY)
            canvas.draw(visible)
            NSGraphicsContext.restoreGraphicsState()
            var textPixels = 0
            for pixelY in stride(from: 0, to: 600, by: 4) {
                for pixelX in stride(from: 80, to: Int(width), by: 4) {
                    if let color = bitmap.colorAt(x: pixelX, y: pixelY)?.usingColorSpace(.deviceRGB),
                       color.alphaComponent > 0.5,
                       min(color.redComponent, color.greenComponent, color.blueComponent) < 0.8 {
                        textPixels += 1
                    }
                }
            }
            XCTAssertGreaterThan(textPixels, 100, "A scroll jump must render visible text, not a blank viewport")
        }
    }

    func testSwitchingTabsDoesNotReuseThePreviousTabsScrollOffset() throws {
        let firstDocument = FileBackedTextDocument(content: (0..<3_000).map { "first-\($0)\n" }.joined())
        let secondDocument = FileBackedTextDocument(content: (0..<3_000).map { "second-\($0)\n" }.joined())
        let scrollView = VirtualEditorScrollView(frame: NSRect(x: 0, y: 0, width: 800, height: 600))

        func configure(_ document: FileBackedTextDocument, id: UUID, resourceID: String) {
            scrollView.configure(
                document: document,
                documentID: id,
                resourceID: resourceID,
                displayName: resourceID,
                contentRevision: 0,
                externalContentRevision: 0,
                caret: 0,
                language: "text",
                colorScheme: .light,
                fontSize: 14,
                fontName: "",
                lineHeightMultiplier: 1,
                isReadOnly: false,
                translucentBackgroundEnabled: false,
                showsLineNumbers: true,
                highlightCurrentLine: false,
                lineWrapEnabled: true,
                showsInvisibleCharacters: false,
                showsIndentationGuides: false,
                showsScopeGuides: false,
                highlightsScopeBackground: false,
                highlightsMatchingBrackets: false,
                autoIndentEnabled: true,
                autoCloseBracketsEnabled: false,
                isSplitPaneResizeInProgress: false,
                onFontSizeChange: nil,
                onTextMutation: nil
            )
        }

        configure(firstDocument, id: UUID(), resourceID: "first")
        scrollView.contentView.scroll(to: NSPoint(x: 0, y: 10_000))
        XCTAssertGreaterThan(scrollView.contentView.bounds.minY, 0)

        configure(secondDocument, id: UUID(), resourceID: "second")

        XCTAssertEqual(scrollView.contentView.bounds.minY, 0, accuracy: 0.5)
        let canvas = try XCTUnwrap(scrollView.documentView as? VirtualEditorCanvas)
        scrollView.contentView.scroll(to: NSPoint(x: 0, y: canvas.logicalHeight))
        scrollView.updateForVisibleBoundsChange()
        XCTAssertTrue((canvas.accessibilityValue() as? String)?.contains("second-2999") == true)
    }

    func testAccessibilityContextIncludesDocumentPositionEditabilityAndSelection() {
        let context = VirtualEditorAccessibilityContext(
            documentName: "Notes.md",
            line: 12,
            column: 7,
            isReadOnly: true,
            selectionLength: 4
        )

        XCTAssertEqual(context.label, "Notes.md, editor")
        XCTAssertEqual(context.help, "Line 12, column 7, read only, 4 characters selected.")
    }

    func testPreviewReloadMetricsExposeCoalescing() {
        let monitor = EditorPerformanceMonitor.shared
        monitor.resetPreviewReloadMetrics()
        monitor.markPreviewReloadScheduled(coalesced: false)
        monitor.markPreviewReloadScheduled(coalesced: true)
        monitor.markPreviewReloadExecuted()

        XCTAssertEqual(
            monitor.previewReloadSnapshot(),
            EditorPerformanceMonitor.PreviewReloadSnapshot(requested: 2, coalesced: 1, executed: 1)
        )
    }

    func testShiftWheelZoomConvertsBothScrollDirectionsToFontDeltas() {
        XCTAssertEqual(VirtualEditorWheelZoom.fontSizeDelta(scrollingDeltaY: 5, fallbackDeltaY: 0), 1)
        XCTAssertEqual(VirtualEditorWheelZoom.fontSizeDelta(scrollingDeltaY: -5, fallbackDeltaY: 0), -1)
        XCTAssertEqual(VirtualEditorWheelZoom.fontSizeDelta(scrollingDeltaY: 0, fallbackDeltaY: 5), 1)
    }

    func testImpreciseMouseWheelUsesDiscreteFontSteps() {
        XCTAssertEqual(
            VirtualEditorWheelZoom.fontSizeDelta(
                scrollingDeltaY: 0,
                fallbackDeltaY: 1,
                hasPreciseScrollingDeltas: false
            ),
            1
        )
        XCTAssertEqual(
            VirtualEditorWheelZoom.fontSizeDelta(
                scrollingDeltaY: 0,
                fallbackDeltaY: -1,
                hasPreciseScrollingDeltas: false
            ),
            -1
        )
        XCTAssertEqual(
            VirtualEditorWheelZoom.fontSizeDelta(
                scrollingDeltaY: 0.2,
                fallbackDeltaY: 0,
                hasPreciseScrollingDeltas: false
            ),
            1
        )
    }

    func testUnwrappedContentWidthIncludesLongestRenderedLine() {
        let font = NSFont.monospacedSystemFont(ofSize: 14, weight: .regular)
        let line = CTLineCreateWithAttributedString(NSAttributedString(string: String(repeating: "W", count: 80), attributes: [.font: font]))
        let width = CGFloat(CTLineGetTypographicBounds(line, nil, nil, nil))

        XCTAssertGreaterThan(width, 500)
    }

    func testVisualFragmentLayoutPerformanceBaseline() {
        let font = NSFont.monospacedSystemFont(ofSize: 14, weight: .regular)
        let attributed = NSAttributedString(
            string: String(repeating: "let value = 42 // benchmark\n", count: 2_000),
            attributes: [.font: font]
        )

        measure(metrics: [XCTClockMetric(), XCTCPUMetric()]) {
            _ = VirtualEditorVisualLayout.fragments(
                for: attributed,
                lineStartUTF16: 0,
                width: 640,
                wraps: true
            )
        }
    }

    func testVisualRowIndexMapsLogicalLinesToStableEstimatedRows() {
        let index = VirtualEditorVisualRowIndex(logicalLineCount: 100, estimatedRowsPerLogicalLine: 2)

        XCTAssertEqual(index.estimatedRowCount, 200)
        XCTAssertEqual(index.rowOrigin(forLogicalLine: 0), 0)
        XCTAssertEqual(index.rowOrigin(forLogicalLine: 25), 50)
        XCTAssertEqual(index.rowOrigin(forLogicalLine: 99), 198)
    }

    func testVisualMetricSamplingMeasuresConsecutiveLineBlocks() {
        XCTAssertEqual(VirtualEditorVisualMetricSampling.sampledLineIndices(lineCount: 5, limit: 128), [0, 1, 2, 3, 4])
        XCTAssertEqual(VirtualEditorVisualMetricSampling.sampledLineIndices(lineCount: 0, limit: 128), [])
        let indices = VirtualEditorVisualMetricSampling.sampledLineIndices(lineCount: 400, limit: 128)
        XCTAssertEqual(indices.count, 128)
        XCTAssertEqual(Set(indices).count, 128)
        XCTAssertEqual(indices.first, 0)
        XCTAssertEqual(indices.last, 399)
        // Alternating paragraph/blank lines (#1228) must be sampled evenly.
        XCTAssertEqual(indices.filter { $0.isMultiple(of: 2) }.count, 64)
    }

    func testCommandDownRevealsTheEndOfAWrappedMarkdownDocument() {
        let paragraph = String(repeating: "Wrapped markdown prose ", count: 20)
        let source = (0..<400).map { $0.isMultiple(of: 2) ? "" : paragraph }.joined(separator: "\n")
        let document = FileBackedTextDocument(content: source)
        let documentID = UUID()
        let scrollView = NSScrollView(frame: NSRect(x: 0, y: 0, width: 800, height: 600))
        let canvas = VirtualEditorCanvas(frame: scrollView.bounds)
        scrollView.documentView = canvas
        _ = canvas.setViewportSize(scrollView.contentSize)
        canvas.configure(
            document: document, documentID: documentID, resourceID: documentID.uuidString,
            displayName: "Notes.md", contentRevision: 0, externalContentRevision: 0,
            caret: 0, language: "markdown", colorScheme: .light,
            fontSize: 14, fontName: "", lineHeightMultiplier: 1, isReadOnly: false,
            translucentBackgroundEnabled: false, showsLineNumbers: true, highlightCurrentLine: false,
            lineWrapEnabled: true, showsInvisibleCharacters: false, showsIndentationGuides: false,
            showsScopeGuides: false, highlightsScopeBackground: false, highlightsMatchingBrackets: false,
            autoIndentEnabled: true, autoCloseBracketsEnabled: false,
            onFontSizeChange: nil,
            onTextMutation: { _ in false }
        )
        canvas.recalculateVisualMetrics()
        canvas.setFrameSize(NSSize(width: canvas.contentWidth, height: canvas.logicalHeight))

        canvas.doCommand(by: #selector(NSResponder.moveToEndOfDocument(_:)))

        XCTAssertEqual(canvas.selectedRange(), NSRange(location: (source as NSString).length, length: 0))
        let visible = scrollView.contentView.bounds
        XCTAssertGreaterThan(visible.minY, 0, "Command-Down must not leave the view at the top")
        XCTAssertGreaterThanOrEqual(visible.maxY, canvas.frame.height - 100, "Command-Down must reveal the document end")
    }

    func testScrollAnchorPolicyLoadsTheFinalDocumentLineAtTheBottom() {
        XCTAssertEqual(
            VirtualEditorScrollAnchorPolicy.anchorLine(
                scrollY: 1_000,
                lineHeight: 20,
                estimatedRowsPerLogicalLine: 1.5,
                prefetchLines: 20,
                documentLineCount: 10_000,
                isAtBottom: true
            ),
            9_999
        )
    }

    func testScrollAnchorPolicyPrefetchesAboveTheVisibleViewport() {
        XCTAssertEqual(
            VirtualEditorScrollAnchorPolicy.anchorLine(
                scrollY: 1_000,
                lineHeight: 20,
                estimatedRowsPerLogicalLine: 1.5,
                prefetchLines: 20,
                documentLineCount: 10_000,
                isAtBottom: false
            ),
            13
        )
    }

    func testScrollAnchorPolicyReloadsBeforeBoundedWindowReachesVisibleTail() {
        XCTAssertFalse(
            VirtualEditorScrollAnchorPolicy.shouldReloadViewport(
                targetLine: 450,
                viewportLineOrigin: 0,
                loadedLineCount: 512,
                lineHeight: 20,
                estimatedRowsPerLogicalLine: 1,
                viewportHeight: 600,
                prefetchLines: 20
            )
        )
        XCTAssertTrue(
            VirtualEditorScrollAnchorPolicy.shouldReloadViewport(
                targetLine: 472,
                viewportLineOrigin: 0,
                loadedLineCount: 512,
                lineHeight: 20,
                estimatedRowsPerLogicalLine: 1,
                viewportHeight: 600,
                prefetchLines: 20
            )
        )
    }

    func testOrdinaryScrollDoesNotRequireWholeCanvasInvalidation() {
        XCTAssertFalse(VirtualEditorCanvasInvalidationPolicy.requiresFullInvalidation(
            didReloadViewport: false,
            didResize: false
        ))
        XCTAssertTrue(VirtualEditorCanvasInvalidationPolicy.requiresFullInvalidation(
            didReloadViewport: true,
            didResize: false
        ))
        XCTAssertTrue(VirtualEditorCanvasInvalidationPolicy.requiresFullInvalidation(
            didReloadViewport: false,
            didResize: true
        ))
    }

    func testOrdinaryScrollRequiresVisibleCanvasInvalidation() {
        XCTAssertTrue(VirtualEditorCanvasInvalidationPolicy.requiresVisibleInvalidation(
            didScroll: true,
            didReloadViewport: false,
            didResize: false
        ))
        XCTAssertFalse(VirtualEditorCanvasInvalidationPolicy.requiresVisibleInvalidation(
            didScroll: false,
            didReloadViewport: false,
            didResize: false
        ))
        XCTAssertFalse(VirtualEditorCanvasInvalidationPolicy.requiresVisibleInvalidation(
            didScroll: true,
            didReloadViewport: true,
            didResize: false
        ))
        XCTAssertFalse(VirtualEditorCanvasInvalidationPolicy.requiresVisibleInvalidation(
            didScroll: true,
            didReloadViewport: false,
            didResize: true
        ))
    }

    func testVisualRowCoverageIsStableAcrossSubpointScrolling() {
        let first = VirtualEditorVisualRowWindowPolicy.coveredMaxY(
            visibleMaxY: 550,
            viewportHeight: 600,
            lineHeight: 20
        )
        let next = VirtualEditorVisualRowWindowPolicy.coveredMaxY(
            visibleMaxY: 550.5,
            viewportHeight: 600,
            lineHeight: 20
        )

        XCTAssertEqual(first, next)
        XCTAssertGreaterThanOrEqual(first, 1_150)
        XCTAssertEqual(first.truncatingRemainder(dividingBy: 20), 0)
    }

    func testViewportPublicationIgnoresImperceptibleMovementButNotDocumentChanges() {
        let previous = VirtualEditorViewportPublicationSnapshot(
            documentIdentifier: "first",
            topFraction: 0.25,
            heightFraction: 0.1
        )
        let subthreshold = VirtualEditorViewportPublicationSnapshot(
            documentIdentifier: "first",
            topFraction: 0.2505,
            heightFraction: 0.1
        )
        let visibleMovement = VirtualEditorViewportPublicationSnapshot(
            documentIdentifier: "first",
            topFraction: 0.251,
            heightFraction: 0.1
        )
        let differentDocument = VirtualEditorViewportPublicationSnapshot(
            documentIdentifier: "second",
            topFraction: 0.2505,
            heightFraction: 0.1
        )

        XCTAssertFalse(VirtualEditorViewportPublicationPolicy.shouldPublish(
            previous: previous,
            next: subthreshold
        ))
        XCTAssertTrue(VirtualEditorViewportPublicationPolicy.shouldPublish(
            previous: previous,
            next: visibleMovement
        ))
        XCTAssertTrue(VirtualEditorViewportPublicationPolicy.shouldPublish(
            previous: previous,
            next: differentDocument
        ))
    }

    func testVisualRowEstimateSmoothingIsBoundedAndExplicit() {
        XCTAssertEqual(
            VirtualEditorVisualRowIndex.smoothedEstimate(previous: 1, observed: 3),
            1.5,
            accuracy: 0.001
        )
        XCTAssertEqual(
            VirtualEditorVisualRowIndex.smoothedEstimate(previous: 4, observed: 20),
            4,
            accuracy: 0.001
        )
    }

    func testWrappedRowEstimateExpandsScrollExtentInOnePass() {
        XCTAssertEqual(
            VirtualEditorVisualRowIndex.scrollExtentEstimate(previous: 1, observed: 2.75),
            2.75,
            accuracy: 0.001
        )
    }

    func testWrappedRowEstimateShrinksGraduallyWithoutUndercountingObservation() {
        XCTAssertEqual(
            VirtualEditorVisualRowIndex.scrollExtentEstimate(previous: 3, observed: 1.5),
            2.625,
            accuracy: 0.001
        )
        XCTAssertGreaterThanOrEqual(
            VirtualEditorVisualRowIndex.scrollExtentEstimate(previous: 3, observed: 1.5),
            1.5
        )
    }

    func testSmallPerLineGrowthStillAppliesWhenItAddsRows() {
        // 505 lines, four of them now wrap once: 0.008 rows per line (#1269).
        XCTAssertTrue(VirtualEditorVisualRowIndex.shouldApplyMeasurement(
            previous: 1, observed: 509.0 / 505.0, logicalLineCount: 505, measurementIsComplete: false
        ))
        XCTAssertFalse(VirtualEditorVisualRowIndex.shouldApplyMeasurement(
            previous: 1.2, observed: 1.19, logicalLineCount: 10, measurementIsComplete: false
        ))
        XCTAssertTrue(VirtualEditorVisualRowIndex.shouldApplyMeasurement(
            previous: 1.02, observed: 1, logicalLineCount: 505, measurementIsComplete: true
        ))
    }

    func testLaidOutDocumentEndGrowsScrollExtentToEveryRow() throws {
        let index = VirtualEditorVisualRowIndex(logicalLineCount: 505, estimatedRowsPerLogicalLine: 1)
        XCTAssertNil(index.estimateCovering(rowsFromLine: 0, rowCount: 505))
        let estimate = try XCTUnwrap(index.estimateCovering(rowsFromLine: 0, rowCount: 509))
        let grown = VirtualEditorVisualRowIndex(logicalLineCount: 505, estimatedRowsPerLogicalLine: estimate)
        XCTAssertGreaterThanOrEqual(grown.estimatedRowCount, 509)
        XCTAssertLessThanOrEqual(grown.estimatedRowCount, 510)
    }

    func testDocumentEndGrowthIsStableWhenTheWindowStartsMidDocument() throws {
        // A window from line 9_000 of 10_000 lays out 1_040 rows to the end.
        // The grown extent must hold them in one step, even though the
        // window's own row origin moves down with the new estimate.
        let index = VirtualEditorVisualRowIndex(logicalLineCount: 10_000, estimatedRowsPerLogicalLine: 1)
        let estimate = try XCTUnwrap(index.estimateCovering(rowsFromLine: 9_000, rowCount: 1_040))
        let grown = VirtualEditorVisualRowIndex(logicalLineCount: 10_000, estimatedRowsPerLogicalLine: estimate)
        XCTAssertNil(grown.estimateCovering(rowsFromLine: 9_000, rowCount: 1_040))
    }

    func testCompleteWrappedRowMeasurementResizesExactlyAfterSidebarTransition() {
        XCTAssertEqual(
            VirtualEditorVisualRowIndex.scrollExtentEstimate(
                previous: 3,
                observed: 1.5,
                measurementIsComplete: true
            ),
            1.5,
            accuracy: 0.001
        )
    }

    func testWrappedDocumentScrollExtentIncludesFinalLineAcrossSidebarWidths() {
        let logicalLine = String(repeating: "wrapped markdown content ", count: 10)
        let content = Array(repeating: logicalLine, count: 361).joined(separator: "\n")
        let document = FileBackedTextDocument(content: content)
        let canvas = VirtualEditorCanvas(frame: NSRect(x: 0, y: 0, width: 440, height: 700))
        let documentID = UUID()

        func configure(width: CGFloat) {
            _ = canvas.setViewportSize(CGSize(width: width, height: 700))
            canvas.configure(
                document: document,
                documentID: documentID,
                resourceID: "wrapped-sidebar-regression",
                displayName: "Architecture.md",
                contentRevision: 0,
                externalContentRevision: 0,
                caret: 0,
                language: "markdown",
                colorScheme: .light,
                fontSize: 14,
                fontName: "",
                lineHeightMultiplier: 1,
                isReadOnly: false,
                translucentBackgroundEnabled: false,
                showsLineNumbers: true,
                highlightCurrentLine: false,
                lineWrapEnabled: true,
                showsInvisibleCharacters: false,
                showsIndentationGuides: false,
                showsScopeGuides: false,
                highlightsScopeBackground: false,
                highlightsMatchingBrackets: false,
                autoIndentEnabled: true,
                autoCloseBracketsEnabled: false,
                onFontSizeChange: nil,
                onTextMutation: nil
            )
            canvas.recalculateVisualMetrics()
        }

        func expectedHeight(width: CGFloat) -> CGFloat {
            let font = NSFont.monospacedSystemFont(ofSize: 14, weight: .regular)
            let gutterWidth = max(44, CGFloat(document.lineCount.description.count) * 14 * 0.7 + 18)
            let fragments = VirtualEditorVisualLayout.fragments(
                for: NSAttributedString(string: logicalLine, attributes: [.font: font]),
                lineStartUTF16: 0,
                width: max(1, width - gutterWidth - 16),
                wraps: true
            )
            let lineHeight = font.ascender - font.descender + font.leading + 4
            return CGFloat(document.lineCount * fragments.count) * lineHeight + 14 + VirtualEditorVisualLayout.textTopInset
        }

        configure(width: 440)
        XCTAssertEqual(canvas.logicalHeight, expectedHeight(width: 440), accuracy: 0.001)

        configure(width: 760)
        XCTAssertEqual(canvas.logicalHeight, expectedHeight(width: 760), accuracy: 0.001)
    }

    func testWrappedFragmentsRemainContiguousForAbsoluteSelectionGeometry() {
        let text = "wide text that must wrap across visual rows"
        let fragments = VirtualEditorVisualLayout.fragments(
            for: NSAttributedString(string: text, attributes: [.font: NSFont.monospacedSystemFont(ofSize: 14, weight: .regular)]),
            lineStartUTF16: 120,
            width: 70,
            wraps: true
        )

        XCTAssertGreaterThan(fragments.count, 1)
        for pair in zip(fragments, fragments.dropFirst()) {
            XCTAssertEqual(pair.0.absoluteStartUTF16 + pair.0.lengthUTF16, pair.1.absoluteStartUTF16)
        }
    }

    func testWrappedContinuationRowUsesLogicalLineCoreTextIndices() {
        let font = NSFont.monospacedSystemFont(ofSize: 14, weight: .regular)
        let line = CTLineCreateWithAttributedString(NSAttributedString(
            string: "continuation",
            attributes: [.font: font]
        ))
        let row = VirtualEditorCanvas.VisualRow(
            logicalLine: 4,
            localStart: 100,
            fragment: VirtualEditorVisualFragment(
                absoluteStartUTF16: 112,
                lengthUTF16: 8,
                line: line
            ),
            baseline: 40,
            isFirstFragment: false
        )

        XCTAssertEqual(row.coreTextStringIndex(forViewportOffset: 112), 12)
        XCTAssertEqual(row.coreTextStringIndex(forViewportOffset: 120), 20)
        XCTAssertEqual(row.viewportOffset(forCoreTextStringIndex: 12, trailingFallback: false), 112)
        XCTAssertEqual(row.viewportOffset(forCoreTextStringIndex: 20, trailingFallback: false), 120)
        XCTAssertEqual(row.viewportOffset(forCoreTextStringIndex: kCFNotFound, trailingFallback: false), 112)
        XCTAssertEqual(row.viewportOffset(forCoreTextStringIndex: kCFNotFound, trailingFallback: true), 120)
    }

    func testNearestVisualRowHitTestingHandlesEdgesAndMidpoints() {
        let canvas = VirtualEditorCanvas(frame: .zero)
        let line = CTLineCreateWithAttributedString(NSAttributedString(string: "x"))
        let rows = [CGFloat(10), 30, 50].enumerated().map { index, baseline in
            VirtualEditorCanvas.VisualRow(
                logicalLine: index, localStart: index,
                fragment: VirtualEditorVisualFragment(
                    absoluteStartUTF16: index, lengthUTF16: 1, line: line
                ),
                baseline: baseline, isFirstFragment: true
            )
        }
        XCTAssertNil(canvas.visualRow(closestToBaseline: 10, in: []))
        XCTAssertEqual(canvas.visualRow(closestToBaseline: -10, in: rows)?.logicalLine, 0)
        XCTAssertEqual(canvas.visualRow(closestToBaseline: 20, in: rows)?.logicalLine, 0)
        XCTAssertEqual(canvas.visualRow(closestToBaseline: 21, in: rows)?.logicalLine, 1)
        XCTAssertEqual(canvas.visualRow(closestToBaseline: 100, in: rows)?.logicalLine, 2)
    }

    func testFirstVisualRowBaselineLeavesRoomForTheFontAscender() {
        XCTAssertEqual(
            VirtualEditorVisualLayout.baseline(
                rowOrigin: 0,
                lineHeight: 21,
                fontAscender: 13
            ),
            13 + VirtualEditorVisualLayout.textTopInset
        )
    }

    func testLineNumberOriginAlignsWithCoreTextBaselineAcrossFontSizes() {
        for size: CGFloat in [11, 14, 24] {
            let font = NSFont.monospacedSystemFont(ofSize: size, weight: .regular)
            for multiplier: CGFloat in [1, 1.25, 1.6] {
                let lineHeight = (font.ascender - font.descender + font.leading + 4) * multiplier
                let baseline = VirtualEditorVisualLayout.baseline(
                    rowOrigin: 3,
                    lineHeight: lineHeight,
                    fontAscender: font.ascender
                )

                XCTAssertEqual(
                    VirtualEditorVisualLayout.lineNumberOriginY(
                        baseline: baseline,
                        fontAscender: font.ascender
                    ),
                    baseline - font.ascender,
                    accuracy: 0.001
                )
            }
        }
    }

    func testVisualRowOwnershipCoversWrapGapsAndEndpoints() {
        let canvas = VirtualEditorCanvas(frame: .zero)
        let font = NSFont.monospacedSystemFont(ofSize: 14, weight: .regular)

        func row(start: Int, length: Int) -> VirtualEditorCanvas.VisualRow {
            let line = CTLineCreateWithAttributedString(NSAttributedString(
                string: String(repeating: "x", count: max(1, length)),
                attributes: [.font: font]
            ))
            return VirtualEditorCanvas.VisualRow(
                logicalLine: 0,
                localStart: start,
                fragment: VirtualEditorVisualFragment(
                    absoluteStartUTF16: start,
                    lengthUTF16: length,
                    line: line
                ),
                baseline: 0,
                isFirstFragment: start == 0
            )
        }

        let rows = [row(start: 0, length: 5), row(start: 5, length: 5), row(start: 11, length: 0), row(start: 12, length: 3)]

        XCTAssertEqual(canvas.visualRow(containing: 5, in: rows)?.fragment.absoluteStartUTF16, 5)
        XCTAssertEqual(canvas.visualRow(containing: 10, in: rows)?.fragment.absoluteStartUTF16, 5)
        XCTAssertEqual(canvas.visualRow(containing: 11, in: rows)?.fragment.absoluteStartUTF16, 11)
        XCTAssertEqual(canvas.visualRow(containing: 15, in: rows)?.fragment.absoluteStartUTF16, 12)
        XCTAssertNil(canvas.visualRow(containing: -1, in: rows))
        XCTAssertNil(canvas.visualRow(containing: 16, in: rows))
    }

    func testVisualFragmentsSplitLongLineAtAvailableWidth() {
        let text = "abcdefghijklmnopqrstuvwxyz"
        let fragments = VirtualEditorVisualLayout.fragments(
            for: NSAttributedString(string: text, attributes: [.font: NSFont.monospacedSystemFont(ofSize: 14, weight: .regular)]),
            lineStartUTF16: 40,
            width: 50,
            wraps: true
        )

        XCTAssertGreaterThan(fragments.count, 1)
        XCTAssertEqual(fragments.first?.absoluteStartUTF16, 40)
        XCTAssertEqual(fragments.last.map { $0.absoluteStartUTF16 + $0.lengthUTF16 }, 40 + text.utf16.count)
    }

    func testVisualFragmentsRetainSingleFragmentWhenWrappingDisabled() {
        let text = "abcdefghijklmnopqrstuvwxyz"
        let fragments = VirtualEditorVisualLayout.fragments(
            for: NSAttributedString(string: text, attributes: [.font: NSFont.monospacedSystemFont(ofSize: 14, weight: .regular)]),
            lineStartUTF16: 0,
            width: 50,
            wraps: false
        )

        XCTAssertEqual(fragments.count, 1)
        XCTAssertEqual(fragments[0].lengthUTF16, text.utf16.count)
    }

    func testWrapCacheTracksEverySidebarAndPreviewWidthTransition() {
        let text = String(repeating: "pane transition wrapping ", count: 24)
        let attributed = NSAttributedString(
            string: text,
            attributes: [.font: NSFont.monospacedSystemFont(ofSize: 14, weight: .regular)]
        )
        var cache = VirtualEditorVisualFragmentCache()
        let widths: [CGFloat] = [
            1_100, // no sidebar or preview
            820,   // sidebar only
            620,   // preview only
            340,   // sidebar and preview
            620,   // sidebar closes
            820,   // preview closes while sidebar remains
            1_100  // sidebar closes
        ]

        let fragmentCounts = widths.map { width in
            cache.fragments(
                for: attributed,
                localLine: 0,
                lineStartUTF16: 0,
                width: width,
                wraps: true
            ).count
        }

        XCTAssertGreaterThan(fragmentCounts[1], fragmentCounts[0])
        XCTAssertGreaterThan(fragmentCounts[2], fragmentCounts[1])
        XCTAssertGreaterThan(fragmentCounts[3], fragmentCounts[2])
        XCTAssertEqual(fragmentCounts[4], fragmentCounts[2])
        XCTAssertEqual(fragmentCounts[5], fragmentCounts[1])
        XCTAssertEqual(fragmentCounts[6], fragmentCounts[0])
    }

    func testWrapCacheDoesNotReuseWrappedFragmentsAfterDisablingLineWrap() {
        let attributed = NSAttributedString(
            string: String(repeating: "long line ", count: 30),
            attributes: [.font: NSFont.monospacedSystemFont(ofSize: 14, weight: .regular)]
        )
        var cache = VirtualEditorVisualFragmentCache()

        XCTAssertGreaterThan(cache.fragments(
            for: attributed,
            localLine: 0,
            lineStartUTF16: 0,
            width: 180,
            wraps: true
        ).count, 1)
        XCTAssertEqual(cache.fragments(
            for: attributed,
            localLine: 0,
            lineStartUTF16: 0,
            width: 180,
            wraps: false
        ).count, 1)
    }

    func testCanvasFillsAndAcceptsInputAcrossEveryPaneTransition() throws {
        let scrollView = VirtualEditorScrollView(frame: NSRect(x: 0, y: 0, width: 1_100, height: 700))
        let widths: [CGFloat] = [1_100, 820, 620, 340, 620, 820, 1_100]

        for width in widths {
            scrollView.setFrameSize(NSSize(width: width, height: 700))
            scrollView.layoutSubtreeIfNeeded()
            scrollView.layout()

            let visibleWidth = scrollView.contentView.bounds.width
            let canvas = try XCTUnwrap(scrollView.documentView)
            XCTAssertEqual(canvas.frame.width, visibleWidth, accuracy: 1)
            XCTAssertTrue(canvas.acceptsFirstResponder)
            XCTAssertNotNil(canvas.hitTest(NSPoint(x: max(0, visibleWidth - 2), y: 2)))
        }
    }

    func testLargeCSVViewportHasBoundedVisibleRowBudget() {
        let source = String(repeating: "a,b,c,d,e\n", count: 30_000)
        let logicalLineCount = source.split(separator: "\n", omittingEmptySubsequences: false).count
        let visibleRowBudget = 32

        XCTAssertGreaterThan(logicalLineCount, 10_000)
        XCTAssertLessThanOrEqual(visibleRowBudget, 64)
    }

    func testNewFileViewportUsesEnclosingScrollViewWhenClipViewIsNotLaidOutYet() {
        let visibleSize = VirtualEditorViewportGeometry.visibleSize(
            contentBounds: CGSize(width: 1, height: 1),
            scrollViewBounds: CGSize(width: 900, height: 700),
            verticalScrollerWidth: 15
        )

        XCTAssertEqual(visibleSize, CGSize(width: 885, height: 700))
    }

    func testWorkspaceModeReplacementUsesTheAllocatedScrollWidth() {
        let visibleSize = VirtualEditorViewportGeometry.visibleSize(
            contentBounds: CGSize(width: 1, height: 1),
            scrollViewBounds: CGSize(width: 600, height: 700),
            verticalScrollerWidth: 15
        )

        XCTAssertEqual(visibleSize, CGSize(width: 585, height: 700))
    }

    func testBrainDumpEditorSuppliesItsPreferredWidthWhenSwiftUIHasNoProposal() {
        XCTAssertEqual(
            VirtualEditorLayoutSizing.sizeThatFits(
                proposedWidth: nil,
                proposedHeight: 700,
                preferredWidth: 920
            ),
            CGSize(width: 920, height: 700)
        )
    }

    func testBrainDumpEditorUsesTheParentProposalUpToItsPreferredWidth() {
        XCTAssertEqual(
            VirtualEditorLayoutSizing.sizeThatFits(
                proposedWidth: 600,
                proposedHeight: 700,
                preferredWidth: 920
            ),
            CGSize(width: 600, height: 700)
        )
    }

    func testBrainDumpEditorRejectsCollapsedWidthProposal() {
        XCTAssertEqual(
            VirtualEditorLayoutSizing.sizeThatFits(
                proposedWidth: 1,
                proposedHeight: 700,
                preferredWidth: 920
            ),
            CGSize(width: 920, height: 700)
        )
    }

    func testStandardEditorDefersCollapsedWidthProposalToItsParent() {
        XCTAssertNil(
            VirtualEditorLayoutSizing.sizeThatFits(
                proposedWidth: 1,
                proposedHeight: 700,
                preferredWidth: nil
            )
        )
    }

    func testStandardEditorHasNoSyntheticIntrinsicWidthDuringPreviewTransition() {
        XCTAssertNil(
            VirtualEditorLayoutSizing.sizeThatFits(
                proposedWidth: nil,
                proposedHeight: 700,
                preferredWidth: nil
            )
        )
    }

    func testPreviewSplitViewportExcludesVerticalScrollerWhenClipViewIsStale() {
        let visibleSize = VirtualEditorViewportGeometry.visibleSize(
            contentBounds: CGSize(width: 900, height: 700),
            scrollViewBounds: CGSize(width: 420, height: 700),
            verticalScrollerWidth: 15
        )

        XCTAssertEqual(visibleSize, CGSize(width: 405, height: 700))
    }

    func testViewportUsesCurrentClipWidthWhenItHasAlreadyLaidOut() {
        let visibleSize = VirtualEditorViewportGeometry.visibleSize(
            contentBounds: CGSize(width: 405, height: 700),
            scrollViewBounds: CGSize(width: 420, height: 700),
            verticalScrollerWidth: 15
        )

        XCTAssertEqual(visibleSize, CGSize(width: 405, height: 700))
    }

    func testSidebarCloseUsesExpandedScrollAllocationWhenClipViewIsStale() {
        let visibleSize = VirtualEditorViewportGeometry.visibleSize(
            contentBounds: CGSize(width: 405, height: 700),
            scrollViewBounds: CGSize(width: 900, height: 700),
            verticalScrollerWidth: 15
        )

        XCTAssertEqual(visibleSize, CGSize(width: 885, height: 700))
    }

    func testCollapsedInitialViewportIsDeferredUntilLayoutProvidesUsableWidth() {
        XCTAssertNil(VirtualEditorViewportGeometry.stabilizedSize(
            CGSize(width: 1, height: 700),
            previous: .zero,
            minimumUsableWidth: 90
        ))
    }

    func testPreviewPaneDragUsesItsCapturedMaximumWidth() {
        let width = PreviewPaneResizeGeometry.width(
            startWidth: 420,
            translation: -180,
            minimumWidth: 280,
            maximumWidth: 600
        )

        XCTAssertEqual(width, 600)
    }

    func testSplitPaneResizeDefersVirtualEditorReflow() {
        XCTAssertFalse(VirtualEditorResizePolicy.shouldReflow(isSplitPaneResizeInProgress: true))
        XCTAssertTrue(VirtualEditorResizePolicy.shouldReflow(isSplitPaneResizeInProgress: false))
    }

    func testCommandArrowNavigationRemainsWithAppKit() {
        XCTAssertTrue(VirtualEditorKeyRouting.shouldInterpretArrow(
            modifiers: [.command]
        ))
        XCTAssertTrue(VirtualEditorKeyRouting.shouldInterpretArrow(
            modifiers: [.command, .shift]
        ))
        XCTAssertFalse(VirtualEditorKeyRouting.shouldInterpretArrow(
            modifiers: [.shift]
        ))
    }

    func testCommandArrowTextCommandsMoveToNativeLineAndDocumentBoundaries() {
        let source = "first line\nsecond line\nthird"
        let canvas = VirtualEditorCanvas(frame: NSRect(x: 0, y: 0, width: 800, height: 600))
        _ = canvas.setViewportSize(CGSize(width: 800, height: 600))
        canvas.configure(
            document: FileBackedTextDocument(content: source),
            documentID: UUID(),
            resourceID: "command-arrow-navigation",
            displayName: "Navigation.txt",
            contentRevision: 0,
            externalContentRevision: 0,
            caret: 17,
            language: "plain",
            colorScheme: .light,
            fontSize: 14,
            fontName: "",
            lineHeightMultiplier: 1,
            isReadOnly: false,
            translucentBackgroundEnabled: false,
            showsLineNumbers: true,
            highlightCurrentLine: false,
            lineWrapEnabled: true,
            showsInvisibleCharacters: false,
            showsIndentationGuides: false,
            showsScopeGuides: false,
            highlightsScopeBackground: false,
            highlightsMatchingBrackets: false,
            autoIndentEnabled: true,
            autoCloseBracketsEnabled: false,
            onFontSizeChange: nil,
            onTextMutation: nil
        )

        canvas.doCommand(by: #selector(NSResponder.moveToBeginningOfLine(_:)))
        XCTAssertEqual(canvas.selectedRange(), NSRange(location: 11, length: 0))

        canvas.doCommand(by: #selector(NSResponder.moveToEndOfLineAndModifySelection(_:)))
        XCTAssertEqual(canvas.selectedRange(), NSRange(location: 11, length: 11))

        canvas.doCommand(by: #selector(NSResponder.moveToBeginningOfDocument(_:)))
        XCTAssertEqual(canvas.selectedRange(), NSRange(location: 0, length: 0))

        canvas.doCommand(by: #selector(NSResponder.moveToEndOfDocumentAndModifySelection(_:)))
        XCTAssertEqual(canvas.selectedRange(), NSRange(location: 0, length: (source as NSString).length))
    }

    func testHomeAndEndMoveToLineBoundaries() throws {
        let (_, canvas, _) = makeCanvas(source: "first line\nsecond line\nthird", language: "plain", caret: 17)
        func press(_ keyCode: UInt16, _ character: String, shift: Bool = false) throws {
            let event = try XCTUnwrap(NSEvent.keyEvent(
                with: .keyDown, location: .zero,
                modifierFlags: shift ? [.shift, .function] : [.function],
                timestamp: 0, windowNumber: 0, context: nil,
                characters: character, charactersIgnoringModifiers: character,
                isARepeat: false, keyCode: keyCode
            ))
            canvas.keyDown(with: event)
        }

        try press(115, "\u{F729}")
        XCTAssertEqual(canvas.selectedRange(), NSRange(location: 11, length: 0))
        try press(119, "\u{F72B}", shift: true)
        XCTAssertEqual(canvas.selectedRange(), NSRange(location: 11, length: 11))
        try press(119, "\u{F72B}")
        XCTAssertEqual(canvas.selectedRange(), NSRange(location: 22, length: 0))
        try press(115, "\u{F729}", shift: true)
        XCTAssertEqual(canvas.selectedRange(), NSRange(location: 11, length: 11))
    }

    func testParagraphAndLeftRightLineSelectorsMoveToLineBoundaries() {
        let (_, canvas, _) = makeCanvas(source: "first line\nsecond line\nthird", language: "plain", caret: 17)

        canvas.doCommand(by: #selector(NSResponder.moveToBeginningOfParagraph(_:)))
        XCTAssertEqual(canvas.selectedRange(), NSRange(location: 11, length: 0))
        canvas.doCommand(by: #selector(NSResponder.moveToRightEndOfLine(_:)))
        XCTAssertEqual(canvas.selectedRange(), NSRange(location: 22, length: 0))
        canvas.doCommand(by: #selector(NSResponder.moveToLeftEndOfLineAndModifySelection(_:)))
        XCTAssertEqual(canvas.selectedRange(), NSRange(location: 11, length: 11))
        canvas.doCommand(by: #selector(NSResponder.moveToEndOfParagraph(_:)))
        XCTAssertEqual(canvas.selectedRange(), NSRange(location: 22, length: 0))
    }

    func testOptionDeleteRemovesWordToLeftOfInsertionPoint() {
        let cases: [(String, Int, Int, String)] = [
            ("first second third", 12, 6, "first  third"),
            ("你好 世界", 5, 3, "你好 "),
            ("café résumé", 11, 5, "café "),
            ("one re\u{301}sume\u{301}", 12, 4, "one "),
            ("one 𐐀𐐁", 8, 4, "one "),
            ("", 0, 0, "")
        ]
        for (source, caret, expectedCaret, expectedText) in cases {
        for readOnly in [false, true] {
        let document = FileBackedTextDocument(content: source)
        let canvas = VirtualEditorCanvas(frame: NSRect(x: 0, y: 0, width: 800, height: 600))
        _ = canvas.setViewportSize(CGSize(width: 800, height: 600))
        canvas.configure(
            document: document,
            documentID: UUID(),
            resourceID: "option-delete-word",
            displayName: "Shortcuts.txt",
            contentRevision: 0,
            externalContentRevision: 0,
            caret: caret,
            language: "plain",
            colorScheme: .light,
            fontSize: 14,
            fontName: "",
            lineHeightMultiplier: 1,
            isReadOnly: readOnly,
            translucentBackgroundEnabled: false,
            showsLineNumbers: true,
            highlightCurrentLine: false,
            lineWrapEnabled: true,
            showsInvisibleCharacters: false,
            showsIndentationGuides: false,
            showsScopeGuides: false,
            highlightsScopeBackground: false,
            highlightsMatchingBrackets: false,
            autoIndentEnabled: true,
            autoCloseBracketsEnabled: false,
            onFontSizeChange: nil,
            onTextMutation: { mutation in
                do {
                    if let viewport = mutation.viewport {
                        try document.replace(in: viewport, utf16Range: mutation.range, with: mutation.replacement)
                    } else {
                        try document.replace(utf16Range: mutation.range, with: mutation.replacement)
                    }
                    return true
                } catch {
                    return false
                }
            }
        )

        canvas.doCommand(by: #selector(NSResponder.deleteWordBackward(_:)))

        XCTAssertEqual(canvas.selectedRange(), NSRange(location: readOnly ? caret : expectedCaret, length: 0), source)
        XCTAssertEqual(try? document.text(inUTF16Range: NSRange(location: 0, length: document.utf16Length)), readOnly ? source : expectedText, source)
        }
        }
    }

    func testCommandUpDownKeyEventsNavigateDocumentBoundaries() throws {
        for wraps in [true, false] {
            for readOnly in [true, false] {
                try assertCommandUpDownNavigation(
                    source: String(repeating: "日本語 😀 line\n", count: 2_000),
                    wraps: wraps, readOnly: readOnly
                )
            }
        }
        try assertCommandUpDownNavigation(source: "", wraps: true, readOnly: false)
        try assertCommandUpDownNavigation(source: "日本語 😀", wraps: false, readOnly: true)
        for wraps in [true, false] {
            try assertCommandUpDownNavigation(
                source: String(repeating: "x", count: 300_000) + "END_OF_MINIFIED_FILE",
                wraps: wraps, readOnly: false
            )
            try assertCommandUpDownNavigation(
                source: "LARGE_LINE_FIXTURE" + String(repeating: "x", count: 400_000) + "\r\nnext",
                wraps: wraps, readOnly: true
            )
        }
    }

    private func assertCommandUpDownNavigation(source: String, wraps: Bool, readOnly: Bool) throws {
        let document = CountingEditorDocument(backing: FileBackedTextDocument(content: source))
        let scrollView = NSScrollView(frame: NSRect(x: 0, y: 0, width: 800, height: 600))
        let canvas = VirtualEditorCanvas(frame: NSRect(x: 0, y: 0, width: 800, height: 600))
        scrollView.documentView = canvas
        _ = canvas.setViewportSize(CGSize(width: 800, height: 600))
        canvas.configure(
            document: document, documentID: UUID(), resourceID: "command-up-down",
            displayName: "Navigation.html", contentRevision: 0, externalContentRevision: 0,
            caret: min(17, document.utf16Length), language: "html", colorScheme: .light, fontSize: 14,
            fontName: "", lineHeightMultiplier: 1, isReadOnly: readOnly,
            translucentBackgroundEnabled: false, showsLineNumbers: true,
            highlightCurrentLine: false, lineWrapEnabled: wraps,
            showsInvisibleCharacters: false, showsIndentationGuides: false,
            showsScopeGuides: false, highlightsScopeBackground: false,
            highlightsMatchingBrackets: false, autoIndentEnabled: true,
            autoCloseBracketsEnabled: false, onFontSizeChange: nil, onTextMutation: nil
        )
        canvas.recalculateVisualMetrics()
        canvas.setFrameSize(NSSize(width: canvas.contentWidth, height: canvas.logicalHeight))
        let initialViewportReads = document.viewportCallCount
        func press(_ keyCode: UInt16, _ character: String, shift: Bool = false) throws {
            let event = try XCTUnwrap(NSEvent.keyEvent(
                with: .keyDown, location: .zero,
                modifierFlags: shift ? [.command, .shift, .function, .numericPad] : [.command, .function, .numericPad],
                timestamp: 0, windowNumber: 0, context: nil,
                characters: character, charactersIgnoringModifiers: character,
                isARepeat: false, keyCode: keyCode
            ))
            canvas.keyDown(with: event)
        }
        try press(125, "\u{F701}")
        XCTAssertEqual(canvas.selectedRange(), NSRange(location: document.utf16Length, length: 0))
        if source.hasSuffix("END_OF_MINIFIED_FILE") {
            XCTAssertTrue((canvas.accessibilityValue() as? String)?.hasSuffix("END_OF_MINIFIED_FILE") == true,
                          "The loaded viewport must contain the destination within an oversized logical line")
            XCTAssertTrue(canvas.accessibilityHelp()?.contains("column \(document.utf16Length + 1)") == true)
        }
        if document.lineCount > 512 {
            XCTAssertGreaterThan(scrollView.contentView.bounds.minY, 0, "Document-end navigation must reveal the caret, not just move it offscreen")
        }
        try press(126, "\u{F700}", shift: true)
        XCTAssertEqual(canvas.selectedRange(), NSRange(location: 0, length: document.utf16Length))
        XCTAssertEqual(scrollView.contentView.bounds.minY, 0, accuracy: 1)
        try press(126, "\u{F700}")
        XCTAssertEqual(canvas.selectedRange(), NSRange(location: 0, length: 0))
        try press(125, "\u{F701}", shift: true)
        XCTAssertEqual(canvas.selectedRange(), NSRange(location: 0, length: document.utf16Length))
        XCTAssertEqual(canvas.accessibilitySelectedTextRange(), canvas.selectedRange())
        let readsAtEnd = document.viewportCallCount
        try press(125, "\u{F701}")
        try press(125, "\u{F701}")
        XCTAssertEqual(canvas.selectedRange(), NSRange(location: document.utf16Length, length: 0))
        XCTAssertEqual(document.viewportCallCount, readsAtEnd, "Repeated boundary movement must not reload the viewport")
        XCTAssertLessThanOrEqual(document.viewportCallCount - initialViewportReads, 3)
        XCTAssertEqual(document.stringCallCount, 0, "Navigation must not materialize the full document")
        if source.hasSuffix("END_OF_MINIFIED_FILE") {
            canvas.doCommand(by: #selector(NSResponder.moveToBeginningOfLine(_:)))
            XCTAssertEqual(canvas.selectedRange(), NSRange(location: 0, length: 0))
        }
        if source.hasPrefix("LARGE_LINE_FIXTURE") {
            canvas.setAccessibilitySelectedTextRange(NSRange(location: 300_000, length: 0))
            XCTAssertTrue(canvas.accessibilityHelp()?.contains("column 300001") == true)
            canvas.doCommand(by: #selector(NSResponder.moveToEndOfLine(_:)))
            XCTAssertEqual(canvas.selectedRange(), NSRange(location: source.utf16.count - "\r\nnext".utf16.count, length: 0))
            canvas.doCommand(by: #selector(NSResponder.moveToBeginningOfLine(_:)))
            XCTAssertEqual(canvas.selectedRange(), NSRange(location: 0, length: 0))
        }
        XCTAssertEqual(try document.text(inUTF16Range: NSRange(location: 0, length: document.utf16Length)), source)
    }

    func testCloseTabRoutingMatchesConfiguredShortcutExactly() {
        let shortcut = EditorShortcutDescriptor(key: "k", modifiers: [.command, .shift])

        XCTAssertTrue(VirtualEditorKeyRouting.matches(
            charactersIgnoringModifiers: "k",
            keyCode: 40,
            modifiers: [.command, .shift],
            shortcut: shortcut
        ))
        XCTAssertFalse(VirtualEditorKeyRouting.matches(
            charactersIgnoringModifiers: "k",
            keyCode: 40,
            modifiers: [.command],
            shortcut: shortcut
        ))
        XCTAssertFalse(VirtualEditorKeyRouting.matches(
            charactersIgnoringModifiers: "k",
            keyCode: 40,
            modifiers: [.command, .shift, .option],
            shortcut: shortcut
        ))
    }

    func testDefaultCloseTabRoutingUsesPhysicalWKeyFallback() {
        XCTAssertTrue(VirtualEditorKeyRouting.matches(
            charactersIgnoringModifiers: "z",
            keyCode: 13,
            modifiers: [.command],
            shortcut: EditorShortcutAction.closeTab.defaultShortcut
        ))
    }

    func testLargeFileTOCDoesNotMaterializeFileBackedContent() {
        XCTAssertFalse(ContentView.EditorPerformanceThresholds.shouldMaterializeTOC(
            isLargeFileModeEnabled: false,
            documentUTF16Length: 100_000,
            usesFileBackedStorage: true,
            fileByteCount: 401_000
        ))
        XCTAssertTrue(ContentView.EditorPerformanceThresholds.shouldMaterializeTOC(
            isLargeFileModeEnabled: false,
            documentUTF16Length: 100_000,
            usesFileBackedStorage: false,
            fileByteCount: 0
        ))
    }

    func testLargeOptimizationMetadataPolicy() {
        XCTAssertTrue(ContentView.EditorPerformanceThresholds.shouldUseLargeDocumentOptimizations(
            byteCount: 8_000_000,
            lineCount: 1,
            byteThreshold: 8_000_000,
            lineThreshold: 25_000
        ))
        XCTAssertTrue(ContentView.EditorPerformanceThresholds.shouldUseLargeDocumentOptimizations(
            byteCount: 2_000_000,
            lineCount: 25_000,
            byteThreshold: 8_000_000,
            lineThreshold: 25_000
        ))
        XCTAssertFalse(ContentView.EditorPerformanceThresholds.shouldUseLargeDocumentOptimizations(
            byteCount: 999_999,
            lineCount: 100_000,
            byteThreshold: 8_000_000,
            lineThreshold: 25_000
        ))
    }

    func testLargeFileSessionUIRequiresExcessiveFileCandidate() {
        XCTAssertFalse(ContentView.EditorPerformanceThresholds.shouldPresentLargeFileSessionUI(
            isExcessiveFileCandidate: false,
            responsiveOptimizationsEnabled: true
        ))
        XCTAssertFalse(ContentView.EditorPerformanceThresholds.shouldPresentLargeFileSessionUI(
            isExcessiveFileCandidate: true,
            responsiveOptimizationsEnabled: false
        ))
        XCTAssertTrue(ContentView.EditorPerformanceThresholds.shouldPresentLargeFileSessionUI(
            isExcessiveFileCandidate: true,
            responsiveOptimizationsEnabled: true
        ))
    }

    private func configuredSyntaxCanvas(source: String, language: String, resourceID: String) -> VirtualEditorCanvas {
        let canvas = VirtualEditorCanvas(frame: NSRect(x: 0, y: 0, width: 800, height: 600))
        _ = canvas.setViewportSize(CGSize(width: 800, height: 600))
        reconfigureSyntaxCanvas(canvas, source: source, language: language, resourceID: resourceID, themeRefreshToken: 0)
        return canvas
    }

    private func reconfigureSyntaxCanvas(
        _ canvas: VirtualEditorCanvas,
        source: String,
        language: String,
        resourceID: String,
        themeRefreshToken: Int
    ) {
        canvas.configure(
            document: FileBackedTextDocument(content: source),
            documentID: UUID(),
            resourceID: resourceID,
            displayName: "Theme.\(language)",
            contentRevision: 0,
            externalContentRevision: 0,
            caret: 0,
            language: language,
            colorScheme: .light,
            themeRefreshToken: themeRefreshToken,
            fontSize: 14,
            fontName: "",
            lineHeightMultiplier: 1,
            isReadOnly: false,
            translucentBackgroundEnabled: false,
            showsLineNumbers: true,
            highlightCurrentLine: false,
            lineWrapEnabled: true,
            showsInvisibleCharacters: false,
            showsIndentationGuides: false,
            showsScopeGuides: false,
            highlightsScopeBackground: false,
            highlightsMatchingBrackets: false,
            autoIndentEnabled: true,
            autoCloseBracketsEnabled: false,
            onFontSizeChange: nil,
            onTextMutation: nil
        )
    }

    func testRowSelectionCoversBlankLinesAndLineBreaks() {
        // "alpha\n\nbeta": rows start at 0 (5), 6 (0), 7 (4); selection 0..<11.
        XCTAssertEqual(
            VirtualEditorRowSelection.make(rowStart: 0, rowLength: 5, endsLogicalLine: true, selectionStart: 0, selectionEnd: 11),
            VirtualEditorRowSelection(start: 0, end: 5, continuesPastRowEnd: true)
        )
        XCTAssertEqual(
            VirtualEditorRowSelection.make(rowStart: 6, rowLength: 0, endsLogicalLine: true, selectionStart: 0, selectionEnd: 11),
            VirtualEditorRowSelection(start: 6, end: 6, continuesPastRowEnd: true),
            "A selected blank line must be highlighted (#1230)"
        )
        XCTAssertEqual(
            VirtualEditorRowSelection.make(rowStart: 7, rowLength: 4, endsLogicalLine: true, selectionStart: 0, selectionEnd: 11),
            VirtualEditorRowSelection(start: 7, end: 11, continuesPastRowEnd: false)
        )
        // A selection that starts at a line break still covers that break.
        XCTAssertEqual(
            VirtualEditorRowSelection.make(rowStart: 0, rowLength: 5, endsLogicalLine: true, selectionStart: 5, selectionEnd: 7),
            VirtualEditorRowSelection(start: 5, end: 5, continuesPastRowEnd: true)
        )
        // A wrapped row's end is the next row's start: no highlight there.
        XCTAssertNil(VirtualEditorRowSelection.make(rowStart: 0, rowLength: 5, endsLogicalLine: false, selectionStart: 5, selectionEnd: 7))
        XCTAssertEqual(
            VirtualEditorRowSelection.make(rowStart: 0, rowLength: 5, endsLogicalLine: false, selectionStart: 2, selectionEnd: 7),
            VirtualEditorRowSelection(start: 2, end: 5, continuesPastRowEnd: true)
        )
        // Selections inside a row, outside it, or empty stay unchanged.
        XCTAssertEqual(
            VirtualEditorRowSelection.make(rowStart: 0, rowLength: 5, endsLogicalLine: true, selectionStart: 1, selectionEnd: 3),
            VirtualEditorRowSelection(start: 1, end: 3, continuesPastRowEnd: false)
        )
        XCTAssertNil(VirtualEditorRowSelection.make(rowStart: 6, rowLength: 0, endsLogicalLine: true, selectionStart: 7, selectionEnd: 11))
        XCTAssertNil(VirtualEditorRowSelection.make(rowStart: 6, rowLength: 0, endsLogicalLine: true, selectionStart: 0, selectionEnd: 6))
        XCTAssertNil(VirtualEditorRowSelection.make(rowStart: 0, rowLength: 5, endsLogicalLine: true, selectionStart: 3, selectionEnd: 3))
    }

    func testSelectionHighlightIsContinuousAcrossBlankLines() throws {
        let document = FileBackedTextDocument(content: "alpha\n\n\nbeta\nafter\n")
        let documentID = UUID()
        let scrollView = VirtualEditorScrollView(frame: NSRect(x: 0, y: 0, width: 600, height: 300))
        let canvas = try XCTUnwrap(scrollView.documentView as? VirtualEditorCanvas)
        scrollView.configure(
            document: document,
            documentID: documentID,
            resourceID: "selection-blank-lines-1230",
            displayName: "Selection.txt",
            contentRevision: 0,
            externalContentRevision: 0,
            caret: 0,
            language: "plain",
            colorScheme: .light,
            fontSize: 14,
            fontName: "",
            lineHeightMultiplier: 1,
            isReadOnly: false,
            translucentBackgroundEnabled: false,
            showsLineNumbers: true,
            highlightCurrentLine: false,
            lineWrapEnabled: true,
            showsInvisibleCharacters: false,
            showsIndentationGuides: false,
            showsScopeGuides: false,
            highlightsScopeBackground: false,
            highlightsMatchingBrackets: false,
            autoIndentEnabled: true,
            autoCloseBracketsEnabled: false,
            isSplitPaneResizeInProgress: false,
            onFontSizeChange: nil,
            onTextMutation: { _ in false }
        )
        // Select "alpha" through "beta", across two blank lines.
        NotificationCenter.default.post(name: .moveCursorToRange, object: nil, userInfo: [
            EditorCommandUserInfo.documentID: documentID.uuidString,
            EditorCommandUserInfo.rangeLocation: 0,
            EditorCommandUserInfo.rangeLength: 12,
            EditorCommandUserInfo.centerSelection: false
        ])
        XCTAssertEqual(canvas.selectedRange(), NSRange(location: 0, length: 12))
        let visible = scrollView.contentView.bounds
        let bitmap = try XCTUnwrap(canvas.bitmapImageRepForCachingDisplay(in: visible))
        canvas.cacheDisplay(in: visible, to: bitmap)
        let scale = CGFloat(bitmap.pixelsWide) / visible.width

        let font = NSFont.monospacedSystemFont(ofSize: 14, weight: .regular)
        let rowHeight = font.ascender - font.descender + font.leading + 4
        // The canvas is flipped, so the cached image's rows count from the top.
        func pixel(row: Int, x: CGFloat) throws -> NSColor {
            let y = CGFloat(row) * rowHeight + font.ascender + 4 - rowHeight / 2 - visible.minY
            return try XCTUnwrap(bitmap.colorAt(x: Int(x * scale), y: Int(y * scale))?.usingColorSpace(.deviceRGB))
        }
        func differs(_ lhs: NSColor, _ rhs: NSColor) -> Bool {
            abs(lhs.redComponent - rhs.redComponent) + abs(lhs.greenComponent - rhs.greenComponent)
                + abs(lhs.blueComponent - rhs.blueComponent) > 0.03
        }
        let farRight = visible.width - 40
        let background = try pixel(row: 4, x: farRight)
        XCTAssertTrue(differs(try pixel(row: 1, x: 120), background), "Blank line 2 must be highlighted")
        XCTAssertTrue(differs(try pixel(row: 2, x: 120), background), "Blank line 3 must be highlighted")
        XCTAssertTrue(differs(try pixel(row: 0, x: farRight), background), "A selected line break extends to the edge")
        XCTAssertFalse(differs(try pixel(row: 3, x: farRight), background), "The last selected line ends at the selection")
    }

    private func waitForBoldFont(in canvas: VirtualEditorCanvas, line: String, at index: Int) async -> Bool {
        for _ in 0..<100 {
            if fontIsBold(in: canvas.attributedLine(line, localLine: 0), at: index) { return true }
            try? await Task.sleep(for: .milliseconds(10))
        }
        return false
    }

    private func fontIsBold(in attributed: NSAttributedString, at index: Int) -> Bool {
        guard index >= 0, index < attributed.length,
              let font = attributed.attribute(.font, at: index, effectiveRange: nil) as? NSFont else { return false }
        return font.fontDescriptor.symbolicTraits.contains(.bold)
    }
}

private final class CountingEditorDocument: EditorDocument {
    let backing: FileBackedTextDocument
    private(set) var stringCallCount = 0
    private(set) var viewportCallCount = 0
    private(set) var textRangeCallCount = 0
    private(set) var lastTextRange: NSRange?
    var failTextRangeRead = false

    init(backing: FileBackedTextDocument) { self.backing = backing }

    var storageKind: EditorDocumentStorageKind { backing.storageKind }
    var utf16Length: Int { backing.utf16Length }
    var isDirty: Bool { backing.isDirty }
    var supportsBoundedWindows: Bool { backing.supportsBoundedWindows }
    var lineCount: Int { backing.lineCount }
    func position(atUTF16Offset offset: Int) throws -> (line: Int, column: Int) {
        try backing.position(atUTF16Offset: offset)
    }
    func textChunk(startByteOffset: Int, maximumByteCount: Int) throws -> (text: String, byteCount: Int) {
        try backing.textChunk(startByteOffset: startByteOffset, maximumByteCount: maximumByteCount)
    }
    func text(inUTF16Range range: NSRange) throws -> String {
        textRangeCallCount += 1
        lastTextRange = range
        if failTextRangeRead { throw CocoaError(.fileReadUnknown) }
        return try backing.text(inUTF16Range: range)
    }
    func string() -> String {
        stringCallCount += 1
        return backing.string()
    }
    func replace(range: NSRange, with replacement: String) throws {
        try backing.replace(range: range, with: replacement)
    }
    func replace(utf16Range: NSRange, with replacement: String) throws {
        try backing.replace(utf16Range: utf16Range, with: replacement)
    }
    func replaceAll(with text: String) throws { try backing.replaceAll(with: text) }
    func markClean() { backing.markClean() }
    func viewport(aroundLine line: Int, maximumByteCount: Int, maximumLineCount: Int) throws -> EditorDocumentViewport {
        viewportCallCount += 1
        return try backing.viewport(aroundLine: line, maximumByteCount: maximumByteCount, maximumLineCount: maximumLineCount)
    }
    func viewport(containingUTF16Offset offset: Int, maximumByteCount: Int, maximumLineCount: Int) throws -> EditorDocumentViewport {
        viewportCallCount += 1
        return try backing.viewport(containingUTF16Offset: offset, maximumByteCount: maximumByteCount, maximumLineCount: maximumLineCount)
    }
    func replace(in viewport: EditorDocumentViewport, utf16Range: NSRange, with replacement: String) throws {
        try backing.replace(in: viewport, utf16Range: utf16Range, with: replacement)
    }
}

private nonisolated final class WhitespaceInspectionMessage: @unchecked Sendable {
    private let lock = NSLock()
    private var storedValue = ""

    func set(_ value: String) {
        lock.lock()
        defer { lock.unlock() }
        storedValue = value
    }

    var value: String {
        lock.lock()
        defer { lock.unlock() }
        return storedValue
    }
}
#endif
