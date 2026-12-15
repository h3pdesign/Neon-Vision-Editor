//
//  MarkdownQuickLookView.swift
//  Neon Vision Editor Quick Look
//
//  Native, lightweight Markdown document preview for Quick Look.
//

import SwiftUI

struct MarkdownQuickLookView: View {
    let model: PreviewModel
    let theme: EditorTheme
    let showsControls: Bool

    @State private var showsTableOfContents = false
    @State private var showsSource = false
    @State private var document: MarkdownQuickLookDocument

    init(model: PreviewModel, theme: EditorTheme, showsControls: Bool) {
        self.model = model
        self.theme = theme
        self.showsControls = showsControls
        _document = State(initialValue: MarkdownQuickLookDocument(source: model.text))
    }

    var body: some View {
        ZStack(alignment: .topLeading) {
            if showsSource {
                EditorView(
                    text: model.text,
                    contentType: model.contentType,
                    fileExtension: model.fileExtension,
                    fileName: model.fileName,
                    theme: theme,
                    isTruncated: model.isTruncated
                )
            } else {
                documentView
            }

            if showsControls {
                controls
                    .padding(.horizontal, 16)
                    .padding(.top, 14)
            }
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity)
        // Let Finder remain visible behind the document while preserving
        // enough contrast for rendered Markdown.
        .background(.thinMaterial)
        .onChange(of: model.text) { _, newText in
            document = MarkdownQuickLookDocument(source: newText)
            showsTableOfContents = false
        }
    }

    private var documentView: some View {
        ScrollViewReader { proxy in
            HStack(spacing: 0) {
                if showsTableOfContents, !document.headings.isEmpty {
                    tableOfContents(proxy: proxy)
                        .transition(.move(edge: .leading).combined(with: .opacity))
                }

                ScrollView {
                    LazyVStack(alignment: .leading, spacing: 14) {
                        ForEach(document.blocks) { block in
                            MarkdownQuickLookBlockView(block: block)
                                .id(block.id)
                        }
                    }
                    .padding(.horizontal, 28)
                    .padding(.top, showsControls ? 64 : 24)
                    .padding(.bottom, 28)
                    .frame(maxWidth: .infinity, alignment: .leading)
                    .textSelection(.enabled)
                }
                .scrollIndicators(.automatic)
            }
            .animation(.easeInOut(duration: 0.18), value: showsTableOfContents)
        }
    }

    private var controls: some View {
        HStack(alignment: .center, spacing: 2) {
            Button {
                showsSource = false
            } label: {
                Label("Preview", systemImage: "doc.richtext")
            }
            .accessibilityLabel("Show rendered Markdown preview")
            .accessibilityAddTraits(showsSource ? [] : .isSelected)
            .quickLookControl(isActive: !showsSource)

            Button {
                showsSource = true
            } label: {
                Label("Source", systemImage: "chevron.left.forwardslash.chevron.right")
            }
            .accessibilityLabel("Show Markdown source")
            .accessibilityAddTraits(showsSource ? .isSelected : [])
            .quickLookControl(isActive: showsSource)

            if !showsSource, !document.headings.isEmpty {
                Divider()
                    .frame(height: 16)
                    .padding(.horizontal, 2)

                Button {
                    showsTableOfContents.toggle()
                } label: {
                    Label("Contents", systemImage: "list.bullet.indent")
                }
                .accessibilityLabel(showsTableOfContents ? "Hide table of contents" : "Show table of contents")
                .quickLookControl(isActive: showsTableOfContents)
            }
        }
        .padding(4)
        .background(.regularMaterial, in: RoundedRectangle(cornerRadius: 11, style: .continuous))
        .overlay {
            RoundedRectangle(cornerRadius: 11, style: .continuous)
                .strokeBorder(Color.primary.opacity(0.10))
        }
        .shadow(color: .black.opacity(0.10), radius: 6, y: 2)
        .frame(maxWidth: .infinity, alignment: .leading)
    }

