import XCTest
@testable import Neon_Vision_Editor

@MainActor
final class LineSortTests: XCTestCase {
    func testSortUniqueLinesSortsAndRemovesExactDuplicates() {
        XCTAssertEqual(
            ContentView.sortedUniqueLines("beta\nAlpha\nbeta\nalpha\nAlpha"),
            "Alpha\nalpha\nbeta"
        )
    }

    func testSortUniqueLinesPreservesBlankLineAsAValue() {
        XCTAssertEqual(
            ContentView.sortedUniqueLines("beta\n\nalpha\n"),
            "\nalpha\nbeta"
        )
    }

    func testSortLinesKeepsCRLFWithoutAddingBlankLines() {
        XCTAssertEqual(ContentView.sortedLines("b\r\nc\r\na"), "a\r\nb\r\nc")
        XCTAssertEqual(ContentView.sortedUniqueLines("b\r\na\r\nb"), "a\r\nb")
    }

    func testSortLinesKeepsCROnlyLineEndings() {
        XCTAssertEqual(ContentView.sortedLines("b\rc\ra"), "a\rb\rc")
    }

    func testSortLinesKeepsLFBehavior() {
        XCTAssertEqual(ContentView.sortedLines("beta\nAlpha\n"), "\nAlpha\nbeta")
    }

    func testSortLinesSplitsMixedLineEndings() {
        XCTAssertEqual(ContentView.sortedLines("c\nb\ra\r\nd"), "a\nb\rc\r\nd")
    }
}
