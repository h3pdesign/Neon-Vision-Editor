import Foundation
import Testing
@testable import Neon_Vision_Editor
#if os(macOS)
import AppKit
#else
import UIKit
#endif

struct MarkdownEditingCommandsTests {
    private let table = "| A | B |\n| - | - |\n| 1 | 2 |\n| 3 | 4 |"

    private func applying(_ replacement: MarkdownEditing.Replacement, to text: String) -> String {
        (text as NSString).replacingCharacters(in: replacement.range, with: replacement.text)
    }

    // MARK: Table rows and columns

    @Test func insertRowBelowAddsAnEmptyRowAndSelectsItsFirstCell() throws {
        let caret = (table as NSString).range(of: "1").location
        let replacement = try #require(MarkdownEditing.editTable(.insertRowBelow, in: table, selection: NSRange(location: caret, length: 0)))
        let result = applying(replacement, to: table)
        #expect(result == "| A   | B   |\n| --- | --- |\n| 1   | 2   |\n|     |     |\n| 3   | 4   |")
        let lineStart = (result as NSString).range(of: "|     |").location
        #expect(replacement.selection.location == lineStart + 2)
    }

    @Test func caretAtTheStartOfARowEditsThatRow() throws {
        let rowStart = (table as NSString).range(of: "| 3").location
        let replacement = try #require(MarkdownEditing.editTable(.deleteRow, in: table, selection: NSRange(location: rowStart, length: 0)))
        #expect(applying(replacement, to: table) == "| A   | B   |\n| --- | --- |\n| 1   | 2   |")
    }

    @Test func insertRowOnTheHeaderGoesAboveTheFirstBodyRow() throws {
        let replacement = try #require(MarkdownEditing.editTable(.insertRowBelow, in: table, selection: NSRange(location: 2, length: 0)))
        let lines = applying(replacement, to: table).components(separatedBy: "\n")
        #expect(lines[2] == "|     |     |")
        #expect(lines[3] == "| 1   | 2   |")
    }

    @Test func deleteRowKeepsHeaderAndSeparator() throws {
        #expect(MarkdownEditing.editTable(.deleteRow, in: table, selection: NSRange(location: 2, length: 0)) == nil)
        let caret = (table as NSString).range(of: "3").location
        let replacement = try #require(MarkdownEditing.editTable(.deleteRow, in: table, selection: NSRange(location: caret, length: 0)))
        #expect(applying(replacement, to: table) == "| A   | B   |\n| --- | --- |\n| 1   | 2   |")
    }

    @Test func insertAndDeleteColumns() throws {
        let caret = (table as NSString).range(of: "A").location
        let inserted = try #require(MarkdownEditing.editTable(.insertColumnRight, in: table, selection: NSRange(location: caret, length: 0)))
        let wide = applying(inserted, to: table)
        #expect(wide.components(separatedBy: "\n")[0] == "| A   |     | B   |")
        #expect(wide.components(separatedBy: "\n")[1] == "| --- | --- | --- |")
        let bCaret = (wide as NSString).range(of: "B").location
        let deleted = try #require(MarkdownEditing.editTable(.deleteColumn, in: wide, selection: NSRange(location: bCaret, length: 0)))
        #expect(applying(deleted, to: wide).components(separatedBy: "\n")[0] == "| A   |     |")
    }

    @Test func deleteColumnKeepsTheLastColumn() {
        let single = "| A |\n| - |\n| 1 |"
        #expect(MarkdownEditing.editTable(.deleteColumn, in: single, selection: NSRange(location: 2, length: 0)) == nil)
    }

    @Test func tableEditsOutsideATableDoNothing() {
        #expect(MarkdownEditing.editTable(.insertRowBelow, in: "plain text", selection: NSRange(location: 1, length: 0)) == nil)
    }

    // MARK: Delimited text

    @Test func tabSeparatedCellsBecomeATable() throws {
        let markdown = try #require(MarkdownEditing.markdownTable(fromDelimitedText: "Name\tCity\nAda\tLondon\n"))
        #expect(markdown == "| Name | City   |\n| ---- | ------ |\n| Ada  | London |")
    }

