#if os(iOS)
import XCTest
import SwiftUI
@testable import Neon_Vision_Editor

@MainActor
final class MobileEditorInteractionTests: XCTestCase {
    func testSystemFontPickerReportsThePostScriptNameOfTheChosenFace() {
        XCTAssertEqual(SystemEditorFontPicker.postScriptName(for: UIFontDescriptor(name: "Menlo-Bold", size: 0)), "Menlo-Bold")
        let family = UIFontDescriptor(fontAttributes: [.family: "Courier New"])
        XCTAssertEqual(SystemEditorFontPicker.postScriptName(for: family), "CourierNewPSMT")
        XCTAssertNil(SystemEditorFontPicker.postScriptName(for: nil))

        var picked: [String] = []
        var cancelled = 0
        let coordinator = SystemEditorFontPicker.Coordinator(
            onPick: { picked.append($0) },
            onCancel: { cancelled += 1 }
        )
        let picker = UIFontPickerViewController(configuration: UIFontPickerViewController.Configuration())
        picker.selectedFontDescriptor = UIFontDescriptor(name: "Menlo-Italic", size: 0)
        coordinator.fontPickerViewControllerDidPickFont(picker)
        coordinator.fontPickerViewControllerDidCancel(picker)
        XCTAssertEqual(picked, ["Menlo-Italic"])
        XCTAssertEqual(cancelled, 1)
        // A picked font resolves to the same face the editor loads by name.
        XCTAssertEqual(UIFont(name: picked[0], size: 14)?.fontName, "Menlo-Italic")
    }

    func testAFontThatCannotBeRequestedIsAskedForOnlyOnceAWeek() throws {
        let suite = "font-request-\(UUID().uuidString)"
        let defaults = try XCTUnwrap(UserDefaults(suiteName: suite))
        defer { defaults.removePersistentDomain(forName: suite) }
        let name = "NoSuchFont-Regular"
        XCTAssertFalse(SystemEditorFontPicker.isKnownUnavailable(name, defaults: defaults))
        // A real request shows the system's missing font alert, so store its failure.
        defaults.set([name: Date()], forKey: SystemEditorFontPicker.unavailableFontKey)
        XCTAssertTrue(SystemEditorFontPicker.isKnownUnavailable(name, defaults: defaults))
        XCTAssertFalse(SystemEditorFontPicker.isKnownUnavailable("Other-Regular", defaults: defaults))
        XCTAssertFalse(SystemEditorFontPicker.isKnownUnavailable(
            name, defaults: defaults, now: Date().addingTimeInterval(8 * 86_400)
        ))
    }

    func testNativeTextSnapshotFollowsEveryKindOfBufferEdit() {
        let editor = EditorInputTextView(frame: .zero, textContainer: nil)
        XCTAssertEqual(editor.nativeTextSnapshot, "")

        editor.text = "let café = \"☕️\"\n"
        XCTAssertEqual(editor.nativeTextSnapshot, editor.text)

        editor.textStorage.replaceCharacters(in: NSRange(location: 0, length: 3), with: "var")
        XCTAssertEqual(editor.nativeTextSnapshot, "var café = \"☕️\"\n")

        editor.selectedRange = NSRange(location: 0, length: 0)
        editor.insertText("// ")
        XCTAssertEqual(editor.nativeTextSnapshot, "// var café = \"☕️\"\n")

        editor.text = ""
        XCTAssertEqual(editor.nativeTextSnapshot, "")
    }

    func testJSONFoldingHidesLinesWithoutChangingText() {
        let json = """
        {
          "name": "demo",
          "items": [
            1,
            2,
            3
          ],
          "meta": {
            "a": true
          }
        }
        """
        withEditor(json, language: "json") { container in
            let view = container.textView
            let folding = view.structureFolding
            XCTAssertTrue(folding.isAvailable)
            @MainActor func lineStart(_ line: Int) -> Int {
                let text = view.textStorage.string as NSString
                var start = 0
                for _ in 0..<line { start = NSMaxRange(text.lineRange(for: NSRange(location: start, length: 0))) }
                return start
            }
            @MainActor func lineRect(_ line: Int) -> CGRect {
                let start = folding.visibleCharacterIndex(for: lineStart(line))
                view.layoutManager.ensureLayout(for: view.textContainer)
                let glyph = view.layoutManager.glyphIndexForCharacter(at: start)
                return view.layoutManager.lineFragmentRect(forGlyphAt: glyph, effectiveRange: nil)
            }
            @MainActor func snapshot(_ name: String) {
                container.layoutIfNeeded()
                RunLoop.main.run(until: Date().addingTimeInterval(0.2))
                let image = UIGraphicsImageRenderer(bounds: container.bounds).image { _ in
                    container.drawHierarchy(in: container.bounds, afterScreenUpdates: true)
                }
                try? image.pngData()?.write(to: URL(fileURLWithPath: "/tmp/nve-fold-\(name).png"))
                let attachment = XCTAttachment(image: image)
                attachment.name = name
                attachment.lifetime = .keepAlways
                add(attachment)
            }
            RunLoop.main.run(until: Date().addingTimeInterval(0.6))
            view.textStorage.addAttribute(.foregroundColor, value: UIColor.black,
                                          range: NSRange(location: 0, length: view.textStorage.length))
            let lineHeight = lineRect(1).height
            let unfoldedClosingY = lineRect(6).minY
            snapshot("unfolded")

            XCTAssertEqual(folding.controlState(lineStart: lineStart(2), nextLineStart: lineStart(3)), .foldable)
            XCTAssertTrue(folding.foldAll())
            snapshot("folded")
            XCTAssertEqual(view.textStorage.string, json, "Folding must not change the document")
            XCTAssertEqual(folding.model.visibleFolds.count, 2)
            XCTAssertEqual(folding.controlState(lineStart: lineStart(2), nextLineStart: lineStart(3)), .folded)
            XCTAssertEqual(lineRect(6).minY, lineRect(2).maxY, accuracy: 0.5, "The closing line follows its header")
            XCTAssertEqual(unfoldedClosingY - lineRect(6).minY, lineHeight * 3, accuracy: 1)
            XCTAssertEqual(lineRect(9).minY, lineRect(7).maxY, accuracy: 0.5)

            // A caret that steps into folded text moves on in its direction:
            // down onto the closing line, back up onto the header.
            view.selectedRange = NSRange(location: lineStart(1), length: 0)
            folding.selectionDidChange()
            view.selectedRange = NSRange(location: lineStart(4), length: 0)
            folding.selectionDidChange()
            XCTAssertEqual(view.selectedRange.location, lineStart(6))
            view.selectedRange = NSRange(location: lineStart(6) - 1, length: 0)
            folding.selectionDidChange()
            XCTAssertEqual(view.selectedRange.location, lineStart(3) - 1)

            // An edit before a fold moves it; an edit inside a fold opens it.
            view.textStorage.replaceCharacters(in: NSRange(location: 1, length: 0), with: " ")
            XCTAssertEqual(folding.model.visibleFolds.count, 2)
            XCTAssertEqual(folding.controlState(lineStart: lineStart(2), nextLineStart: lineStart(3)), .folded)
            view.textStorage.replaceCharacters(in: NSRange(location: lineStart(8) + 2, length: 0), with: " ")
            XCTAssertEqual(folding.model.visibleFolds.count, 1)

            // Jumps open the fold they land in; the gutter toggles the rest.
            view.scrollRangeToVisible(NSRange(location: lineStart(4), length: 1))
            XCTAssertTrue(folding.model.isEmpty)
            XCTAssertTrue(folding.toggleFold(lineStart: lineStart(7)))
            XCTAssertEqual(folding.controlState(lineStart: lineStart(7), nextLineStart: lineStart(8)), .folded)
            XCTAssertTrue(folding.toggleFold(lineStart: lineStart(7)))
            XCTAssertTrue(folding.model.isEmpty)
            XCTAssertEqual(lineRect(6).minY, unfoldedClosingY, accuracy: 0.5)
        }
    }

    func testPlainTextHasNoFoldControls() {
        withEditor("{\n  \"a\": 1\n}\n") { container in
            XCTAssertFalse(container.textView.structureFolding.isAvailable)
            XCTAssertFalse(container.textView.structureFolding.foldAll())
            XCTAssertEqual(container.textView.accessibilityCustomActions?.map(\.name), ["Select Line"])
        }
    }

    func testFoldsSurviveLineShiftsAndRevealCoversSpannedFolds() {
        let json = "{\n  \"items\": [\n    1,\n    2\n  ],\n  \"meta\": {\n    \"a\": true,\n    \"b\": false\n  }\n}\n"
        withEditor(json, language: "json") { container in
            let view = container.textView
            let folding = view.structureFolding
            @MainActor func lineStart(_ line: Int) -> Int {
                let text = view.textStorage.string as NSString
                var start = 0
                for _ in 0..<line { start = NSMaxRange(text.lineRange(for: NSRange(location: start, length: 0))) }
                return start
            }
            XCTAssertTrue(folding.toggleFold(lineStart: lineStart(5)))
            // Four new lines move "items" to line 5, the old line of the "meta" fold.
            view.selectedRange = NSRange(location: lineStart(1), length: 0)
            view.insertText("\n\n\n\n")
            XCTAssertEqual(folding.model.folds.count, 1)
            XCTAssertTrue(folding.toggleFold(lineStart: lineStart(5)))
            XCTAssertEqual(folding.model.folds.count, 2)

            // A range that spans folds opens them even when both ends are visible.
            folding.reveal(NSRange(location: lineStart(5), length: lineStart(13) - lineStart(5)))
            XCTAssertTrue(folding.model.isEmpty)

            // Fold from the closing line folds that structure, as on the Mac.
            view.selectedRange = NSRange(location: lineStart(8) + 2, length: 0)
            XCTAssertTrue(folding.foldAtCaret())
            XCTAssertEqual(folding.model.folds.map(\.hiddenStartUTF16), [lineStart(6)])

            // VoiceOver gets the same commands, with Unfold on a folded header.
            let fold = NSLocalizedString("Fold", comment: "Editor fold command")
            let unfold = NSLocalizedString("Unfold", comment: "Editor unfold command")
            let foldAll = NSLocalizedString("Fold All", comment: "Editor fold all command")
            let unfoldAll = NSLocalizedString("Unfold All", comment: "Editor unfold all command")
            view.selectedRange = NSRange(location: lineStart(5), length: 0)
            XCTAssertEqual(view.accessibilityCustomActions?.map(\.name), ["Select Line", unfold, foldAll, unfoldAll])
            XCTAssertTrue(view.accessibilityCustomActions?[1].actionHandler?(view.accessibilityCustomActions![1]) ?? false)
            XCTAssertTrue(folding.model.isEmpty)
            XCTAssertEqual(view.accessibilityCustomActions?.map(\.name), ["Select Line", fold, foldAll])
            // After the closing brace no structure holds the caret, so Fold is not offered.
            view.selectedRange = NSRange(location: view.textStorage.length, length: 0)
            XCTAssertEqual(view.accessibilityCustomActions?.map(\.name), ["Select Line", foldAll])
        }
    }

    func testTouchPlacedCaretIsNotTreatedAsKeyboardNavigation() {
        XCTAssertTrue(EditorTouchSelectionPolicy.isTouchDriven(
            activeTouchCount: 1, secondsSinceLastTouchEnded: .infinity, isTracking: false, hasActiveGesture: false))
        XCTAssertTrue(EditorTouchSelectionPolicy.isTouchDriven(
            activeTouchCount: 0, secondsSinceLastTouchEnded: 0.05, isTracking: false, hasActiveGesture: false))
        XCTAssertTrue(EditorTouchSelectionPolicy.isTouchDriven(
            activeTouchCount: 0, secondsSinceLastTouchEnded: .infinity, isTracking: false, hasActiveGesture: true))
        XCTAssertFalse(EditorTouchSelectionPolicy.isTouchDriven(
            activeTouchCount: 0, secondsSinceLastTouchEnded: 2, isTracking: false, hasActiveGesture: false))

        let editor = EditorInputTextView(frame: CGRect(x: 0, y: 0, width: 320, height: 200), textContainer: nil)
        XCTAssertFalse(editor.isSelectionDrivenByTouch)
        editor.touchesCancelled([], with: nil)
        XCTAssertTrue(editor.isSelectionDrivenByTouch, "A touch that just ended still owns the caret move")
        editor.pressesBegan([], with: nil)
        XCTAssertFalse(editor.isSelectionDrivenByTouch, "A key press hands caret moves back to keyboard reveal")
    }

