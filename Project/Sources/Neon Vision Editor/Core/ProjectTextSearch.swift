import Foundation

nonisolated struct ProjectSearchOptions: Equatable, Sendable {
    var caseSensitive = false
    var wholeWord = false
    var useRegex = false
    /// Files to search, such as "*.swift, !Tests". Empty searches every file.
    var filePatterns = ""
}

/// Searches and replaces text in project files. Positions count UTF-16 units in
/// the text as the editor shows it: decoded, without a byte-order mark, and with
/// "\n" line breaks.
enum ProjectTextSearch {
    nonisolated struct FileMatch: Equatable, Sendable {
        let line: Int
        let column: Int
        let snippet: String
        let range: NSRange
    }

    nonisolated struct Replacement: Sendable {
        let data: Data
        let appliedMatches: Int
        let skippedMatches: Int
    }

    nonisolated static func isValidPattern(_ query: String, options: ProjectSearchOptions) -> Bool {
        !options.useRegex || (try? NSRegularExpression(pattern: query)) != nil
    }

    nonisolated static func matches(
        in data: Data,
        fileURL: URL,
        query: String,
        options: ProjectSearchOptions,
        limit: Int
    ) -> [FileMatch] {
        guard limit > 0, !isBinary(data),
              options.useRegex || mayContain(query, in: data) else { return [] }
        let text = EditorLoadHelper.sanitizeTextForFileLoad(decoded(data, fileURL: fileURL).text, useFastPath: true)
        let ranges = ReleaseRuntimePolicy.findMatches(
            in: text,
            query: query,
            useRegex: options.useRegex,
            caseSensitive: options.caseSensitive,
            wholeWord: options.wholeWord,
            limit: limit
        ).ranges
        guard !ranges.isEmpty else { return [] }

        let nsText = text as NSString
        var output: [FileMatch] = []
        output.reserveCapacity(ranges.count)
        var line = 1
        var lineStart = 0
        // The ranges ascend, so one pass over the line breaks is enough.
        for range in ranges {
            while lineStart < range.location {
                let lineBreak = nsText.range(
                    of: "\n",
                    options: .literal,
                    range: NSRange(location: lineStart, length: range.location - lineStart)
                )
                guard lineBreak.location != NSNotFound else { break }
                line += 1
                lineStart = lineBreak.location + 1
            }
            output.append(FileMatch(
                line: line,
                column: range.location - lineStart + 1,
                snippet: snippet(for: range, in: nsText),
                range: range
            ))
        }
        return output
    }

    /// Replaces the given matches and keeps the file's encoding and line
    /// endings. Skips a match whose line changed since the search. Returns nil
    /// when the file can't be written back unchanged apart from the
    /// replacements.
    nonisolated static func replacing(
        _ matches: [FileMatch],
        in data: Data,
        fileURL: URL,
        query: String,
        replacement: String,
        options: ProjectSearchOptions
    ) -> Replacement? {
        let file = decoded(data, fileURL: fileURL)
        guard file.encoding.encodedData(for: file.text) == data else { return nil }
        let text = EditorLoadHelper.sanitizeTextForFileLoad(file.text, useFastPath: true)
        let nsText = text as NSString
        let collapsedBreaks = collapsedLineBreaks(in: file.text)

        let output = NSMutableString(string: file.text)
        var applied = 0
        var followingStart = Int.max
        for match in matches.sorted(by: { $0.range.location > $1.range.location }) {
            let range = match.range
            guard NSMaxRange(range) <= min(followingStart, nsText.length),
                  snippet(for: range, in: nsText) == match.snippet,
                  let replacementText = ReleaseRuntimePolicy.replacementForFindMatch(
                    in: text,
                    range: range,
                    query: query,
                    replacement: replacement,
                    useRegex: options.useRegex,
                    caseSensitive: options.caseSensitive,
                    wholeWord: options.wholeWord
                  ) else { continue }
            let start = range.location + count(of: collapsedBreaks, before: range.location)
            let end = NSMaxRange(range) + count(of: collapsedBreaks, before: NSMaxRange(range))
            output.replaceCharacters(in: NSRange(location: start, length: end - start), with: replacementText)
            followingStart = range.location
            applied += 1
        }
        guard let updated = file.encoding.encodedData(for: output as String) else { return nil }
        return Replacement(data: updated, appliedMatches: applied, skippedMatches: matches.count - applied)
    }