    private func tableOfContents(proxy: ScrollViewProxy) -> some View {
        ScrollView {
            LazyVStack(alignment: .leading, spacing: 4) {
                Text("Contents")
                    .font(.system(size: 10, weight: .semibold))
                    .foregroundStyle(.secondary)
                    .padding(.bottom, 6)

                ForEach(document.headings) { heading in
                    Button {
                        withAnimation(.easeInOut(duration: 0.18)) {
                            proxy.scrollTo(heading.id, anchor: .top)
                        }
                    } label: {
                        Text(heading.title)
                            .font(.system(size: 10, weight: heading.level <= 2 ? .semibold : .regular))
                            .lineLimit(2)
                            .multilineTextAlignment(.leading)
                            .frame(maxWidth: .infinity, alignment: .leading)
                            .padding(.leading, CGFloat(max(0, heading.level - 1)) * 8)
                            .padding(.vertical, 4)
                    }
                    .buttonStyle(.plain)
                    .accessibilityLabel("Go to \(heading.title)")
                }
            }
            .padding(12)
        }
        .frame(width: 210)
        .background(.regularMaterial)
        .overlay(alignment: .trailing) {
            Divider()
        }
        .accessibilityElement(children: .contain)
        .accessibilityLabel("Markdown table of contents")
    }
}

private extension View {
    func quickLookControl(isActive: Bool) -> some View {
        buttonStyle(.plain)
            .font(.system(size: 11, weight: .medium))
            .foregroundStyle(isActive ? Color.accentColor : Color.primary)
            .labelStyle(.titleAndIcon)
            .padding(.horizontal, 9)
            .frame(height: 30, alignment: .center)
            .background(isActive ? Color.accentColor.opacity(0.14) : .clear, in: RoundedRectangle(cornerRadius: 8, style: .continuous))
            .contentShape(RoundedRectangle(cornerRadius: 8, style: .continuous))
    }
}

private struct MarkdownQuickLookBlockView: View {
    let block: MarkdownQuickLookDocument.Block

    var body: some View {
        content
            .padding(.top, block.followsListItem ? 3 : (block.isFirst ? 0 : 12))
    }

    @ViewBuilder
    private var content: some View {
        switch block.kind {
        case let .heading(level, title):
            Text(inlineAttributed(title))
                .font(headingFont(for: level))
                .fontWeight(.bold)
                .foregroundStyle(.primary)
                .padding(.top, level == 1 ? 4 : 10)
                .frame(maxWidth: .infinity, alignment: .leading)
        case let .paragraph(source):
            bodyText(source)
        case let .code(text):
            ScrollView(.horizontal) {
                Text(text)
                    .font(.system(size: 10, design: .monospaced))
                    .fixedSize(horizontal: true, vertical: true)
                    .padding(10)
            }
            .frame(maxWidth: .infinity, alignment: .leading)
            .background(Color.primary.opacity(0.06), in: RoundedRectangle(cornerRadius: 6, style: .continuous))
        case let .listItem(depth, marker, text):
            HStack(alignment: .firstTextBaseline, spacing: 6) {
                listMarker(marker)
                bodyText(text)
            }
            .padding(.leading, CGFloat(depth) * 16 + 4)
        case let .quote(text):
            HStack(alignment: .top, spacing: 10) {
                RoundedRectangle(cornerRadius: 1.5)
                    .fill(Color.secondary.opacity(0.45))
                    .frame(width: 3)
                bodyText(text)
                    .foregroundStyle(.secondary)
            }
            .fixedSize(horizontal: false, vertical: true)
        case let .table(header, rows):
            ScrollView(.horizontal) {
                Grid(alignment: .leading, horizontalSpacing: 14, verticalSpacing: 5) {
                    GridRow {
                        ForEach(header.indices, id: \.self) { column in
                            Text(inlineAttributed(header[column]))
                                .font(.system(size: 10, weight: .semibold))
                        }
                    }
                    Divider()
                        .gridCellUnsizedAxes(.horizontal)
                    ForEach(rows.indices, id: \.self) { row in
                        GridRow {
                            ForEach(header.indices, id: \.self) { column in
                                Text(inlineAttributed(column < rows[row].count ? rows[row][column] : ""))
                                    .font(.system(size: 10))
                            }
                        }
                    }
                }
                .padding(10)
            }
            .frame(maxWidth: .infinity, alignment: .leading)
            .background(Color.primary.opacity(0.04), in: RoundedRectangle(cornerRadius: 6, style: .continuous))
        case .rule:
            Divider()
        case let .frontMatter(text):
            Text(text)
                .font(.system(size: 9, design: .monospaced))
                .foregroundStyle(.secondary)
                .padding(8)
                .frame(maxWidth: .infinity, alignment: .leading)
                .background(Color.primary.opacity(0.04), in: RoundedRectangle(cornerRadius: 6, style: .continuous))
        }
    }