    func testNativeTextSnapshotIgnoresAttributeOnlyEdits() {
        let editor = EditorInputTextView(frame: .zero, textContainer: nil)
        editor.text = "highlight me"
        let revision = editor.textContentRevision

        editor.textStorage.addAttribute(.foregroundColor, value: UIColor.red, range: NSRange(location: 0, length: 9))
        XCTAssertEqual(editor.textContentRevision, revision)

        editor.textStorage.replaceCharacters(in: NSRange(location: 0, length: 1), with: "H")
        XCTAssertNotEqual(editor.textContentRevision, revision)
    }

    func testNativeTextSnapshotKeepsCanonicalEquivalence() {
        let editor = EditorInputTextView(frame: .zero, textContainer: nil)
        editor.text = "cafe\u{301}"
        // The whole-document guard must still treat NFC and NFD text as equal,
        // so a length difference alone never triggers a reinstall.
        XCTAssertTrue(editor.nativeTextSnapshot == "caf\u{E9}")
        XCTAssertNotEqual((editor.nativeTextSnapshot as NSString).length, ("caf\u{E9}" as NSString).length)
    }

    func testMobileSafetyWrapCacheSeparatesCanonicallyEquivalentText() {
        let limit = EditorRuntimeLimits.mobileSafetyWrapLineUTF16Length
        let padding = String(repeating: "let value = 1\n", count: EditorRuntimeLimits.generatedChunkInstallUTF16Length / 14 + 1)
        // One long line whose precomposed form is under the limit and whose
        // decomposed form is over it, although Swift treats the two as equal.
        let characterCount = limit * 2 / 3
        let precomposed = padding + String(repeating: "\u{E9}", count: characterCount)
        let decomposed = padding + String(repeating: "e\u{301}", count: characterCount)
        XCTAssertTrue(precomposed == decomposed)

        for text in [precomposed, decomposed, precomposed] {
            XCTAssertEqual(
                MobileDocumentScanCache.shouldUseMobileSafetyWrap(text: text),
                shouldUseMobileSafetyWrap(text: text as NSString, requestedWrap: false)
            )
        }
        XCTAssertFalse(shouldUseMobileSafetyWrap(text: precomposed as NSString, requestedWrap: false))
        XCTAssertTrue(shouldUseMobileSafetyWrap(text: decomposed as NSString, requestedWrap: false))
    }

    func testMobileDocumentScanCacheMatchesDirectScans() {
        let lineLength = EditorRuntimeLimits.mobileSafetyWrapLineUTF16Length
        let padding = String(repeating: "let value = 1\n", count: EditorRuntimeLimits.generatedChunkInstallUTF16Length / 14 + 1)
        let ordinary = padding
        let longLine = padding + String(repeating: "x", count: lineLength)

        for text in [ordinary, longLine, ordinary, "short"] {
            XCTAssertEqual(
                MobileDocumentScanCache.shouldUseMobileSafetyWrap(text: text),
                shouldUseMobileSafetyWrap(text: text as NSString, requestedWrap: false)
            )
        }

        let threshold = EditorRuntimeLimits.generatedFileAutoDetectionUTF16Threshold
        let plain = String(repeating: "a line of code\n", count: threshold / 15 + 1)
        let generated = "// @generated\n" + plain
        let tailEdit = plain + "// @generated\n"
        let minified = String(repeating: "x", count: threshold)
        for text in [plain, tailEdit, generated, plain, minified, "// @generated"] {
            XCTAssertEqual(
                MobileDocumentScanCache.isLikelyGeneratedOrMinified(text: text as NSString),
                isLikelyGeneratedOrMinifiedSyntaxText(text as NSString),
                "Mismatch for text starting with \(text.prefix(16))"
            )
        }
    }

    func testLargeSyntaxScrollPolicy() {
        let defaults = UserDefaults.standard
        let syntaxKey = "SettingsLargeFileSyntaxHighlighting"
        let openKey = "SettingsLargeFileOpenMode"
        let previousSyntax = defaults.object(forKey: syntaxKey)
        let previousOpen = defaults.object(forKey: openKey)
        defer {
            if let previousSyntax { defaults.set(previousSyntax, forKey: syntaxKey) }
            else { defaults.removeObject(forKey: syntaxKey) }
            if let previousOpen { defaults.set(previousOpen, forKey: openKey) }
            else { defaults.removeObject(forKey: openKey) }
        }

        defaults.set("minimal", forKey: syntaxKey)
        defaults.set("deferred", forKey: openKey)
        for language in ["swift", "typescript", "python", "html", "json", "csv"] {
            XCTAssertTrue(
                shouldRefreshViewportSyntaxOnScroll(language: language, textLength: 2_500_000),
                "Expected a bounded scrolling highlight pass for \(language)"
            )
        }
        XCTAssertFalse(shouldRefreshViewportSyntaxOnScroll(language: "markdown", textLength: 2_500_000))

        defaults.set("off", forKey: syntaxKey)
        XCTAssertFalse(shouldRefreshViewportSyntaxOnScroll(language: "swift", textLength: 2_500_000))

        defaults.set("minimal", forKey: syntaxKey)
        defaults.set("plainText", forKey: openKey)
        XCTAssertFalse(shouldRefreshViewportSyntaxOnScroll(language: "swift", textLength: 2_500_000))
    }

