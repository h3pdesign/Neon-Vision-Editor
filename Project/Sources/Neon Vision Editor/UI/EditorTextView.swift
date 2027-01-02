import SwiftUI
import Foundation
#if canImport(JavaScriptCore)
import JavaScriptCore
#endif

struct EditorTextMutation {
    let documentID: UUID
    let range: NSRange
    let replacement: String
    let viewport: EditorDocumentViewport?

    init(documentID: UUID, range: NSRange, replacement: String, viewport: EditorDocumentViewport? = nil) {
        self.documentID = documentID
        self.range = range
        self.replacement = replacement
        self.viewport = viewport
    }
}

enum EditorLineMoveDirection: String {
    case up
    case down
}

struct EditorLineMoveResult: Equatable {
    let replacementRange: NSRange
    let replacement: String
    let selectedRange: NSRange
}

func editorLineMove(
    in text: String,
    selectedRange rawSelection: NSRange,
    direction: EditorLineMoveDirection
) -> EditorLineMoveResult? {
    let nsText = text as NSString
    guard rawSelection.location != NSNotFound else { return nil }
    let selectionLocation = min(max(0, rawSelection.location), nsText.length)
    let selectionLength = min(max(0, rawSelection.length), max(0, nsText.length - selectionLocation))
    let selection = NSRange(location: selectionLocation, length: selectionLength)

    let lines = text.components(separatedBy: "\n")
    guard lines.count > 1 else { return nil }

    var lineStarts: [Int] = [0]
    lineStarts.reserveCapacity(lines.count)
    for index in 0..<(lines.count - 1) {
        lineStarts.append(lineStarts[index] + (lines[index] as NSString).length + 1)
    }

    func lineIndex(atUTF16Location location: Int) -> Int {
        var lower = 0
        var upper = lineStarts.count
        while lower + 1 < upper {
            let midpoint = (lower + upper) / 2
            if lineStarts[midpoint] <= location {
                lower = midpoint
            } else {
                upper = midpoint
            }
        }
        return lower
    }

    let firstLine = lineIndex(atUTF16Location: selection.location)
    let endProbe = selection.length > 0
        ? max(selection.location, NSMaxRange(selection) - 1)
        : selection.location
    let lastLine = lineIndex(atUTF16Location: min(endProbe, nsText.length))
    let lastMovableLine = text.hasSuffix("\n") ? lines.count - 2 : lines.count - 1

    switch direction {
    case .up:
        guard firstLine > 0 else { return nil }
    case .down:
        guard lastLine < lastMovableLine else { return nil }
    }

    var reordered = lines
    let movedLines = Array(reordered[firstLine...lastLine])
    reordered.removeSubrange(firstLine...lastLine)
    let destinationLine: Int
    let affectedFirstLine: Int
    let affectedLastLine: Int
    switch direction {
    case .up:
        destinationLine = firstLine - 1
        affectedFirstLine = firstLine - 1
        affectedLastLine = lastLine
    case .down:
        destinationLine = firstLine + 1
        affectedFirstLine = firstLine
        affectedLastLine = lastLine + 1
    }
    reordered.insert(contentsOf: movedLines, at: destinationLine)
    // Keep each position's carriage return, so moving the last line of a
    // CRLF document without a final line break keeps every line break CRLF.
    for index in affectedFirstLine...affectedLastLine {
        let originalEnd = editorSplitCarriageReturn(lines[index]).lineEnd
        reordered[index] = editorSplitCarriageReturn(reordered[index]).body + originalEnd
    }

    let reorderedText = reordered.joined(separator: "\n") as NSString
    let affectedStart = lineStarts[affectedFirstLine]
    let affectedEnd = affectedLastLine + 1 < lineStarts.count
        ? lineStarts[affectedLastLine + 1]
        : nsText.length
    let replacementRange = NSRange(location: affectedStart, length: affectedEnd - affectedStart)
    let replacement = reorderedText.substring(with: replacementRange)

    var reorderedStarts: [Int] = [0]
    reorderedStarts.reserveCapacity(reordered.count)
    for index in 0..<(reordered.count - 1) {
        reorderedStarts.append(reorderedStarts[index] + (reordered[index] as NSString).length + 1)
    }
    let startOffsetWithinLine = selection.location - lineStarts[firstLine]
    let newSelectionLocation = reorderedStarts[destinationLine]
        + min(startOffsetWithinLine, (reordered[destinationLine] as NSString).length)
    // Map both endpoints to their moved lines. A selected line break may
    // disappear at EOF, and CRLF length can change with the destination.
    let destinationLastLine = destinationLine + lastLine - firstLine
    let endOffsetWithinLine = NSMaxRange(selection) - lineStarts[lastLine]
    let destinationLineLength = (reordered[destinationLastLine] as NSString).length
        + (destinationLastLine + 1 < reordered.count ? 1 : 0)
    let includesLastLineBreak = lastLine + 1 < lineStarts.count
        && NSMaxRange(selection) == lineStarts[lastLine + 1]
    let newSelectionEnd = selection.length == 0 ? newSelectionLocation
        : reorderedStarts[destinationLastLine]
            + (includesLastLineBreak ? destinationLineLength : min(endOffsetWithinLine, destinationLineLength))

    return EditorLineMoveResult(
        replacementRange: replacementRange,
        replacement: replacement,
        selectedRange: NSRange(location: newSelectionLocation, length: newSelectionEnd - newSelectionLocation)
    )
}

/// Line commands of the command palette and the Editor menu. Each changes only
/// the lines the selection touches, or the caret line without a selection.
enum EditorLineTransform: String {
    case duplicate
    case delete
    case toggleComment
    case uppercase
    case lowercase
    case sort
    case sortUnique
    case join
    case reverse
    case removeDuplicates
    case removeBlankLines
    case titleCase
    case camelCase
    case snakeCase
    case kebabCase
    case base64Encode
    case base64Decode
    case urlEncode
    case urlDecode
    case indentWithSpaces
    case indentWithTabs
}

/// Reverse Lines, Remove Duplicate Lines, Remove Blank Lines and the
/// indentation conversions change the whole document when nothing is selected or the whole document is selected.
func editorLineTransformTargetsDocument(
    _ transform: EditorLineTransform,
    selection: NSRange,
    documentLength: Int
) -> Bool {
    switch transform {
    case .reverse, .removeDuplicates, .removeBlankLines, .indentWithSpaces, .indentWithTabs: break
    default: return false
    }
    return selection.length == 0 || (selection.location == 0 && selection.length >= documentLength)
}

struct EditorCommentDelimiters: Equatable {
    let open: String
    let close: String?
}

