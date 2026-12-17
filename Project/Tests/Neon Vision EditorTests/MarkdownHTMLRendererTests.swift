import Foundation
import Testing
@testable import Neon_Vision_Editor

struct MarkdownHTMLRendererTests {
    private func html(_ markdown: String, dialect: ContentView.MarkdownPreviewDialect = .gfm) -> String {
        ContentView.simpleMarkdownToHTML(markdown, dialect: dialect)
    }

    @Test func nestedListsKeepTheirHierarchy() {
        let output = html("- One\n  - Two\n    - Three\n- Four")
        #expect(output.contains("<ul>\n<li>One\n<ul>\n<li>Two\n<ul>\n<li>Three</li>\n</ul>\n</li>\n</ul>\n</li>\n<li>Four</li>\n</ul>"))
    }

    @Test func orderedListsKeepTheirStartNumber() {
        #expect(html("5. Five\n6. Six").contains("<ol start=\"5\">"))
        #expect(html("1. One\n2. Two").contains("<ol>\n"))
    }

    @Test func multiParagraphListItemsStayInOneItem() {
        let output = html("1. First\n\n   Continued\n2. Second")
        #expect(output.contains("<li>\n<p>First</p>\n<p>Continued</p>\n</li>"))
        #expect(output.components(separatedBy: "<ol").count - 1 == 1)
    }

    @Test func nestedQuotesAndIndentedCodeRender() {
        let output = html("> Outer\n>\n> > Inner\n\n    let indented = true\n")
        #expect(output.contains("<blockquote>\n<p>Outer</p>\n<blockquote>\n<p>Inner</p>"))
        #expect(output.contains("class=\"code-block\""))
        #expect(output.contains("indented"))
    }

    @Test func headingsGetUniqueGitHubAnchors() {
        let output = html("# Getting Started!\n## Getting Started\n### API & Usage")
        #expect(output.contains("<h1 id=\"getting-started\">"))
        #expect(output.contains("<h2 id=\"getting-started-1\">"))
        #expect(output.contains("<h3 id=\"api--usage\">"))
    }

    @Test func referenceLinksResolve() {
        let output = html("See [the site][ref].\n\n[ref]: https://example.com \"Example\"")
        #expect(output.contains("<a href=\"https://example.com\" title=\"Example\">the site</a>"))
    }

    @Test func frontMatterBecomesAMetadataTable() {
        let output = html("---\ntitle: \"Hello\"\ntags:\n  - a\n  - b\n---\n# Body")
        #expect(output.contains("class=\"front-matter\""))
        #expect(output.contains("<tr><th>title</th><td>Hello</td></tr>"))
        #expect(output.contains("<tr><th>tags</th><td>a, b</td></tr>"))
        #expect(!output.contains("<hr/>"))
        #expect(output.contains("<h1 id=\"body\">Body</h1>"))
    }

    @Test func horizontalRuleAtStartIsNotFrontMatter() {
        let output = html("---\nJust text\n\n---")
        #expect(!output.contains("front-matter"))
        #expect(output.contains("<hr/>"))
    }

    @Test func footnotesRenderReferencesAndList() {
        let output = html("Text[^1] and more[^note].\n\n[^1]: First note.\n[^note]: Second **bold**.\n    Continued line.")
        #expect(output.contains("<sup class=\"footnote-ref\"><a href=\"#fn-1\" id=\"fnref-1\">1</a></sup>"))
        #expect(output.contains("<sup class=\"footnote-ref\"><a href=\"#fn-note\" id=\"fnref-note\">2</a></sup>"))
        #expect(output.contains("<section class=\"footnotes\""))
        #expect(output.contains("<li id=\"fn-note\">"))
        #expect(output.contains("<strong>bold</strong>"))
        #expect(output.contains("Continued line."))
        #expect(output.contains("href=\"#fnref-1\" class=\"footnote-backref\""))
        #expect(!output.contains("[^1]:"))
    }