    func testReadableToolbarGlassUsesSystemAdaptiveNativeGlass() throws {
        let view = UIVisualEffectView()
        IOSReadableGlassAppearance.apply(to: view)

        if #available(iOS 26.0, *) {
            let glass = try XCTUnwrap(view.effect as? UIGlassEffect)
            XCTAssertNil(glass.tintColor)
        } else {
            XCTAssertNotNil(view.effect)
        }
    }

    func testKeyboardAccessoryUsesSharedLiquidGlassPreference() {
        let enabledView = UIVisualEffectView()
        IOSAdaptiveChromePreference.apply(to: enabledView, enabled: true)
        if #available(iOS 26.0, *) {
            XCTAssertTrue(enabledView.effect is UIGlassEffect)
        } else {
            XCTAssertNotNil(enabledView.effect)
        }

        let disabledView = UIVisualEffectView()
        IOSAdaptiveChromePreference.apply(to: disabledView, enabled: false)
        XCTAssertNil(disabledView.effect)
        XCTAssertEqual(disabledView.backgroundColor, .secondarySystemBackground)
    }

    private func editor(
        _ text: String,
        wrap: Bool = false,
        documentID: UUID? = nil,
        documentResourceID: String = "mobile-regression",
        storedCaretLocation: Int? = nil,
        isTabLoadingContent: Bool = false,
        language: String = "plain text",
        isLargeFileMode: Bool = false,
        showKeyboardAccessoryBar: Bool = false,
        softwareKeyboardVisible: Bool = false,
        formattingPreferences: EditorFormattingPreferences = .init(
            boldKeywords: false,
            italicComments: false,
            underlineLinks: false,
            boldMarkdownHeadings: false
        ),
        onTextMutation: ((EditorTextMutation) -> Void)? = nil
    ) -> CustomTextEditor {
        CustomTextEditor(text: .constant(text), document: nil, documentID: documentID,
            documentResourceID: documentResourceID, storedCaretLocation: storedCaretLocation,
            externalEditRevision: 0, language: language, colorScheme: .light,
            ignoreBackgroundOverrides: false,
            fontSize: 16, isLineWrapEnabled: .constant(wrap), isLargeFileMode: isLargeFileMode,
            showsCodeMinimap: false, translucentBackgroundEnabled: false,
            showKeyboardAccessoryBar: showKeyboardAccessoryBar,
            softwareKeyboardVisible: softwareKeyboardVisible, showLineNumbers: true,
            formattingPreferences: formattingPreferences,
            showInvisibleCharacters: false, highlightCurrentLine: false,
            highlightMatchingBrackets: false, showIndentationGuides: false,
            showScopeGuides: false, highlightScopeBackground: false,
            indentStyle: "spaces", indentWidth: 4, autoIndentEnabled: false,
            autoCloseBracketsEnabled: false, highlightRefreshToken: 0,
            isTabLoadingContent: isTabLoadingContent, isReadOnly: false,
            onFontSizeChange: nil, onTextMutation: onTextMutation,
            onShortcutAction: nil)
    }

    private func withEditor(
        _ text: String,
        initiallyWrapped: Bool = false,
        language: String = "plain text",
        showKeyboardAccessoryBar: Bool = false,
        softwareKeyboardVisible: Bool = false,
        body: (LineNumberedTextViewContainer) -> Void
    ) {
        let host = UIHostingController(rootView: editor(
            text,
            wrap: initiallyWrapped,
            language: language,
            showKeyboardAccessoryBar: showKeyboardAccessoryBar,
            softwareKeyboardVisible: softwareKeyboardVisible
        ))
        guard let scene = UIApplication.shared.connectedScenes.compactMap({ $0 as? UIWindowScene }).first else {
            return XCTFail("Missing iPhone window scene")
        }
        let window = UIWindow(windowScene: scene)
        window.frame = scene.coordinateSpace.bounds
        window.rootViewController = host
        window.makeKeyAndVisible()
        host.view.layoutIfNeeded()
        if initiallyWrapped {
            RunLoop.main.run(until: Date().addingTimeInterval(0.2))
            host.rootView = editor(text, wrap: false, language: language)
            host.view.layoutIfNeeded()
        }
        func find(_ view: UIView) -> LineNumberedTextViewContainer? {
            if let container = view as? LineNumberedTextViewContainer { return container }
            return view.subviews.lazy.compactMap(find).first
        }
        guard let container = find(host.view) else { return XCTFail("Missing editor") }
        body(container)
        window.isHidden = true
    }

    func testLargeJSONInstallsCompleteUnicodeBufferWithoutClaimingFocus() async throws {
        try await assertLargeJSONInstallation(
            "[\n" + String(repeating: "{\"name\":\"😀 sample\",\"value\":123},\n", count: 80_000) + "null\n]"
        )
    }

    func testMinifiedJSONInstallsCompleteBufferWithoutBlockingRunLoop() async throws {
        try await assertLargeJSONInstallation(
            "{\"items\":[" + String(repeating: "{\"id\":123,\"text\":\"sample\",\"active\":true},", count: 65_000)
                + "{\"text\":\"😀\"}]}"
        )
    }

    func testChunkedJSONOpeningIncludesDelayedWidthWork() async throws {
        try await assertLargeJSONInstallation(
            "[\n" + String(repeating: "{\"name\":\"😀 sample\",\"value\":123},\n", count: 80_000) + "null\n]",
            largeFileMode: true
        )
    }

    func testExtremelyLongUnicodeJSONBelowSyntaxCutoffRemainsResponsive() async throws {
        try await assertLargeJSONInstallation(
            "\"" + String(repeating: "😀", count: 500_000) + "\"",
            exerciseEditing: true
        )
    }

    func testExtremelyLongUnicodeJSONAboveSyntaxCutoffRemainsResponsive() async throws {
        try await assertLargeJSONInstallation("\"" + String(repeating: "😀", count: 650_000) + "\"")
    }

    func testSegmentedLargeLineMappingPreservesUnicodeAndOriginalBreaks() {
        let source = "pre\u{2029}\n" + String(repeating: "x😀", count: 6_000) + "\rpost"
        let segmented = SegmentedLargeLineText(source: source)
        XCTAssertFalse(segmented.separatorOffsets.isEmpty)
        let displayed = NSMutableString(string: segmented.display)
        for offset in segmented.separatorOffsets.reversed() {
            displayed.deleteCharacters(in: NSRange(location: offset, length: 1))
        }
        XCTAssertEqual(displayed as String, source)
        for separator in segmented.separatorOffsets {
            let raw = SegmentedLargeLineText.sourceOffset(separator, separators: segmented.separatorOffsets)
            XCTAssertEqual(SegmentedLargeLineText.displayOffset(raw, separators: segmented.separatorOffsets), separator + 1)
            XCTAssertEqual(SegmentedLargeLineText.sourceOffset(separator + 1, separators: segmented.separatorOffsets), raw)
        }
    }

    func testSegmentedLargeLineEditorEditsAndCopiesRawText() throws {
        // This is the actual ContentView path for the issue's x-emoji fixture;
        // the legacy TextKit 1 editor is no longer selected for this document.
        final class TextBox { var value: String; init(_ value: String) { self.value = value } }
        let original = "\"" + String(repeating: "x😀", count: 500_000) + "\""
        let box = TextBox(original)
        let documentID = UUID()
        var mutationCount = 0
        let applyMutation: (EditorTextMutation) -> Void = { mutation in
            XCTAssertEqual(mutation.documentID, documentID)
            box.value = (box.value as NSString).replacingCharacters(in: mutation.range, with: mutation.replacement)
            mutationCount += 1
        }
        var shortcutAction: EditorShortcutAction?
        let binding = Binding<String>(get: { box.value }, set: { box.value = $0 })
        let editor = SegmentedLargeLineEditor(
            text: binding,
            documentID: documentID,
            documentResourceID: "segmented-test",
            storedCaretLocation: nil,
            colorScheme: .light,
            formattingPreferences: EditorFormattingPreferences(
                boldKeywords: false,
                italicComments: false,
                underlineLinks: false,
                boldMarkdownHeadings: false
            ),
            ignoreBackgroundOverrides: false,
            fontSize: 14,
            isReadOnly: false,
            showKeyboardAccessoryBar: false,
            softwareKeyboardVisible: false,
            onTextMutation: applyMutation,
            onShortcutAction: { shortcutAction = $0 }
        )
        let openingProbe = OpeningProbe()
        openingProbe.start()
        let host = UIHostingController(rootView: editor)
        let scene = try XCTUnwrap(UIApplication.shared.connectedScenes.compactMap { $0 as? UIWindowScene }.first)
        let window = UIWindow(windowScene: scene)
        window.frame = scene.coordinateSpace.bounds
        window.rootViewController = host
        window.makeKeyAndVisible()
        defer { window.isHidden = true }
        host.view.layoutIfNeeded()
        RunLoop.main.run(until: Date().addingTimeInterval(0.05))
        openingProbe.stop()
        XCTAssertLessThan(openingProbe.longestGap, 1.0)
        func find(_ view: UIView) -> SegmentedLargeLineInputView? {
            if let input = view as? SegmentedLargeLineInputView { return input }
            return view.subviews.lazy.compactMap(find).first
        }
        let input = try XCTUnwrap(find(host.view))
        XCTAssertNotNil(input.textLayoutManager)
        let newTabCommand = try XCTUnwrap((input.keyCommands ?? []).first {
            $0.input == "t" && $0.modifierFlags == .command
        })
        input.handleConfiguredAppShortcut(newTabCommand)
        XCTAssertEqual(shortcutAction, .newTab)
        XCTAssertGreaterThan(input.text.utf16.count, original.utf16.count)
        XCTAssertEqual(input.accessibilityValue, original)
        let started = ProcessInfo.processInfo.systemUptime
        input.selectedRange = NSRange(location: 1, length: 0)
        XCTAssertTrue(input.becomeFirstResponder())
        input.insertText("z")
        XCTAssertEqual((box.value as NSString).substring(to: 3), "\"zx")
        XCTAssertEqual((box.value as NSString).length, (original as NSString).length + 1)
        XCTAssertLessThan(ProcessInfo.processInfo.systemUptime - started, 5)
        let breakOffset = try XCTUnwrap(SegmentedLargeLineText(source: box.value).separatorOffsets.first)
        let displayBeforeCopy = try XCTUnwrap(input.text)
        let copyBreakIndex = String.Index(utf16Offset: breakOffset, in: displayBeforeCopy)
        let copyRange = NSRange(
            displayBeforeCopy.index(before: copyBreakIndex)..<displayBeforeCopy.index(copyBreakIndex, offsetBy: 2),
            in: displayBeforeCopy
        )
        input.selectedRange = copyRange
        input.copy(nil)
        XCTAssertEqual(UIPasteboard.general.string, input.copiedSource?(copyRange))
        let undoManager = try XCTUnwrap(input.undoManager)
        XCTAssertTrue(undoManager.canUndo)
        undoManager.undo()
        XCTAssertEqual((box.value as NSString).length, (original as NSString).length)
        XCTAssertGreaterThanOrEqual(mutationCount, 2)
        XCTAssertEqual((box.value as NSString).substring(to: 2), "\"x")
        input.selectedRange = NSRange(location: 1, length: 0)
        let largeInsertion = String(repeating: "q😀", count: 10_000)
        let insertionStart = ProcessInfo.processInfo.systemUptime
        input.insertText(largeInsertion)
        XCTAssertLessThan(ProcessInfo.processInfo.systemUptime - insertionStart, 1.0)
        XCTAssertEqual((box.value as NSString).length, (original as NSString).length + (largeInsertion as NSString).length)
        XCTAssertNotNil(input.textLayoutManager)
        XCTAssertGreaterThan(input.text.utf16.count - (box.value as NSString).length, 1)
        undoManager.undo()
        XCTAssertEqual((box.value as NSString).length, (original as NSString).length)
        let initialBreak = try XCTUnwrap(SegmentedLargeLineText(source: box.value).separatorOffsets.first)
        let displayBeforeCut = try XCTUnwrap(input.text)
        let cutBreakIndex = String.Index(utf16Offset: initialBreak, in: displayBeforeCut)
        let cutRange = NSRange(
            displayBeforeCut.index(before: cutBreakIndex)..<displayBeforeCut.index(cutBreakIndex, offsetBy: 2),
            in: displayBeforeCut
        )
        input.selectedRange = cutRange
        let selectedSource = try XCTUnwrap(input.copiedSource?(cutRange))
        let selectedLength = (selectedSource as NSString).length
        input.cut(nil)
        XCTAssertEqual((box.value as NSString).length, (original as NSString).length - selectedLength)
        XCTAssertFalse(box.value.contains(SegmentedLargeLineText.separator))
        XCTAssertEqual(UIPasteboard.general.string, selectedSource)
        XCTAssertTrue(input.isFirstResponder)
        XCTAssertEqual(input.selectedRange.length, 0)
        input.paste(nil)
        XCTAssertTrue(box.value == original, "Cut and paste across a display-only break must preserve original bytes")
        let external = "external\n" + String(repeating: "x😀", count: 500_000)
        box.value = external
        host.rootView = SegmentedLargeLineEditor(
            text: binding,
            documentID: documentID,
            documentResourceID: "segmented-external",
            storedCaretLocation: nil,
            colorScheme: .light,
            formattingPreferences: EditorFormattingPreferences(
                boldKeywords: false,
                italicComments: false,
                underlineLinks: false,
                boldMarkdownHeadings: false
            ),
            ignoreBackgroundOverrides: false,
            fontSize: 14,
            isReadOnly: false,
            showKeyboardAccessoryBar: false,
            softwareKeyboardVisible: false,
            onTextMutation: applyMutation,
            onShortcutAction: nil
        )
        let reloadDeadline = Date().addingTimeInterval(2)
        while !(find(host.view)?.accessibilityValue as? String ?? "").hasPrefix("external"), Date() < reloadDeadline {
            RunLoop.main.run(until: Date().addingTimeInterval(0.01))
        }
        let refreshed = try XCTUnwrap(find(host.view))
        XCTAssertEqual((refreshed.accessibilityValue ?? "").prefix(8), "external")
        XCTAssertEqual((refreshed.accessibilityValue ?? "").utf16.count, external.utf16.count)
        XCTAssertNotNil(refreshed.textLayoutManager)
    }

    func testPathologicalGeneratedSwiftLineUsesSafetyWrap() async throws {
        try await assertLargeJSONInstallation(
            "//" + String(repeating: "W", count: 500_000),
            language: "swift"
        )
    }

    func testPathologicalUnicodeLineWithStandardOpenModeRemainsResponsive() async throws {
        try await assertLargeJSONInstallation(
            "\"" + String(repeating: "😀", count: 500_000) + "\"",
            openMode: "standard"
        )
    }

    func testOpeningProbeIncludesWorkBeforeFirstRunLoopTick() {
        let probe = OpeningProbe()
        probe.start()
        // Deliberately block only this test to prove the measurement cannot omit
        // synchronous presentation simply because its timer has not fired yet.
        Thread.sleep(forTimeInterval: 0.03)
        probe.stop()
        XCTAssertGreaterThanOrEqual(probe.longestGap, 0.03)
        XCTAssertGreaterThanOrEqual(probe.elapsed, probe.longestGap)
    }

    private func hideKeyboardButton(in view: UIView) -> UIButton? {
        if let button = view as? UIButton, button.accessibilityIdentifier == "keyboard-hide" {
            return button
        }
        return view.subviews.lazy.compactMap { self.hideKeyboardButton(in: $0) }.first
    }

    private func buttonIdentifiers(in view: UIView) -> [String] {
        ((view as? UIButton)?.accessibilityIdentifier.map { [$0] } ?? []) +
            view.subviews.flatMap { buttonIdentifiers(in: $0) }
    }

    func testPhoneKeyboardBarOffersHideKeyboard() {
        let editor = EditorInputTextView(frame: .zero, textContainer: nil)
        let overlayButton = hideKeyboardButton(in: editor.makeKeyboardAccessoryView(isEditorOverlay: true))
        XCTAssertNotNil(overlayButton)
        XCTAssertEqual(
            overlayButton?.accessibilityLabel,
            NSLocalizedString("Hide Keyboard", comment: "Keyboard accessory button that dismisses the software keyboard")
        )
        // iPad's input accessory keeps the system keyboard's own dismiss key.
        XCTAssertNil(hideKeyboardButton(in: editor.makeKeyboardAccessoryView(isEditorOverlay: false)))
    }

    func testHideKeyboardButtonResignsTheEditor() throws {
        try XCTSkipIf(UIDevice.current.userInterfaceIdiom != .phone, "iPad intentionally uses the native input accessory, not the phone overlay")
        withEditor("Short note", showKeyboardAccessoryBar: true, softwareKeyboardVisible: true) { container in
            let view = container.textView
            XCTAssertTrue(view.becomeFirstResponder())
            guard let overlay = container.keyboardAccessoryOverlay, let button = hideKeyboardButton(in: overlay) else {
                return XCTFail("Missing Hide Keyboard button in the editor keyboard overlay")
            }
            button.sendActions(for: .touchUpInside)
            XCTAssertFalse(view.isFirstResponder)
            XCTAssertTrue(overlay.isHidden)
        }
    }

    func testFocusedEditorExposesConfiguredAppShortcuts() {
        let editor = EditorInputTextView(frame: .zero, textContainer: nil)
        var receivedAction: EditorShortcutAction?
        editor.onConfiguredAppShortcut = { receivedAction = $0 }
        let commands = editor.keyCommands ?? []
        let bridgeCommands = KeyboardCommandView().keyCommands ?? []
        for action in EditorShortcutAction.allCases {
            let shortcut = action.defaultShortcut
            var flags: UIKeyModifierFlags = []
            if shortcut.modifiers.contains(.command) { flags.insert(.command) }
            if shortcut.modifiers.contains(.shift) { flags.insert(.shift) }
            if shortcut.modifiers.contains(.alternate) { flags.insert(.alternate) }
            if shortcut.modifiers.contains(.control) { flags.insert(.control) }
            let matches = commands.filter {
                $0.input == shortcut.key &&
                $0.modifierFlags == flags
            }
            XCTAssertEqual(matches.count, 1, "Focused-editor shortcut must have one owner: \(action.title)")
            XCTAssertEqual(bridgeCommands.filter {
                $0.input == shortcut.key && $0.modifierFlags == flags
            }.count, 1, "Unfocused shortcut bridge must match: \(action.title)")
            XCTAssertEqual(matches.first.flatMap { KeyboardCommandView.configuredAction(for: $0) }, action)
        }
        let newTabCommand = try? XCTUnwrap(commands.first {
            $0.input == "t" && $0.modifierFlags == .command
        })
        if let newTabCommand {
            editor.handleConfiguredAppShortcut(newTabCommand)
            XCTAssertEqual(receivedAction, .newTab)
        }
    }

    func testFocusedEditorUsesUpdatedShortcutPreference() {
        let key = ShortcutPreferences.storageKey(for: .quickOpen)
        let previous = UserDefaults.standard.object(forKey: key)
        defer {
            if let previous { UserDefaults.standard.set(previous, forKey: key) }
            else { UserDefaults.standard.removeObject(forKey: key) }
        }
        let editor = EditorInputTextView(frame: .zero, textContainer: nil)
        UserDefaults.standard.set("cmd+shift+9", forKey: key)
        let command = editor.keyCommands?.first {
            $0.input == "9" && $0.modifierFlags == [.command, .shift]
        }
        XCTAssertNotNil(command)
        var receivedAction: EditorShortcutAction?
        editor.onConfiguredAppShortcut = { receivedAction = $0 }
        if let command { editor.handleConfiguredAppShortcut(command) }
        XCTAssertEqual(receivedAction, .quickOpen)
    }

    func testConfiguredShortcutCannotReplaceFocusedEditorCopy() {
        let key = ShortcutPreferences.storageKey(for: .quickOpen)
        let previous = UserDefaults.standard.object(forKey: key)
        defer {
            if let previous { UserDefaults.standard.set(previous, forKey: key) }
            else { UserDefaults.standard.removeObject(forKey: key) }
        }
        UserDefaults.standard.set("cmd+c", forKey: key)
        let editor = EditorInputTextView(frame: .zero, textContainer: nil)
        let copyCommands = (editor.keyCommands ?? []).filter {
            $0.input == "c" && $0.modifierFlags == .command
        }
        XCTAssertEqual(copyCommands.count, 1)
        XCTAssertNil(copyCommands.first.flatMap { KeyboardCommandView.configuredAction(for: $0) })
        XCTAssertFalse((KeyboardCommandView().keyCommands ?? []).contains {
            $0.input == "c" && $0.modifierFlags == .command
        })
    }

    private func assertLargeJSONInstallation(
        _ source: String,
        largeFileMode: Bool = false,
        language: String = "json",
        openMode: String = "deferred",
        exerciseEditing: Bool = false
    ) async throws {
        executionTimeAllowance = 60
        let defaults = UserDefaults.standard
        let key = "SettingsLargeFileOpenMode"
        let previous = defaults.object(forKey: key)
        defaults.set(openMode, forKey: key)
        defer {
            if let previous { defaults.set(previous, forKey: key) }
            else { defaults.removeObject(forKey: key) }
        }
        let probe = OpeningProbe()
        probe.start()
        defer { probe.stop() }
        // Ordinary multi-megabyte documents do not use the 100 MB large-file flag.
        let host = UIHostingController(rootView: editor(source, language: language, isLargeFileMode: largeFileMode))
        let scene = try XCTUnwrap(UIApplication.shared.connectedScenes.compactMap { $0 as? UIWindowScene }.first)
        let window = UIWindow(windowScene: scene)
        window.frame = scene.coordinateSpace.bounds
        window.rootViewController = host
        window.makeKeyAndVisible()
        defer { window.isHidden = true }
        host.view.layoutIfNeeded()
        func find(_ view: UIView) -> LineNumberedTextViewContainer? {
            if let container = view as? LineNumberedTextViewContainer { return container }
            return view.subviews.lazy.compactMap(find).first
        }
        let container = try XCTUnwrap(find(host.view))
        let coordinator = try XCTUnwrap(container.textView.delegate as? CustomTextEditor.Coordinator)
        let expectedLength = (source as NSString).length
        let presentation = probe.elapsed
        while container.textView.textStorage.length < expectedLength, probe.elapsed < 30 {
            try await Task.sleep(nanoseconds: 10_000_000)
        }
        let bufferInstalled = probe.elapsed
        while coordinator.hasPendingLargeTextWork, probe.elapsed < 30 {
            try await Task.sleep(nanoseconds: 10_000_000)
        }
        let widthSettled = probe.elapsed
        host.view.layoutIfNeeded()
        // Display-link callbacks are display opportunities, not a physical
        // first-pixel measurement. Include two after the final width/layout work.
        let targetFrames = probe.displayTicks + 2
        while probe.displayTicks < targetFrames, probe.elapsed < 30 {
            try await Task.sleep(nanoseconds: 10_000_000)
        }
        probe.stop()
        let metrics: [String: Any] = [
            "utf8Bytes": source.utf8.count, "utf16Units": expectedLength,
            "largeFileMode": largeFileMode, "presentationSeconds": presentation,
            "bufferInstalledSeconds": bufferInstalled, "widthSettledSeconds": widthSettled,
            "firstDisplayTickSeconds": probe.firstDisplayTick ?? -1,
            "settledDisplaySeconds": probe.elapsed, "longestMainRunLoopGapSeconds": probe.longestGap,
            "displayTicks": probe.displayTicks, "widthWorkStillPending": coordinator.hasPendingLargeTextWork
        ]
        let attachment = XCTAttachment(data: try JSONSerialization.data(withJSONObject: metrics, options: [.prettyPrinted, .sortedKeys]), uniformTypeIdentifier: "public.json")
        attachment.name = "Editor opening responsiveness"
        attachment.lifetime = .keepAlways
        add(attachment)
        XCTAssertFalse(coordinator.hasPendingLargeTextWork, "Opening includes delayed width work")
        XCTAssertGreaterThanOrEqual(probe.displayTicks, targetFrames, "Include post-layout display cycles")
        XCTAssertTrue(container.textView.text == source, "The complete document must survive chunk installation")
        XCTAssertTrue(container.textView.isEditable)
        XCTAssertFalse(container.textView.isFirstResponder)
        if shouldUseMobileSafetyWrap(text: source as NSString, requestedWrap: false) {
            XCTAssertEqual(container.textView.textContainer.lineBreakMode, .byCharWrapping)
            XCTAssertTrue(container.textView.textContainer.widthTracksTextView)
            XCTAssertFalse(container.horizontalScrollView.isScrollEnabled)
            XCTAssertFalse((container.textView.accessibilityHint ?? "").isEmpty)
        }
        XCTAssertLessThan(probe.elapsed, 30, "Presentation, installation and delayed layout must finish")
        XCTAssertLessThan(probe.longestGap, 1.0, "The entire opening interval must yield to the main run loop")
        if exerciseEditing {
            let editingStart = ProcessInfo.processInfo.systemUptime
            container.textView.selectedRange = NSRange(location: 1, length: 0)
            XCTAssertTrue(container.textView.becomeFirstResponder())
            container.textView.insertText("x")
            XCTAssertEqual(container.textView.textStorage.length, expectedLength + 1)
            let undoManager = try XCTUnwrap(container.textView.undoManager)
            XCTAssertTrue(undoManager.canUndo)
            undoManager.undo()
            XCTAssertEqual(container.textView.text, source)
            undoManager.redo()
            XCTAssertEqual(container.textView.textStorage.length, expectedLength + 1)
            XCTAssertLessThan(
                ProcessInfo.processInfo.systemUptime - editingStart, 5,
                "Selection, focus, insertion and undo/redo must remain interactive"
            )
        }
    }

    @MainActor
    private final class OpeningProbe: NSObject {
        private var timer: Timer?
        private var displayLink: CADisplayLink?
        private var startedAt = ProcessInfo.processInfo.systemUptime
        private var previousTick = ProcessInfo.processInfo.systemUptime
        private var stoppedAt: TimeInterval?
        private(set) var longestGap = 0.0
        private(set) var displayTicks = 0
        private(set) var firstDisplayTick: TimeInterval?
        var elapsed: TimeInterval { (stoppedAt ?? ProcessInfo.processInfo.systemUptime) - startedAt }

        func start() {
            startedAt = ProcessInfo.processInfo.systemUptime
            previousTick = startedAt
            let timer = Timer(timeInterval: 0.01, repeats: true) { [weak self] _ in
                MainActor.assumeIsolated { self?.tick() }
            }
            self.timer = timer
            RunLoop.main.add(timer, forMode: .common)
            let link = CADisplayLink(target: self, selector: #selector(displayTick))
            displayLink = link
            link.add(to: .main, forMode: .common)
        }

        private func tick() {
            let now = ProcessInfo.processInfo.systemUptime
            longestGap = max(longestGap, now - previousTick)
            previousTick = now
        }

        @objc private func displayTick() {
            if firstDisplayTick == nil { firstDisplayTick = elapsed }
            displayTicks += 1
        }

        func stop() {
            guard stoppedAt == nil else { return }
            tick()
            stoppedAt = ProcessInfo.processInfo.systemUptime
            timer?.invalidate()
            timer = nil
            displayLink?.invalidate()
            displayLink = nil
        }
    }

    func testUnwrappedLongLineKeepsLastGlyphReachable() {
        withEditor(String(repeating: "W", count: 5_000)) { container in
            let view = container.textView
            view.layoutManager.ensureLayout(for: view.textContainer)
            let last = view.layoutManager.glyphIndexForCharacter(at: view.textStorage.length - 1)
            let rect = view.layoutManager.boundingRect(forGlyphRange: NSRange(location: last, length: 1), in: view.textContainer)
            XCTAssertGreaterThan(rect.width, 0, "The final character must not be clipped away")
            XCTAssertLessThanOrEqual(rect.maxX, view.textContainer.size.width)
            XCTAssertGreaterThan(view.textContainer.size.width, 40_000)
        }
    }

    func testUnwrappedTextRendersAcrossViewportAfterHorizontalScroll() {
        assertUnwrappedViewportRenders(language: "markdown", initiallyWrapped: true)
    }

    func testUnwrappedHTMLRendersAcrossViewportWithoutKeyboard() {
        assertUnwrappedViewportRenders(language: "html", initiallyWrapped: false)
    }

    private func assertUnwrappedViewportRenders(language: String, initiallyWrapped: Bool) {
        let row = language == "html"
            ? "<a href=\"https://example.com/" + String(repeating: "long-path/", count: 100) + "\">Link</a>\n"
            : "### " + String(repeating: "**Wissenschaftliche Prüfung** und öffentliche Darstellung ", count: 20) + "\n"
        withEditor(String(repeating: row, count: 200), initiallyWrapped: initiallyWrapped, language: language) { container in
            let view = container.textView
            RunLoop.main.run(until: Date().addingTimeInterval(1.0))
            view.textColor = .black
            view.backgroundColor = .white
            view.textStorage.addAttribute(.foregroundColor, value: UIColor.black,
                                          range: NSRange(location: 0, length: view.textStorage.length))
            XCTAssertFalse(view.isFirstResponder)
            for offset: CGFloat in [0, 100, 220] {
                view.setEditorContentOffset(CGPoint(x: offset, y: 300), animated: false)
                view.setNeedsLayout()
                container.layoutIfNeeded()
                RunLoop.main.run(until: Date().addingTimeInterval(0.1))
                XCTAssertEqual(view.editorContentOffset.x, offset, accuracy: 0.5, "Horizontal scrolling must retain its offset")
                XCTAssertEqual(view.contentOffset.x, 0, accuracy: 0.5, "Only the outer viewport owns horizontal scrolling")
                XCTAssertGreaterThanOrEqual(view.bounds.width, view.textContainer.size.width)
                let renderer = UIGraphicsImageRenderer(bounds: container.bounds)
                let snapshot = renderer.image { _ in
                    container.drawHierarchy(in: container.bounds, afterScreenUpdates: true)
                }
                let attachment = XCTAttachment(image: snapshot)
                attachment.name = "No wrap horizontal offset \(offset)"
                attachment.lifetime = .keepAlways
                self.add(attachment)
                guard let image = snapshot.cgImage else {
                    return XCTFail("Missing rendered pixels")
                }
                var pixels = [UInt8](repeating: 255, count: image.width * image.height * 4)
                let context = CGContext(data: &pixels, width: image.width, height: image.height,
                    bitsPerComponent: 8, bytesPerRow: image.width * 4,
                    space: CGColorSpaceCreateDeviceRGB(), bitmapInfo: CGImageAlphaInfo.premultipliedLast.rawValue)!
                context.draw(image, in: CGRect(x: 0, y: 0, width: image.width, height: image.height))
                let scale = snapshot.scale
                let region = CGRect(x: container.bounds.width - 70, y: 15, width: 40, height: 150)
                var inkPixels = 0
                for y in Int(region.minY * scale)..<Int(region.maxY * scale) {
                    for x in Int(region.minX * scale)..<Int(region.maxX * scale) {
                        let index = y * image.width * 4 + x * 4
                        if pixels[index] < 100 && pixels[index + 1] < 100 && pixels[index + 2] < 100 {
                            inkPixels += 1
                        }
                    }
                }
                XCTAssertGreaterThan(inkPixels, 100, "Text must reach the right viewport edge at offset \(offset)")
            }
        }
    }

    func testLargeDocumentModeRespectsEnabledLineWrap() throws {
        let host = UIHostingController(rootView: editor(
            String(repeating: "wrapped text ", count: 2_000),
            wrap: true,
            isLargeFileMode: true
        ))
        let scene = try XCTUnwrap(
            UIApplication.shared.connectedScenes.compactMap { $0 as? UIWindowScene }.first
        )
        let window = UIWindow(windowScene: scene)
        window.frame = scene.coordinateSpace.bounds
        window.rootViewController = host
        window.makeKeyAndVisible()
        host.view.layoutIfNeeded()

        func findEditor(in view: UIView) -> EditorInputTextView? {
            if let editor = view as? EditorInputTextView { return editor }
            return view.subviews.lazy.compactMap { findEditor(in: $0) }.first
        }
        let textView = try XCTUnwrap(findEditor(in: host.view))

        XCTAssertEqual(textView.textContainer.lineBreakMode, .byWordWrapping)
        XCTAssertTrue(textView.textContainer.widthTracksTextView)
        XCTAssertLessThan(textView.textContainer.size.width, 1_000)
        window.isHidden = true
    }

    func testLargeWrappedHTMLResponsiveInstallStaysWithinBudget() async throws {
        let defaults = UserDefaults.standard
        let key = "SettingsLargeFileOpenMode"
        let previousMode = defaults.object(forKey: key)
        defaults.set("deferred", forKey: key)
        defer {
            if let previousMode { defaults.set(previousMode, forKey: key) }
            else { defaults.removeObject(forKey: key) }
        }
        let row = "<article class=\"item\"><a href=\"https://example.com/path\">Large HTML row</a></article>\n"
        // Match the 10–20 MB documents reported on iPhone rather than testing
        // only a small file that happens to cross the responsive-mode cutoff.
        let source = String(repeating: row, count: 180_000)
        let expectedLength = (source as NSString).length
        let started = ProcessInfo.processInfo.systemUptime
        let host = UIHostingController(rootView: editor(
            source,
            wrap: true,
            language: "html",
            isLargeFileMode: true
        ))
        let scene = try XCTUnwrap(
            UIApplication.shared.connectedScenes.compactMap { $0 as? UIWindowScene }.first
        )
        let window = UIWindow(windowScene: scene)
        window.frame = scene.coordinateSpace.bounds
        window.rootViewController = host
        window.makeKeyAndVisible()
        host.view.layoutIfNeeded()

        func findEditor(in view: UIView) -> EditorInputTextView? {
            if let editor = view as? EditorInputTextView { return editor }
            return view.subviews.lazy.compactMap { findEditor(in: $0) }.first
        }
        let textView = try XCTUnwrap(findEditor(in: host.view))
        let deadline = Date().addingTimeInterval(8)
        while textView.textStorage.length < expectedLength, Date() < deadline {
            try await Task.sleep(for: .milliseconds(20))
        }
        let elapsed = ProcessInfo.processInfo.systemUptime - started

        XCTAssertEqual(textView.textStorage.length, expectedLength)
        XCTAssertLessThan(elapsed, 3.0, "Responsive installation took \(elapsed)s")
        XCTAssertEqual(textView.textContainer.lineBreakMode, .byWordWrapping)
        window.isHidden = true
    }

    func testChunkedNoWrapInstallKeepsLongLinesHorizontallyReachable() async throws {
        let defaults = UserDefaults.standard
        let key = "SettingsLargeFileOpenMode"
        let previousMode = defaults.object(forKey: key)
        defaults.set("deferred", forKey: key)
        defer {
            if let previousMode { defaults.set(previousMode, forKey: key) }
            else { defaults.removeObject(forKey: key) }
        }

        let longLine = String(repeating: "W", count: 5_000)
        let source = longLine + "\n" + String(repeating: "short line\n", count: 110_000)
        let expectedLength = (source as NSString).length
        let host = UIHostingController(rootView: editor(
            source,
            wrap: false,
            language: "markdown",
            isLargeFileMode: true
        ))
        let scene = try XCTUnwrap(
            UIApplication.shared.connectedScenes.compactMap { $0 as? UIWindowScene }.first
        )
        let window = UIWindow(windowScene: scene)
        window.frame = scene.coordinateSpace.bounds
        window.rootViewController = host
        window.makeKeyAndVisible()
        host.view.layoutIfNeeded()

        func findEditor(in view: UIView) -> EditorInputTextView? {
            if let editor = view as? EditorInputTextView { return editor }
            return view.subviews.lazy.compactMap { findEditor(in: $0) }.first
        }
        let textView = try XCTUnwrap(findEditor(in: host.view))
        let deadline = Date().addingTimeInterval(5)
        while textView.textStorage.length < expectedLength, Date() < deadline {
            try await Task.sleep(for: .milliseconds(20))
        }
        textView.layoutIfNeeded()

        XCTAssertEqual(textView.textStorage.length, expectedLength)
        XCTAssertEqual(textView.textContainer.lineBreakMode, .byClipping)
        XCTAssertFalse(textView.textContainer.widthTracksTextView)
        XCTAssertGreaterThan(textView.textContainer.size.width, 40_000)
        let horizontalScrollView = try XCTUnwrap(textView.editorContainer?.horizontalScrollView)
        textView.editorContainer?.layoutIfNeeded()
        XCTAssertGreaterThan(horizontalScrollView.contentSize.width, horizontalScrollView.bounds.width)
        XCTAssertTrue(horizontalScrollView.isScrollEnabled)
        XCTAssertTrue(horizontalScrollView.showsHorizontalScrollIndicator)
        XCTAssertEqual(textView.bounds.width, horizontalScrollView.contentSize.width, accuracy: 1)
        window.isHidden = true
    }

    func testChunkedNoWrapCaretRestoreStartsAtLeadingEdge() async throws {
        let defaults = UserDefaults.standard
        let key = "SettingsLargeFileOpenMode"
        let previousMode = defaults.object(forKey: key)
        defaults.set("deferred", forKey: key)
        defer {
            if let previousMode { defaults.set(previousMode, forKey: key) }
            else { defaults.removeObject(forKey: key) }
        }

        let longLine = String(repeating: "W", count: 5_000)
        let source = longLine + "\n" + String(repeating: "short line\n", count: 110_000)
        let expectedLength = (source as NSString).length
        let host = UIHostingController(rootView: editor(
            source,
            wrap: false,
            storedCaretLocation: 4_500,
            language: "markdown",
            isLargeFileMode: true
        ))
        let scene = try XCTUnwrap(
            UIApplication.shared.connectedScenes.compactMap { $0 as? UIWindowScene }.first
        )
        let window = UIWindow(windowScene: scene)
        window.frame = scene.coordinateSpace.bounds
        window.rootViewController = host
        window.makeKeyAndVisible()
        host.view.layoutIfNeeded()

        func findEditor(in view: UIView) -> EditorInputTextView? {
            if let editor = view as? EditorInputTextView { return editor }
            return view.subviews.lazy.compactMap { findEditor(in: $0) }.first
        }
        let textView = try XCTUnwrap(findEditor(in: host.view))
        let deadline = Date().addingTimeInterval(5)
        while textView.textStorage.length < expectedLength, Date() < deadline {
            try await Task.sleep(for: .milliseconds(20))
        }
        // Allow the immediate syntax pass to apply and restore its viewport.
        try await Task.sleep(for: .milliseconds(100))
        textView.layoutIfNeeded()

        XCTAssertEqual(textView.textStorage.length, expectedLength)
        XCTAssertEqual(textView.selectedRange.location, 4_500)
        XCTAssertEqual(textView.contentOffset.x, 0, accuracy: 0.5)
        XCTAssertGreaterThan(textView.textContainer.size.width, 40_000)
        window.isHidden = true
    }

    func testLineWrapChangeAppliesWhilePhoneKeyboardIsActiveAndPersistsAfterDismissal() async throws {
        func root(wrapEnabled: Bool, keyboardVisible: Bool) -> CustomTextEditor {
            CustomTextEditor(
                text: .constant(String(repeating: "keyboard wrap transition ", count: 500)),
                document: nil,
                documentID: nil,
                documentResourceID: "keyboard-wrap-transition",
                storedCaretLocation: nil,
                externalEditRevision: 0,
                language: "html",
                colorScheme: .light,
                ignoreBackgroundOverrides: false,
                fontSize: 16,
                isLineWrapEnabled: .constant(wrapEnabled),
                isLargeFileMode: false,
                showsCodeMinimap: false,
                translucentBackgroundEnabled: false,
                showKeyboardAccessoryBar: true,
                softwareKeyboardVisible: keyboardVisible,
                showLineNumbers: true,
                formattingPreferences: .init(
                    boldKeywords: false,
                    italicComments: false,
                    underlineLinks: false,
                    boldMarkdownHeadings: false
                ),
                showInvisibleCharacters: false,
                highlightCurrentLine: false,
                highlightMatchingBrackets: false,
                showIndentationGuides: false,
                showScopeGuides: false,
                highlightScopeBackground: false,
                indentStyle: "spaces",
                indentWidth: 4,
                autoIndentEnabled: false,
                autoCloseBracketsEnabled: false,
                highlightRefreshToken: 0,
                isTabLoadingContent: false,
                isReadOnly: false,
                onFontSizeChange: nil,
                onTextMutation: nil,
                onShortcutAction: nil
            )
        }

        let host = UIHostingController(rootView: root(wrapEnabled: false, keyboardVisible: true))
        let scene = try XCTUnwrap(
            UIApplication.shared.connectedScenes.compactMap { $0 as? UIWindowScene }.first
        )
        let window = UIWindow(windowScene: scene)
        window.frame = scene.coordinateSpace.bounds
        window.rootViewController = host
        window.makeKeyAndVisible()
        defer { window.isHidden = true }
        host.view.layoutIfNeeded()

        func findEditor(in view: UIView) -> EditorInputTextView? {
            if let editor = view as? EditorInputTextView { return editor }
            return view.subviews.lazy.compactMap { findEditor(in: $0) }.first
        }
        let textView = try XCTUnwrap(findEditor(in: host.view))
        XCTAssertTrue(textView.becomeFirstResponder())
        XCTAssertEqual(textView.textContainer.lineBreakMode, .byClipping)

        textView.setEditorContentOffset(CGPoint(x: 220, y: 0), animated: false)
        XCTAssertEqual(textView.editorContentOffset.x, 220, accuracy: 0.5)
        // Supply a changed configuration value. Mutating a plain reference
        // captured by Binding.get does not invalidate SwiftUI's representable.
        host.rootView = root(wrapEnabled: true, keyboardVisible: true)
        for _ in 0..<5 { host.view.layoutIfNeeded(); try await Task.sleep(for: .milliseconds(10)) }

        XCTAssertEqual(textView.textContainer.lineBreakMode, .byWordWrapping)
        XCTAssertTrue(textView.textContainer.widthTracksTextView)
        XCTAssertEqual(textView.editorContentOffset.x, 0, accuracy: 0.5)
        XCTAssertEqual(textView.bounds.width, textView.editorViewport.width, accuracy: 1)
        XCTAssertFalse(textView.editorContainer?.horizontalScrollView.isScrollEnabled ?? true)

        _ = textView.resignFirstResponder()
        host.rootView = root(wrapEnabled: true, keyboardVisible: false)
        for _ in 0..<5 { host.view.layoutIfNeeded(); try await Task.sleep(for: .milliseconds(10)) }

        XCTAssertEqual(textView.textContainer.lineBreakMode, .byWordWrapping)
        XCTAssertTrue(textView.textContainer.widthTracksTextView)
    }

    func testHTMLSyntaxHighlightingRendersOnIPhoneAndSupportsLargeViewports() async throws {
        XCTAssertTrue(supportsViewportSyntaxHighlighting(language: "html", textLength: 2_500_000))
        let source = "<!DOCTYPE NETSCAPE-Bookmark-file-1>\n<DL><p><DT><A HREF=\"https://example.com\">Example</A></DL>"
        let host = UIHostingController(
            rootView: editor(source, language: "html", isLargeFileMode: true)
        )
        let scene = try XCTUnwrap(
            UIApplication.shared.connectedScenes.compactMap { $0 as? UIWindowScene }.first
        )
        let window = UIWindow(windowScene: scene)
        window.frame = scene.coordinateSpace.bounds
        window.rootViewController = host
        window.makeKeyAndVisible()
        host.view.layoutIfNeeded()

        func findEditor(in view: UIView) -> EditorInputTextView? {
            if let editor = view as? EditorInputTextView { return editor }
            return view.subviews.lazy.compactMap { findEditor(in: $0) }.first
        }
        let textView = try XCTUnwrap(findEditor(in: host.view))
        let deadline = Date().addingTimeInterval(2)
        var colors: Set<UIColor> = []
        while colors.count < 2, Date() < deadline {
            colors.removeAll()
            textView.textStorage.enumerateAttribute(
                .foregroundColor,
                in: NSRange(location: 0, length: textView.textStorage.length)
            ) { value, _, _ in
                if let color = value as? UIColor { colors.insert(color) }
            }
            if colors.count < 2 {
                try await Task.sleep(nanoseconds: 20_000_000)
            }
        }
        XCTAssertGreaterThanOrEqual(colors.count, 2)
        window.isHidden = true
    }

    func testLinkUnderlineFormattingAppliesOnIPhoneAndIPad() async throws {
        let source = "[Documentation](https://example.com)"
        let host = UIHostingController(rootView: editor(
            source,
            language: "markdown",
            formattingPreferences: .init(
                boldKeywords: false,
                italicComments: false,
                underlineLinks: true,
                boldMarkdownHeadings: false
            )
        ))
        let scene = try XCTUnwrap(
            UIApplication.shared.connectedScenes.compactMap { $0 as? UIWindowScene }.first
        )
        let window = UIWindow(windowScene: scene)
        window.frame = scene.coordinateSpace.bounds
        window.rootViewController = host
        window.makeKeyAndVisible()
        host.view.layoutIfNeeded()

        func findEditor(in view: UIView) -> EditorInputTextView? {
            if let editor = view as? EditorInputTextView { return editor }
            return view.subviews.lazy.compactMap { findEditor(in: $0) }.first
        }
        let textView = try XCTUnwrap(findEditor(in: host.view))
        let linkRange = (source as NSString).range(of: "Documentation")
        let deadline = Date().addingTimeInterval(2)
        var underlineStyle = 0
        while underlineStyle == 0, Date() < deadline {
            underlineStyle = textView.textStorage.attribute(
                .underlineStyle,
                at: linkRange.location,
                effectiveRange: nil
            ) as? Int ?? 0
            if underlineStyle == 0 {
                try await Task.sleep(nanoseconds: 20_000_000)
            }
        }

        XCTAssertEqual(underlineStyle, NSUnderlineStyle.single.rawValue)
        window.isHidden = true
    }

    func testUnwrappedUnicodeLineFitsItsActualTypographicWidth() {
        let source = String(repeating: "漢", count: 5_000)
        withEditor(source) { container in
            let view = container.textView
            let expected = (source as NSString).size(withAttributes: [.font: view.font!]).width
            XCTAssertGreaterThanOrEqual(view.textContainer.size.width, expected)
        }
    }

    func testTableOfContentsJumpCentersAndMarksDistantLineWithoutFocus() {
        var text = ""
        for section in 1...40 {
            text += "## Heading \(section)\n\n"
            text += String(repeating: "Body line for section \(section).\n", count: 12) + "\n"
        }
        let targetLine = 436 // "## Heading 30"
        withEditor(text) { container in
            let view = container.textView
            container.layoutIfNeeded()
            NotificationCenter.default.post(
                name: .moveCursorToLine,
                object: targetLine,
                userInfo: [EditorCommandUserInfo.focusEditor: false]
            )
            RunLoop.main.run(until: Date().addingTimeInterval(0.2))

            let nsText = view.text as NSString
            var location = 0
            for _ in 1..<targetLine {
                location = NSMaxRange(nsText.lineRange(for: NSRange(location: location, length: 0)))
            }
            XCTAssertTrue(nsText.substring(from: location).hasPrefix("## Heading 30\n"))
            XCTAssertEqual(view.selectedRange, NSRange(location: location, length: 0))
            XCTAssertFalse(view.isFirstResponder)
            XCTAssertEqual(view.navigationHighlightLocation, location)

            view.layoutManager.ensureLayout(for: view.textContainer)
            let glyph = view.layoutManager.glyphIndexForCharacter(at: location)
            let lineRect = view.layoutManager.lineFragmentRect(forGlyphAt: glyph, effectiveRange: nil)
            let lineMidY = lineRect.midY + view.textContainerInset.top
            XCTAssertGreaterThan(lineMidY, view.contentOffset.y)
            XCTAssertLessThan(lineMidY, view.contentOffset.y + view.bounds.height)

            view.selectedRange = NSRange(location: location, length: 5)
            XCTAssertNil(view.navigationHighlightLocation)
        }
    }

    func testNoWrapTypingDoesNotJumpViewportWhenCapacityGrows() {
        withEditor(String(repeating: "W", count: 5_000)) { container in
            let view = container.textView
            XCTAssertTrue(view.becomeFirstResponder())
            view.selectedRange = NSRange(location: 0, length: 0)
            view.layoutIfNeeded()
            let initialOffset = view.editorContentOffset

            for _ in 0..<20 {
                view.insertText("x")
                view.layoutIfNeeded()
                XCTAssertEqual(view.editorContentOffset.x, initialOffset.x, accuracy: 0.5)
                XCTAssertEqual(view.editorContentOffset.y, initialOffset.y, accuracy: 0.5)
            }
        }
    }

    func testNoWrapCaretRevealScrollsTheDrawingCanvas() {
        withEditor(String(repeating: "W", count: 500)) { container in
            let view = container.textView
            XCTAssertTrue(view.becomeFirstResponder())
            view.selectedRange = NSRange(location: view.textStorage.length, length: 0)
            view.insertText("x")
            container.layoutIfNeeded()
            view.revealCaretWithContext()
            let caret = view.caretRect(for: view.endOfDocument)
            XCTAssertGreaterThan(view.editorContentOffset.x, 0)
            XCTAssertGreaterThanOrEqual(caret.minX, view.editorViewport.minX - 1)
            XCTAssertLessThanOrEqual(caret.maxX, view.editorViewport.maxX + 1)
            XCTAssertEqual(view.contentOffset.x, 0, accuracy: 0.5)
        }
    }

    func testEmptyNoWrapDocumentDoesNotExposeArbitraryHorizontalCanvas() {
        withEditor("") { container in
            let view = container.textView
            XCTAssertLessThanOrEqual(view.contentSize.width, view.bounds.width + 1)
            XCTAssertFalse(view.alwaysBounceHorizontal)
            XCTAssertFalse(view.showsHorizontalScrollIndicator)
            XCTAssertLessThanOrEqual(container.horizontalScrollView.contentSize.width, container.horizontalScrollView.bounds.width + 1)
        }
    }

    func testBottomInsetReservesThreeLines() {
        withEditor("one\ntwo") { container in
            XCTAssertGreaterThanOrEqual(container.textView.textContainerInset.bottom,
                (container.textView.font?.lineHeight ?? 0) * 3)
        }
    }

    func testPhoneKeyboardToolbarUsesAdaptiveEditorOverlay() throws {
        try XCTSkipIf(UIDevice.current.userInterfaceIdiom != .phone, "iPad intentionally uses the native input accessory, not the phone overlay")
        let defaults = UserDefaults.standard
        let previousValue = defaults.object(forKey: IOSAdaptiveChromePreference.storageKey)
        defaults.set(true, forKey: IOSAdaptiveChromePreference.storageKey)
        defer {
            if let previousValue {
                defaults.set(previousValue, forKey: IOSAdaptiveChromePreference.storageKey)
            } else {
                defaults.removeObject(forKey: IOSAdaptiveChromePreference.storageKey)
            }
        }
        withEditor("Code behind toolbar", showKeyboardAccessoryBar: true, softwareKeyboardVisible: true) { container in
            let view = container.textView
            XCTAssertTrue(view.becomeFirstResponder())
            guard let accessory = container.keyboardAccessoryOverlay,
                  accessory.subviews.count == 1,
                  let glass = accessory.subviews.first as? UIVisualEffectView,
                  let scroll = glass.contentView.subviews.compactMap({ $0 as? UIScrollView }).first else {
                return XCTFail("Missing keyboard glass overlay")
            }
            XCTAssertNil(view.inputAccessoryView, "The keyboard host must not own the phone toolbar")
            XCTAssertTrue(accessory.superview === container)
            XCTAssertFalse(accessory.isOpaque)
            XCTAssertEqual(accessory.backgroundColor, .clear)
            XCTAssertFalse(glass.isOpaque)
            XCTAssertEqual(glass.layer.cornerRadius, 21)
            XCTAssertTrue(glass.clipsToBounds)
            XCTAssertFalse(scroll.isOpaque)
            XCTAssertEqual(scroll.backgroundColor, .clear)
            if #available(iOS 26.0, *) {
                XCTAssertTrue(glass.effect is UIGlassEffect)
            }
        }
    }

    func testPhoneKeyboardToolbarRebuildsWhenLiquidGlassSettingChanges() throws {
        try XCTSkipIf(UIDevice.current.userInterfaceIdiom != .phone, "iPad intentionally uses the native input accessory, not the phone overlay")
        let defaults = UserDefaults.standard
        let previousValue = defaults.object(forKey: IOSAdaptiveChromePreference.storageKey)
        defaults.set(true, forKey: IOSAdaptiveChromePreference.storageKey)
        defer {
            if let previousValue {
                defaults.set(previousValue, forKey: IOSAdaptiveChromePreference.storageKey)
            } else {
                defaults.removeObject(forKey: IOSAdaptiveChromePreference.storageKey)
            }
        }

        withEditor("Code behind toolbar", showKeyboardAccessoryBar: true, softwareKeyboardVisible: true) { container in
            let view = container.textView
            XCTAssertTrue(view.becomeFirstResponder())
            guard let initialGlass = container.keyboardAccessoryOverlay?.subviews.first as? UIVisualEffectView else {
                return XCTFail("Missing initial keyboard glass overlay")
            }
            XCTAssertNotNil(initialGlass.effect)

            defaults.set(false, forKey: IOSAdaptiveChromePreference.storageKey)
            view.setBracketAccessoryVisible(true)
            guard let updatedGlass = container.keyboardAccessoryOverlay?.subviews.first as? UIVisualEffectView else {
                return XCTFail("Missing rebuilt keyboard overlay")
            }
            XCTAssertNil(updatedGlass.effect)
            XCTAssertEqual(updatedGlass.backgroundColor, .secondarySystemBackground)
        }
    }

    func testIPadKeyboardAccessoryDoesNotCoverNativeGlassWithLegacyBlur() {
        guard UIDevice.current.userInterfaceIdiom == .pad else { return }
        withEditor("Code behind toolbar", showKeyboardAccessoryBar: true) { container in
            let view = container.textView
            view.setBracketAccessoryVisible(true)
            guard let accessory = view.inputAccessoryView,
                  let glass = accessory.subviews.first as? UIVisualEffectView else {
                return XCTFail("Missing iPad keyboard glass")
            }
            if #available(iOS 26.0, *) {
                XCTAssertEqual(accessory.subviews.count, 1)
                XCTAssertTrue(glass.effect is UIGlassEffect)
                view.setKeyboardAccessoryBackgroundColor(.red)
                XCTAssertEqual(accessory.backgroundColor, .clear)
            }
        }
    }

    func testKeyboardShortcutActionsFollowTheirVisibilitySetting() {
        let defaults = UserDefaults.standard
        let enabledKey = "SettingsKeyboardShortcutAccessoryBarIOS"
        let actionsKey = KeyboardAccessoryAction.storageKey
        let previousEnabled = defaults.object(forKey: enabledKey)
        let previousActions = defaults.object(forKey: actionsKey)
        defer {
            if let previousEnabled { defaults.set(previousEnabled, forKey: enabledKey) }
            else { defaults.removeObject(forKey: enabledKey) }
            if let previousActions { defaults.set(previousActions, forKey: actionsKey) }
            else { defaults.removeObject(forKey: actionsKey) }
        }
        defaults.set(KeyboardAccessoryAction.storageValue(for: KeyboardAccessoryAction.defaultActions), forKey: actionsKey)
        defaults.set(false, forKey: enabledKey)

        withEditor("Code behind toolbar", showKeyboardAccessoryBar: true, softwareKeyboardVisible: true) { container in
            let view = container.textView
            XCTAssertTrue(view.becomeFirstResponder())
            @MainActor func shortcutButtons(in root: UIView?) -> [UIButton] {
                guard let root else { return [] }
                let current = (root as? UIButton).flatMap {
                    $0.accessibilityIdentifier?.hasPrefix("keyboard-accessory-") == true ? $0 : nil
                }
                return (current.map { [$0] } ?? []) + root.subviews.flatMap { shortcutButtons(in: $0) }
            }
            let accessory = UIDevice.current.userInterfaceIdiom == .phone
                ? container.keyboardAccessoryOverlay : view.inputAccessoryView
            XCTAssertTrue(shortcutButtons(in: accessory).isEmpty)

            defaults.set(true, forKey: enabledKey)
            view.setBracketAccessoryVisible(true)
            let updatedAccessory = UIDevice.current.userInterfaceIdiom == .phone
                ? container.keyboardAccessoryOverlay : view.inputAccessoryView
            XCTAssertFalse(shortcutButtons(in: updatedAccessory).isEmpty)
        }
    }

    func testPhoneKeyboardOverlayRemainsClearAcrossRebuilds() throws {
        try XCTSkipIf(UIDevice.current.userInterfaceIdiom != .phone, "iPad intentionally uses the native input accessory, not the phone overlay")
        withEditor("Code behind toolbar", showKeyboardAccessoryBar: true, softwareKeyboardVisible: true) { container in
            let view = container.textView
            let editorBackground = UIColor(red: 0.92, green: 0.84, blue: 0.96, alpha: 1)
            view.setKeyboardAccessoryBackgroundColor(editorBackground)
            XCTAssertTrue(view.becomeFirstResponder())
            assertAccessoryBackground(container, matches: editorBackground)

            view.setBracketAccessoryVisible(false)
            // With the snippet bar off, the overlay keeps only Hide Keyboard.
            XCTAssertFalse(container.keyboardAccessoryOverlay?.isHidden ?? true)
            XCTAssertEqual(container.keyboardAccessoryOverlay.map { buttonIdentifiers(in: $0) }, ["keyboard-hide"])
            view.setBracketAccessoryVisible(true)
            assertAccessoryBackground(container, matches: editorBackground)
            container.setSoftwareKeyboardVisible(false)
            XCTAssertTrue(container.keyboardAccessoryOverlay?.isHidden ?? true)
        }
    }

    func testKeyboardOverlayAnchorsToKeyboardLayoutGuide() throws {
        try XCTSkipIf(UIDevice.current.userInterfaceIdiom != .phone, "iPad intentionally uses the native input accessory, not the phone overlay")
        withEditor(
            String(repeating: "Editor content behind glass\n", count: 30),
            showKeyboardAccessoryBar: true,
            softwareKeyboardVisible: true
        ) { container in
            let view = container.textView
            XCTAssertTrue(view.becomeFirstResponder())
            container.layoutIfNeeded()
            guard let overlay = container.keyboardAccessoryOverlay else {
                return XCTFail("Missing editor keyboard overlay")
            }
            XCTAssertNotNil(container.window)
            XCTAssertNotNil(overlay.window)
            XCTAssertFalse(overlay.isHidden)
            XCTAssertGreaterThan(overlay.bounds.height, 40)
            XCTAssertLessThan(overlay.frame.minY, container.bounds.height)
            XCTAssertTrue(overlay.window === container.window)
            XCTAssertEqual(overlay.frame.maxY, container.keyboardLayoutGuide.layoutFrame.minY, accuracy: 1)
        }
    }

    private func assertAccessoryBackground(_ container: LineNumberedTextViewContainer, matches editorBackground: UIColor) {
        guard let accessory = container.keyboardAccessoryOverlay,
              let glass = accessory.subviews.first as? UIVisualEffectView else {
            return XCTFail("Missing glass keyboard overlay")
        }
        XCTAssertFalse(accessory.isHidden)
        if #available(iOS 26.0, *) {
            XCTAssertEqual(accessory.backgroundColor, .clear)
            XCTAssertTrue(glass.effect is UIGlassEffect)
        } else if UIAccessibility.isReduceTransparencyEnabled {
            XCTAssertEqual(accessory.backgroundColor, editorBackground)
            XCTAssertNil(glass.effect)
        } else {
            XCTAssertEqual(accessory.backgroundColor, .clear)
            XCTAssertTrue(glass.effect is UIBlurEffect)
        }
    }

    func testTripleTapRecognizerExistsWithoutDelayingOrdinaryTouches() {
        withEditor("one\ntwo") { container in
            let taps = (container.textView.gestureRecognizers ?? []).compactMap { $0 as? UITapGestureRecognizer }
            XCTAssertTrue(taps.contains { $0.numberOfTapsRequired == 3 && !$0.delaysTouchesBegan })
        }
    }

    func testIOSPointerSelectionDoesNotEnableTextDragInteraction() {
        XCTAssertFalse(EditorPointerSelectionPolicy.shouldEnableTextDragInteraction(for: .pad))
        XCTAssertFalse(EditorPointerSelectionPolicy.shouldEnableTextDragInteraction(for: .phone))
    }

    func testLogicalLineSelectionPreservesUnicodeAndIncludesLineEnding() {
        let view = EditorInputTextView()
        view.text = "😀 first\r\nsecond\n"
        view.selectLogicalLine(at: 3)
        XCTAssertEqual((view.text as NSString).substring(with: view.selectedRange), "😀 first\r\n")
        view.selectLogicalLine(at: view.textStorage.length)
        XCTAssertEqual(view.selectedRange, NSRange(location: view.textStorage.length, length: 0))
        view.isSelectable = false
        view.selectLogicalLine(at: 0)
        XCTAssertEqual(view.selectedRange.length, 0)
        XCTAssertEqual(view.accessibilityCustomActions?.first?.name, "Select Line")
    }

    func testStoredCaretUpdateDoesNotCollapseTripleTapSelection() {
        XCTAssertFalse(CustomTextEditor.shouldRestoreStoredCaret(
            didSwitchDocumentResource: false
        ))
        XCTAssertTrue(CustomTextEditor.shouldRestoreStoredCaret(
            didSwitchDocumentResource: true
        ))
        XCTAssertTrue(CustomTextEditor.shouldRestoreStoredCaret(
            didSwitchDocumentResource: false, didFinishTabLoad: true
        ), "A completed load must restore the bookmark instead of the placeholder caret")
    }

    func testPersistedCaretEchoDoesNotOverrideNewerNativeCaret() async throws {
        let source = String(repeating: "中文 é😀 wrapped text\n", count: 300)
        let host = UIHostingController(rootView: editor(source, wrap: true, storedCaretLocation: 0))
        let scene = try XCTUnwrap(UIApplication.shared.connectedScenes.compactMap { $0 as? UIWindowScene }.first)
        let window = UIWindow(windowScene: scene)
        window.frame = scene.coordinateSpace.bounds
        window.rootViewController = host
        window.makeKeyAndVisible()
        defer { window.isHidden = true }
        func container(in view: UIView) -> LineNumberedTextViewContainer? {
            if let result = view as? LineNumberedTextViewContainer { return result }
            return view.subviews.lazy.compactMap(container).first
        }
        for _ in 0..<5 { host.view.layoutIfNeeded(); await Task.yield() }
        let textView = try XCTUnwrap(container(in: host.view)?.textView)
        XCTAssertTrue(textView.becomeFirstResponder())
        textView.selectedRange = NSRange(location: 5, length: 0)
        // A persisted notification for this position reaches SwiftUI after UIKit
        // has already moved the insertion point again during precise placement.
        host.rootView = editor(source, wrap: true, storedCaretLocation: 5)
        textView.selectedRange = NSRange(location: 12, length: 0)
        for _ in 0..<10 {
            host.view.layoutIfNeeded()
            try await Task.sleep(for: .milliseconds(10))
        }
        XCTAssertEqual(textView.selectedRange, NSRange(location: 12, length: 0))
    }

    func testCompletedDeferredLoadRestoresBookmarkAfterChunkInstallation() async throws {
        let key = "SettingsLargeFileOpenMode"
        let previousMode = UserDefaults.standard.object(forKey: key)
        UserDefaults.standard.set("deferred", forKey: key)
        defer {
            if let previousMode { UserDefaults.standard.set(previousMode, forKey: key) }
            else { UserDefaults.standard.removeObject(forKey: key) }
        }
        let bookmark = 150_000
        let documentID = UUID()
        let transientCaret = expectation(forNotification: .caretPositionDidChange, object: nil) {
            $0.userInfo?[EditorCommandUserInfo.documentID] as? String == documentID.uuidString &&
                $0.userInfo?["location"] as? Int != bookmark
        }
        transientCaret.isInverted = true
        let source = String(repeating: "short line\n", count: 110_000)
        let host = UIHostingController(rootView: editor(
            "", documentID: documentID, storedCaretLocation: bookmark, isTabLoadingContent: true,
            language: "markdown", isLargeFileMode: true
        ))
        let scene = try XCTUnwrap(UIApplication.shared.connectedScenes.compactMap { $0 as? UIWindowScene }.first)
        let window = UIWindow(windowScene: scene)
        window.frame = scene.coordinateSpace.bounds
        window.rootViewController = host
        window.makeKeyAndVisible()
        defer { window.isHidden = true }
        func findEditor(in view: UIView) -> EditorInputTextView? {
            if let editor = view as? EditorInputTextView { return editor }
            return view.subviews.lazy.compactMap { findEditor(in: $0) }.first
        }
        for _ in 0..<5 { host.view.layoutIfNeeded(); await Task.yield() }
        let textView = try XCTUnwrap(findEditor(in: host.view))
        host.rootView = editor(source, documentID: documentID, storedCaretLocation: bookmark,
                               language: "markdown", isLargeFileMode: true)
        let deadline = Date().addingTimeInterval(5)
        while (textView.textStorage.length != (source as NSString).length || !textView.isEditable), Date() < deadline {
            host.view.layoutIfNeeded()
            try await Task.sleep(for: .milliseconds(20))
        }
        XCTAssertEqual(textView.textStorage.length, (source as NSString).length)
        XCTAssertTrue(textView.isEditable)
        XCTAssertEqual(textView.selectedRange, NSRange(location: bookmark, length: 0))
        await fulfillment(of: [transientCaret], timeout: 0.2)
    }

    func testLoadingPlaceholderDoesNotPublishAPersistableCaret() async throws {
        let documentID = UUID()
        let notification = expectation(forNotification: .caretPositionDidChange, object: nil) {
            $0.userInfo?[EditorCommandUserInfo.documentID] as? String == documentID.uuidString
        }
        notification.isInverted = true
        let host = UIHostingController(rootView: editor(
            "", documentID: documentID, storedCaretLocation: 150_000, isTabLoadingContent: true
        ))
        let scene = try XCTUnwrap(UIApplication.shared.connectedScenes.compactMap { $0 as? UIWindowScene }.first)
        let window = UIWindow(windowScene: scene)
        window.frame = scene.coordinateSpace.bounds
        window.rootViewController = host
        window.makeKeyAndVisible()
        defer { window.isHidden = true }
        host.view.layoutIfNeeded()
        await fulfillment(of: [notification], timeout: 0.2)
    }

    func testResourceActivationRestoresBookmarkWithoutCollapsingSameResourceSelection() async throws {
        let documentID = UUID()
        let source = "first line\nsecond line\nthird line\n"
        let host = UIHostingController(rootView: editor(source, documentID: documentID, storedCaretLocation: 4))
        let scene = try XCTUnwrap(UIApplication.shared.connectedScenes.compactMap { $0 as? UIWindowScene }.first)
        let window = UIWindow(windowScene: scene)
        window.frame = scene.coordinateSpace.bounds
        window.rootViewController = host
        window.makeKeyAndVisible()
        defer { window.isHidden = true }
        func findEditor(in view: UIView) -> EditorInputTextView? {
            if let editor = view as? EditorInputTextView { return editor }
            return view.subviews.lazy.compactMap { findEditor(in: $0) }.first
        }
        func settle() async throws {
            for _ in 0..<5 { host.view.layoutIfNeeded(); try await Task.sleep(for: .milliseconds(10)) }
        }
        try await settle()
        let textView = try XCTUnwrap(findEditor(in: host.view))
        XCTAssertEqual(textView.selectedRange, NSRange(location: 4, length: 0))
        textView.selectedRange = NSRange(location: 11, length: 11)
        host.rootView = editor(source, documentID: documentID, storedCaretLocation: 0)
        try await settle()
        XCTAssertEqual(textView.selectedRange, NSRange(location: 11, length: 11))
        host.rootView = editor(source, documentID: documentID, documentResourceID: "other-resource", storedCaretLocation: 23)
        try await settle()
        XCTAssertEqual(textView.selectedRange, NSRange(location: 23, length: 0))
        NotificationCenter.default.post(name: .moveCursorToRange, object: nil, userInfo: [
            EditorCommandUserInfo.documentID: documentID.uuidString,
            EditorCommandUserInfo.rangeLocation: 11, EditorCommandUserInfo.rangeLength: 6
        ])
        try await settle()
        XCTAssertEqual(textView.selectedRange, NSRange(location: 11, length: 6),
                       "Find navigation must remain an explicit command, independent of caret persistence")
    }

    func testActiveTypingUpdatesLineNumbersImmediately() {
        withEditor("one\ntwo") { container in
            let view = container.textView
            XCTAssertTrue(view.becomeFirstResponder())
            view.selectedRange = NSRange(location: 3, length: 0)
            view.insertText("\n")
            XCTAssertEqual(container.lineNumberView.lineStarts, EditorLineStartIndex.offsets(in: view.text))
        }
    }

    func testCaretHasThreeLinesOfRoomAfterTypingAtEOF() {
        withEditor(String(repeating: "line\n", count: 50)) { container in
            let view = container.textView
            XCTAssertTrue(view.becomeFirstResponder())
            view.selectedRange = NSRange(location: view.textStorage.length, length: 0)
            view.layoutIfNeeded()
            view.revealCaretWithContext()
            let scrolled = expectation(description: "UIKit completes its pending layout and scroll")
            DispatchQueue.main.async { scrolled.fulfill() }
            wait(for: [scrolled], timeout: 2)
            let caret = view.caretRect(for: view.endOfDocument)
            XCTAssertGreaterThanOrEqual(view.bounds.maxY - caret.maxY, view.editingLineHeight * 3 - 1,
                "firstResponder=\(view.isFirstResponder) bounds=\(view.bounds) content=\(view.contentSize) caret=\(caret) inset=\(view.textContainerInset)")
        }
    }

    func testCaretRevealRunsWhenSelectionPredatesResponderPromotion() {
        withEditor(String(repeating: "line\n", count: 50)) { container in
            let view = container.textView
            view.selectedRange = NSRange(location: view.textStorage.length, length: 0)
            XCTAssertFalse(view.isFirstResponder)

            XCTAssertTrue(view.becomeFirstResponder())
            container.layoutIfNeeded()
            RunLoop.main.run(until: Date().addingTimeInterval(0.05))

            let caret = view.caretRect(for: view.endOfDocument)
            XCTAssertGreaterThanOrEqual(
                view.bounds.maxY - caret.maxY,
                view.editingLineHeight * 3 - 1,
                "Caret reveal must not wait for the first typed character"
            )
        }
    }

    func testEmptyGutterAndHorizontalScrollRenderNumbers() {
        for text in ["", "short\n" + String(repeating: "W", count: 5_000)] {
            withEditor(text) { container in
                container.textView.setEditorContentOffset(CGPoint(x: text.isEmpty ? 0 : 2_000, y: 0), animated: false)
                container.layoutIfNeeded()
                let image = UIGraphicsImageRenderer(bounds: container.lineNumberView.bounds).image { _ in
                    container.lineNumberView.draw(container.lineNumberView.bounds)
                }
                let attachment = XCTAttachment(image: image)
                attachment.name = text.isEmpty ? "Empty gutter" : "Horizontally scrolled gutter"
                attachment.lifetime = .keepAlways
                add(attachment)
                XCTAssertNotNil(image.cgImage)
                let blank = UIGraphicsImageRenderer(bounds: container.lineNumberView.bounds).image { _ in }
                XCTAssertNotEqual(image.pngData(), blank.pngData(), "The gutter must paint a line number")
            }
        }
    }

    func testLongLineBeyondFormerSamplingLimitIsNotClipped() {
        let source = String(repeating: "short\n", count: 20_001) + String(repeating: "W", count: 5_000)
        let measurementStart = ProcessInfo.processInfo.systemUptime
        let width = measuredEditorTextWidth(source, attributes: [.font: UIFont.monospacedSystemFont(ofSize: 16, weight: .regular)])
        XCTAssertGreaterThan(width, 40_000)
        XCTAssertLessThan(ProcessInfo.processInfo.systemUptime - measurementStart, 1, "Width measurement")
        let start = ProcessInfo.processInfo.systemUptime
        withEditor(source) { container in
            XCTAssertGreaterThan(container.textView.textContainer.size.width, 40_000)
        }
        let elapsed = ProcessInfo.processInfo.systemUptime - start
        print("Mobile long-line fixture (125 KB) open: \(elapsed) seconds")
        XCTAssertLessThan(elapsed, 3)
    }

    func testLineWidthMeasurementPreservesUnicodeAndTabAdvances() {
        let attributes: [NSAttributedString.Key: Any] = [
            .font: UIFont.monospacedSystemFont(ofSize: 16, weight: .regular),
            .kern: 1.5
        ]
        let lines = ["short", "日本語😀\tend", String(repeating: "W", count: 100)]
        let expected = lines.map { ($0 as NSString).size(withAttributes: attributes).width }.max()!
        XCTAssertEqual(measuredEditorTextWidth(lines.joined(separator: "\n"), attributes: attributes), expected, accuracy: 0.01)
        XCTAssertEqual(measuredEditorTextWidth("", attributes: attributes), 0)
    }

    func testCancelledWidthMeasurementSkipsDocumentScan() async {
        let worker = Task.detached {
            withUnsafeCurrentTask { $0?.cancel() }
            return measuredEditorTextWidth(String(repeating: "line\n", count: 100_000), attributes: [:])
        }
        let width = await worker.value
        XCTAssertEqual(width, 0)
    }

    func testLargeDocumentLineIndexUpdatesWithoutDocumentMutationCallback() {
        let source = String(repeating: "line\n", count: 52_000)
        let container = LineNumberedTextViewContainer(frame: CGRect(x: 0, y: 0, width: 390, height: 600))
        container.layoutIfNeeded()
        container.textView.font = .monospacedSystemFont(ofSize: 16, weight: .regular)
        // Match CustomTextEditor's TextKit 1 setup before installing the fixture.
        container.textView.layoutManager.allowsNonContiguousLayout = true
        let coordinator = editor(source).makeCoordinator()
        coordinator.container = container
        coordinator.textView = container.textView
        container.textView.text = source
        container.updateLineNumbers(for: source, fontSize: 16)
        // An undo/programmatic replacement has no shouldChange delta.
        container.textView.text = "\n" + source
        coordinator.textViewDidChange(container.textView)
        XCTAssertEqual(container.lineNumberView.lineStarts.count, 52_002)
        XCTAssertEqual(container.lineNumberView.lineStarts[1], 1)
    }

    func testLargeSQLReplaceAllUsesOneNativeBatchAndPreservesSelection() throws {
        let documentID = UUID()
        let sqlLine = "SELECT value FROM demo WHERE id = 123; -- PLSQL fixture\n"
        let segment = String(repeating: sqlLine, count: 270) + "TARGET_TOKEN\n"
        let source = String(repeating: segment, count: 40)
        let replacement = source.replacingOccurrences(of: "TARGET_TOKEN", with: "REPLACED")
        XCTAssertGreaterThan(source.utf8.count, 600_000)
        XCTAssertEqual(source.components(separatedBy: "TARGET_TOKEN").count - 1, 40)

        var receivedMutations: [EditorTextMutation] = []
        let editor = editor(
            source,
            documentID: documentID,
            language: "sql",
            onTextMutation: { receivedMutations.append($0) }
        )
        let coordinator = editor.makeCoordinator()
        let container = LineNumberedTextViewContainer(frame: CGRect(x: 0, y: 0, width: 1_024, height: 768))
        coordinator.container = container
        coordinator.textView = container.textView
        container.textView.delegate = coordinator
        container.textView.text = source
        container.textView.selectedRange = NSRange(location: 12_345, length: 0)

        let matchRanges = ReleaseRuntimePolicy.findMatches(
            in: source,
            query: "TARGET_TOKEN",
            useRegex: false,
            caseSensitive: true
        ).ranges
        NotificationCenter.default.post(
            name: .replaceEditorRangesRequested,
            object: nil,
            userInfo: [
                EditorCommandUserInfo.documentID: documentID.uuidString,
                EditorCommandUserInfo.replacementRanges: matchRanges.map { NSValue(range: $0) },
                EditorCommandUserInfo.replacementTexts: Array(repeating: "REPLACED", count: matchRanges.count)
            ]
        )

        XCTAssertEqual(container.textView.text, replacement)
        XCTAssertEqual(container.textView.selectedRange, NSRange(location: 12_345, length: 0))
        XCTAssertEqual(receivedMutations.count, 40)
        XCTAssertEqual(receivedMutations.first?.replacement, "REPLACED")
        XCTAssertEqual(receivedMutations.last?.replacement, "REPLACED")
        XCTAssertTrue(isProgrammingSyntaxLanguage("sql"))
        XCTAssertTrue(supportsViewportSyntaxHighlighting(language: "sql", textLength: source.utf16.count))
    }

    func testReplaceAllBatchRegistersOneUndoableAction() throws {
        let documentID = UUID()
        let source = "one TARGET two TARGET"
        var modelText = source
        let editor = editor(source, documentID: documentID) { mutation in
            modelText = (modelText as NSString).replacingCharacters(
                in: mutation.range,
                with: mutation.replacement
            )
        }
        let coordinator = editor.makeCoordinator()
        let container = LineNumberedTextViewContainer(frame: CGRect(x: 0, y: 0, width: 390, height: 600))
        coordinator.container = container
        coordinator.textView = container.textView
        container.textView.delegate = coordinator
        container.textView.text = source
        let host = UIViewController()
        host.view.addSubview(container)
        let window = UIWindow(frame: container.frame)
        window.rootViewController = host
        window.makeKeyAndVisible()
        defer { window.isHidden = true }

        let ranges = ReleaseRuntimePolicy.findMatches(
            in: source,
            query: "TARGET",
            useRegex: false,
            caseSensitive: true
        ).ranges
        NotificationCenter.default.post(
            name: .replaceEditorRangesRequested,
            object: nil,
            userInfo: [
                EditorCommandUserInfo.documentID: documentID.uuidString,
                EditorCommandUserInfo.replacementRanges: ranges.map { NSValue(range: $0) },
                EditorCommandUserInfo.replacementTexts: ["X", "X"]
            ]
        )

        XCTAssertEqual(container.textView.text, "one X two X")
        XCTAssertEqual(modelText, "one X two X")
        let undoManager = try XCTUnwrap(container.textView.undoManager)
        XCTAssertTrue(undoManager.canUndo)

        undoManager.undo()
        XCTAssertEqual(container.textView.text, source)
        XCTAssertEqual(modelText, source)
        XCTAssertTrue(undoManager.canRedo)

        undoManager.redo()
        XCTAssertEqual(container.textView.text, "one X two X")
        XCTAssertEqual(modelText, "one X two X")
    }
}
#endif
