import XCTest
@testable import Neon_Vision_Editor

@MainActor
final class EditorProductivityTests: XCTestCase {
    // MARK: Reopen Closed Tab

    func testClosedTabHistoryKeepsNewestFirstWithoutDuplicates() {
        let history = ClosedTabHistory(fileExists: { _ in true })
        let a = URL(fileURLWithPath: "/tmp/a.md")
        let b = URL(fileURLWithPath: "/tmp/b.md")
        history.record(a)
        history.record(b)
        history.record(URL(fileURLWithPath: "/tmp/./a.md"))
        history.record(nil)
        history.record(URL(string: "https://example.com/c.md"))
        XCTAssertEqual(history.urls.map(\.lastPathComponent), ["a.md", "b.md"])
        XCTAssertTrue(history.canReopen)
        XCTAssertEqual(history.takeMostRecent(bookmarkedURLs: [])?.lastPathComponent, "a.md")
        XCTAssertEqual(history.takeMostRecent(bookmarkedURLs: [])?.lastPathComponent, "b.md")
        XCTAssertNil(history.takeMostRecent(bookmarkedURLs: []))
        XCTAssertFalse(history.canReopen)
    }

    func testClosedTabHistorySkipsMissingFilesAndPrefersBookmarkedURL() {
        let missing = URL(fileURLWithPath: "/tmp/missing.md")
        let present = URL(fileURLWithPath: "/tmp/present.md")
        let history = ClosedTabHistory(fileExists: { $0.lastPathComponent != "missing.md" })
        history.record(present)
        history.record(missing)
        let bookmarked = URL(fileURLWithPath: "/tmp/present.md")
        XCTAssertEqual(history.takeMostRecent(bookmarkedURLs: [bookmarked]), bookmarked)
        XCTAssertTrue(history.urls.isEmpty)
    }

    func testClosedTabHistoryIsCapped() {
        let history = ClosedTabHistory(fileExists: { _ in true })
        for index in 0..<(ClosedTabHistory.maximumCount + 5) {
            history.record(URL(fileURLWithPath: "/tmp/file\(index).md"))
        }
        XCTAssertEqual(history.urls.count, ClosedTabHistory.maximumCount)
        XCTAssertEqual(history.urls.first?.lastPathComponent, "file\(ClosedTabHistory.maximumCount + 4).md")
    }

    func testClosingAFileTabRecordsItForReopen() {
        ClosedTabHistory.shared.removeAll()
        defer { ClosedTabHistory.shared.removeAll() }
        let model = EditorViewModel()
        let url = URL(fileURLWithPath: NSTemporaryDirectory()).appendingPathComponent("reopen-\(UUID().uuidString).md")
        let id = model.addPDFNoteTab(name: url.lastPathComponent, fileURL: url, content: "# Notes")
        model.closeTab(tabID: id)
        XCTAssertEqual(ClosedTabHistory.shared.urls.first?.standardizedFileURL, url.standardizedFileURL)
    }

    // MARK: Expand Selection

    private func expansions(of text: String, from selection: NSRange) -> [String] {
        let source = text as NSString
        var current = selection
        var steps: [String] = []
        while let next = EditorSelectionExpansion.expandedRange(in: source, from: current) {
            steps.append(source.substring(with: next))
            current = next
            if steps.count > 20 { break }
        }
        return steps
    }

    func testExpandSelectionGrowsFromWordToDocument() {
        let text = "let a = 1\n    call(alpha, \"beta gamma\")\nend"
        let caret = (text as NSString).range(of: "gamma").location + 2
        XCTAssertEqual(expansions(of: text, from: NSRange(location: caret, length: 0)), [
            "gamma",
            "beta gamma",
            "\"beta gamma\"",
            "alpha, \"beta gamma\"",
            "(alpha, \"beta gamma\")",
            "call(alpha, \"beta gamma\")",
            "    call(alpha, \"beta gamma\")",
            text
        ])
    }

    func testExpandSelectionHandlesNestedBracketsAndApostrophes() {
        let text = "f([x, {y: don't}])"
        let caret = (text as NSString).range(of: "don").location
        let steps = expansions(of: text, from: NSRange(location: caret, length: 0))
        XCTAssertEqual(steps.first, "don")
        XCTAssertTrue(steps.contains("y: don't"), "\(steps)")
        XCTAssertTrue(steps.contains("{y: don't}"), "\(steps)")
        XCTAssertTrue(steps.contains("[x, {y: don't}]"), "\(steps)")
        XCTAssertEqual(steps.last, text)
        XCTAssertNil(EditorSelectionExpansion.expandedRange(in: text as NSString, from: NSRange(location: 0, length: (text as NSString).length)))
        XCTAssertNil(EditorSelectionExpansion.expandedRange(in: "" as NSString, from: NSRange(location: 0, length: 0)))
    }