/// The comment syntax Toggle Comment uses, or nil for formats without comments.
func editorCommentDelimiters(for language: String) -> EditorCommentDelimiters? {
    switch language.trimmingCharacters(in: .whitespacesAndNewlines).lowercased() {
    case "swift", "javascript", "typescript", "php", "java", "kotlin", "go", "rust", "c", "cpp",
         "csharp", "objective-c", "proto", "meierscript", "xcconfig", "strings", "typst":
        return EditorCommentDelimiters(open: "//", close: nil)
    case "python", "ruby", "bash", "zsh", "fish", "perl", "r", "powershell", "yaml", "toml",
         "nix", "dotenv", "nginx", "makefile", "dockerfile", "hcl", "graphql":
        return EditorCommentDelimiters(open: "#", close: nil)
    case "sql", "lua", "ada":
        return EditorCommentDelimiters(open: "--", close: nil)
    case "ini":
        return EditorCommentDelimiters(open: ";", close: nil)
    case "tex":
        return EditorCommentDelimiters(open: "%", close: nil)
    case "vim":
        return EditorCommentDelimiters(open: "\"", close: nil)
    case "html", "xml", "markdown":
        return EditorCommentDelimiters(open: "<!--", close: "-->")
    case "expressionengine":
        return EditorCommentDelimiters(open: "{!--", close: "--}")
    case "cobol":
        return EditorCommentDelimiters(open: "*>", close: nil)
    case "css":
        return EditorCommentDelimiters(open: "/*", close: "*/")
    default:
        return nil
    }
}

/// The full lines a selection touches, without the final line break. A
/// selection that ends just after a line break does not include the next line.
private func editorSelectedLineBlock(in text: NSString, selection: NSRange) -> NSRange {
    let newline: unichar = 10
    var start = selection.location
    while start > 0, text.character(at: start - 1) != newline {
        start -= 1
    }
    var end = selection.length > 0 ? NSMaxRange(selection) - 1 : selection.location
    while end < text.length, text.character(at: end) != newline {
        end += 1
    }
    return NSRange(location: start, length: max(0, end - start))
}

/// Splits a line into its text and a trailing carriage return, so CRLF
/// documents keep their line endings.
private func editorSplitCarriageReturn(_ line: String) -> (body: String, lineEnd: String) {
    line.hasSuffix("\r") ? (String(line.dropLast()), "\r") : (line, "")
}

/// True when the line break just before `location` is CRLF, so a command on
/// the last line of a CRLF document without a final line break can keep it.
private func editorLineBreakBeforeIsCRLF(in text: NSString, at location: Int) -> Bool {
    location >= 2 && text.character(at: location - 1) == 10 && text.character(at: location - 2) == 13
}

