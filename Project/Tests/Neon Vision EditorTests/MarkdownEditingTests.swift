import Foundation
import Testing
@testable import Neon_Vision_Editor

struct MarkdownEditingTests {
    @Test func formatTableAlignsColumnsAndKeepsAlignment() throws {
        let text = "Intro\n|Name|Value|\n|:-|-:|\n|a|12345|\n|long name|1|\nAfter"
        let replacement = try #require(MarkdownEditing.formatTable(in: text, selection: NSRange(location: 8, length: 0)))
        #expect(replacement.text == """
        | Name      | Value |
        | :-------- | ----: |
        | a         | 12345 |
        | long name |     1 |
        """)
        let result = (text as NSString).replacingCharacters(in: replacement.range, with: replacement.text)
        #expect(result.hasPrefix("Intro\n| Name"))
        #expect(result.hasSuffix("|     1 |\nAfter"))
    }

    @Test func formatTableIgnoresTextOutsideTables() {
        #expect(MarkdownEditing.formatTable(in: "Just | a pipe", selection: NSRange(location: 2, length: 0)) == nil)
    }

    @Test func tabMovesBetweenTableCells() throws {
        let text = "| A | B |\n| - | - |\n| one | two |"
        let ns = text as NSString
        let next = try #require(MarkdownEditing.adjacentTableCell(in: text, from: 2, backwards: false))
        #expect(ns.substring(with: next) == "B")
        let row = try #require(MarkdownEditing.adjacentTableCell(in: text, from: NSMaxRange(next), backwards: false))
        #expect(ns.substring(with: row) == "one")
        let back = try #require(MarkdownEditing.adjacentTableCell(in: text, from: row.location, backwards: true))
        #expect(ns.substring(with: back) == "B")
        #expect(MarkdownEditing.adjacentTableCell(in: "plain text", from: 2, backwards: false) == nil)
    }

    @Test func toggleTaskCyclesCheckboxes() throws {
        let open = try #require(MarkdownEditing.toggleTasks(in: "- [ ] Item", selection: NSRange(location: 3, length: 0)))
        #expect(open.text == "- [x] Item")
        let done = try #require(MarkdownEditing.toggleTasks(in: "  1. [X] Item", selection: NSRange(location: 0, length: 0)))
        #expect(done.text == "  1. [ ] Item")
        let list = try #require(MarkdownEditing.toggleTasks(in: "* Item", selection: NSRange(location: 0, length: 0)))
        #expect(list.text == "* [ ] Item")
        let plain = try #require(MarkdownEditing.toggleTasks(in: "Item", selection: NSRange(location: 0, length: 0)))
        #expect(plain.text == "- [ ] Item")
    }

    @Test func toggleTaskOnMultipleLinesChecksAllWhenAnyIsOpen() throws {
        let text = "- [x] One\n- [ ] Two\n"
        let replacement = try #require(MarkdownEditing.toggleTasks(in: text, selection: NSRange(location: 0, length: 15)))
        #expect(replacement.text == "- [x] One\n- [x] Two\n")
    }

    @Test func toggleTaskByPreviewLine() throws {
        let text = "# Title\n\n- [ ] First\n- [x] Second"
        let replacement = try #require(MarkdownEditing.toggleTask(in: text, line: 3))
        let result = (text as NSString).replacingCharacters(in: replacement.range, with: replacement.text)
        #expect(result == "# Title\n\n- [ ] First\n- [ ] Second")
        #expect(MarkdownEditing.toggleTask(in: text, line: 0) == nil)
        #expect(MarkdownEditing.toggleTask(in: text, line: 42) == nil)
    }

    @Test func smartLinkPasteWrapsSelectedText() {
        #expect(MarkdownEditing.smartLinkPaste(selectedText: "docs", pastedText: "https://example.com/a") == "[docs](https://example.com/a)")
        #expect(MarkdownEditing.smartLinkPaste(selectedText: "docs", pastedText: "not a url") == nil)
        #expect(MarkdownEditing.smartLinkPaste(selectedText: "", pastedText: "https://example.com") == nil)
        #expect(MarkdownEditing.smartLinkPaste(selectedText: "two\nlines", pastedText: "https://example.com") == nil)
    }

    @Test func storedImagesGetUniqueAssetPaths() throws {
        let folder = FileManager.default.temporaryDirectory.appendingPathComponent(UUID().uuidString, isDirectory: true)
        try FileManager.default.createDirectory(at: folder, withIntermediateDirectories: true)
        defer { try? FileManager.default.removeItem(at: folder) }
        let document = folder.appendingPathComponent("Notes.md")
        let first = try MarkdownEditing.storeImage(Data([1]), fileExtension: "PNG", preferredName: "Shot 1", nextTo: document)
        let second = try MarkdownEditing.storeImage(Data([2]), fileExtension: "png", preferredName: "Shot 1", nextTo: document)
        #expect(first == "assets/Shot 1.png")
        #expect(second == "assets/Shot 1-2.png")
        #expect(MarkdownEditing.imageMarkdown(relativePath: first, alt: "Shot") == "![Shot](assets/Shot%201.png)")
        let unnamed = try MarkdownEditing.storeImage(Data([3]), fileExtension: "png", preferredName: nil, nextTo: document)
        #expect(unnamed.hasPrefix("assets/Notes-"))
    }

    @Test func formatTableKeepsEscapedPipes() throws {
        let text = "| a\\|b | c |\n|---|---|\n| 1 | 2 |"
        let replacement = try #require(MarkdownEditing.formatTable(in: text, selection: NSRange(location: 2, length: 0)))
        #expect(replacement.text == "| a\\|b | c   |\n| ---- | --- |\n| 1    | 2   |")
    }

    @Test func outlineSkipsCodeFencesAndFrontMatter() {
        let content = "---\ntitle: Notes\n---\n# Intro\n```bash\n# not a heading\n```\n## Setup\n"
        let titles = SidebarView.tocItemsForTesting(content: content, language: "markdown").map(\.title)
        #expect(titles == ["Intro", "Setup"])
    }

    @Test func readingTimeRoundsToWholeMinutes() {
        #expect(MarkdownEditing.readingMinutes(forWordCount: 0) == 0)
        #expect(MarkdownEditing.readingMinutes(forWordCount: 20) == 1)
        #expect(MarkdownEditing.readingMinutes(forWordCount: 450) == 2)
    }

    @Test func pastedImageDataKeepsItsFormat() {
        #expect(MarkdownEditing.imageFileExtension(for: Data([0x89, 0x50, 0x4E, 0x47, 0x0D, 0x0A])) == "png")
        #expect(MarkdownEditing.imageFileExtension(for: Data([0xFF, 0xD8, 0xFF, 0xE0])) == "jpg")
        #expect(MarkdownEditing.imageFileExtension(for: Data("GIF89a".utf8)) == "gif")
        #expect(MarkdownEditing.imageFileExtension(for: Data("RIFF\u{0}\u{0}\u{0}\u{0}WEBPVP8 ".utf8)) == "webp")
        #expect(MarkdownEditing.imageFileExtension(for: Data("\u{0}\u{0}\u{0}\u{18}ftypheic".utf8)) == "heic")
        #expect(MarkdownEditing.imageFileExtension(for: Data()) == "png")
    }

    @Test func imageAltTextIsEscaped() {
        #expect(MarkdownEditing.imageMarkdown(relativePath: "assets/chart.png", alt: "chart [v2]")
            == "![chart \\[v2\\]](assets/chart.png)")
    }

    @Test func previewLinksOpenOnlyTextAndPreviewFiles() {
        #expect(ContentView.markdownPreviewLinkOpensInEditor(URL(fileURLWithPath: "/tmp/notes.md")))
        #expect(ContentView.markdownPreviewLinkOpensInEditor(URL(fileURLWithPath: "/tmp/data.json")))
        #expect(ContentView.markdownPreviewLinkOpensInEditor(URL(fileURLWithPath: "/tmp/report.pdf")))
        #expect(!ContentView.markdownPreviewLinkOpensInEditor(URL(fileURLWithPath: "/tmp/archive.zip")))
        #expect(!ContentView.markdownPreviewLinkOpensInEditor(URL(fileURLWithPath: "/tmp/movie.mov")))
    }
}