    func testExpandSelectionStaysFastWithManyUnmatchedBrackets() {
        let text = String(repeating: "(", count: 16_000) + "word" as NSString
        let start = Date()
        let expanded = EditorSelectionExpansion.expandedRange(
            in: text, from: NSRange(location: text.length - 2, length: 0))
        let elapsed = Date().timeIntervalSince(start)
        XCTAssertEqual(expanded.map { text.substring(with: $0) }, "word")
        XCTAssertLessThan(elapsed, 1.0, "Expanding took \(elapsed) s")
    }

    func testShrinkSelectionWalksBackOnlyThroughExpandSteps() {
        var history = EditorSelectionExpansion.History()
        let caret = NSRange(location: 3, length: 0)
        let word = NSRange(location: 1, length: 4)
        let line = NSRange(location: 0, length: 10)
        history.recordExpansion(from: caret, to: word)
        history.recordExpansion(from: word, to: line)
        XCTAssertEqual(history.shrink(from: line), word)
        XCTAssertEqual(history.shrink(from: word), caret)
        XCTAssertNil(history.shrink(from: caret))

        history.recordExpansion(from: caret, to: word)
        // The person selected something else: Shrink does nothing.
        XCTAssertNil(history.shrink(from: NSRange(location: 7, length: 2)))
        XCTAssertTrue(history.isEmpty)
    }

    // MARK: Bookmarks

    func testBookmarkNavigationWraps() {
        let lines = [2, 5, 9]
        XCTAssertEqual(EditorLineBookmarks.next(after: 5, in: lines), 9)
        XCTAssertEqual(EditorLineBookmarks.next(after: 9, in: lines), 2)
        XCTAssertEqual(EditorLineBookmarks.previous(before: 5, in: lines), 2)
        XCTAssertEqual(EditorLineBookmarks.previous(before: 2, in: lines), 9)
        XCTAssertNil(EditorLineBookmarks.next(after: 0, in: []))
        XCTAssertEqual(EditorLineBookmarks.toggled([2, 9], line: 5), [2, 5, 9])
        XCTAssertEqual(EditorLineBookmarks.toggled([2, 5, 9], line: 5), [2, 9])
        XCTAssertEqual(EditorLineBookmarks.lineBreakCount(in: "a\r\nb\nc\rd"), 3)
    }

    func testBookmarksMoveWithTheirLinesWhileEditing() {
        let tab = TabData(name: "notes.txt", content: "zero\none\ntwo\nthree\nfour", language: "plain", fileURL: nil)
        tab.toggleBookmark(line: 1)
        tab.toggleBookmark(line: 3)
        XCTAssertEqual(tab.bookmarkedLines, [1, 3])

        // Two new lines at the very start push every bookmark down.
        XCTAssertTrue(tab.replaceContent(in: NSRange(location: 0, length: 0), with: "a\nb\n"))
        XCTAssertEqual(tab.bookmarkedLines, [3, 5])

        // Typing inside a bookmarked line keeps it in place.
        let text = tab.document.string() as NSString
        let oneLocation = text.range(of: "one").location
        XCTAssertTrue(tab.replaceContent(in: NSRange(location: oneLocation + 3, length: 0), with: "!"))
        XCTAssertEqual(tab.bookmarkedLines, [3, 5])

        // Deleting the line break before "three" joins it to "two".
        let joined = (tab.document.string() as NSString).range(of: "two\nthree")
        XCTAssertTrue(tab.replaceContent(in: NSRange(location: joined.location + 3, length: 1), with: " "))
        XCTAssertEqual(tab.bookmarkedLines, [3, 4])
        XCTAssertEqual((tab.document.string() as NSString).components(separatedBy: "\n")[4], "two three")

        tab.clearBookmarks()
        XCTAssertTrue(tab.bookmarkedLines.isEmpty)
    }

    // MARK: Column guide

    #if os(macOS)
    func testColumnGuideAcceptsOnlyOfferedColumns() {
        XCTAssertNil(VirtualEditorColumnGuide.lineX(column: 0, characterWidth: 7, textOriginX: 50))
        XCTAssertNil(VirtualEditorColumnGuide.lineX(column: 33, characterWidth: 7, textOriginX: 50))
        XCTAssertEqual(VirtualEditorColumnGuide.lineX(column: 80, characterWidth: 7, textOriginX: 50), 610)
        XCTAssertEqual(VirtualEditorColumnGuide.lineX(column: 120, characterWidth: 8, textOriginX: 10), 970)
        XCTAssertNil(VirtualEditorColumnGuide.lineX(column: 100, characterWidth: 0, textOriginX: 10))
    }
    #endif

