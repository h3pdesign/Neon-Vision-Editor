import Foundation
import Markdown

/// Renders Markdown for the preview, copied HTML and PDF export.
///
/// swift-markdown (cmark-gfm) supplies the block structure: nested lists, list
/// start numbers, multi-paragraph items, reference links and indented code.
/// Code blocks, Mermaid, KaTeX math, raw HTML filtering and images keep using
/// the preview helpers, so the output stays inert and theme-compatible.
/// Front matter, footnotes and GitHub alerts are handled here because
/// cmark-gfm does not parse them.
nonisolated enum MarkdownHTMLRenderer {
    typealias Dialect = ContentView.MarkdownPreviewDialect

    static func render(_ markdown: String, dialect: Dialect) -> String {
        var lines = MarkdownSourceLines(markdown)
        let frontMatter = MarkdownFrontMatter.extract(from: &lines)
        let footnotes = dialect == .gfm ? MarkdownFootnotes.extract(from: &lines) : [:]
        let math = MarkdownMathProtection.protect(&lines)

        var writer = MarkdownHTMLWriter(
            dialect: dialect,
            math: math,
            lines: lines,
            footnoteDefinitions: footnotes
        )
        let document = Document(parsing: lines.text, options: [.disableSmartOpts])
        var html = frontMatter.map(MarkdownFrontMatter.html) ?? ""
        html += writer.blocks(document.children)
        html += writer.footnotesHTML()
        return math.restoring(in: html)
    }

    /// GitHub-compatible heading anchor: lowercase, punctuation removed,
    /// spaces replaced by hyphens.
    static func slug(for title: String) -> String {
        var slug = ""
        for scalar in title.lowercased().unicodeScalars {
            if CharacterSet.alphanumerics.contains(scalar) || scalar == "-" || scalar == "_" {
                slug.unicodeScalars.append(scalar)
            } else if scalar == " " {
                slug.append("-")
            }
        }
        return slug
    }
}

// MARK: - Source lines

/// Document lines plus the original line number of each, so features such as
/// task toggling can map rendered elements back to the editor.
nonisolated struct MarkdownSourceLines {
    var lines: [String]
    var originalLineNumbers: [Int]

    init(_ markdown: String) {
        lines = markdown.replacingOccurrences(of: "\r\n", with: "\n").components(separatedBy: "\n")
        originalLineNumbers = Array(lines.indices)
    }

    var text: String { lines.joined(separator: "\n") }

    /// Zero-based original line for a one-based parsed line.
    func originalLine(forParsedLine line: Int) -> Int? {
        let index = line - 1
        guard originalLineNumbers.indices.contains(index) else { return nil }
        return originalLineNumbers[index]
    }

    mutating func removeLines(in range: Range<Int>) {
        lines.removeSubrange(range)
        originalLineNumbers.removeSubrange(range)
    }

    /// Indices of lines that are outside fenced code blocks.
    func proseLineIndices() -> [Int] {
        var result: [Int] = []
        var fence: (marker: Character, length: Int)?
        for (index, line) in lines.enumerated() {
            let content = Self.containerContent(of: line)
            if let open = fence {
                if let close = Self.fence(in: content), close.marker == open.marker,
                   close.length >= open.length, close.info.isEmpty {
                    fence = nil
                }
                continue
            }
            if let open = Self.fence(in: content) {
                fence = (open.marker, open.length)
                continue
            }
            result.append(index)
        }
        return result
    }

    /// The line without block quote markers, list markers and indentation.
    static func containerContent(of line: String) -> Substring {
        var rest = line[...]
        while true {
            let trimmed = rest.drop(while: { $0 == " " || $0 == "\t" })
            if trimmed.first == ">" {
                rest = trimmed.dropFirst()
                continue
            }
            if let marker = listMarkerLength(in: trimmed) {
                rest = trimmed.dropFirst(marker)
                continue
            }
            return trimmed
        }
    }

    private static func listMarkerLength(in text: Substring) -> Int? {
        guard let first = text.first else { return nil }
        var length = 0
        if first == "-" || first == "*" || first == "+" {
            length = 1
        } else if first.isASCII, first.isNumber {
            let digits = text.prefix(while: { $0.isASCII && $0.isNumber }).count
            guard digits <= 9 else { return nil }
            let delimiterIndex = text.index(text.startIndex, offsetBy: digits)
            guard delimiterIndex < text.endIndex, text[delimiterIndex] == "." || text[delimiterIndex] == ")" else { return nil }
            length = digits + 1
        } else {
            return nil
        }
        let afterMarker = text.dropFirst(length)
        guard let space = afterMarker.first, space == " " || space == "\t" else { return nil }
        return length + 1
    }

    static func fence(in content: Substring) -> (marker: Character, length: Int, info: String)? {
        guard let first = content.first, first == "`" || first == "~" else { return nil }
        let length = content.prefix(while: { $0 == first }).count
        guard length >= 3 else { return nil }
        let info = content.dropFirst(length).trimmingCharacters(in: .whitespaces)
        if first == "`", info.contains("`") { return nil }
        return (first, length, info)
    }
}