func editorLineTransform(
    in text: String,
    selectedRange rawSelection: NSRange,
    transform: EditorLineTransform,
    language: String = "",
    indentWidth: Int = UserDefaults.standard.object(forKey: "SettingsIndentWidth") as? Int ?? 4
) -> EditorLineMoveResult? {
    let nsText = text as NSString
    guard rawSelection.location != NSNotFound else { return nil }
    let selectionLocation = min(max(0, rawSelection.location), nsText.length)
    let selectionLength = min(max(0, rawSelection.length), max(0, nsText.length - selectionLocation))
    let selection = NSRange(location: selectionLocation, length: selectionLength)
    let block = editorSelectedLineBlock(in: nsText, selection: selection)
    let blockText = nsText.substring(with: block)
    let lines = blockText.components(separatedBy: "\n")

    let result: EditorLineMoveResult
    switch transform {
    case .duplicate:
        // A block that holds its own carriage return is followed by "\r\n"
        // already. Only the last line of a CRLF document without a final
        // line break needs the "\r" added to the new break, whether the
        // CRLF break comes before the block or inside it.
        let lineBreak = !blockText.hasSuffix("\r")
            && (editorLineBreakBeforeIsCRLF(in: nsText, at: block.location) || blockText.contains("\r\n"))
            ? "\r\n"
            : "\n"
        let lineBreakLength = (lineBreak as NSString).length
        result = EditorLineMoveResult(
            replacementRange: NSRange(location: NSMaxRange(block), length: 0),
            replacement: lineBreak + blockText,
            selectedRange: NSRange(location: selection.location + block.length + lineBreakLength, length: selection.length)
        )

    case .delete:
        guard nsText.length > 0 else { return nil }
        if NSMaxRange(block) < nsText.length {
            result = EditorLineMoveResult(
                replacementRange: NSRange(location: block.location, length: block.length + 1),
                replacement: "",
                selectedRange: NSRange(location: block.location, length: 0)
            )
        } else if block.location > 0 {
            let previousLine = editorSelectedLineBlock(
                in: nsText,
                selection: NSRange(location: block.location - 1, length: 0)
            )
            // Remove the whole preceding line break, including the "\r" of CRLF.
            let lineBreakLength = editorLineBreakBeforeIsCRLF(in: nsText, at: block.location) ? 2 : 1
            result = EditorLineMoveResult(
                replacementRange: NSRange(
                    location: block.location - lineBreakLength,
                    length: block.length + lineBreakLength
                ),
                replacement: "",
                selectedRange: NSRange(location: previousLine.location, length: 0)
            )
        } else {
            result = EditorLineMoveResult(
                replacementRange: block,
                replacement: "",
                selectedRange: NSRange(location: 0, length: 0)
            )
        }

    case .uppercase, .lowercase:
        let target = selection.length > 0 ? selection : block
        let original = nsText.substring(with: target)
        let converted = transform == .uppercase ? original.uppercased() : original.lowercased()
        let convertedLength = (converted as NSString).length
        let selectedRange = selection.length > 0
            ? NSRange(location: target.location, length: convertedLength)
            : NSRange(location: min(selection.location, target.location + convertedLength), length: 0)
        result = EditorLineMoveResult(replacementRange: target, replacement: converted, selectedRange: selectedRange)

    case .sort, .sortUnique:
        guard lines.count > 1 else { return nil }
        // Sort the line text without carriage returns and keep each
        // position's line ending, so the last line of a CRLF document
        // without a final line break does not move a "\r" into the middle.
        let split = lines.map(editorSplitCarriageReturn)
        var sorted = split.map(\.body).sorted { $0.localizedCaseInsensitiveCompare($1) == .orderedAscending }
        if transform == .sortUnique {
            var seen = Set<String>()
            sorted = sorted.filter { seen.insert($0).inserted }
        }
        let lineEnds = split.map(\.lineEnd)
        let replacement = sorted.enumerated().map { index, body in
            body + (index == sorted.count - 1 ? lineEnds[lineEnds.count - 1] : lineEnds[index])
        }.joined(separator: "\n")
        result = EditorLineMoveResult(
            replacementRange: block,
            replacement: replacement,
            selectedRange: NSRange(location: block.location, length: (replacement as NSString).length)
        )

    case .reverse, .removeDuplicates, .removeBlankLines:
        guard lines.count > 1 else { return nil }
        // Like Sort Lines, keep each position's line ending so the last line
        // of a CRLF document without a final line break keeps its form.
        let split = lines.map(editorSplitCarriageReturn)
        var bodies = split.map(\.body)
        switch transform {
        case .reverse:
            bodies.reverse()
        case .removeDuplicates:
            // Blank lines separate paragraphs, as in Markdown, so they are
            // not duplicates of each other.
            var seen = Set<String>()
            bodies = bodies.filter { $0.trimmingCharacters(in: .whitespaces).isEmpty || seen.insert($0).inserted }
        default:
            bodies = bodies.filter { !$0.trimmingCharacters(in: .whitespaces).isEmpty }
        }
        if bodies.isEmpty {
            // Only blank lines: remove them together with one adjacent line
            // break, so no empty line is left behind.
            var removal = block
            if NSMaxRange(block) < nsText.length {
                removal.length += 1
            } else if block.location > 0 {
                let lineBreakLength = editorLineBreakBeforeIsCRLF(in: nsText, at: block.location) ? 2 : 1
                removal = NSRange(location: block.location - lineBreakLength, length: block.length + lineBreakLength)
            }
            result = EditorLineMoveResult(
                replacementRange: removal,
                replacement: "",
                selectedRange: NSRange(location: removal.location, length: 0)
            )
            break
        }
        let lineEnds = split.map(\.lineEnd)
        let replacement = bodies.enumerated().map { index, body in
            body + (index == bodies.count - 1 ? lineEnds[lineEnds.count - 1] : lineEnds[index])
        }.joined(separator: "\n")
        result = EditorLineMoveResult(
            replacementRange: block,
            replacement: replacement,
            selectedRange: NSRange(location: block.location, length: (replacement as NSString).length)
        )

    case .indentWithSpaces, .indentWithTabs:
        let width = max(1, indentWidth)
        let replacement = lines.map { line in
            let indentation = line.prefix { $0 == " " || $0 == "\t" }
            let columns = indentation.reduce(0) { $1 == "\t" ? ($0 / width + 1) * width : $0 + 1 }
            let converted = transform == .indentWithSpaces
                ? String(repeating: " ", count: columns)
                : String(repeating: "\t", count: columns / width) + String(repeating: " ", count: columns % width)
            return converted + line.dropFirst(indentation.count)
        }.joined(separator: "\n")
        guard replacement != blockText else { return nil }
        result = EditorLineMoveResult(
            replacementRange: block,
            replacement: replacement,
            selectedRange: NSRange(location: block.location, length: (replacement as NSString).length)
        )

    case .titleCase, .camelCase, .snakeCase, .kebabCase,
         .base64Encode, .base64Decode, .urlEncode, .urlDecode:
        // Without a selection, identifier styles change the word at the
        // caret and the other transforms change the caret line.
        let target: NSRange
        if selection.length > 0 {
            target = selection
        } else if [EditorLineTransform.camelCase, .snakeCase, .kebabCase, .titleCase].contains(transform) {
            guard let word = editorIdentifierRange(in: nsText, at: selection.location) else { return nil }
            target = word
        } else {
            let lineBody = editorSplitCarriageReturn(blockText).body
            target = NSRange(location: block.location, length: (lineBody as NSString).length)
        }
        guard target.length > 0,
              let converted = editorTextTransform(nsText.substring(with: target), transform: transform) else { return nil }
        let convertedLength = (converted as NSString).length
        let selectedRange = selection.length > 0
            ? NSRange(location: target.location, length: convertedLength)
            : NSRange(location: target.location + convertedLength, length: 0)
        result = EditorLineMoveResult(replacementRange: target, replacement: converted, selectedRange: selectedRange)

    case .join:
        var joinBlock = block
        if lines.count < 2 {
            // Without a multi-line selection, join the caret line with the next one.
            guard NSMaxRange(block) < nsText.length else { return nil }
            let nextLine = editorSelectedLineBlock(
                in: nsText,
                selection: NSRange(location: NSMaxRange(block) + 1, length: 0)
            )
            joinBlock = NSRange(location: block.location, length: NSMaxRange(nextLine) - block.location)
        }
        let joinLines = nsText.substring(with: joinBlock).components(separatedBy: "\n")
        let lineEnd = editorSplitCarriageReturn(joinLines.last ?? "").lineEnd
        var first = editorSplitCarriageReturn(joinLines[0]).body
        while let last = first.last, last.isWhitespace {
            first.removeLast()
        }
        let rest = joinLines.dropFirst()
            .map { $0.trimmingCharacters(in: .whitespacesAndNewlines) }
            .filter { !$0.isEmpty }
        let parts = (first.trimmingCharacters(in: .whitespaces).isEmpty ? [] : [first]) + rest
        let joined = parts.joined(separator: " ")
        let selectedRange = selection.length > 0
            ? NSRange(location: joinBlock.location, length: (joined as NSString).length)
            : NSRange(location: joinBlock.location + (parts.count > 1 ? (first as NSString).length : 0), length: 0)
        result = EditorLineMoveResult(
            replacementRange: joinBlock,
            replacement: joined + lineEnd,
            selectedRange: selectedRange
        )

    case .toggleComment:
        guard let delimiters = editorCommentDelimiters(for: language) else { return nil }
        let open = delimiters.open
        let split = lines.map(editorSplitCarriageReturn)
        func leadingWhitespace(_ body: String) -> Substring {
            body.prefix { $0 == " " || $0 == "\t" }
        }
        func trailingWhitespaceTrimmed(_ text: Substring) -> Substring {
            var end = text.endIndex
            while end > text.startIndex {
                let previous = text.index(before: end)
                guard text[previous] == " " || text[previous] == "\t" else { break }
                end = previous
            }
            return text[text.startIndex..<end]
        }
        func isCommented(_ body: String) -> Bool {
            let code = trailingWhitespaceTrimmed(body.dropFirst(leadingWhitespace(body).count))
            guard code.hasPrefix(open) else { return false }
            guard let close = delimiters.close else { return true }
            return code.count >= open.count + close.count && code.hasSuffix(close)
        }
        let codeLines = split.filter { !$0.body.trimmingCharacters(in: .whitespaces).isEmpty }
        guard !codeLines.isEmpty else { return nil }
        let uncomment = codeLines.allSatisfy { isCommented($0.body) }
        let indent = codeLines.map { leadingWhitespace($0.body).count }.min() ?? 0

        var caretColumnDelta = 0
        var caretColumnStart = 0
        let updated: [String] = split.map { line in
            guard !line.body.trimmingCharacters(in: .whitespaces).isEmpty else {
                return line.body + line.lineEnd
            }
            if uncomment {
                let whitespace = leadingWhitespace(line.body)
                var inner = String(line.body.dropFirst(whitespace.count + open.count))
                var removed = (open as NSString).length
                if inner.hasPrefix(" ") {
                    inner.removeFirst()
                    removed += 1
                }
                var trailing = ""
                if let close = delimiters.close {
                    while let last = inner.last, last == " " || last == "\t" {
                        trailing = String(last) + trailing
                        inner.removeLast()
                    }
                    if inner.hasSuffix(close) {
                        inner.removeLast(close.count)
                    }
                    if inner.hasSuffix(" ") {
                        inner.removeLast()
                    }
                }
                caretColumnStart = (String(whitespace) as NSString).length
                caretColumnDelta = -removed
                return whitespace + inner + trailing + line.lineEnd
            }
            let prefix = String(line.body.prefix(indent))
            var body = String(line.body.dropFirst(indent))
            if delimiters.close != nil {
                while let last = body.last, last == " " || last == "\t" {
                    body.removeLast()
                }
            }
            caretColumnStart = (prefix as NSString).length
            caretColumnDelta = ((open + " ") as NSString).length
            let suffix = delimiters.close.map { " " + $0 } ?? ""
            return prefix + open + " " + body + suffix + line.lineEnd
        }
        let replacement = updated.joined(separator: "\n")
        let selectedRange: NSRange
        if selection.length == 0, lines.count == 1 {
            let column = selection.location - block.location
            let lineLength = (editorSplitCarriageReturn(replacement).body as NSString).length
            let newColumn = column >= caretColumnStart
                ? max(caretColumnStart, column + caretColumnDelta)
                : column
            selectedRange = NSRange(location: block.location + min(newColumn, lineLength), length: 0)
        } else {
            selectedRange = NSRange(location: block.location, length: (replacement as NSString).length)
        }
        result = EditorLineMoveResult(replacementRange: block, replacement: replacement, selectedRange: selectedRange)
    }

    guard nsText.substring(with: result.replacementRange) != result.replacement else { return nil }
    return result
}

