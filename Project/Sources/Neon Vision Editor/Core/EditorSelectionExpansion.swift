import Foundation

/// Edit > Expand Selection grows the selection one step at a time: word,
/// quoted text, bracket contents, brackets, line text, whole line, document.
/// Shrink Selection walks back through the steps that Expand made.
enum EditorSelectionExpansion {
    /// Bracket scans stop after this many UTF-16 units in each direction.
    static let bracketScanLimit = 200_000
    /// All bracket scans of one expansion together read at most this many
    /// UTF-16 units, so many unmatched openers cannot make the work quadratic.
    static let bracketScanBudget = 400_000

    private static let openers: [unichar: unichar] = [0x28: 0x29, 0x5B: 0x5D, 0x7B: 0x7D] // ( [ {
    private static let closers: [unichar: unichar] = [0x29: 0x28, 0x5D: 0x5B, 0x7D: 0x7B]
    private static let quotes: Set<unichar> = [0x22, 0x27, 0x60] // " ' `

    /// The smallest step that strictly contains `selection`, or nil when the
    /// whole text is already selected.
    static func expandedRange(in text: NSString, from selection: NSRange) -> NSRange? {
        let length = text.length
        guard length > 0 else { return nil }
        let location = min(max(0, selection.location), length)
        let current = NSRange(location: location, length: min(max(0, selection.length), length - location))

        var candidates: [NSRange] = []
        if let word = wordRange(in: text, around: current) { candidates.append(word) }
        candidates.append(contentsOf: quotedRanges(in: text, around: current))
        candidates.append(contentsOf: bracketRanges(in: text, around: current))
        candidates.append(contentsOf: lineRanges(in: text, around: current))
        candidates.append(NSRange(location: 0, length: length))

        return candidates
            .filter { $0.length > current.length && contains($0, current) }
            .min { $0.length < $1.length }
    }

    /// Remembers Expand steps so Shrink can restore the earlier selections.
    struct History: Equatable {
        private var steps: [Step] = []

        private struct Step: Equatable {
            let from: NSRange
            let to: NSRange
        }

        var isEmpty: Bool { steps.isEmpty }

        mutating func recordExpansion(from: NSRange, to: NSRange) {
            // A selection made in another way starts a new chain.
            if let last = steps.last, last.to != from { steps.removeAll() }
            steps.append(Step(from: from, to: to))
        }

        /// The selection before the last Expand, when `current` is still the
        /// selection that Expand made.
        mutating func shrink(from current: NSRange) -> NSRange? {
            guard let last = steps.last, last.to == current else {
                steps.removeAll()
                return nil
            }
            steps.removeLast()
            return last.from
        }
    }

    private static func contains(_ outer: NSRange, _ inner: NSRange) -> Bool {
        outer.location <= inner.location && NSMaxRange(outer) >= NSMaxRange(inner)
    }

    private static func isWordCharacter(_ character: unichar) -> Bool {
        if character == 0x5F { return true } // _
        guard let scalar = Unicode.Scalar(character) else { return false }
        return CharacterSet.alphanumerics.contains(scalar)
    }

    private static func isLineBreak(_ character: unichar) -> Bool {
        character == 0x0A || character == 0x0D || character == 0x2028 || character == 0x2029
    }

    private static func wordRange(in text: NSString, around selection: NSRange) -> NSRange? {
        for index in selection.location..<NSMaxRange(selection) where !isWordCharacter(text.character(at: index)) {
            return nil
        }
        var start = selection.location
        while start > 0, isWordCharacter(text.character(at: start - 1)) { start -= 1 }
        var end = NSMaxRange(selection)
        while end < text.length, isWordCharacter(text.character(at: end)) { end += 1 }
        guard end > start else { return nil }
        return NSRange(location: start, length: end - start)
    }

