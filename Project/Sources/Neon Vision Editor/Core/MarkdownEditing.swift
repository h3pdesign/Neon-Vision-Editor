import Foundation

/// Text transforms behind the Markdown editing commands: table formatting and
/// cell navigation, task toggling, smart link paste and image assets. They work
/// on plain strings, so the macOS and iOS editors share them.
nonisolated enum MarkdownEditing {
    struct Replacement: Equatable {
        let range: NSRange
        let text: String
        let selection: NSRange
    }

    // MARK: Lines

    static func lineRange(in text: NSString, containing location: Int) -> NSRange {
        text.lineRange(for: NSRange(location: min(max(0, location), text.length), length: 0))
    }

    /// Line content range without its line break.
    static func contentRange(of lineRange: NSRange, in text: NSString) -> NSRange {
        var length = lineRange.length
        while length > 0 {
            let character = text.character(at: lineRange.location + length - 1)
            guard character == 10 || character == 13 else { break }
            length -= 1
        }
        return NSRange(location: lineRange.location, length: length)
    }

    // MARK: Tables

    static func isTableRow(_ line: String) -> Bool {
        let trimmed = line.trimmingCharacters(in: .whitespaces)
        return trimmed.contains("|") && !trimmed.hasPrefix("```") && !trimmed.hasPrefix("~~~")
    }

    static func isSeparatorRow(_ line: String) -> Bool {
        let cells = ContentView.splitMarkdownTableRow(line)
        guard !cells.isEmpty else { return false }
        return cells.allSatisfy { cell in
            let trimmed = cell.trimmingCharacters(in: .whitespaces)
            guard trimmed.count >= 1 else { return false }
            return trimmed.allSatisfy { $0 == "-" || $0 == ":" } && trimmed.contains("-")
        }
    }

    /// The table block (header, separator and body rows) around `location`.
    static func tableLineRanges(in text: NSString, around location: Int) -> [NSRange]? {
        let current = lineRange(in: text, containing: location)
        func line(_ range: NSRange) -> String { text.substring(with: contentRange(of: range, in: text)) }
        guard isTableRow(line(current)) else { return nil }
        var ranges = [current]
        var cursor = current.location
        while cursor > 0 {
            let previous = lineRange(in: text, containing: cursor - 1)
            guard isTableRow(line(previous)) else { break }
            ranges.insert(previous, at: 0)
            cursor = previous.location
        }
        cursor = NSMaxRange(current)
        while cursor < text.length {
            let next = lineRange(in: text, containing: cursor)
            guard next.length > 0, isTableRow(line(next)) else { break }
            ranges.append(next)
            cursor = NSMaxRange(next)
        }
        guard ranges.count >= 2, isSeparatorRow(line(ranges[1])) else { return nil }
        return ranges
    }

    /// Aligns the columns of the table around `selection` with padded cells.
    static func formatTable(in text: String, selection: NSRange) -> Replacement? {
        let source = text as NSString
        guard let ranges = tableLineRanges(in: source, around: selection.location) else { return nil }
        let indentation = String(source.substring(with: ranges[0]).prefix { $0 == " " || $0 == "\t" })
        // Cells keep their source text (escapes included), so formatting only changes spacing.
        var rows = ranges.map { range in
            cellRanges(in: source, line: contentRange(of: range, in: source)).map { source.substring(with: $0) }
        }
        let columnCount = rows.map(\.count).max() ?? 0
        guard columnCount > 0 else { return nil }
        rows = rows.map { $0 + Array(repeating: "", count: columnCount - $0.count) }
        let alignments: [String?] = rows[1].map { cell in
            let trimmed = cell.trimmingCharacters(in: .whitespaces)
            switch (trimmed.hasPrefix(":"), trimmed.hasSuffix(":")) {
            case (true, true): return "center"
            case (false, true): return "right"
            case (true, false): return "left"
            default: return nil
            }
        }
        var widths = Array(repeating: 3, count: columnCount)
        for (index, row) in rows.enumerated() where index != 1 {
            for (column, cell) in row.enumerated() {
                widths[column] = max(widths[column], displayWidth(cell.trimmingCharacters(in: .whitespaces)))
            }
        }
        func pad(_ cell: String, to width: Int, alignment: String?) -> String {
            let value = cell.trimmingCharacters(in: .whitespaces)
            let padding = max(0, width - displayWidth(value))
            switch alignment {
            case "right": return String(repeating: " ", count: padding) + value
            case "center":
                let left = padding / 2
                return String(repeating: " ", count: left) + value + String(repeating: " ", count: padding - left)
            default: return value + String(repeating: " ", count: padding)
            }
        }
        var lines: [String] = []
        for (index, row) in rows.enumerated() {
            let cells: [String]
            if index == 1 {
                cells = (0..<columnCount).map { column in
                    let dashes = String(repeating: "-", count: widths[column])
                    switch alignments[column] {
                    case "center": return ":" + String(dashes.dropFirst(2)) + ":"
                    case "right": return String(dashes.dropFirst()) + ":"
                    case "left": return ":" + String(dashes.dropFirst())
                    default: return dashes
                    }
                }
            } else {
                cells = row.enumerated().map { pad($0.element, to: widths[$0.offset], alignment: alignments[$0.offset]) }
            }
            lines.append(indentation + "| " + cells.joined(separator: " | ") + " |")
        }
        let first = ranges[0]
        let lastContent = contentRange(of: ranges[ranges.count - 1], in: source)
        let range = NSRange(location: first.location, length: NSMaxRange(lastContent) - first.location)
        let formatted = lines.joined(separator: "\n")
        guard formatted != source.substring(with: range) else { return nil }
        let caret = min(range.location + (formatted as NSString).length, max(range.location, selection.location))
        return Replacement(range: range, text: formatted, selection: NSRange(location: caret, length: 0))
    }

    /// The next (or previous) cell's content range in the table row at `location`,
    /// moving across rows. Nil outside a table, so Tab keeps its normal behavior.
    static func adjacentTableCell(in text: String, from location: Int, backwards: Bool) -> NSRange? {
        let source = text as NSString
        guard let ranges = tableLineRanges(in: source, around: location) else { return nil }
        var cells: [NSRange] = []
        for (index, lineRange) in ranges.enumerated() where index != 1 {
            cells.append(contentsOf: cellRanges(in: source, line: contentRange(of: lineRange, in: source)))
        }
        guard !cells.isEmpty else { return nil }
        let current = cells.firstIndex { $0.location <= location && location <= NSMaxRange($0) }
        if backwards {
            if let current { return current > 0 ? cells[current - 1] : nil }
            return cells.last { NSMaxRange($0) < location }
        }
        if let current { return current + 1 < cells.count ? cells[current + 1] : nil }
        return cells.first { $0.location > location }
    }

    static func cellRanges(in text: NSString, line: NSRange) -> [NSRange] {
        var pipes: [Int] = []
        var escaped = false
        var inCode = false
        for offset in 0..<line.length {
            let character = text.character(at: line.location + offset)
            if escaped { escaped = false; continue }
            if character == 92 { escaped = true; continue }
            if character == 96 { inCode.toggle(); continue }
            if character == 124, !inCode { pipes.append(line.location + offset) }
        }
        guard !pipes.isEmpty else { return [] }
        var boundaries = pipes
        let leading = text.substring(with: NSRange(location: line.location, length: pipes[0] - line.location))
        if !leading.trimmingCharacters(in: .whitespaces).isEmpty { boundaries.insert(line.location - 1, at: 0) }
        let trailing = text.substring(with: NSRange(location: pipes[pipes.count - 1] + 1, length: NSMaxRange(line) - pipes[pipes.count - 1] - 1))
        if !trailing.trimmingCharacters(in: .whitespaces).isEmpty { boundaries.append(NSMaxRange(line)) }
        var cells: [NSRange] = []
        for (start, end) in zip(boundaries, boundaries.dropFirst()) {
            var lower = start + 1
            var upper = end
            while lower < upper, text.character(at: lower) == 32 { lower += 1 }
            while upper > lower, text.character(at: upper - 1) == 32 { upper -= 1 }
            cells.append(NSRange(location: lower, length: upper - lower))
        }
        return cells
    }

    /// Column width for alignment: East Asian wide characters count twice.
    static func displayWidth(_ text: String) -> Int {
        text.unicodeScalars.reduce(0) { width, scalar in
            switch scalar.value {
            case 0x0300...0x036F, 0x200B...0x200F, 0xFE00...0xFE0F: return width
            case 0x1100...0x115F, 0x2E80...0xA4CF, 0xAC00...0xD7A3, 0xF900...0xFAFF,
                 0xFE30...0xFE4F, 0xFF00...0xFF60, 0xFFE0...0xFFE6, 0x1F300...0x1FAFF, 0x20000...0x3FFFD:
                return width + 2
            default: return width + 1
            }
        }
    }

    // MARK: Tasks

    private static let taskRegex = try! NSRegularExpression(pattern: #"^(\s*(?:>\s*)*(?:[-*+]|\d{1,9}[.)])\s+)\[([ xX])\]"#)
    private static let listItemRegex = try! NSRegularExpression(pattern: #"^(\s*(?:>\s*)*(?:[-*+]|\d{1,9}[.)])\s+)"#)

    /// Toggles `[ ]`/`[x]` on every line touched by `selection`. Plain list items
    /// become open tasks, and other lines become `- [ ]` items.
    static func toggleTasks(in text: String, selection: NSRange) -> Replacement? {
        let source = text as NSString
        let first = lineRange(in: source, containing: selection.location)
        let lastLocation = selection.length > 0 ? NSMaxRange(selection) - 1 : selection.location
        let last = lineRange(in: source, containing: max(selection.location, lastLocation))
        let range = NSRange(location: first.location, length: NSMaxRange(last) - first.location)
        let block = source.substring(with: range)
        let lines = block.components(separatedBy: "\n")
        let hasOpenTask = lines.contains { taskState(of: $0) == false }
        var output: [String] = []
        for (index, line) in lines.enumerated() {
            if index == lines.count - 1, line.isEmpty, lines.count > 1 {
                output.append(line)
                continue
            }
            output.append(toggledTaskLine(line, check: lines.count > 1 ? hasOpenTask : nil))
        }
        let replacement = output.joined(separator: "\n")
        guard replacement != block else { return nil }
        let delta = (replacement as NSString).length - (block as NSString).length
        let caret = min(max(range.location, selection.location + (lines.count == 1 ? delta : 0)), range.location + (replacement as NSString).length)
        let newSelection = selection.length > 0
            ? NSRange(location: range.location, length: (replacement as NSString).length)
            : NSRange(location: caret, length: 0)
        return Replacement(range: range, text: replacement, selection: newSelection)
    }

    /// Toggles the task checkbox on one zero-based line, as clicked in the preview.
    static func toggleTask(in text: String, line: Int) -> Replacement? {
        let source = text as NSString
        var location = 0
        var current = 0
        while current < line, location < source.length {
            location = NSMaxRange(lineRange(in: source, containing: location))
            current += 1
        }
        guard current == line, location <= source.length else { return nil }
        let range = contentRange(of: lineRange(in: source, containing: location), in: source)
        let original = source.substring(with: range)
        guard taskState(of: original) != nil else { return nil }
        let toggled = toggledTaskLine(original, check: nil)
        return Replacement(range: range, text: toggled, selection: NSRange(location: range.location, length: 0))
    }

    /// True for `[x]`, false for `[ ]`, nil when the line is not a task.
    static func taskState(of line: String) -> Bool? {
        let nsLine = line as NSString
        guard let match = taskRegex.firstMatch(in: line, range: NSRange(location: 0, length: nsLine.length)) else { return nil }
        return nsLine.substring(with: match.range(at: 2)) != " "
    }

    private static func toggledTaskLine(_ line: String, check: Bool?) -> String {
        let nsLine = line as NSString
        let full = NSRange(location: 0, length: nsLine.length)
        if let match = taskRegex.firstMatch(in: line, range: full) {
            let checked = nsLine.substring(with: match.range(at: 2)) != " "
            let target = check ?? !checked
            return nsLine.replacingCharacters(in: match.range(at: 2), with: target ? "x" : " ")
        }
        if let match = listItemRegex.firstMatch(in: line, range: full) {
            return nsLine.replacingCharacters(in: NSRange(location: NSMaxRange(match.range), length: 0), with: "[ ] ")
        }
        guard !line.trimmingCharacters(in: .whitespaces).isEmpty else { return line }
        let indentation = line.prefix { $0 == " " || $0 == "\t" }
        return String(indentation) + "- [ ] " + String(line.dropFirst(indentation.count))
    }

    // MARK: Links and images

    /// `[selection](url)` when a single web URL is pasted over selected text.
    static func smartLinkPaste(selectedText: String, pastedText: String) -> String? {
        let selected = selectedText.trimmingCharacters(in: .whitespacesAndNewlines)
        let pasted = pastedText.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !selected.isEmpty, !selected.contains("\n"),
              !pasted.isEmpty, !pasted.contains(where: \.isWhitespace),
              let url = URL(string: pasted), let scheme = url.scheme?.lowercased(),
              ["http", "https", "mailto"].contains(scheme), url.host != nil || scheme == "mailto",
              !(selected.hasPrefix("[") && selected.contains("](")) else { return nil }
        let escapedText = selectedText
            .replacingOccurrences(of: "[", with: "\\[")
            .replacingOccurrences(of: "]", with: "\\]")
        let destination = pasted.replacingOccurrences(of: "(", with: "%28").replacingOccurrences(of: ")", with: "%29")
        return "[\(escapedText)](\(destination))"
    }

    static let imageFileExtensions: Set<String> = ["png", "jpg", "jpeg", "gif", "webp", "heic", "tiff", "tif", "svg", "avif"]

    static func isImageFile(_ url: URL) -> Bool {
        url.isFileURL && imageFileExtensions.contains(url.pathExtension.lowercased())
    }

    /// Markdown image reference for a path relative to the document.
    static func imageMarkdown(relativePath: String, alt: String) -> String {
        let encoded = relativePath.addingPercentEncoding(withAllowedCharacters: .urlPathAllowed) ?? relativePath
        let escapedAlt = alt
            .replacingOccurrences(of: "\\", with: "\\\\")
            .replacingOccurrences(of: "[", with: "\\[")
            .replacingOccurrences(of: "]", with: "\\]")
        return "![\(escapedAlt)](\(encoded))"
    }

    /// File extension for pasted image data, taken from its signature, so
    /// photos keep their own format instead of being saved as PNG.
    static func imageFileExtension(for data: Data) -> String {
        let bytes = [UInt8](data.prefix(16))
        func starts(_ signature: [UInt8], at offset: Int = 0) -> Bool {
            bytes.count >= offset + signature.count && Array(bytes[offset..<(offset + signature.count)]) == signature
        }
        if starts([0x89, 0x50, 0x4E, 0x47]) { return "png" }
        if starts([0xFF, 0xD8, 0xFF]) { return "jpg" }
        if starts([0x47, 0x49, 0x46, 0x38]) { return "gif" }
        if starts([0x52, 0x49, 0x46, 0x46]), starts([0x57, 0x45, 0x42, 0x50], at: 8) { return "webp" }
        if starts([0x66, 0x74, 0x79, 0x70], at: 4) {
            let brand = String(decoding: bytes.count >= 12 ? Array(bytes[8..<12]) : [], as: UTF8.self)
            if brand.hasPrefix("avi") { return "avif" }
            return "heic"
        }
        if starts([0x49, 0x49, 0x2A, 0x00]) || starts([0x4D, 0x4D, 0x00, 0x2A]) { return "tiff" }
        return "png"
    }

    /// Writes image data into an `assets` folder next to the document and
    /// returns the path relative to the document's folder.
    static func storeImage(
        _ data: Data,
        fileExtension: String,
        preferredName: String?,
        nextTo documentURL: URL,
        now: Date = Date()
    ) throws -> String {
        let folder = documentURL.deletingLastPathComponent()
        let assets = folder.appendingPathComponent("assets", isDirectory: true)
        try FileManager.default.createDirectory(at: assets, withIntermediateDirectories: true)
        let formatter = DateFormatter()
        formatter.locale = Locale(identifier: "en_US_POSIX")
        formatter.dateFormat = "yyyyMMdd-HHmmss"
        let base = sanitizedFileName(preferredName ?? "")
            ?? "\(documentURL.deletingPathExtension().lastPathComponent)-\(formatter.string(from: now))"
        let ext = fileExtension.lowercased()
        var candidate = assets.appendingPathComponent(base).appendingPathExtension(ext)
        var suffix = 2
        while FileManager.default.fileExists(atPath: candidate.path) {
            candidate = assets.appendingPathComponent("\(base)-\(suffix)").appendingPathExtension(ext)
            suffix += 1
        }
        try data.write(to: candidate, options: .withoutOverwriting)
        return "assets/\(candidate.lastPathComponent)"
    }

    /// Stores each image next to the document, with security-scoped access to
    /// `scope` (the project or a granted folder). Stops at the first failure and
    /// returns the references stored so far. Runs off the main thread.
    static func storeImages(
        _ images: [MarkdownImagePayload],
        nextTo documentURL: URL,
        accessing scope: URL?
    ) -> (references: [String], failed: Bool) {
        let didAccessScope = scope?.startAccessingSecurityScopedResource() ?? false
        defer { if didAccessScope { scope?.stopAccessingSecurityScopedResource() } }
        var references: [String] = []
        for image in images {
            do {
                let path = try storeImage(
                    image.data,
                    fileExtension: image.fileExtension,
                    preferredName: image.name,
                    nextTo: documentURL
                )
                references.append(imageMarkdown(relativePath: path, alt: image.name ?? "image"))
            } catch {
                return (references, true)
            }
        }
        return (references, false)
    }

    private static func sanitizedFileName(_ name: String) -> String? {
        let allowed = CharacterSet.alphanumerics.union(CharacterSet(charactersIn: "-_ ."))
        let cleaned = String(name.unicodeScalars.filter { allowed.contains($0) })
            .trimmingCharacters(in: CharacterSet(charactersIn: " ."))
        return cleaned.isEmpty ? nil : cleaned
    }

    // MARK: Reading time

    /// Minutes at 200 words per minute, at least one for any text.
    static func readingMinutes(forWordCount words: Int) -> Int {
        guard words > 0 else { return 0 }
        return max(1, Int((Double(words) / 200).rounded()))
    }
}

/// An image to store as a Markdown asset: its data, file extension and name.
nonisolated struct MarkdownImagePayload: Sendable {
    let data: Data
    let fileExtension: String
    let name: String?
}
