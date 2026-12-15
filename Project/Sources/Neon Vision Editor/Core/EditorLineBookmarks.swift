import Foundation

/// Line bookmarks: Toggle Bookmark marks the caret's line, Next and Previous
/// Bookmark jump between marked lines. Lines are zero-based document lines.
nonisolated enum EditorLineBookmarks {
    /// One edit, described in lines of the document before the edit.
    struct LineEdit: Equatable {
        let startLine: Int
        let startColumn: Int
        let removedLineBreaks: Int
        let insertedLineBreaks: Int
    }

    static func toggled(_ lines: [Int], line: Int) -> [Int] {
        guard line >= 0 else { return lines }
        if lines.contains(line) { return lines.filter { $0 != line } }
        return (lines + [line]).sorted()
    }

    /// The first bookmark after `line`, wrapping to the first one.
    static func next(after line: Int, in lines: [Int]) -> Int? {
        lines.first { $0 > line } ?? lines.first
    }

    /// The last bookmark before `line`, wrapping to the last one.
    static func previous(before line: Int, in lines: [Int]) -> Int? {
        lines.last { $0 < line } ?? lines.last
    }

    static func lineBreakCount(in text: String) -> Int {
        var count = 0
        var previousWasCarriageReturn = false
        for unit in text.utf16 {
            switch unit {
            case 0x0D:
                count += 1
                previousWasCarriageReturn = true
            case 0x0A:
                if !previousWasCarriageReturn { count += 1 }
                previousWasCarriageReturn = false
            default:
                previousWasCarriageReturn = false
            }
        }
        return count
    }

    /// Moves bookmarks with the text: lines after the edit shift by the
    /// change in line count, and bookmarks on removed lines join the edit's
    /// first line. Text inserted at the start of a bookmarked line pushes the
    /// bookmark down with that line.
    static func adjusted(_ lines: [Int], for edit: LineEdit) -> [Int] {
        guard !lines.isEmpty else { return lines }
        let delta = edit.insertedLineBreaks - edit.removedLineBreaks
        let lastRemovedLine = edit.startLine + edit.removedLineBreaks
        var result = Set<Int>()
        for line in lines {
            if line < edit.startLine {
                result.insert(line)
            } else if line == edit.startLine {
                let movesWithText = edit.startColumn == 0 && edit.removedLineBreaks == 0
                result.insert(movesWithText ? line + edit.insertedLineBreaks : line)
            } else if line <= lastRemovedLine {
                result.insert(edit.startLine)
            } else {
                result.insert(line + delta)
            }
        }
        return result.filter { $0 >= 0 }.sorted()
    }
}