    private func bodyText(_ source: String) -> some View {
        Text(inlineAttributed(source))
            .font(.system(size: 10))
            .foregroundStyle(.primary)
            .lineSpacing(3)
            .fixedSize(horizontal: false, vertical: true)
            .frame(maxWidth: .infinity, alignment: .leading)
    }

    @ViewBuilder
    private func listMarker(_ marker: MarkdownQuickLookDocument.ListMarker) -> some View {
        switch marker {
        case .bullet:
            Text("•")
                .font(.system(size: 10, weight: .bold))
        case let .ordered(number):
            Text(verbatim: "\(number).")
                .font(.system(size: 10).monospacedDigit())
        case let .task(isChecked):
            Image(systemName: isChecked ? "checkmark.square.fill" : "square")
                .font(.system(size: 10))
                .foregroundStyle(isChecked ? Color.accentColor : Color.secondary)
        }
    }

    private func headingFont(for level: Int) -> Font {
        switch level {
        case 1: return .system(size: 21, weight: .bold)
        case 2: return .system(size: 17, weight: .bold)
        case 3: return .system(size: 14, weight: .bold)
        default: return .system(size: 12, weight: .semibold)
        }
    }

    private func inlineAttributed(_ source: String) -> AttributedString {
        let options = AttributedString.MarkdownParsingOptions(
            interpretedSyntax: .inlineOnlyPreservingWhitespace,
            failurePolicy: .returnPartiallyParsedIfPossible
        )
        return (try? AttributedString(markdown: source, options: options)) ?? AttributedString(source)
    }
}

/// Splits Markdown into the block structure Quick Look draws natively:
/// headings, paragraphs, fenced code, nested and task lists, quotes,
/// tables, rules and YAML front matter. Inline syntax is left to
/// `AttributedString(markdown:)`.
struct MarkdownQuickLookDocument {
    struct Heading: Identifiable {
        let id: String
        let level: Int
        let title: String
    }

    enum ListMarker: Equatable {
        case bullet
        case ordered(Int)
        case task(Bool)
    }

    struct Block: Identifiable {
        enum Kind {
            case heading(level: Int, title: String)
            case paragraph(String)
            case code(String)
            case listItem(depth: Int, marker: ListMarker, text: String)
            case quote(String)
            case table(header: [String], rows: [[String]])
            case rule
            case frontMatter(String)
        }

        let id: String
        let kind: Kind
        var isFirst = false
        var followsListItem = false
    }

    let blocks: [Block]
    let headings: [Heading]