    /// The match's line, shortened around the match when the line is very long,
    /// as in a minified file.
    nonisolated private static func snippet(for range: NSRange, in text: NSString) -> String {
        let line = text.lineRange(for: NSRange(location: range.location, length: 0))
        guard line.length > 500 else {
            let shown = text.substring(with: line).trimmingCharacters(in: .newlines)
            return shown.isEmpty ? "(empty line)" : shown
        }
        let start = max(line.location, range.location - 80)
        let end = min(NSMaxRange(line), start + 400)
        let window = text.rangeOfComposedCharacterSequences(for: NSRange(location: start, length: end - start))
        let shown = text.substring(with: window).trimmingCharacters(in: .newlines)
        return (start > line.location ? "…" : "") + shown + (end < NSMaxRange(line) ? "…" : "")
    }

    nonisolated private static func decoded(_ data: Data, fileURL: URL) -> DecodedFileText {
        EditorLoadHelper.decodeFileText(data, fileURL: fileURL, preferredLanguageHint: nil, isLargeCandidate: false)
    }

    /// False only when the query can't be in the file, which saves decoding it.
    /// A file or query with anything but plain ASCII always returns true,
    /// because encodings and Unicode case folding can still match there.
    nonisolated static func mayContain(_ query: String, in data: Data) -> Bool {
        func isPlain(_ byte: UInt8) -> Bool {
            (byte >= 0x20 && byte < 0x7F) || byte == 9 || byte == 10 || byte == 13
        }
        func folded(_ byte: UInt8) -> UInt8 { byte >= 65 && byte <= 90 ? byte | 0x20 : byte }
        let needle = query.utf8.map(folded)
        guard let first = needle.first, needle.allSatisfy(isPlain) else { return true }
        return data.withUnsafeBytes { bytes in
            var found = false
            for index in bytes.indices {
                let byte = bytes[index]
                guard isPlain(byte) else { return true }
                if !found, folded(byte) == first, bytes.count - index >= needle.count {
                    found = needle.indices.allSatisfy { folded(bytes[index + $0]) == needle[$0] }
                }
                if found { return true }
            }
            return false
        }
    }

    nonisolated private static func isBinary(_ data: Data) -> Bool {
        guard data.prefix(4096).contains(0) else { return false }
        // UTF-16 and UTF-32 text has zero bytes too, but starts with a mark.
        return !(data.starts(with: [0xFF, 0xFE]) || data.starts(with: [0xFE, 0xFF])
            || data.starts(with: [0x00, 0x00, 0xFE, 0xFF]))
    }

    /// Offsets, in the editor's text, of the breaks that are "\r\n" in the file.
    nonisolated private static func collapsedLineBreaks(in text: String) -> [Int] {
        guard text.utf8.contains(13) else { return [] }
        var offsets: [Int] = []
        var offset = 0
        var previous: UInt16 = 0
        for unit in text.utf16 {
            if unit == 10, previous == 13 {
                offsets.append(offset - 1)
            } else {
                offset += 1
            }
            previous = unit
        }
        return offsets
    }

    nonisolated private static func count(of sortedOffsets: [Int], before location: Int) -> Int {
        var low = 0
        var high = sortedOffsets.count
        while low < high {
            let middle = (low + high) / 2
            if sortedOffsets[middle] < location {
                low = middle + 1
            } else {
                high = middle
            }
        }
        return low
    }
}