// MARK: - Front matter

nonisolated enum MarkdownFrontMatter {
    struct Entry {
        let key: String
        var value: String
    }

    /// Removes a leading YAML front matter block (`---` … `---` or `...`).
    static func extract(from lines: inout MarkdownSourceLines) -> [Entry]? {
        guard lines.lines.first?.trimmingCharacters(in: .whitespaces) == "---" else { return nil }
        let searchLimit = min(lines.lines.count, 400)
        guard searchLimit > 2,
              let closing = (1..<searchLimit).first(where: {
                  let line = lines.lines[$0].trimmingCharacters(in: .whitespaces)
                  return line == "---" || line == "..."
              }), closing > 1 else { return nil }
        let body = Array(lines.lines[1..<closing])
        var entries: [Entry] = []
        for line in body {
            guard !line.trimmingCharacters(in: .whitespaces).isEmpty,
                  !line.trimmingCharacters(in: .whitespaces).hasPrefix("#") else { continue }
            let isContinuation = line.first == " " || line.first == "\t" || line.hasPrefix("- ")
            if !isContinuation, let colon = line.firstIndex(of: ":") {
                let key = line[..<colon].trimmingCharacters(in: .whitespaces)
                guard !key.isEmpty, !key.contains(" ") || key.count <= 40 else { return nil }
                let value = line[line.index(after: colon)...].trimmingCharacters(in: .whitespaces)
                entries.append(Entry(key: key, value: unquoted(value)))
            } else if !entries.isEmpty {
                var item = line.trimmingCharacters(in: .whitespaces)
                if item.hasPrefix("- ") { item = String(item.dropFirst(2)) }
                let index = entries.count - 1
                entries[index].value += entries[index].value.isEmpty ? unquoted(item) : ", " + unquoted(item)
            } else {
                return nil
            }
        }
        guard !entries.isEmpty else { return nil }
        lines.removeLines(in: 0..<(closing + 1))
        return entries
    }

    static func html(_ entries: [Entry]) -> String {
        let rows = entries.map {
            "<tr><th>\(ContentView.escapedHTML($0.key))</th><td>\(ContentView.escapedHTML($0.value))</td></tr>"
        }.joined(separator: "\n")
        return """
        <details class="front-matter">
        <summary>Front Matter</summary>
        <table>
        <tbody>
        \(rows)
        </tbody>
        </table>
        </details>

        """
    }

    private static func unquoted(_ value: String) -> String {
        guard value.count >= 2,
              let first = value.first, let last = value.last,
              first == last, first == "\"" || first == "'" else { return value }
        return String(value.dropFirst().dropLast())
    }
}

// MARK: - Footnotes