    init(source: String) {
        let lines = source
            .replacingOccurrences(of: "\r\n", with: "\n")
            .components(separatedBy: "\n")
        var parsedBlocks: [Block] = []
        var parsedHeadings: [Heading] = []
        var paragraphLines: [String] = []
        var paragraphStart = 0

        func append(_ kind: Block.Kind, at index: Int, prefix: String) {
            var block = Block(id: "\(prefix)-\(index)", kind: kind)
            block.isFirst = parsedBlocks.isEmpty
            if case .listItem = kind, let previous = parsedBlocks.last, case .listItem = previous.kind {
                block.followsListItem = true
            }
            parsedBlocks.append(block)
        }

        func flushParagraph() {
            let text = paragraphLines.joined(separator: "\n")
            if !text.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty {
                append(.paragraph(text), at: paragraphStart, prefix: "body")
            }
            paragraphLines.removeAll(keepingCapacity: true)
        }

        var index = 0
        if let end = Self.frontMatterEnd(in: lines) {
            append(.frontMatter(lines[1..<end].joined(separator: "\n")), at: 0, prefix: "front-matter")
            index = end + 1
        }

        while index < lines.count {
            let line = lines[index]
            let trimmed = line.trimmingCharacters(in: .whitespaces)

            if trimmed.isEmpty {
                flushParagraph()
                index += 1
                continue
            }

            if let fence = Self.fence(in: line) {
                flushParagraph()
                var codeLines: [String] = []
                var cursor = index + 1
                while cursor < lines.count {
                    let candidate = lines[cursor].trimmingCharacters(in: .whitespaces)
                    if candidate.hasPrefix(fence), candidate.allSatisfy({ $0 == fence.first }) { break }
                    codeLines.append(lines[cursor])
                    cursor += 1
                }
                append(.code(codeLines.joined(separator: "\n")), at: index, prefix: "code")
                index = cursor + 1
                continue
            }

            if let heading = Self.heading(in: line) {
                flushParagraph()
                let id = "heading-\(index)"
                parsedHeadings.append(Heading(id: id, level: heading.level, title: heading.title))
                append(.heading(level: heading.level, title: heading.title), at: index, prefix: "heading")
                index += 1
                continue
            }

            if Self.isRule(trimmed) {
                flushParagraph()
                append(.rule, at: index, prefix: "rule")
                index += 1
                continue
            }

            if trimmed.contains("|"), index + 1 < lines.count, Self.isTableSeparator(lines[index + 1]) {
                flushParagraph()
                let header = Self.tableCells(in: line)
                var rows: [[String]] = []
                var cursor = index + 2
                while cursor < lines.count {
                    let row = lines[cursor]
                    guard row.contains("|"), !row.trimmingCharacters(in: .whitespaces).isEmpty else { break }
                    rows.append(Self.tableCells(in: row))
                    cursor += 1
                }
                append(.table(header: header, rows: rows), at: index, prefix: "table")
                index = cursor
                continue
            }

            if trimmed.hasPrefix(">") {
                flushParagraph()
                var quoteLines: [String] = []
                var cursor = index
                while cursor < lines.count {
                    let candidate = lines[cursor].trimmingCharacters(in: .whitespaces)
                    guard candidate.hasPrefix(">") else { break }
                    var content = candidate.dropFirst()
                    if content.first == " " { content = content.dropFirst() }
                    quoteLines.append(String(content))
                    cursor += 1
                }
                append(.quote(quoteLines.joined(separator: "\n")), at: index, prefix: "quote")
                index = cursor
                continue
            }

            if let item = Self.listItem(in: line) {
                flushParagraph()
                var text = item.text
                var cursor = index + 1
                while cursor < lines.count {
                    let next = lines[cursor]
                    let nextTrimmed = next.trimmingCharacters(in: .whitespaces)
                    guard !nextTrimmed.isEmpty,
                          Self.indentWidth(of: next) >= item.contentIndent,
                          Self.listItem(in: next) == nil,
                          Self.fence(in: next) == nil else { break }
                    text += "\n" + nextTrimmed
                    cursor += 1
                }
                append(.listItem(depth: item.depth, marker: item.marker, text: text), at: index, prefix: "list")
                index = cursor
                continue
            }

            if paragraphLines.isEmpty { paragraphStart = index }
            paragraphLines.append(trimmed)
            index += 1
        }
        flushParagraph()

        if parsedBlocks.isEmpty {
            parsedBlocks = [Block(id: "body-empty", kind: .paragraph(source), isFirst: true)]
        }
        blocks = parsedBlocks
        headings = parsedHeadings
    }

    private static func heading(in line: String) -> (level: Int, title: String)? {
        let hashes = line.prefix { $0 == "#" }
        let level = hashes.count
        guard (1...6).contains(level) else { return nil }

        let afterHashes = line.dropFirst(level)
        guard afterHashes.first == " " || afterHashes.first == "\t" else { return nil }
        let title = afterHashes.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !title.isEmpty else { return nil }
        return (level, title)
    }