/// The run of letters, digits, `_` and `-` around `location`, or nil when the
/// caret is not next to one.
private func editorIdentifierRange(in text: NSString, at location: Int) -> NSRange? {
    func isIdentifierCharacter(_ index: Int) -> Bool {
        guard index >= 0, index < text.length else { return false }
        let character = text.character(at: index)
        if character == 95 || character == 45 { return true }
        guard let scalar = Unicode.Scalar(character) else { return false }
        return CharacterSet.alphanumerics.contains(scalar)
    }
    var start = min(max(0, location), text.length)
    var end = start
    while isIdentifierCharacter(start - 1) { start -= 1 }
    while isIdentifierCharacter(end) { end += 1 }
    return end > start ? NSRange(location: start, length: end - start) : nil
}

/// Splits an identifier or phrase into words at spaces,
/// punctuation, `_`, `-` and camelCase boundaries, so `HTTPServer_url` gives
/// `HTTP`, `Server`, `url`.
func editorIdentifierWords(_ text: String) -> [String] {
    var words: [String] = []
    var current = ""
    let characters = Array(text)
    for (index, character) in characters.enumerated() {
        guard character.isLetter || character.isNumber else {
            if !current.isEmpty { words.append(current); current = "" }
            continue
        }
        if let previous = current.last {
            let next = index + 1 < characters.count ? characters[index + 1] : nil
            let lowerToUpper = (previous.isLowercase || previous.isNumber) && character.isUppercase
            let acronymEnd = previous.isUppercase && character.isUppercase && (next?.isLowercase ?? false)
            if lowerToUpper || acronymEnd {
                words.append(current)
                current = ""
            }
        }
        current.append(character)
    }
    if !current.isEmpty { words.append(current) }
    return words
}

/// Converts text for the Transform commands. Returns nil when the text cannot
/// be converted, such as invalid Base64, so the document stays unchanged.
func editorTextTransform(_ text: String, transform: EditorLineTransform) -> String? {
    switch transform {
    case .titleCase:
        return text.localizedCapitalized
    case .camelCase, .snakeCase, .kebabCase:
        // Convert each line on its own and keep its indentation, trailing
        // spaces and line ending.
        return text.components(separatedBy: "\n").map { line -> String in
            let (body, lineEnd) = editorSplitCarriageReturn(line)
            let leading = body.prefix { $0 == " " || $0 == "\t" }
            let rest = body.dropFirst(leading.count)
            var core = rest
            while let last = core.last, last == " " || last == "\t" {
                core = core.dropLast()
            }
            let trailing = rest.suffix(rest.count - core.count)
            let words = editorIdentifierWords(String(core))
            guard !words.isEmpty else { return line }
            let converted: String
            switch transform {
            case .camelCase:
                converted = words.enumerated().map { index, word in
                    index == 0 ? word.lowercased() : word.prefix(1).uppercased() + word.dropFirst().lowercased()
                }.joined()
            case .snakeCase:
                converted = words.map { $0.lowercased() }.joined(separator: "_")
            default:
                converted = words.map { $0.lowercased() }.joined(separator: "-")
            }
            return String(leading) + converted + String(trailing) + lineEnd
        }.joined(separator: "\n")
    case .base64Encode:
        return Data(text.utf8).base64EncodedString()
    case .base64Decode:
        var compact = text.filter { !$0.isWhitespace }
        // Accept URL-safe Base64 and missing padding.
        compact = compact.replacingOccurrences(of: "-", with: "+").replacingOccurrences(of: "_", with: "/")
        let remainder = compact.count % 4
        if remainder == 1 { return nil }
        if remainder > 0 { compact += String(repeating: "=", count: 4 - remainder) }
        guard let data = Data(base64Encoded: compact),
              let decoded = String(data: data, encoding: .utf8) else { return nil }
        return decoded
    case .urlEncode:
        // Percent-encode everything except RFC 3986 unreserved characters.
        var allowed = CharacterSet(charactersIn: "abcdefghijklmnopqrstuvwxyzABCDEFGHIJKLMNOPQRSTUVWXYZ0123456789")
        allowed.insert(charactersIn: "-._~")
        return text.addingPercentEncoding(withAllowedCharacters: allowed)
    case .urlDecode:
        return text.removingPercentEncoding
    default:
        return nil
    }
}