    /// Text inside matching quotes on the selection's line, then with the quotes.
    private static func quotedRanges(in text: NSString, around selection: NSRange) -> [NSRange] {
        let line = text.lineRange(for: selection)
        guard contains(line, selection) else { return [] }
        var ranges: [NSRange] = []
        var openIndex: Int?
        var openQuote: unichar = 0
        var index = line.location
        let end = NSMaxRange(line)
        while index < end {
            let character = text.character(at: index)
            if character == 0x5C { // backslash escapes the next character
                index += 2
                continue
            }
            if quotes.contains(character) {
                if let open = openIndex {
                    if character == openQuote {
                        // expandedRange keeps only the pairs around the selection.
                        ranges.append(NSRange(location: open + 1, length: index - open - 1))
                        ranges.append(NSRange(location: open, length: index - open + 1))
                        openIndex = nil
                    }
                } else if !isApostrophe(at: index, in: text) {
                    openIndex = index
                    openQuote = character
                }
            }
            index += 1
        }
        return ranges
    }

    /// An apostrophe inside a word, as in "don't", does not open a quote.
    private static func isApostrophe(at index: Int, in text: NSString) -> Bool {
        guard text.character(at: index) == 0x27, index > 0, index + 1 < text.length else { return false }
        return isWordCharacter(text.character(at: index - 1)) && isWordCharacter(text.character(at: index + 1))
    }

    /// Contents of the enclosing (), [] and {} pairs, each followed by the pair itself.
    private static func bracketRanges(in text: NSString, around selection: NSRange) -> [NSRange] {
        var ranges: [NSRange] = []
        let lowerBound = max(0, selection.location - bracketScanLimit)
        let upperBound = min(text.length, NSMaxRange(selection) + bracketScanLimit)
        var pendingClosers: [unichar] = []
        var budget = bracketScanBudget
        var index = selection.location - 1
        while index >= lowerBound, ranges.count < 8, budget > 0 {
            budget -= 1
            let character = text.character(at: index)
            if closers[character] != nil {
                pendingClosers.append(character)
            } else if let closer = openers[character] {
                if let last = pendingClosers.last {
                    if last == closer { pendingClosers.removeLast() }
                } else if let close = matchingCloser(for: index, closer: closer, in: text,
                                                     upperBound: upperBound, budget: &budget),
                          close >= NSMaxRange(selection) {
                    ranges.append(NSRange(location: index + 1, length: close - index - 1))
                    ranges.append(NSRange(location: index, length: close - index + 1))
                }
            }
            index -= 1
        }
        return ranges
    }

    private static func matchingCloser(
        for open: Int, closer: unichar, in text: NSString, upperBound: Int, budget: inout Int
    ) -> Int? {
        var stack: [unichar] = []
        var index = open + 1
        while index < upperBound, budget > 0 {
            budget -= 1
            let character = text.character(at: index)
            if let expected = openers[character] {
                stack.append(expected)
            } else if closers[character] != nil {
                if let last = stack.last {
                    guard last == character else { return nil }
                    stack.removeLast()
                } else {
                    return character == closer ? index : nil
                }
            }
            index += 1
        }
        return nil
    }

    /// The line text without its indentation, then the whole line, both
    /// without the line break.
    private static func lineRanges(in text: NSString, around selection: NSRange) -> [NSRange] {
        let line = text.lineRange(for: selection)
        var end = NSMaxRange(line)
        while end > line.location, isLineBreak(text.character(at: end - 1)) { end -= 1 }
        let fullLine = NSRange(location: line.location, length: end - line.location)
        var start = fullLine.location
        while start < end, text.character(at: start) == 0x20 || text.character(at: start) == 0x09 { start += 1 }
        var trimmedEnd = end
        while trimmedEnd > start,
              text.character(at: trimmedEnd - 1) == 0x20 || text.character(at: trimmedEnd - 1) == 0x09 { trimmedEnd -= 1 }
        return [NSRange(location: start, length: trimmedEnd - start), fullLine]
    }
}
