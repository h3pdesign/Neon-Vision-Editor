import Foundation

/// Table row and column commands, delimited text to tables, and ordered list
/// renumbering. Plain string transforms shared by the macOS and iOS editors.
nonisolated extension MarkdownEditing {
    // MARK: Table rows and columns

    enum TableEdit: CaseIterable {
        case insertRowBelow, deleteRow, insertColumnRight, deleteColumn
    }

    /// Adds or removes the row or column at the selection and re-aligns the table.
    static func editTable(_ edit: TableEdit, in text: String, selection: NSRange) -> Replacement? {
        let source = text as NSString
        guard let ranges = tableLineRanges(in: source, around: selection.location) else { return nil }
        let indentation = String(source.substring(with: ranges[0]).prefix { $0 == " " || $0 == "\t" })
        var rows = ranges.map { range in
            cellRanges(in: source, line: contentRange(of: range, in: source)).map {
                source.substring(with: $0).trimmingCharacters(in: .whitespaces)
            }
        }
        let columnCount = rows.map(\.count).max() ?? 0
        guard columnCount > 0 else { return nil }
        rows = rows.map { $0 + Array(repeating: "", count: columnCount - $0.count) }
        // Line ranges include their line break, so the start of a row is also the
        // end of the row above: match the containing row first.
        let rowIndex = ranges.firstIndex { NSLocationInRange(selection.location, $0) }
            ?? ranges.count - 1
        let rowCells = cellRanges(in: source, line: contentRange(of: ranges[rowIndex], in: source))
        let columnIndex = min(
            columnCount - 1,
            rowCells.firstIndex { $0.location <= selection.location && selection.location <= NSMaxRange($0) }
                ?? rowCells.lastIndex { $0.location <= selection.location }
                ?? 0
        )

        var targetRow = rowIndex
        var targetColumn = columnIndex
        switch edit {
        case .insertRowBelow:
            let insertAt = max(2, rowIndex + 1)
            rows.insert(Array(repeating: "", count: columnCount), at: insertAt)
            targetRow = insertAt
            targetColumn = 0
        case .deleteRow:
            guard rowIndex >= 2 else { return nil }
            rows.remove(at: rowIndex)
            targetRow = min(rowIndex, rows.count - 1)
            if targetRow == 1 { targetRow = 0 }
        case .insertColumnRight:
            for index in rows.indices {
                rows[index].insert(index == 1 ? "---" : "", at: columnIndex + 1)
            }
            targetColumn = columnIndex + 1
        case .deleteColumn:
            guard columnCount > 1 else { return nil }
            for index in rows.indices {
                rows[index].remove(at: columnIndex)
            }
            targetColumn = min(columnIndex, columnCount - 2)
        }

        var lines = rows.map { indentation + "| " + $0.joined(separator: " | ") + " |" }
        let draft = lines.joined(separator: "\n")
        let formatted = formatTable(in: draft, selection: NSRange(location: 0, length: 0))?.text ?? draft
        lines = formatted.components(separatedBy: "\n")
        let first = ranges[0]
        let lastContent = contentRange(of: ranges[ranges.count - 1], in: source)
        let range = NSRange(location: first.location, length: NSMaxRange(lastContent) - first.location)

        let formattedSource = formatted as NSString
        var lineStart = 0
        for line in lines.prefix(targetRow) {
            lineStart += (line as NSString).length + 1
        }
        let targetLine = NSRange(location: lineStart, length: (lines[targetRow] as NSString).length)
        let cells = cellRanges(in: formattedSource, line: targetLine)
        var cell = cells.indices.contains(targetColumn) ? cells[targetColumn] : NSRange(location: targetLine.location, length: 0)
        if cell.length == 0, cells.indices.contains(targetColumn) {
            // An empty cell trims to its closing pipe: put the caret after "| " instead.
            let cellStart = targetColumn == 0
                ? targetLine.location + (lines[targetRow] as NSString).range(of: "|").location
                : NSMaxRange(cells[targetColumn - 1])
            let pipe = formattedSource.range(of: "|", range: NSRange(location: cellStart, length: cell.location - cellStart + 1))
            if pipe.location != NSNotFound { cell.location = min(pipe.location + 2, cell.location) }
        }
        return Replacement(
            range: range,
            text: formatted,
            selection: NSRange(location: range.location + cell.location, length: cell.length)
        )
    }

    // MARK: Delimited text

    /// A Markdown table for comma, semicolon or tab separated text, such as cells
    /// copied from a spreadsheet. The first row becomes the header. Nil unless
    /// every row has the same number (two or more) of columns.
    static func markdownTable(fromDelimitedText text: String) -> String? {
        let normalized = text.replacingOccurrences(of: "\r\n", with: "\n").replacingOccurrences(of: "\r", with: "\n")
        let trimmed = normalized.trimmingCharacters(in: .newlines)
        guard !trimmed.isEmpty else { return nil }
        let delimiter: Character
        if trimmed.contains("\t") {
            delimiter = "\t"
        } else {
            let firstLine = trimmed.prefix { $0 != "\n" }
            delimiter = firstLine.filter { $0 == ";" }.count > firstLine.filter { $0 == "," }.count ? ";" : ","
        }
        let rows = parseDelimitedRows(trimmed, delimiter: delimiter)
        guard let columnCount = rows.first?.count, columnCount >= 2,
              rows.allSatisfy({ $0.count == columnCount }) else { return nil }
        func cell(_ value: String) -> String {
            value
                .trimmingCharacters(in: .whitespaces)
                .replacingOccurrences(of: "|", with: "\\|")
                .replacingOccurrences(of: "\n", with: "<br>")
        }
        var lines = ["| " + rows[0].map(cell).joined(separator: " | ") + " |"]
        lines.append("| " + Array(repeating: "---", count: columnCount).joined(separator: " | ") + " |")
        for row in rows.dropFirst() {
            lines.append("| " + row.map(cell).joined(separator: " | ") + " |")
        }
        let draft = lines.joined(separator: "\n")
        return formatTable(in: draft, selection: NSRange(location: 0, length: 0))?.text ?? draft
    }

    /// RFC 4180 style parsing: quoted fields may hold delimiters, line breaks and `""`.
    static func parseDelimitedRows(_ text: String, delimiter: Character) -> [[String]] {
        var rows: [[String]] = []
        var row: [String] = []
        var field = ""
        var inQuotes = false
        var index = text.startIndex
        while index < text.endIndex {
            let character = text[index]
            let next = text.index(after: index)
            if inQuotes {
                if character == "\"" {
                    if next < text.endIndex, text[next] == "\"" {
                        field.append("\"")
                        index = text.index(after: next)
                        continue
                    }
                    inQuotes = false
                } else {
                    field.append(character)
                }
            } else if character == "\"", field.trimmingCharacters(in: .whitespaces).isEmpty {
                field = ""
                inQuotes = true
            } else if character == delimiter {
                row.append(field)
                field = ""
            } else if character == "\n" {
                row.append(field)
                rows.append(row)
                row = []
                field = ""
            } else {
                field.append(character)
            }
            index = next
        }
        row.append(field)
        rows.append(row)
        return rows
    }

    // MARK: Ordered lists

    private static let orderedItemRegex = try! NSRegularExpression(pattern: #"^([ \t]*)(\d{1,9})([.)])([ \t]+)"#)

    private struct OrderedItem {
        let indent: Int
        let number: Int
        let delimiter: String
        let numberRange: NSRange
    }

    private static func orderedItem(_ line: String) -> OrderedItem? {
        let ns = line as NSString
        guard let match = orderedItemRegex.firstMatch(in: line, range: NSRange(location: 0, length: ns.length)),
              let number = Int(ns.substring(with: match.range(at: 2))) else { return nil }
        return OrderedItem(
            indent: indentWidth(ns.substring(with: match.range(at: 1))),
            number: number,
            delimiter: ns.substring(with: match.range(at: 3)),
            numberRange: match.range(at: 2)
        )
    }

    private static func indentWidth(_ whitespace: String) -> Int {
        whitespace.reduce(0) { $0 + ($1 == "\t" ? 4 : 1) }
    }

    private static func leadingIndent(_ line: String) -> Int {
        indentWidth(String(line.prefix { $0 == " " || $0 == "\t" }))
    }

    /// Renumbers the items of the list that follow `lineEnd` at `indent`, starting
    /// at `nextNumber`. Nested content and single blank lines inside the list are
    /// kept. Returns the renumbered text and where it ends, or nil without changes.
    private static func renumberedItems(
        in source: NSString,
        from start: Int,
        indent: Int,
        delimiter: String,
        nextNumber: Int
    ) -> (end: Int, text: String)? {
        var number = nextNumber
        var cursor = start
        var end = start
        var output = ""
        var pending = ""
        var blankLines = 0
        var changed = false
        while cursor < source.length {
            let lineRange = source.lineRange(for: NSRange(location: cursor, length: 0))
            let fullLine = source.substring(with: lineRange)
            let line = source.substring(with: contentRange(of: lineRange, in: source))
            cursor = NSMaxRange(lineRange)
            if line.trimmingCharacters(in: .whitespaces).isEmpty {
                blankLines += 1
                if blankLines > 1 { break }
                pending += fullLine
                continue
            }
            blankLines = 0
            let lineEnding = (fullLine as NSString).substring(from: (line as NSString).length)
            if let item = orderedItem(line), item.indent == indent, item.delimiter == delimiter {
                let renumbered = (line as NSString).replacingCharacters(in: item.numberRange, with: String(number))
                if item.number != number { changed = true }
                output += pending + renumbered + lineEnding
                pending = ""
                number += 1
                end = NSMaxRange(lineRange)
            } else if leadingIndent(line) > indent {
                output += pending + fullLine
                pending = ""
                end = NSMaxRange(lineRange)
            } else {
                break
            }
        }
        guard changed else { return nil }
        return (end, output)
    }

    /// Renumbers the ordered list at the caret, from its first item's number.
    static func renumberOrderedList(in text: String, at location: Int) -> Replacement? {
        let source = text as NSString
        var itemLine = lineRange(in: source, containing: location)
        var line = source.substring(with: contentRange(of: itemLine, in: source))
        // Continuation lines belong to the item above them.
        while orderedItem(line) == nil, itemLine.location > 0,
              !line.trimmingCharacters(in: .whitespaces).isEmpty, leadingIndent(line) > 0 {
            itemLine = lineRange(in: source, containing: itemLine.location - 1)
            line = source.substring(with: contentRange(of: itemLine, in: source))
        }
        guard let item = orderedItem(line) else { return nil }
        // Walk up to the list's first item at this indentation.
        var first = itemLine
        var firstNumber = item.number
        var cursor = itemLine.location
        var blankRun = 0
        while cursor > 0 {
            let previous = lineRange(in: source, containing: cursor - 1)
            let previousLine = source.substring(with: contentRange(of: previous, in: source))
            cursor = previous.location
            if previousLine.trimmingCharacters(in: .whitespaces).isEmpty {
                blankRun += 1
                if blankRun > 1 { break }
                continue
            }
            blankRun = 0
            if let previousItem = orderedItem(previousLine), previousItem.indent == item.indent,
               previousItem.delimiter == item.delimiter {
                first = previous
                firstNumber = previousItem.number
            } else if leadingIndent(previousLine) <= item.indent {
                break
            }
        }
        guard let renumbered = renumberedItems(
            in: source,
            from: NSMaxRange(first),
            indent: item.indent,
            delimiter: item.delimiter,
            nextNumber: firstNumber + 1
        ) else { return nil }
        let range = NSRange(location: NSMaxRange(first), length: renumbered.end - NSMaxRange(first))
        let selection = NSRange(location: min(max(0, location), source.length), length: 0)
        let delta = (renumbered.text as NSString).length - range.length
        let caret = selection.location >= NSMaxRange(range) ? selection.location + delta : selection.location
        return Replacement(range: range, text: renumbered.text, selection: NSRange(location: caret, length: 0))
    }

    /// Return in an ordered list: inserts `insertion` (a line break plus the next
    /// item's marker) and renumbers the items below, as one edit. Nil when no
    /// item below needs a new number.
    static func orderedListReturn(in text: NSString, replacing range: NSRange, with insertion: String) -> Replacement? {
        guard let newLineStart = insertion.lastIndex(of: "\n") else { return nil }
        let newLine = String(insertion[insertion.index(after: newLineStart)...])
        guard let item = orderedItem(newLine) else { return nil }
        let currentLine = lineRange(in: text, containing: NSMaxRange(range))
        let lineEnd = NSMaxRange(currentLine)
        guard lineEnd > NSMaxRange(range) || lineEnd == text.length,
              let renumbered = renumberedItems(
                  in: text,
                  from: lineEnd,
                  indent: item.indent,
                  delimiter: item.delimiter,
                  nextNumber: item.number + 1
              ) else { return nil }
        let rest = text.substring(with: NSRange(location: NSMaxRange(range), length: lineEnd - NSMaxRange(range)))
        let replacementRange = NSRange(location: range.location, length: renumbered.end - range.location)
        let caret = range.location + (insertion as NSString).length
        return Replacement(
            range: replacementRange,
            text: insertion + rest + renumbered.text,
            selection: NSRange(location: caret, length: 0)
        )
    }
}