func htmlAutoCloseInsertion(
    in text: NSString,
    insertionRange: NSRange,
    language: String
) -> (replacement: String, caretOffset: Int)? {
    let normalizedLanguage = language.trimmingCharacters(in: .whitespacesAndNewlines).lowercased()
    guard normalizedLanguage == "html" || normalizedLanguage == "xhtml" || normalizedLanguage == "expressionengine",
          insertionRange.location != NSNotFound,
          insertionRange.length == 0,
          insertionRange.location <= text.length else {
        return nil
    }

    let scanStart = max(0, insertionRange.location - 512)
    let prefix = text.substring(with: NSRange(location: scanStart, length: insertionRange.location - scanStart))
    guard let openingBracket = prefix.lastIndex(of: "<") else { return nil }
    let tagFragment = String(prefix[openingBracket...])
    guard !tagFragment.contains(">"),
          !tagFragment.hasPrefix("</"),
          !tagFragment.hasPrefix("<!"),
          !tagFragment.hasPrefix("<?"),
          !tagFragment.trimmingCharacters(in: .whitespacesAndNewlines).hasSuffix("/") else {
        return nil
    }

    let nameStart = tagFragment.index(after: tagFragment.startIndex)
    let remainder = tagFragment[nameStart...]
    let tagName = remainder.prefix { character in
        character.isLetter || character.isNumber || character == "-" || character == ":" || character == "_"
    }
    guard let first = tagName.first, first.isLetter else { return nil }

    let normalizedTag = tagName.lowercased()
    let voidTags: Set<String> = [
        "area", "base", "br", "col", "embed", "hr", "img", "input",
        "link", "meta", "param", "source", "track", "wbr"
    ]
    guard !voidTags.contains(normalizedTag) else { return nil }

    let closing = "</\(tagName)>"
    return (replacement: ">\(closing)", caretOffset: 1)
}

nonisolated func shouldPreserveEditorViewportDuringContentInstall(
    didSwitchDocumentResource: Bool,
    didFinishTabLoad: Bool
) -> Bool {
    // External refreshes update the current document in place. Only a resource
    // switch or the completion of an explicit file-open load resets its viewport.
    !didSwitchDocumentResource && !didFinishTabLoad
}

private let continuedMarkdownListPrefixRegex = try! NSRegularExpression(
    pattern: #"^([ \t]*)([-*+]|\d+[.)])([ \t]+)(.*)$"#
)

func continuedMarkdownListPrefix(for linePrefix: String, normalizedIndent: String) -> String? {
    let nsLine = linePrefix as NSString
    let fullRange = NSRange(location: 0, length: nsLine.length)
    guard let match = continuedMarkdownListPrefixRegex.firstMatch(in: linePrefix, options: [], range: fullRange),
          match.numberOfRanges >= 5 else { return nil }
    let trailingContent = nsLine.substring(with: match.range(at: 4))
    guard !trailingContent.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty else { return nil }
    let marker = nsLine.substring(with: match.range(at: 2))
    let spacer = nsLine.substring(with: match.range(at: 3))
    let continuedMarker: String
    if let delimiter = marker.last, delimiter == "." || delimiter == ")",
       let value = Int(marker.dropLast()), value < Int.max {
        continuedMarker = "\(value + 1)\(delimiter)"
    } else {
        continuedMarker = marker
    }
    return normalizedIndent + continuedMarker + spacer
}

func autoIndentReturnContext(
    in text: NSString,
    proposedRange: NSRange,
    selectedRange: NSRange
) -> (replacementRange: NSRange, linePrefix: String)? {
    guard proposedRange.location != NSNotFound,
          proposedRange.location >= 0,
          proposedRange.length >= 0,
          NSMaxRange(proposedRange) <= text.length else {
        return nil
    }

    let shouldPreserveKeyboardReplacement =
        proposedRange.length > 0 &&
        selectedRange.length == 0 &&
        selectedRange.location == NSMaxRange(proposedRange)
    let insertionRange = shouldPreserveKeyboardReplacement
        ? NSRange(location: NSMaxRange(proposedRange), length: 0)
        : proposedRange
    let lineRange = text.lineRange(for: NSRange(location: insertionRange.location, length: 0))
    let prefixRange = NSRange(
        location: lineRange.location,
        length: max(0, insertionRange.location - lineRange.location)
    )
    return (insertionRange, text.substring(with: prefixRange))
}

enum LargeFileInstallRuntime {
    static let chunkUTF16 = 32_768
}

@MainActor
enum EmmetExpander {
    private final class BundleMarker: NSObject {}

    private static let supportedMarkupLanguages: Set<String> = ["html", "xml", "svg", "php"]
    private static let supportedStylesheetLanguages: Set<String> = ["css", "scss", "sass", "less", "stylus", "sss"]

#if canImport(JavaScriptCore)
    private static let engine: JSValue? = {
        let bundles = [Bundle.main, Bundle(for: BundleMarker.self)]
        let resourceURL = bundles.lazy.compactMap { bundle in
            bundle.url(forResource: "emmet.bundle", withExtension: "js", subdirectory: "Emmet")
                ?? bundle.url(forResource: "emmet.bundle", withExtension: "js")
        }.first
        guard let resourceURL,
              let script = try? String(contentsOf: resourceURL, encoding: .utf8),
              let context = JSContext() else { return nil }
        context.exceptionHandler = { _, _ in }
        context.evaluateScript(script)
        return context.objectForKeyedSubscript("NeonEmmet")?.objectForKeyedSubscript("expandAt")
    }()
#endif

    static func expansionIfPossible(
        in text: String,
        cursorUTF16Location: Int,
        language: String,
        indentStyle: String = "spaces",
        indentWidth: Int = 4
    ) -> (range: NSRange, expansion: String, caretOffset: Int)? {
        let normalizedLanguage = language.lowercased()
        guard supportedMarkupLanguages.contains(normalizedLanguage)
                || supportedStylesheetLanguages.contains(normalizedLanguage) else { return nil }
        if normalizedLanguage == "php" && !isHTMLContextInPHP(text: text, cursorUTF16Location: cursorUTF16Location) {
            return nil
        }
#if canImport(JavaScriptCore)
        guard let engine else { return nil }
        let source = text as NSString
        let clampedCursor = min(max(0, cursorUTF16Location), source.length)
        let syntax = resolvedSyntax(
            language: normalizedLanguage,
            text: source,
            cursor: clampedCursor
        )
        let indentUnit = EditorCommandSemantics.indentation(style: indentStyle, width: indentWidth)
        let lineRange = source.lineRange(for: NSRange(location: clampedCursor, length: 0))
        let linePrefixLength = max(0, min(clampedCursor - lineRange.location, lineRange.length))
        let linePrefix = source.substring(with: NSRange(location: lineRange.location, length: linePrefixLength))
        let baseIndent = String(linePrefix.prefix { $0 == " " || $0 == "\t" })
        guard let result = engine.call(withArguments: [text, clampedCursor, syntax, indentUnit, baseIndent]),
              !result.isNull, !result.isUndefined,
              let dictionary = result.toDictionary() as? [String: Any],
              let location = dictionary["location"] as? Int,
              let abbreviation = dictionary["abbreviation"] as? String,
              let expansion = dictionary["expansion"] as? String,
              let caretOffset = dictionary["caretOffset"] as? Int,
              location >= 0,
              location <= clampedCursor,
              !abbreviation.isEmpty,
              !expansion.isEmpty else { return nil }
        return (
            NSRange(location: location, length: clampedCursor - location),
            expansion,
            min(max(0, caretOffset), expansion.utf16.count)
        )
#else
        return nil
#endif
    }