    // MARK: Project preview folders

    func testProjectPreviewCardsDefaultToLeftOfEditorAndKeepAStoredChoice() {
        XCTAssertEqual(MarkdownProjectPreviewPlacement.defaultPlacement, .editorLeading)
        XCTAssertEqual(MarkdownProjectPreviewPlacement.resolved(""), .editorLeading)
        XCTAssertEqual(MarkdownProjectPreviewPlacement.resolved("unknown"), .editorLeading)
        XCTAssertEqual(MarkdownProjectPreviewPlacement.resolved(MarkdownProjectPreviewPlacement.trailing.rawValue), .trailing)
        XCTAssertEqual(MarkdownProjectPreviewPlacement.resolved(MarkdownProjectPreviewPlacement.leading.rawValue), .leading)
    }

    func testProjectPreviewMarksCardsOfFilesOpenInTabs() {
        let openPaths = MarkdownProjectPreviewCardData.openTabPaths(from: [
            URL(fileURLWithPath: "/project/docs/../README.md"),
            URL(fileURLWithPath: "/project/manual.pdf"),
            nil
        ])
        XCTAssertTrue(card("README.md").isOpen(inTabPaths: openPaths))
        XCTAssertTrue(card("manual.pdf").isOpen(inTabPaths: openPaths))
        XCTAssertFalse(card("docs/guide.md").isOpen(inTabPaths: openPaths))
        XCTAssertFalse(card("README.md").isOpen(inTabPaths: []))
    }

    func testProjectPreviewMainFoldersAreRootAndTopLevelFolders() {
        let sections = MarkdownProjectPreviewFolderSection.sections(for: [
            card("README.md"), card("docs/a.md"), card("docs/guides/b.md")
        ])
        XCTAssertEqual(sections.map(\.isMainFolder), [true, true, false])
    }

    private func card(_ relativePath: String, modified: TimeInterval = 0) -> MarkdownProjectPreviewCardData {
        MarkdownProjectPreviewCardData(
            id: "/project/" + relativePath, url: URL(fileURLWithPath: "/project/" + relativePath),
            relativePath: relativePath, title: nil, excerpt: "", fileSize: nil,
            modificationDate: Date(timeIntervalSince1970: modified), headingCount: 0, pageCount: nil,
            imageData: nil, isLargeFile: false, fileKind: .markdown)
    }

    func testProjectPreviewCardsAreGroupedByFolderWithTheRootFirst() {
        let model = MarkdownProjectPreviewModel()
        let sorted = model.sortedCards([
            card("docs/guides/zeta.md"), card("README.md"), card("docs/alpha.md"),
            card("Archive/old.md"), card("CHANGELOG.md"), card("docs/beta.md")
        ])
        XCTAssertEqual(sorted.map(\.relativePath), [
            "CHANGELOG.md", "README.md",
            "Archive/old.md",
            "docs/alpha.md", "docs/beta.md",
            "docs/guides/zeta.md"
        ])
        let sections = MarkdownProjectPreviewFolderSection.sections(for: sorted)
        XCTAssertEqual(sections.map(\.id), ["", "Archive", "docs", "docs/guides"])
        XCTAssertEqual(sections.map(\.range), [0..<2, 2..<3, 3..<5, 5..<6])
        XCTAssertTrue(sections[0].isProjectRoot)
    }

    func testProjectPreviewLastEditedOrderAppliesInsideEachFolder() {
        let model = MarkdownProjectPreviewModel()
        model.setSortOrder(.lastEdited)
        let sorted = model.sortedCards([
            card("docs/old.md", modified: 1), card("docs/new.md", modified: 9),
            card("root-old.md", modified: 2), card("root-new.md", modified: 8)
        ])
        XCTAssertEqual(sorted.map(\.relativePath), ["root-new.md", "root-old.md", "docs/new.md", "docs/old.md"])
    }

    func testProjectPreviewFolderGroupingStaysFastForLargeProjects() {
        let model = MarkdownProjectPreviewModel()
        let cards = (0..<20_000).map { card("folder\($0 % 200)/sub\($0 % 7)/note\($0).md") }
        let start = Date()
        let sorted = model.sortedCards(cards)
        let sections = MarkdownProjectPreviewFolderSection.sections(for: sorted)
        let elapsed = Date().timeIntervalSince(start)
        XCTAssertEqual(sections.count, 1_400)
        XCTAssertEqual(sections.reduce(0) { $0 + $1.range.count }, cards.count)
        XCTAssertLessThan(elapsed, 2.0, "Sorting 20,000 cards by folder took \(elapsed) s")
    }
}