nonisolated enum MarkdownFootnotes {
    private static let definitionRegex = try! NSRegularExpression(pattern: #"^ {0,3}\[\^([^\]\s]+)\]:[ \t]?(.*)$"#)

    /// Removes `[^id]: text` definitions (with indented continuation lines)
    /// and returns their Markdown keyed by id.
    static func extract(from lines: inout MarkdownSourceLines) -> [String: String] {
        guard lines.lines.contains(where: { $0.contains("[^") }) else { return [:] }
        let prose = Set(lines.proseLineIndices())
        var definitions: [String: String] = [:]
        var removals: [Range<Int>] = []
        var index = 0
        while index < lines.lines.count {
            let line = lines.lines[index]
            guard prose.contains(index),
                  let match = definitionRegex.firstMatch(in: line, range: NSRange(line.startIndex..., in: line)),
                  let idRange = Range(match.range(at: 1), in: line),
                  let textRange = Range(match.range(at: 2), in: line) else {
                index += 1
                continue
            }
            var body = [String(line[textRange])]
            var end = index + 1
            while end < lines.lines.count {
                let next = lines.lines[end]
                if next.hasPrefix("    ") || next.hasPrefix("\t") {
                    body.append(next.hasPrefix("\t") ? String(next.dropFirst()) : String(next.dropFirst(4)))
                    end += 1
                } else if next.trimmingCharacters(in: .whitespaces).isEmpty,
                          end + 1 < lines.lines.count,
                          lines.lines[end + 1].hasPrefix("    ") || lines.lines[end + 1].hasPrefix("\t") {
                    body.append("")
                    end += 1
                } else {
                    break
                }
            }
            let id = String(line[idRange])
            if definitions[id] == nil {
                definitions[id] = body.joined(separator: "\n")
            }
            removals.append(index..<end)
            index = end
        }
        for range in removals.reversed() {
            lines.removeLines(in: range)
        }
        return definitions
    }
}

// MARK: - Math

/// Replaces formulas with inert tokens before parsing, so Markdown emphasis,
/// escapes and table cells cannot change TeX source.
nonisolated struct MarkdownMathProtection {
    struct Formula {
        let source: String
        let original: String
        let display: Bool
    }

    private(set) var formulas: [String: Formula] = [:]
    private(set) var displayTokens: Set<String> = []
    private static let tokenRegex = try! NSRegularExpression(pattern: "NVEMATH[0-9A-Fa-f]{32}TOKEN[0-9]+END")

    static func protect(_ lines: inout MarkdownSourceLines) -> MarkdownMathProtection {
        var protection = MarkdownMathProtection()
        guard lines.lines.contains(where: { $0.contains("$") || $0.contains(#"\("#) || $0.contains(#"\["#) }) else {
            return protection
        }
        let displayPrefix = "NVEMATH\(UUID().uuidString.replacingOccurrences(of: "-", with: ""))TOKEN"
        var displayCount = 0
        var removals: [Range<Int>] = []
        let prose = lines.proseLineIndices()
        var skipUntil = -1
        for index in prose where index > skipUntil {
            let line = lines.lines[index]
            let content = MarkdownSourceLines.containerContent(of: line)
            if content.hasPrefix("$$") || content.hasPrefix(#"\["#),
               let block = MarkdownMathRenderer.displayBlock(
                   in: lines.lines,
                   at: index,
                   quoted: line.prefix(upTo: content.startIndex).contains(">"),
                   firstLine: String(content)
               ) {
                let token = "\(displayPrefix)\(displayCount)END"
                displayCount += 1
                let original = lines.lines[index..<block.nextLine].joined(separator: "\n")
                protection.formulas[token] = Formula(source: block.source, original: original, display: true)
                protection.displayTokens.insert(token)
                lines.lines[index] = String(line[..<content.startIndex]) + token
                if block.nextLine > index + 1 {
                    removals.append((index + 1)..<block.nextLine)
                }
                skipUntil = block.nextLine - 1
                continue
            }
            let inline = MarkdownMathRenderer.protectInline(in: line)
            guard !inline.replacements.isEmpty else { continue }
            lines.lines[index] = inline.text
            for replacement in inline.replacements {
                protection.formulas[replacement.token] = Formula(
                    source: replacement.source,
                    original: replacement.original,
                    display: replacement.display
                )
            }
        }
        for range in removals.reversed() {
            lines.removeLines(in: range)
        }
        return protection
    }

    var isEmpty: Bool { formulas.isEmpty }

    func isDisplayToken(_ text: String) -> Bool {
        displayTokens.contains(text.trimmingCharacters(in: .whitespaces))
    }

    /// Puts the TeX source back, for code and plain text such as anchors.
    func restoringSource(in text: String) -> String {
        guard !isEmpty, text.contains("NVEMATH") else { return text }
        return replacingTokens(in: text) { $0.original }
    }

    /// Renders every remaining token with KaTeX.
    func restoring(in html: String) -> String {
        guard !isEmpty, html.contains("NVEMATH") else { return html }
        return replacingTokens(in: html) { MarkdownMathRenderer.render($0.source, display: $0.display) }
    }

    private func replacingTokens(in text: String, with replacement: (Formula) -> String) -> String {
        let nsText = text as NSString
        var output = ""
        var cursor = 0
        for match in Self.tokenRegex.matches(in: text, range: NSRange(location: 0, length: nsText.length)) {
            let token = nsText.substring(with: match.range)
            guard let formula = formulas[token] else { continue }
            output += nsText.substring(with: NSRange(location: cursor, length: match.range.location - cursor))
            output += replacement(formula)
            cursor = match.range.location + match.range.length
        }
        output += nsText.substring(from: cursor)
        return output
    }
}

// MARK: - HTML writer

nonisolated struct MarkdownHTMLWriter {
    typealias Dialect = ContentView.MarkdownPreviewDialect

    private static let footnoteReferenceRegex = try! NSRegularExpression(pattern: #"\[\^([^\]\s]+)\]"#)
    private static let alertKinds = ["NOTE", "TIP", "IMPORTANT", "WARNING", "CAUTION"]

    let dialect: Dialect
    let math: MarkdownMathProtection
    let lines: MarkdownSourceLines
    let footnoteDefinitions: [String: String]

    private var footnoteOrder: [String] = []
    private var footnoteReferenceCounts: [String: Int] = [:]
    private var headingSlugCounts: [String: Int] = [:]
    private var footnoteAnchors: [String: String] = [:]
    private var linkDepth = 0
    /// False for footnote text, which is parsed on its own: its line numbers
    /// don't match the document, so its tasks can't be toggled from the preview.
    private var emitsSourceLines = true

    init(dialect: Dialect, math: MarkdownMathProtection, lines: MarkdownSourceLines, footnoteDefinitions: [String: String]) {
        self.dialect = dialect
        self.math = math
        self.lines = lines
        self.footnoteDefinitions = footnoteDefinitions
    }

    // MARK: Blocks

    mutating func blocks(_ children: some Sequence<Markup>) -> String {
        children.map { block($0) }.joined()
    }

    mutating func block(_ markup: Markup) -> String {
        switch markup {
        case let paragraph as Paragraph:
            return paragraphHTML(paragraph, tight: false) + "\n"
        case let heading as Heading:
            let level = min(max(heading.level, 1), 6)
            let id = uniqueSlug(math.restoringSource(in: plainText(heading.children)))
            let idAttribute = id.isEmpty ? "" : " id=\"\(ContentView.escapedHTML(id))\""
            return "<h\(level)\(idAttribute)>\(inlines(heading.children))</h\(level)>\n"
        case let quote as BlockQuote:
            if dialect == .gfm, let alert = alertHTML(quote) {
                return alert
            }
            return "<blockquote>\n" + blocks(quote.children) + "</blockquote>\n"
        case let code as CodeBlock:
            var source = math.restoringSource(in: code.code)
            if source.hasSuffix("\n") { source.removeLast() }
            let language = code.language?.trimmingCharacters(in: .whitespaces)
            return ContentView.fencedCodeHTML(
                source,
                language: language?.isEmpty == false ? language : nil,
                marker: "`",
                dialect: dialect
            ) + "\n"
        case let html as HTMLBlock:
            var raw = math.restoringSource(in: html.rawHTML)
            while raw.hasSuffix("\n") { raw.removeLast() }
            return ContentView.safeMarkdownRawHTML(raw) + "\n"
        case is ThematicBreak:
            return "<hr/>\n"
        case let list as OrderedList:
            let start = list.startIndex == 1 ? "" : " start=\"\(list.startIndex)\""
            return "<ol\(start)>\n" + listItems(list) + "</ol>\n"
        case let list as UnorderedList:
            return "<ul>\n" + listItems(list) + "</ul>\n"
        case let table as Table:
            return tableHTML(table)
        default:
            return blocks(markup.children)
        }
    }

    private mutating func paragraphHTML(_ paragraph: Paragraph, tight: Bool) -> String {
        // Split the paragraph at display formulas so they render as blocks.
        let math = self.math
        var segments: [(display: String?, inlines: [Markup])] = [(nil, [])]
        var currentLine: [Markup] = []
        func flushLine() {
            if currentLine.count == 1, let text = currentLine.first as? Text, math.isDisplayToken(text.string) {
                segments.append((text.string.trimmingCharacters(in: .whitespaces), []))
                segments.append((nil, []))
            } else {
                if !segments[segments.count - 1].inlines.isEmpty, !currentLine.isEmpty {
                    segments[segments.count - 1].inlines.append(SoftBreak())
                }
                segments[segments.count - 1].inlines.append(contentsOf: currentLine)
            }
            currentLine.removeAll()
        }
        for child in paragraph.children {
            if child is SoftBreak || child is LineBreak {
                flushLine()
            } else {
                currentLine.append(child)
            }
        }
        flushLine()

        var parts: [String] = []
        for segment in segments {
            if let token = segment.display {
                parts.append("<div class=\"markdown-math-display\">\(token)</div>")
            } else if !segment.inlines.isEmpty {
                let content = inlines(segment.inlines)
                parts.append(tight ? content : "<p>\(content)</p>")
            }
        }
        return parts.joined(separator: "\n")
    }

    private mutating func listItems(_ list: Markup) -> String {
        let tight = isTight(list)
        var html = ""
        for case let item as ListItem in list.children {
            var attributes = ""
            var prefix = ""
            if let checkbox = item.checkbox {
                if dialect == .gfm {
                    let line = emitsSourceLines
                        ? item.range.flatMap { lines.originalLine(forParsedLine: $0.lowerBound.line) }
                        : nil
                    let lineAttribute = line.map { " data-source-line=\"\($0)\"" } ?? ""
                    attributes = " class=\"task-list-item\"\(lineAttribute)"
                    prefix = "<input type=\"checkbox\" disabled\(checkbox == .checked ? " checked" : "")/> "
                } else {
                    prefix = checkbox == .checked ? "[x] " : "[ ] "
                }
            }
            var content = ""
            var previousWasTightParagraph = false
            for child in item.children {
                if tight, let paragraph = child as? Paragraph {
                    if !content.isEmpty { content += "\n" }
                    content += paragraphHTML(paragraph, tight: true)
                    previousWasTightParagraph = true
                } else {
                    if previousWasTightParagraph || (content.isEmpty && !tight) { content += "\n" }
                    content += block(child)
                    previousWasTightParagraph = false
                }
            }
            html += "<li\(attributes)>\(prefix)\(content)</li>\n"
        }
        return html
    }

    /// cmark-gfm keeps list tightness internal, so derive it like CommonMark:
    /// a list is loose when blank lines separate its items or their blocks.
    private func isTight(_ list: Markup) -> Bool {
        let items = Array(list.children)
        func separated(_ blocks: [Markup]) -> Bool {
            for (previous, next) in zip(blocks, blocks.dropFirst()) {
                guard let end = previous.range?.upperBound.line,
                      let start = next.range?.lowerBound.line else { continue }
                if start - end > 1 || hasBlankLine(from: end, to: start) { return true }
            }
            return false
        }
        if separated(items) { return false }
        for item in items where separated(Array(item.children)) {
            return false
        }
        return true
    }

    private func hasBlankLine(from endLine: Int, to startLine: Int) -> Bool {
        guard startLine > endLine + 1 else { return false }
        for line in (endLine + 1)..<startLine where lines.lines.indices.contains(line - 1) {
            if MarkdownSourceLines.containerContent(of: lines.lines[line - 1]).trimmingCharacters(in: .whitespaces).isEmpty {
                return true
            }
        }
        return false
    }

    private mutating func tableHTML(_ table: Table) -> String {
        guard dialect == .gfm else {
            let source = math.restoringSource(in: table.format())
            let rows = source.split(separator: "\n", omittingEmptySubsequences: true)
                .map { ContentView.escapedHTML(String($0)) }
            return "<p>\(rows.joined(separator: "<br/>"))</p>\n"
        }
        let alignments = table.columnAlignments
        func cells(_ row: Markup, tag: String) -> String {
            var html = ""
            for (column, child) in row.children.enumerated() {
                guard let cell = child as? Table.Cell, cell.colspan > 0, cell.rowspan > 0 else { continue }
                var attributes = ""
                if column < alignments.count, let alignment = alignments[column] {
                    let value: String
                    switch alignment {
                    case .left: value = "left"
                    case .center: value = "center"
                    case .right: value = "right"
                    }
                    attributes += " style=\"text-align: \(value);\""
                }
                if cell.colspan > 1 { attributes += " colspan=\"\(cell.colspan)\"" }
                if cell.rowspan > 1 { attributes += " rowspan=\"\(cell.rowspan)\"" }
                html += "<\(tag)\(attributes)>\(inlines(cell.children))</\(tag)>"
            }
            return html
        }
        let head = "<thead><tr>\(cells(table.head, tag: "th"))</tr></thead>"
        var bodyRows: [String] = []
        for row in table.body.children {
            bodyRows.append("<tr>\(cells(row, tag: "td"))</tr>")
        }
        let rows = bodyRows.joined(separator: "\n")
        return """
        <div class="table-scroll">
        <table>
        \(head)
        <tbody>
        \(rows)
        </tbody>
        </table>
        </div>

        """
    }

    /// GitHub alert syntax: a block quote that starts with `[!NOTE]` and friends.
    private mutating func alertHTML(_ quote: BlockQuote) -> String? {
        guard let first = quote.child(at: 0) as? Paragraph else { return nil }
        let children = Array(first.children)
        var markerTexts = ""
        var markerEnd = 0
        for child in children {
            if let text = child as? Text {
                markerTexts += text.string
                markerEnd += 1
            } else {
                break
            }
        }
        let marker = markerTexts.trimmingCharacters(in: .whitespaces)
        guard marker.hasPrefix("[!"), marker.hasSuffix("]") else { return nil }
        let kind = marker.dropFirst(2).dropLast().uppercased()
        guard Self.alertKinds.contains(kind) else { return nil }
        guard markerEnd == children.count || children[markerEnd] is SoftBreak || children[markerEnd] is LineBreak else {
            return nil
        }
        let title = String(kind.prefix(1)) + kind.dropFirst().lowercased()
        var html = "<div class=\"markdown-alert markdown-alert-\(kind.lowercased())\" role=\"note\">\n"
        html += "<p class=\"markdown-alert-title\">\(title)</p>\n"
        let remaining = Array(children.dropFirst(markerEnd + 1))
        if !remaining.isEmpty {
            html += "<p>\(inlines(remaining))</p>\n"
        }
        html += blocks(quote.children.dropFirst())
        html += "</div>\n"
        return html
    }

    // MARK: Inlines

    mutating func inlines(_ children: some Sequence<Markup>) -> String {
        var html = ""
        var pendingText = ""
        for child in children {
            if let text = child as? Text {
                pendingText += text.string
                continue
            }
            if !pendingText.isEmpty {
                html += textHTML(pendingText)
                pendingText = ""
            }
            html += inline(child)
        }
        if !pendingText.isEmpty {
            html += textHTML(pendingText)
        }
        return html
    }

    private mutating func inline(_ markup: Markup) -> String {
        switch markup {
        case let text as Text:
            return textHTML(text.string)
        case let code as InlineCode:
            return "<code>\(ContentView.escapedHTML(math.restoringSource(in: code.code)))</code>"
        case let emphasis as Emphasis:
            return "<em>\(inlines(emphasis.children))</em>"
        case let strong as Strong:
            return "<strong>\(inlines(strong.children))</strong>"
        case let strike as Strikethrough:
            let content = inlines(strike.children)
            return dialect == .gfm ? "<del>\(content)</del>" : "~~\(content)~~"
        case let link as Link:
            let content = withinLink { $0.inlines(link.children) }
            guard let destination = link.destination, Self.isSafeLinkDestination(destination) else {
                return content
            }
            let title = link.title.map { " title=\"\(ContentView.escapedHTML($0))\"" } ?? ""
            return "<a href=\"\(ContentView.escapedHTML(destination))\"\(title)>\(content)</a>"
        case let image as Image:
            let alt = math.restoringSource(in: plainText(image.children))
            guard let source = image.source, !source.isEmpty else { return ContentView.escapedHTML(alt) }
            return ContentView.markdownImageHTML(
                source: ContentView.escapedHTML(source),
                alt: ContentView.escapedHTML(alt)
            )
        case let html as InlineHTML:
            let raw = math.restoringSource(in: html.rawHTML)
            return ContentView.isSafePassiveMarkdownHTML(raw) ? raw : ContentView.escapedHTML(raw)
        case is LineBreak, is SoftBreak:
            return "<br/>"
        case let symbol as SymbolLink:
            return "<code>\(ContentView.escapedHTML(symbol.destination ?? ""))</code>"
        default:
            return inlines(markup.children)
        }
    }

    private mutating func withinLink(_ body: (inout MarkdownHTMLWriter) -> String) -> String {
        linkDepth += 1
        defer { linkDepth -= 1 }
        return body(&self)
    }

    private mutating func textHTML(_ text: String) -> String {
        var html = ContentView.escapedHTML(text)
        if dialect == .gfm, linkDepth == 0 {
            html = ContentView.replacingBareAutolinksOutsideTags(in: html)
            if !footnoteDefinitions.isEmpty, html.contains("[^") {
                html = footnoteReferences(in: html)
            }
        }
        return html
    }

    private mutating func footnoteReferences(in html: String) -> String {
        let nsHTML = html as NSString
        var output = ""
        var cursor = 0
        for match in Self.footnoteReferenceRegex.matches(in: html, range: NSRange(location: 0, length: nsHTML.length)) {
            let id = nsHTML.substring(with: match.range(at: 1))
            guard footnoteDefinitions[id] != nil else { continue }
            if !footnoteOrder.contains(id) { footnoteOrder.append(id) }
            let number = (footnoteOrder.firstIndex(of: id) ?? 0) + 1
            let count = (footnoteReferenceCounts[id] ?? 0) + 1
            footnoteReferenceCounts[id] = count
            let anchor = footnoteAnchor(id)
            let referenceID = count == 1 ? "fnref-\(anchor)" : "fnref-\(anchor)-\(count)"
            output += nsHTML.substring(with: NSRange(location: cursor, length: match.range.location - cursor))
            output += "<sup class=\"footnote-ref\"><a href=\"#fn-\(anchor)\" id=\"\(referenceID)\">\(number)</a></sup>"
            cursor = match.range.location + match.range.length
        }
        output += nsHTML.substring(from: cursor)
        return output
    }

    /// Footnote list for every referenced definition, in reference order.
    mutating func footnotesHTML() -> String {
        guard !footnoteOrder.isEmpty else { return "" }
        var items: [String] = []
        var index = 0
        // Footnote text can reference further footnotes, so walk the growing list.
        while index < footnoteOrder.count {
            let id = footnoteOrder[index]
            index += 1
            let anchor = footnoteAnchor(id)
            var nestedLines = MarkdownSourceLines(footnoteDefinitions[id] ?? "")
            let nestedMath = MarkdownMathProtection.protect(&nestedLines)
            var nested = MarkdownHTMLWriter(
                dialect: dialect,
                math: nestedMath,
                lines: nestedLines,
                footnoteDefinitions: footnoteDefinitions
            )
            nested.footnoteOrder = footnoteOrder
            nested.footnoteReferenceCounts = footnoteReferenceCounts
            nested.headingSlugCounts = headingSlugCounts
            nested.footnoteAnchors = footnoteAnchors
            nested.emitsSourceLines = false
            var content = nestedMath.restoring(in: nested.blocks(Document(parsing: nestedLines.text, options: [.disableSmartOpts]).children))
            footnoteOrder = nested.footnoteOrder
            footnoteReferenceCounts = nested.footnoteReferenceCounts
            footnoteAnchors = nested.footnoteAnchors
            let backReference = "<a href=\"#fnref-\(anchor)\" class=\"footnote-backref\" aria-label=\"Back to reference \(index)\">↩</a>"
            if content.hasSuffix("</p>\n") {
                content = String(content.dropLast(5)) + " \(backReference)</p>\n"
            } else {
                content += "<p>\(backReference)</p>\n"
            }
            items.append("<li id=\"fn-\(anchor)\">\n\(content)</li>")
        }
        return """
        <section class="footnotes" aria-label="Footnotes">
        <hr/>
        <ol>
        \(items.joined(separator: "\n"))
        </ol>
        </section>

        """
    }

    // MARK: Helpers

    private func plainText(_ children: some Sequence<Markup>) -> String {
        children.map { child -> String in
            switch child {
            case let text as Text: return text.string
            case let code as InlineCode: return code.code
            case is SoftBreak, is LineBreak: return " "
            case let html as InlineHTML: return html.rawHTML.hasPrefix("<") ? "" : html.rawHTML
            default: return plainText(child.children)
            }
        }.joined()
    }

    private mutating func uniqueSlug(_ title: String) -> String {
        let base = MarkdownHTMLRenderer.slug(for: title)
        guard !base.isEmpty else { return "" }
        let count = headingSlugCounts[base, default: 0]
        headingSlugCounts[base] = count + 1
        return count == 0 ? base : "\(base)-\(count)"
    }

    /// A unique anchor per footnote id, so ids that differ only in case or
    /// punctuation (`[^Note]`, `[^note]`) don't share one target.
    private mutating func footnoteAnchor(_ id: String) -> String {
        if let anchor = footnoteAnchors[id] { return anchor }
        let slug = MarkdownHTMLRenderer.slug(for: id)
        let base = slug.isEmpty ? "note" : slug
        let used = Set(footnoteAnchors.values)
        var anchor = base
        var suffix = 2
        while used.contains(anchor) {
            anchor = "\(base)-\(suffix)"
            suffix += 1
        }
        footnoteAnchors[id] = anchor
        return anchor
    }

    static func isSafeLinkDestination(_ destination: String) -> Bool {
        let scheme = destination
            .trimmingCharacters(in: .whitespacesAndNewlines)
            .lowercased()
            .filter { !$0.isWhitespace && $0 != "\0" }
        return !(scheme.hasPrefix("javascript:") || scheme.hasPrefix("vbscript:") || scheme.hasPrefix("data:"))
    }
}