    private static func resolvedSyntax(language: String, text: NSString, cursor: Int) -> String {
        if language == "svg" { return "xml" }
        guard language == "html" || language == "php" else { return language }
        let prefix = text.substring(to: cursor) as NSString
        let lastStyleOpen = prefix.range(of: "<style", options: [.backwards, .caseInsensitive]).location
        let lastStyleClose = prefix.range(of: "</style", options: [.backwards, .caseInsensitive]).location
        if lastStyleOpen != NSNotFound && (lastStyleClose == NSNotFound || lastStyleOpen > lastStyleClose) {
            return "css"
        }
        let lineRange = prefix.lineRange(for: NSRange(location: prefix.length, length: 0))
        let line = prefix.substring(with: lineRange)
        if line.range(of: #"style\s*=\s*["'][^"']*$"#, options: [.regularExpression, .caseInsensitive]) != nil {
            return "css"
        }
        return "html"
    }

    private static func isHTMLContextInPHP(text: String, cursorUTF16Location: Int) -> Bool {
        let ns = text as NSString
        let clamped = min(max(0, cursorUTF16Location), ns.length)
        let search = NSRange(location: 0, length: clamped)
        let openRanges = [
            ns.range(of: "<?php", options: .backwards, range: search),
            ns.range(of: "<?=", options: .backwards, range: search),
            ns.range(of: "<?", options: .backwards, range: search)
        ]
        let latestOpen = openRanges.compactMap { $0.location == NSNotFound ? nil : $0.location }.max() ?? -1
        let latestCloseRange = ns.range(of: "?>", options: .backwards, range: search)
        let latestClose = latestCloseRange.location
        return latestOpen == -1 || (latestClose != NSNotFound && latestClose > latestOpen)
    }
}

// MARK: - Paste Notifications
extension Notification.Name {
    static let pastedFileURL = Notification.Name("pastedFileURL")
    static let editorSelectionDidChange = Notification.Name("editorSelectionDidChange")
    static let editorRequestCodeSnapshotFromSelection = Notification.Name("editorRequestCodeSnapshotFromSelection")
    static let editorFocusDidChange = Notification.Name("editorFocusDidChange")
    static let markdownFormattingRequested = Notification.Name("markdownFormattingRequested")
}

// MARK: - Scope Match Models
// Bracket-based scope data used for highlighting and guide rendering.
struct BracketScopeMatch {
    let openRange: NSRange
    let closeRange: NSRange
    let scopeRange: NSRange?
    let guideMarkerRanges: [NSRange]
}

// Indentation-based scope data used for Python/YAML style highlighting.
struct IndentationScopeMatch {
    let scopeRange: NSRange
    let guideMarkerRanges: [NSRange]
}

// MARK: - Bracket/Indent Scope Helpers
func matchingOpeningBracket(for closing: unichar) -> unichar? {
    switch UnicodeScalar(closing) {
    case "}": return unichar(UnicodeScalar("{").value)
    case "]": return unichar(UnicodeScalar("[").value)
    case ")": return unichar(UnicodeScalar("(").value)
    default: return nil
    }
}

func matchingClosingBracket(for opening: unichar) -> unichar? {
    switch UnicodeScalar(opening) {
    case "{": return unichar(UnicodeScalar("}").value)
    case "[": return unichar(UnicodeScalar("]").value)
    case "(": return unichar(UnicodeScalar(")").value)
    default: return nil
    }
}

func isBracket(_ c: unichar) -> Bool {
    matchesAny(c, ["{", "}", "[", "]", "(", ")"])
}

func matchesAny(_ c: unichar, _ chars: [Character]) -> Bool {
    guard let scalar = UnicodeScalar(c) else { return false }
    return chars.contains(Character(scalar))
}