    @Test func quotedCSVKeepsCommasQuotesAndPipes() throws {
        let markdown = try #require(MarkdownEditing.markdownTable(fromDelimitedText: "a,b\n\"x, y\",\"say \"\"hi\"\" | ok\""))
        let lines = markdown.components(separatedBy: "\n")
        #expect(lines[2].contains("x, y"))
        #expect(lines[2].contains("say \"hi\" \\| ok"))
    }

    @Test func semicolonsAreDetected() throws {
        let markdown = try #require(MarkdownEditing.markdownTable(fromDelimitedText: "a;b\n1,5;2"))
        #expect(markdown.contains("| 1,5 | 2   |"))
    }

    @Test func raggedOrSingleColumnTextIsNotATable() {
        #expect(MarkdownEditing.markdownTable(fromDelimitedText: "a,b\n1,2,3") == nil)
        #expect(MarkdownEditing.markdownTable(fromDelimitedText: "just words\nmore words") == nil)
    }

    // MARK: Ordered lists

    @Test func renumberListFixesNumbersFromTheFirstItem() throws {
        let text = "Intro\n\n3. a\n7. b\n   more\n\n1. c\n- other"
        let caret = (text as NSString).range(of: "b").location
        let replacement = try #require(MarkdownEditing.renumberOrderedList(in: text, at: caret))
        #expect(applying(replacement, to: text) == "Intro\n\n3. a\n4. b\n   more\n\n5. c\n- other")
    }

    @Test func renumberLeavesNestedListsAndOtherDelimitersAlone() throws {
        let text = "1. a\n   1. x\n   5. y\n1. b\n1) c"
        let replacement = try #require(MarkdownEditing.renumberOrderedList(in: text, at: 0))
        #expect(applying(replacement, to: text) == "1. a\n   1. x\n   5. y\n2. b\n1) c")
    }

    @Test func renumberReturnsNilWhenNumbersAreRight() {
        #expect(MarkdownEditing.renumberOrderedList(in: "1. a\n2. b", at: 0) == nil)
        #expect(MarkdownEditing.renumberOrderedList(in: "- a\n- b", at: 0) == nil)
    }