    private static func frontMatterEnd(in lines: [String]) -> Int? {
        guard lines.first?.trimmingCharacters(in: .whitespaces) == "---", lines.count > 2 else { return nil }
        for index in 1..<lines.count {
            let trimmed = lines[index].trimmingCharacters(in: .whitespaces)
            if trimmed == "---" || trimmed == "..." {
                return index > 1 ? index : nil
            }
            if trimmed.isEmpty, index == 1 { return nil }
        }
        return nil
    }

    private static func fence(in line: String) -> String? {
        guard indentWidth(of: line) <= 3 else { return nil }
        let trimmed = line.trimmingCharacters(in: .whitespaces)
        for marker: Character in ["`", "~"] {
            let run = trimmed.prefix { $0 == marker }
            if run.count >= 3 { return String(run) }
        }
        return nil
    }

    private static func isRule(_ trimmed: String) -> Bool {
        let compact = trimmed.filter { $0 != " " && $0 != "\t" }
        guard compact.count >= 3, let first = compact.first, "-*_".contains(first) else { return false }
        return compact.allSatisfy { $0 == first }
    }

    private static func isTableSeparator(_ line: String) -> Bool {
        let cells = tableCells(in: line)
        guard !cells.isEmpty else { return false }
        return cells.allSatisfy { cell in
            let core = cell.trimmingCharacters(in: CharacterSet(charactersIn: ":"))
            return !core.isEmpty && core.allSatisfy { $0 == "-" }
        }
    }

    private static func tableCells(in line: String) -> [String] {
        var trimmed = line.trimmingCharacters(in: .whitespaces)
        if trimmed.hasPrefix("|") { trimmed.removeFirst() }
        if trimmed.hasSuffix("|"), !trimmed.hasSuffix("\\|") { trimmed.removeLast() }
        var cells: [String] = []
        var current = ""
        var previous: Character?
        var inCode = false
        for character in trimmed {
            if character == "`" { inCode.toggle() }
            if character == "|", previous != "\\", !inCode {
                cells.append(current.trimmingCharacters(in: .whitespaces))
                current = ""
            } else {
                current.append(character)
            }
            previous = character
        }
        cells.append(current.trimmingCharacters(in: .whitespaces))
        return cells
    }

    private static func indentWidth(of line: String) -> Int {
        var width = 0
        for character in line {
            if character == " " { width += 1 } else if character == "\t" { width += 4 } else { break }
        }
        return width
    }

    private static func listItem(in line: String) -> (depth: Int, marker: ListMarker, text: String, contentIndent: Int)? {
        let indent = indentWidth(of: line)
        let rest = line.drop { $0 == " " || $0 == "\t" }
        var marker: ListMarker
        var markerLength: Int
        if let first = rest.first, "-*+".contains(first) {
            marker = .bullet
            markerLength = 1
        } else {
            let digits = rest.prefix { $0.isASCII && $0.isNumber }
            guard (1...9).contains(digits.count),
                  let delimiter = rest.dropFirst(digits.count).first,
                  delimiter == "." || delimiter == ")" else { return nil }
            marker = .ordered(Int(digits) ?? 1)
            markerLength = digits.count + 1
        }
        let afterMarker = rest.dropFirst(markerLength)
        guard let separator = afterMarker.first, separator == " " || separator == "\t" else { return nil }
        var text = afterMarker.drop { $0 == " " || $0 == "\t" }
        if marker == .bullet, text.count >= 3, text.hasPrefix("["),
           let state = text.dropFirst().first, text.dropFirst(2).first == "]",
           text.count == 3 || text.dropFirst(3).first == " " {
            if state == " " {
                marker = .task(false)
            } else if state == "x" || state == "X" {
                marker = .task(true)
            }
            if case .task = marker { text = text.dropFirst(3).drop { $0 == " " } }
        }
        return (indent / 2, marker, String(text), indent + markerLength + 1)
    }
}