func computeBracketScopeMatch(text: String, caretLocation: Int) -> BracketScopeMatch? {
    let ns = text as NSString
    let length = ns.length
    guard length > 0 else { return nil }

    func matchFrom(start: Int) -> BracketScopeMatch? {
        guard start >= 0 && start < length else { return nil }
        let startChar = ns.character(at: start)
        let openIndex: Int
        let closeIndex: Int

        if let wantedClose = matchingClosingBracket(for: startChar) {
            var depth = 0
            var found: Int?
            for i in start..<length {
                let c = ns.character(at: i)
                if c == startChar { depth += 1 }
                if c == wantedClose {
                    depth -= 1
                    if depth == 0 {
                        found = i
                        break
                    }
                }
            }
            guard let found else { return nil }
            openIndex = start
            closeIndex = found
        } else if let wantedOpen = matchingOpeningBracket(for: startChar) {
            var depth = 0
            var found: Int?
            var i = start
            while i >= 0 {
                let c = ns.character(at: i)
                if c == startChar { depth += 1 }
                if c == wantedOpen {
                    depth -= 1
                    if depth == 0 {
                        found = i
                        break
                    }
                }
                i -= 1
            }
            guard let found else { return nil }
            openIndex = found
            closeIndex = start
        } else {
            return nil
        }

        let openRange = NSRange(location: openIndex, length: 1)
        let closeRange = NSRange(location: closeIndex, length: 1)
        let scopeLength = max(0, closeIndex - openIndex - 1)
        let scopeRange: NSRange? = scopeLength > 0 ? NSRange(location: openIndex + 1, length: scopeLength) : nil

        let openLineRange = ns.lineRange(for: NSRange(location: openIndex, length: 0))
        let closeLineRange = ns.lineRange(for: NSRange(location: closeIndex, length: 0))
        let column = openIndex - openLineRange.location

        var markers: [NSRange] = []
        var lineStart = openLineRange.location
        while lineStart <= closeLineRange.location && lineStart < length {
            let lineRange = ns.lineRange(for: NSRange(location: lineStart, length: 0))
            let lineEndExcludingNewline = lineRange.location + max(0, lineRange.length - 1)
            if lineEndExcludingNewline > lineRange.location {
                let markerLoc = min(lineRange.location + column, lineEndExcludingNewline - 1)
                if markerLoc >= lineRange.location && markerLoc < lineEndExcludingNewline {
                    markers.append(NSRange(location: markerLoc, length: 1))
                }
            }
            let nextLineStart = lineRange.location + lineRange.length
            if nextLineStart <= lineStart { break }
            lineStart = nextLineStart
        }

        return BracketScopeMatch(
            openRange: openRange,
            closeRange: closeRange,
            scopeRange: scopeRange,
            guideMarkerRanges: markers
        )
    }

    let safeCaret = max(0, min(caretLocation, length))
    var probeIndices: [Int] = [safeCaret]
    if safeCaret > 0 { probeIndices.append(safeCaret - 1) }

    var candidateIndices: [Int] = []
    var seenCandidates = Set<Int>()
    func addCandidate(_ index: Int) {
        guard index >= 0 && index < length else { return }
        if seenCandidates.insert(index).inserted {
            candidateIndices.append(index)
        }
    }
    for idx in probeIndices where idx >= 0 && idx < length {
        if isBracket(ns.character(at: idx)) {
            addCandidate(idx)
        }
    }

    // If caret is not directly on a bracket, find the nearest enclosing opening
    // bracket whose matching close still contains the caret.
    var stack: [Int] = []
    if safeCaret > 0 {
        for i in 0..<safeCaret {
            let c = ns.character(at: i)
            if matchingClosingBracket(for: c) != nil {
                stack.append(i)
                continue
            }
            if let wantedOpen = matchingOpeningBracket(for: c), let last = stack.last, ns.character(at: last) == wantedOpen {
                stack.removeLast()
            }
        }
    }
    while let candidate = stack.popLast() {
        let c = ns.character(at: candidate)
        guard let wantedClose = matchingClosingBracket(for: c) else { continue }
        var depth = 0
        var foundClose: Int?
        for i in candidate..<length {
            let current = ns.character(at: i)
            if current == c { depth += 1 }
            if current == wantedClose {
                depth -= 1
                if depth == 0 {
                    foundClose = i
                    break
                }
            }
        }
        if let close = foundClose, safeCaret >= candidate && safeCaret <= close {
            addCandidate(candidate)
        }
    }

    // Bounded fallback keeps scope highlighting responsive in large files when
    // the caret is not directly on, or inside, a bracketed scope.
    let fallbackStart = max(0, safeCaret - EditorRuntimeLimits.bracketScopeNearestFallbackWindowUTF16)
    let fallbackEnd = min(length, safeCaret + EditorRuntimeLimits.bracketScopeNearestFallbackWindowUTF16)
    var left = safeCaret - 1
    var right = safeCaret
    while left >= fallbackStart || right < fallbackEnd {
        if left >= fallbackStart {
            if isBracket(ns.character(at: left)) {
                addCandidate(left)
            }
            left -= 1
        }
        if right < fallbackEnd {
            if isBracket(ns.character(at: right)) {
                addCandidate(right)
            }
            right += 1
        }
    }

    for candidate in candidateIndices {
        if let match = matchFrom(start: candidate) {
            return match
        }
    }
    return nil
}

func supportsScopeGuideVisuals(language: String) -> Bool {
    let lang = language.trimmingCharacters(in: .whitespacesAndNewlines).lowercased()
    return lang != "swift"
}

func supportsIndentationScopes(language: String) -> Bool {
    let lang = language.trimmingCharacters(in: .whitespacesAndNewlines).lowercased()
    return lang == "python" || lang == "yaml" || lang == "yml"
}

func computeIndentationScopeMatch(text: String, caretLocation: Int) -> IndentationScopeMatch? {
    let ns = text as NSString
    let length = ns.length
    guard length > 0 else { return nil }

    struct LineInfo {
        let range: NSRange
        let contentEnd: Int
        let indent: Int?
    }

    func lineIndent(_ lineRange: NSRange) -> Int? {
        guard lineRange.length > 0 else { return nil }
        let line = ns.substring(with: lineRange)
        var indent = 0
        var sawContent = false
        for ch in line {
            if ch == " " {
                indent += 1
                continue
            }
            if ch == "\t" {
                indent += 4
                continue
            }
            if ch == "\n" || ch == "\r" {
                continue
            }
            sawContent = true
            break
        }
        return sawContent ? indent : nil
    }

    var lines: [LineInfo] = []
    var lineStart = 0
    while lineStart < length {
        let lr = ns.lineRange(for: NSRange(location: lineStart, length: 0))
        let contentEnd = lr.location + max(0, lr.length - 1)
        lines.append(LineInfo(range: lr, contentEnd: contentEnd, indent: lineIndent(lr)))
        let next = lr.location + lr.length
        if next <= lineStart { break }
        lineStart = next
    }
    guard !lines.isEmpty else { return nil }

    let safeCaret = max(0, min(caretLocation, max(0, length - 1)))
    guard let caretLineIndex = lines.firstIndex(where: { NSLocationInRange(safeCaret, $0.range) }) else { return nil }

    var blockStart = caretLineIndex
    var baseIndent: Int? = lines[caretLineIndex].indent

    // If caret is on a block header line (e.g. Python ":"), use the next indented line.
    if baseIndent == nil || baseIndent == 0 {
        let currentLine = ns.substring(with: lines[caretLineIndex].range).trimmingCharacters(in: .whitespacesAndNewlines)
        if currentLine.hasSuffix(":") {
            var next = caretLineIndex + 1
            while next < lines.count {
                if let nextIndent = lines[next].indent, nextIndent > 0 {
                    baseIndent = nextIndent
                    blockStart = next
                    break
                }
                next += 1
            }
        }
    }

    guard let indentLevel = baseIndent, indentLevel > 0 else { return nil }

    var start = blockStart
    while start > 0 {
        let prev = lines[start - 1]
        guard let prevIndent = prev.indent else {
            start -= 1
            continue
        }
        if prevIndent >= indentLevel {
            start -= 1
            continue
        }
        break
    }

    var end = blockStart
    var idx = blockStart + 1
    while idx < lines.count {
        let info = lines[idx]
        if let infoIndent = info.indent {
            if infoIndent < indentLevel { break }
            end = idx
            idx += 1
            continue
        }
        // Keep blank lines inside the current block.
        end = idx
        idx += 1
    }

    let startLoc = lines[start].range.location
    let endLoc = lines[end].contentEnd
    guard endLoc > startLoc else { return nil }

    var guideMarkers: [NSRange] = []
    for i in start...end {
        let info = lines[i]
        guard info.contentEnd > info.range.location else { continue }
        guard let infoIndent = info.indent, infoIndent >= indentLevel else { continue }
        let marker = min(info.range.location + max(0, indentLevel - 1), info.contentEnd - 1)
        if marker >= info.range.location && marker < info.contentEnd {
            guideMarkers.append(NSRange(location: marker, length: 1))
        }
    }

    return IndentationScopeMatch(
        scopeRange: NSRange(location: startLoc, length: endLoc - startLoc),
        guideMarkerRanges: guideMarkers
    )
}