    @Test func returnInsideAListRenumbersTheItemsBelow() throws {
        let text = "1. a\n2. b\n3. c" as NSString
        let caret = text.range(of: "a").location + 1
        let replacement = try #require(MarkdownEditing.orderedListReturn(
            in: text,
            replacing: NSRange(location: caret, length: 0),
            with: "\n2. "
        ))
        let result = (text as String as NSString).replacingCharacters(in: replacement.range, with: replacement.text)
        #expect(result == "1. a\n2. \n3. b\n4. c")
        #expect(replacement.selection.location == caret + 4)
    }

    @Test func returnSplittingAnItemKeepsTheRestOfTheLine() throws {
        let text = "1. ab\n2. c" as NSString
        let caret = text.range(of: "b").location
        let replacement = try #require(MarkdownEditing.orderedListReturn(
            in: text,
            replacing: NSRange(location: caret, length: 0),
            with: "\n2. "
        ))
        #expect((text as String as NSString).replacingCharacters(in: replacement.range, with: replacement.text) == "1. a\n2. b\n3. c")
    }

    @Test func returnAtTheEndOfAListNeedsNoRenumbering() {
        let text = "1. a\n2. b" as NSString
        #expect(MarkdownEditing.orderedListReturn(in: text, replacing: NSRange(location: text.length, length: 0), with: "\n3. ") == nil)
    }

    // MARK: Link check

    @Test func linkCheckFindsMissingFilesAndHeadings() {
        let markdown = """
        # Setup

        [ok](#setup) [bad](#nowhere) [web](https://example.com) [mail](mailto:a@b.c)
        ![img](assets/missing.png)
        [other](guide.md#install) [other bad](guide.md#nope) [gone](gone.md)
        """
        let documentURL = URL(fileURLWithPath: "/docs/readme.md")
        let existing: Set<String> = ["/docs/guide.md"]
        let problems = MarkdownLinkCheck.problems(
            in: markdown,
            documentURL: documentURL,
            fileExists: { existing.contains($0.path) },
            fileText: { $0.path == "/docs/guide.md" ? "## Install\n" : nil }
        )
        #expect(problems == [
            .init(line: 3, destination: "#nowhere", kind: .missingHeading),
            .init(line: 4, destination: "assets/missing.png", kind: .missingFile),
            .init(line: 5, destination: "guide.md#nope", kind: .missingHeading),
            .init(line: 5, destination: "gone.md", kind: .missingFile)
        ])
    }

    @Test func linkCheckWithoutADocumentChecksOnlyAnchors() {
        let problems = MarkdownLinkCheck.problems(in: "[a](missing.md) [b](#x)", documentURL: nil)
        #expect(problems == [.init(line: 1, destination: "#x", kind: .missingHeading)])
    }

    @Test func linkCheckMessageListsProblemsByLine() {
        let message = ContentView.markdownLinkCheckMessage(
            [.init(line: 4, destination: "a.png", kind: .missingFile)],
            hasDocumentURL: true
        )
        #expect(message.contains("4"))
        #expect(message.contains("a.png"))
    }

    @Test func linkCheckMessageSaysWhenTheFolderWasNotReadable() {
        let readable = ContentView.markdownLinkCheckMessage([], hasDocumentURL: true, canReadFolder: true)
        let unreadable = ContentView.markdownLinkCheckMessage([], hasDocumentURL: true, canReadFolder: false)
        #expect(readable != unreadable)
        #expect(unreadable.contains("\n"))
    }

    // MARK: Rich text

    @Test func richTextBecomesMarkdown() {
#if os(macOS)
        let body = NSFont.systemFont(ofSize: 12)
        let bold = NSFont.boldSystemFont(ofSize: 12)
        let title = NSFont.boldSystemFont(ofSize: 24)
        let mono = NSFont.monospacedSystemFont(ofSize: 12, weight: .regular)
#else
        let body = UIFont.systemFont(ofSize: 12)
        let bold = UIFont.boldSystemFont(ofSize: 12)
        let title = UIFont.boldSystemFont(ofSize: 24)
        let mono = UIFont.monospacedSystemFont(ofSize: 12, weight: .regular)
#endif
        let text = NSMutableAttributedString()
        text.append(NSAttributedString(string: "Title\n", attributes: [.font: title]))
        text.append(NSAttributedString(string: "Plain ", attributes: [.font: body]))
        text.append(NSAttributedString(string: "strong", attributes: [.font: bold]))
        text.append(NSAttributedString(string: " and ", attributes: [.font: body]))
        text.append(NSAttributedString(string: "code", attributes: [.font: mono]))
        text.append(NSAttributedString(string: " with ", attributes: [.font: body]))
        text.append(NSAttributedString(string: "a link", attributes: [.font: body, .link: URL(string: "https://example.com")!]))
        text.append(NSAttributedString(string: " and a * star.", attributes: [.font: body]))
        let list = NSTextList(markerFormat: .disc, options: 0)
        let style = NSMutableParagraphStyle()
        style.textLists = [list]
        text.append(NSAttributedString(string: "\n\t•\tOne\n\t•\tTwo", attributes: [.font: body, .paragraphStyle: style]))
        let markdown = MarkdownRichTextConversion.markdown(from: text)
        #expect(markdown == "# Title\n\nPlain **strong** and `code` with [a link](https://example.com) and a \\* star.\n\n- One\n- Two")
    }

    @Test func richTextRunsWithTheSameStyleShareOneEmphasis() {
#if os(macOS)
        let body = NSFont.systemFont(ofSize: 12)
        let bold = NSFont.boldSystemFont(ofSize: 12)
#else
        let body = UIFont.systemFont(ofSize: 12)
        let bold = UIFont.boldSystemFont(ofSize: 12)
#endif
        let text = NSMutableAttributedString()
        text.append(NSAttributedString(string: "a ", attributes: [.font: body]))
        // A kerning change splits the bold text into two attribute runs.
        text.append(NSAttributedString(string: "str", attributes: [.font: bold, .kern: 0]))
        text.append(NSAttributedString(string: "ong", attributes: [.font: bold, .kern: 1]))
        text.append(NSAttributedString(string: " b", attributes: [.font: body]))
        #expect(MarkdownRichTextConversion.markdown(from: text) == "a **strong** b")
    }

    // MARK: Preview images

    @Test func previewAssetURLsServeOnlyRegisteredFiles() throws {
        let folder = FileManager.default.temporaryDirectory.appendingPathComponent(UUID().uuidString, isDirectory: true)
        try FileManager.default.createDirectory(at: folder, withIntermediateDirectories: true)
        defer { try? FileManager.default.removeItem(at: folder) }
        let image = folder.appendingPathComponent("a b.png")
        try Data([0x89, 0x50, 0x4E, 0x47]).write(to: image)
        let string = try #require(MarkdownPreviewAssets.url(for: image, accessing: nil))
        let url = try #require(URL(string: string))
        #expect(url.scheme == MarkdownPreviewAssets.scheme)
        let file = try #require(MarkdownPreviewAssets.registeredFile(for: url))
        #expect(file.fileURL.standardizedFileURL.path == image.standardizedFileURL.path)
        #expect(MarkdownPreviewAssets.read(file.fileURL, accessing: nil) == Data([0x89, 0x50, 0x4E, 0x47]))
        let other = try #require(URL(string: "\(MarkdownPreviewAssets.scheme)://local/etc/hosts"))
        #expect(MarkdownPreviewAssets.registeredFile(for: other) == nil)
    }

    @Test func livePreviewHTMLReferencesImagesInsteadOfEmbeddingThem() throws {
        let folder = FileManager.default.temporaryDirectory.appendingPathComponent(UUID().uuidString, isDirectory: true)
        try FileManager.default.createDirectory(at: folder, withIntermediateDirectories: true)
        defer { try? FileManager.default.removeItem(at: folder) }
        try Data([0x89, 0x50, 0x4E, 0x47]).write(to: folder.appendingPathComponent("pic.png"))
        let html = "<img src=\"pic.png\" alt=\"\"/>"
        let document = folder.appendingPathComponent("doc.md")
        let live = ContentView.referencingLocalPreviewImages(in: html, relativeTo: document, accessing: nil)
        #expect(live.contains("\(MarkdownPreviewAssets.scheme)://local/"))
        let exported = ContentView.embeddingLocalImages(in: html, relativeTo: document)
        #expect(exported.contains("data:image/png;base64,"))
    }

    // MARK: Suggestion bubble

    @Test func suggestionBubbleAvoidsText() {
        #if os(macOS)
        typealias Placement = VirtualEditorInlineSuggestionPlacement
        #expect(Placement.bubblePosition(caretX: 50, bubbleWidth: 60, rowTextEndX: 100, visibleMaxX: 400,
                                         belowTextEndX: 300, aboveTextEndX: 300, hasRoomBelow: true, hasRoomAbove: true) == .lineEnd)
        #expect(Placement.bubblePosition(caretX: 200, bubbleWidth: 60, rowTextEndX: 380, visibleMaxX: 400,
                                         belowTextEndX: 100, aboveTextEndX: 300, hasRoomBelow: true, hasRoomAbove: true) == .below)
        #expect(Placement.bubblePosition(caretX: 200, bubbleWidth: 60, rowTextEndX: 380, visibleMaxX: 400,
                                         belowTextEndX: 300, aboveTextEndX: nil, hasRoomBelow: true, hasRoomAbove: true) == .above)
        #expect(Placement.bubblePosition(caretX: 200, bubbleWidth: 60, rowTextEndX: 380, visibleMaxX: 400,
                                         belowTextEndX: 300, aboveTextEndX: 300, hasRoomBelow: true, hasRoomAbove: true) == .fallback)
        #endif
    }
}