    @Test func unknownFootnoteReferencesStayLiteral() {
        #expect(html("Text[^missing].").contains("[^missing]"))
    }

    @Test func gitHubAlertsRender() {
        let output = html("> [!WARNING]\n> Careful **now**.\n\n> [!NOTE]\n> Plain note")
        #expect(output.contains("<div class=\"markdown-alert markdown-alert-warning\" role=\"note\">"))
        #expect(output.contains("<p class=\"markdown-alert-title\">Warning</p>"))
        #expect(output.contains("<p>Careful <strong>now</strong>.</p>"))
        #expect(output.contains("markdown-alert-note"))
        #expect(!output.contains("[!WARNING]"))
        #expect(html("> [!WARNING]\n> Careful", dialect: .commonMark).contains("<blockquote>"))
    }

    @Test func unsafeLinkDestinationsDropTheLink() {
        let output = html("[click](javascript:alert(1)) [ok](docs/next.md#setup)")
        #expect(!output.contains("javascript:"))
        #expect(output.contains("click"))
        #expect(output.contains("<a href=\"docs/next.md#setup\">ok</a>"))
    }

    @Test func taskItemsRecordTheirOriginalSourceLine() {
        let output = html("---\ntitle: x\n---\n- [ ] Open\n- [x] Done")
        #expect(output.contains("<li class=\"task-list-item\" data-source-line=\"3\"><input type=\"checkbox\" disabled/> Open</li>"))
        #expect(output.contains("<li class=\"task-list-item\" data-source-line=\"4\"><input type=\"checkbox\" disabled checked/> Done</li>"))
    }

    @Test func mathInsideEmphasisAndCodeStaysCorrect() {
        let output = html("*Area $a_1 * b_2$* and `$raw$`")
        #expect(output.contains("<em>Area <span class=\"katex\""))
        #expect(output.contains("<code>$raw$</code>"))
    }

    @Test func rawHTMLBlocksAreStillFiltered() {
        let output = html("<script>alert(1)</script>\n\n<div align=\"center\">ok</div>")
        #expect(output.contains("&lt;script&gt;"))
        #expect(output.contains("<div align=\"center\">ok</div>"))
    }

    @Test func remoteImagesStayPlaceholders() {
        let output = html("![Logo](https://example.com/logo.png) ![Local](images/a.png)")
        #expect(output.contains("<a class=\"remote-image-placeholder\" href=\"https://example.com/logo.png\">Remote image: Logo</a>"))
        #expect(output.contains("<img src=\"images/a.png\" alt=\"Local\"/>"))
    }

    @Test func inPageFragmentsAreRecognized() throws {
        let document = try #require(URL(string: "file:///tmp/docs/"))
        let anchor = try #require(URL(string: "file:///tmp/docs/#getting-started"))
        let other = try #require(URL(string: "file:///tmp/docs/other.md#setup"))
        let blank = try #require(URL(string: "about:blank#fn-1"))
        #expect(markdownPreviewInPageFragment(of: anchor, documentURL: document) == "getting-started")
        #expect(markdownPreviewInPageFragment(of: other, documentURL: document) == nil)
        #expect(markdownPreviewInPageFragment(of: blank, documentURL: nil) == "fn-1")
    }

    @Test func footnoteIDsDifferingInCaseGetTheirOwnAnchors() {
        let output = html("A[^Note] and b[^note].\n\n[^Note]: First.\n[^note]: Second.")
        #expect(output.contains("href=\"#fn-note\""))
        #expect(output.contains("href=\"#fn-note-2\""))
        #expect(output.contains("<li id=\"fn-note\">"))
        #expect(output.contains("<li id=\"fn-note-2\">"))
    }

    @Test func tasksInsideFootnotesHaveNoSourceLine() {
        let output = html("- [ ] Top\n\nText[^1]\n\n[^1]: Note\n\n    - [ ] Inside")
        #expect(output.contains("data-source-line=\"0\""))
        #expect(output.components(separatedBy: "data-source-line").count == 2)
    }
}