func isValidRange(_ range: NSRange, utf16Length: Int) -> Bool {
    isSyntaxHighlightRangeValid(range, utf16Length: utf16Length)
}

/// Font-only ranges in the original source; markup and escaped/code text stay intact.
nonisolated func markdownSourceFontRanges(_ source: String) -> [(range: NSRange, bold: Bool, italic: Bool)] {
    let options = AttributedString.MarkdownParsingOptions(appliesSourcePositionAttributes: true)
    guard let parsed = try? AttributedString(markdown: source, options: options) else { return [] }
    return parsed.runs.compactMap { run in
        guard let intent = run.inlinePresentationIntent,
              !intent.contains(.code),
              intent.contains(.stronglyEmphasized) || intent.contains(.emphasized),
              let position = run.markdownSourcePosition,
              let range = Range(position, in: source) else { return nil }
        return (NSRange(range, in: source), intent.contains(.stronglyEmphasized), intent.contains(.emphasized))
    }
}

nonisolated func fastSyntaxColorRanges(
    language: String,
    profile: SyntaxPatternProfile,
    text: NSString,
    in range: NSRange,
    colors: SyntaxColors
) -> [(NSRange, Color)]? {
    let lower = language.lowercased()
    let useCSVFastProfile: Bool = {
        switch profile {
        case .csvFast:
            return true
        case .full:
            return lower == "csv" && range.length >= 180_000
        default:
            return false
        }
    }()
    if useCSVFastProfile {
        let rangeEnd = NSMaxRange(range)
        var out: [(NSRange, Color)] = []
        var i = range.location
        let budgetDeadline = CFAbsoluteTimeGetCurrent() + EditorRuntimeLimits.largeFileCSVTokenBudgetSeconds
        while i < rangeEnd {
            if CFAbsoluteTimeGetCurrent() >= budgetDeadline {
                break
            }
            let ch = text.character(at: i)
            if ch == 34 { // "
                let start = i
                i += 1
                while i < rangeEnd {
                    let c = text.character(at: i)
                    if c == 34 {
                        if i + 1 < rangeEnd && text.character(at: i + 1) == 34 {
                            i += 2
                            continue
                        }
                        i += 1
                        break
                    }
                    i += 1
                }
                out.append((NSRange(location: start, length: max(0, i - start)), colors.string))
                continue
            }
            if ch == 44 { // ,
                out.append((NSRange(location: i, length: 1), colors.property))
            }
            i += 1
        }
        return out
    }

    if isHTMLLikeSyntaxLanguage(lower) || lower == "xml" {
        return fastHTMLSyntaxColorRanges(text: text, in: range, colors: colors)
    }

    let useJSONScanner: Bool = {
        switch profile {
        case .full, .jsonFast:
            return isJSONLikeLanguage(lower)
        default:
            return false
        }
    }()
    if useJSONScanner {
        let isBudgeted: Bool = {
            if case .jsonFast = profile { return true }
            return false
        }()
        // A single string/number can be megabytes long. The outer-loop time
        // budget alone cannot interrupt those token scans.
        let rangeEnd = isBudgeted
            ? range.location + min(range.length, EditorRuntimeLimits.maximumSyntaxPassUTF16Length)
            : NSMaxRange(range)
        var out: [(NSRange, Color)] = []
        var i = range.location
        let budgetDeadline = CFAbsoluteTimeGetCurrent() + EditorRuntimeLimits.largeFileJSONTokenBudgetSeconds
        while i < rangeEnd {
            if isBudgeted && CFAbsoluteTimeGetCurrent() >= budgetDeadline {
                break
            }
            let ch = text.character(at: i)
            if isJSONWhitespace(ch) {
                i += 1
                continue
            }
            if ch == 34 { // "
                let start = i
                i += 1
                while i < rangeEnd {
                    let c = text.character(at: i)
                    if c == 92 { // \
                        i += min(2, rangeEnd - i)
                        continue
                    }
                    i += 1
                    if c == 34 {
                        break
                    }
                }
                let tokenRange = NSRange(location: start, length: max(0, i - start))
                var lookahead = i
                while lookahead < rangeEnd && isJSONWhitespace(text.character(at: lookahead)) {
                    lookahead += 1
                }
                let tokenColor = (lookahead < rangeEnd && text.character(at: lookahead) == 58)
                    ? colors.property
                    : colors.string
                out.append((tokenRange, tokenColor))
                continue
            }
            if ch == 123 || ch == 125 || ch == 91 || ch == 93 || ch == 58 || ch == 44 {
                out.append((NSRange(location: i, length: 1), colors.meta))
                i += 1
                continue
            }
            if ch == 45 || isJSONDigit(ch) {
                let start = i
                if ch == 45 {
                    i += 1
                }
                while i < rangeEnd && isJSONDigit(text.character(at: i)) {
                    i += 1
                }
                if i < rangeEnd && text.character(at: i) == 46 {
                    i += 1
                    while i < rangeEnd && isJSONDigit(text.character(at: i)) {
                        i += 1
                    }
                }
                if i < rangeEnd {
                    let exp = text.character(at: i)
                    if exp == 69 || exp == 101 {
                        i += 1
                        if i < rangeEnd {
                            let sign = text.character(at: i)
                            if sign == 43 || sign == 45 {
                                i += 1
                            }
                        }
                        while i < rangeEnd && isJSONDigit(text.character(at: i)) {
                            i += 1
                        }
                    }
                }
                if i > start {
                    out.append((NSRange(location: start, length: i - start), colors.number))
                    continue
                }
            }
            if isJSONLetter(ch) {
                let start = i
                i += 1
                while i < rangeEnd && isJSONLetter(text.character(at: i)) {
                    i += 1
                }
                let wordRange = NSRange(location: start, length: i - start)
                if isJSONLiteral(text, range: wordRange, literal: [116, 114, 117, 101]) ||
                    isJSONLiteral(text, range: wordRange, literal: [102, 97, 108, 115, 101]) ||
                    isJSONLiteral(text, range: wordRange, literal: [110, 117, 108, 108]) {
                    out.append((wordRange, colors.keyword))
                }
                continue
            }
            i += 1
        }
        return out
    }
    return nil
}
