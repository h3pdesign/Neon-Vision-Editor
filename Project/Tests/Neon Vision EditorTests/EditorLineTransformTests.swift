import XCTest
@testable import Neon_Vision_Editor

/// Line commands change only the lines the selection touches.
@MainActor
final class EditorLineTransformTests: XCTestCase {
    private func apply(
        _ transform: EditorLineTransform,
        to text: String,
        selection: NSRange,
        language: String = "swift"
    ) throws -> (text: String, selection: NSRange) {
        let result = try XCTUnwrap(
            editorLineTransform(in: text, selectedRange: selection, transform: transform, language: language)
        )
        let updated = (text as NSString).replacingCharacters(in: result.replacementRange, with: result.replacement)
        return (updated, result.selectedRange)
    }

    // MARK: Duplicate and delete

    func testDuplicateCopiesCaretLineBelowAndMovesCaretOntoCopy() throws {
        let output = try apply(.duplicate, to: "one\ntwo\nthree", selection: NSRange(location: 5, length: 0))
        XCTAssertEqual(output.text, "one\ntwo\ntwo\nthree")
        XCTAssertEqual(output.selection, NSRange(location: 9, length: 0))
    }

    func testDuplicateCopiesEverySelectedLine() throws {
        let output = try apply(.duplicate, to: "a\nb\nc", selection: NSRange(location: 0, length: 3))
        XCTAssertEqual(output.text, "a\nb\na\nb\nc")
        XCTAssertEqual(output.selection, NSRange(location: 4, length: 3))
    }

    func testDeleteRemovesOnlyTheCaretLine() throws {
        let output = try apply(.delete, to: "one\ntwo\nthree", selection: NSRange(location: 5, length: 0))
        XCTAssertEqual(output.text, "one\nthree")
        XCTAssertEqual(output.selection, NSRange(location: 4, length: 0))
    }

    func testDeleteLastLineRemovesPrecedingLineBreak() throws {
        let output = try apply(.delete, to: "one\ntwo", selection: NSRange(location: 6, length: 0))
        XCTAssertEqual(output.text, "one")
        XCTAssertEqual(output.selection, NSRange(location: 0, length: 0))
    }

    func testSelectionEndingAfterLineBreakExcludesNextLine() throws {
        let output = try apply(.delete, to: "a\nb\nc", selection: NSRange(location: 0, length: 2))
        XCTAssertEqual(output.text, "b\nc")
    }

    func testDuplicateLastLineOfCRLFDocumentKeepsCRLF() throws {
        let output = try apply(.duplicate, to: "a\r\nb", selection: NSRange(location: 4, length: 0))
        XCTAssertEqual(output.text, "a\r\nb\r\nb")
        XCTAssertEqual(output.selection, NSRange(location: 7, length: 0))
        XCTAssertEqual(try apply(.duplicate, to: "a\r\nb\r\n", selection: NSRange(location: 0, length: 0)).text, "a\r\na\r\nb\r\n")
        XCTAssertEqual(try apply(.duplicate, to: "a\r\nb", selection: NSRange(location: 0, length: 4)).text, "a\r\nb\r\na\r\nb")
    }

    func testDeleteLastLineOfCRLFDocumentRemovesWholeLineBreak() throws {
        let output = try apply(.delete, to: "one\r\ntwo", selection: NSRange(location: 6, length: 0))
        XCTAssertEqual(output.text, "one")
        XCTAssertEqual(output.selection, NSRange(location: 0, length: 0))
    }

    func testDeleteInEmptyDocumentDoesNothing() {
        XCTAssertNil(editorLineTransform(in: "", selectedRange: NSRange(location: 0, length: 0), transform: .delete))
    }

    // MARK: Indentation

    private func converted(_ text: String, _ transform: EditorLineTransform, width: Int) -> String? {
        let range = NSRange(location: 0, length: (text as NSString).length)
        return editorLineTransform(in: text, selectedRange: range, transform: transform, indentWidth: width)?.replacement
    }

    func testConvertIndentationChangesOnlyLeadingWhitespace() {
        XCTAssertEqual(converted("\ta\tb\n  \tc\r\nd", .indentWithSpaces, width: 4), "    a\tb\n    c\r\nd")
        XCTAssertEqual(converted("    a  b\n      c\r\nd", .indentWithTabs, width: 4), "\ta  b\n\t  c\r\nd")
        XCTAssertEqual(converted("  a", .indentWithTabs, width: 2), "\ta")
        XCTAssertNil(converted("a\n    b", .indentWithSpaces, width: 4))
    }

    func testConvertIndentationTargetsDocumentWithoutSelection() {
        let caret = NSRange(location: 3, length: 0)
        XCTAssertTrue(editorLineTransformTargetsDocument(.indentWithTabs, selection: caret, documentLength: 10))
        XCTAssertFalse(editorLineTransformTargetsDocument(.indentWithTabs, selection: NSRange(location: 1, length: 4), documentLength: 10))
    }

    // MARK: Toggle comment

    func testToggleCommentCommentsCaretLineAtItsIndentation() throws {
        let output = try apply(.toggleComment, to: "let a = 1\n    let b = 2\nlet c = 3", selection: NSRange(location: 14, length: 0))
        XCTAssertEqual(output.text, "let a = 1\n    // let b = 2\nlet c = 3")
        XCTAssertEqual(output.selection, NSRange(location: 17, length: 0))
    }

    func testToggleCommentUncommentsWhenEverySelectedLineIsCommented() throws {
        let output = try apply(.toggleComment, to: "// a\n  // b\nc", selection: NSRange(location: 0, length: 11))
        XCTAssertEqual(output.text, "a\n  b\nc")
    }

    func testToggleCommentCommentsMixedSelectionAtSharedIndentAndSkipsBlankLines() throws {
        let source = "    if x {\n\n        // y\n    }"
        let output = try apply(.toggleComment, to: source, selection: NSRange(location: 0, length: (source as NSString).length))
        XCTAssertEqual(output.text, "    // if x {\n\n    //     // y\n    // }")
    }

    func testToggleCommentUsesLanguageSyntax() throws {
        XCTAssertEqual(try apply(.toggleComment, to: "x = 1", selection: NSRange(location: 0, length: 0), language: "python").text, "# x = 1")
        XCTAssertEqual(try apply(.toggleComment, to: "SELECT 1", selection: NSRange(location: 0, length: 0), language: "sql").text, "-- SELECT 1")
        XCTAssertEqual(try apply(.toggleComment, to: "<p>Hi</p>", selection: NSRange(location: 0, length: 0), language: "html").text, "<!-- <p>Hi</p> -->")
        XCTAssertEqual(try apply(.toggleComment, to: "a { }", selection: NSRange(location: 0, length: 0), language: "css").text, "/* a { } */")
        XCTAssertEqual(try apply(.toggleComment, to: "{title}", selection: NSRange(location: 0, length: 0), language: "expressionengine").text, "{!-- {title} --}")
        XCTAssertEqual(try apply(.toggleComment, to: "{!-- {title} --}", selection: NSRange(location: 0, length: 0), language: "expressionengine").text, "{title}")
        XCTAssertEqual(try apply(.toggleComment, to: "DISPLAY X.", selection: NSRange(location: 0, length: 0), language: "cobol").text, "*> DISPLAY X.")
    }

    func testToggleCommentRemovesBlockDelimiters() throws {
        XCTAssertEqual(try apply(.toggleComment, to: "  <!-- <p>Hi</p> -->", selection: NSRange(location: 4, length: 0), language: "html").text, "  <p>Hi</p>")
        XCTAssertEqual(try apply(.toggleComment, to: "/*a*/", selection: NSRange(location: 0, length: 0), language: "css").text, "a")
    }

    func testToggleCommentKeepsCarriageReturns() throws {
        let output = try apply(.toggleComment, to: "a\r\nb\r\nc", selection: NSRange(location: 0, length: 4), language: "html")
        XCTAssertEqual(output.text, "<!-- a -->\r\n<!-- b -->\r\nc")
    }

    func testToggleCommentDoesNothingWithoutCommentSyntax() {
        XCTAssertNil(editorLineTransform(in: "{\"a\": 1}", selectedRange: NSRange(location: 0, length: 0), transform: .toggleComment, language: "json"))
        XCTAssertNil(editorLineTransform(in: "text", selectedRange: NSRange(location: 0, length: 0), transform: .toggleComment, language: "plain"))
    }

    func testToggleCommentOnBlankLineDoesNothing() {
        XCTAssertNil(editorLineTransform(in: "a\n   \nb", selectedRange: NSRange(location: 3, length: 0), transform: .toggleComment))
    }

    // MARK: Case, sort, join

    func testUppercaseChangesOnlyTheSelection() throws {
        let output = try apply(.uppercase, to: "hello world\nnext", selection: NSRange(location: 6, length: 5))
        XCTAssertEqual(output.text, "hello WORLD\nnext")
        XCTAssertEqual(output.selection, NSRange(location: 6, length: 5))
    }

    func testLowercaseWithoutSelectionChangesTheCaretLine() throws {
        let output = try apply(.lowercase, to: "KEEP\nLOWER ME\nKEEP", selection: NSRange(location: 7, length: 0))
        XCTAssertEqual(output.text, "KEEP\nlower me\nKEEP")
        XCTAssertEqual(output.selection, NSRange(location: 7, length: 0))
    }

    func testSortSortsOnlySelectedLines() throws {
        let output = try apply(.sort, to: "z\nc\nb\na\nz", selection: NSRange(location: 2, length: 5))
        XCTAssertEqual(output.text, "z\na\nb\nc\nz")
        XCTAssertEqual(output.selection, NSRange(location: 2, length: 5))
    }

    func testSortUniqueRemovesExactDuplicatesInSelection() throws {
        let output = try apply(.sortUnique, to: "b\na\nb\nkeep", selection: NSRange(location: 0, length: 5))
        XCTAssertEqual(output.text, "a\nb\nkeep")
    }

    func testSortKeepsCRLFWhenLastLineHasNoLineBreak() throws {
        let source = "b\r\nc\r\na"
        let output = try apply(.sort, to: source, selection: NSRange(location: 0, length: (source as NSString).length))
        XCTAssertEqual(output.text, "a\r\nb\r\nc")
        let unique = try apply(.sortUnique, to: "b\r\na\r\nb", selection: NSRange(location: 0, length: 7))
        XCTAssertEqual(unique.text, "a\r\nb")
    }

    func testMoveLastLineOfCRLFDocumentKeepsCRLF() throws {
        let source = "a\r\nb"
        let up = try XCTUnwrap(editorLineMove(in: source, selectedRange: NSRange(location: 3, length: 0), direction: .up))
        XCTAssertEqual((source as NSString).replacingCharacters(in: up.replacementRange, with: up.replacement), "b\r\na")
        XCTAssertEqual(up.selectedRange, NSRange(location: 0, length: 0))
        let down = try XCTUnwrap(editorLineMove(in: source, selectedRange: NSRange(location: 0, length: 0), direction: .down))
        XCTAssertEqual((source as NSString).replacingCharacters(in: down.replacementRange, with: down.replacement), "b\r\na")
        XCTAssertEqual(down.selectedRange, NSRange(location: 3, length: 0))
    }

    func testMoveSelectionIncludingLineBreakToEOFMapsBothEndpoints() throws {
        for lineBreak in ["\n", "\r\n"] {
            let source = "😀" + lineBreak + "終"
            let selection = NSRange(location: 0, length: ("😀" + lineBreak as NSString).length)
            let result = try XCTUnwrap(editorLineMove(in: source, selectedRange: selection, direction: .down))
            let updated = (source as NSString).replacingCharacters(in: result.replacementRange, with: result.replacement)
            XCTAssertEqual(updated, "終" + lineBreak + "😀")
            XCTAssertEqual(result.selectedRange, NSRange(location: ("終" + lineBreak as NSString).length, length: 2))
            XCTAssertEqual((updated as NSString).substring(with: result.selectedRange), "😀")
        }
    }

    func testMoveMultilineSelectionToEOFMapsLastEndpoint() throws {
        let source = "a\r\nb\r\nc"
        let result = try XCTUnwrap(editorLineMove(in: source, selectedRange: NSRange(location: 0, length: 6), direction: .down))
        let updated = (source as NSString).replacingCharacters(in: result.replacementRange, with: result.replacement)
        XCTAssertEqual(updated, "c\r\na\r\nb")
        XCTAssertEqual(result.selectedRange, NSRange(location: 3, length: 4))
    }

    func testMoveSelectionAcrossMixedLineEndingsKeepsFollowingLineUnselected() throws {
        let source = "a\r\nb\nc"
        let result = try XCTUnwrap(editorLineMove(in: source, selectedRange: NSRange(location: 0, length: 3), direction: .down))
        let updated = (source as NSString).replacingCharacters(in: result.replacementRange, with: result.replacement)
        XCTAssertEqual(updated, "b\r\na\nc")
        XCTAssertEqual(result.selectedRange, NSRange(location: 3, length: 2))
        XCTAssertEqual((updated as NSString).substring(with: result.selectedRange), "a\n")
    }

    func testMovePartialUnicodeSelectionUpPreservesSelectedText() throws {
        let source = "keep\r\n😀e\u{301}nd"
        let result = try XCTUnwrap(editorLineMove(in: source, selectedRange: NSRange(location: 8, length: 2), direction: .up))
        let updated = (source as NSString).replacingCharacters(in: result.replacementRange, with: result.replacement)
        XCTAssertEqual(updated, "😀e\u{301}nd\r\nkeep")
        XCTAssertEqual(result.selectedRange, NSRange(location: 2, length: 2))
        XCTAssertEqual((updated as NSString).substring(with: result.selectedRange), "e\u{301}")
    }

    func testMoveSelectionOntoCRLFIncludesWholeLineBreak() throws {
        let source = "a\nb\r\nc"
        let result = try XCTUnwrap(editorLineMove(in: source, selectedRange: NSRange(location: 0, length: 2), direction: .down))
        let updated = (source as NSString).replacingCharacters(in: result.replacementRange, with: result.replacement)
        XCTAssertEqual(updated, "b\na\r\nc")
        XCTAssertEqual(result.selectedRange, NSRange(location: 2, length: 3))
        XCTAssertEqual((updated as NSString).substring(with: result.selectedRange), "a\r\n")
    }

    func testMoveLineRejectsMissingSelectionAndSingleLineDocument() {
        XCTAssertNil(editorLineMove(in: "a\nb", selectedRange: NSRange(location: NSNotFound, length: 0), direction: .down))
        XCTAssertNil(editorLineMove(in: "", selectedRange: NSRange(location: 0, length: 0), direction: .up))
        XCTAssertNil(editorLineMove(in: "only", selectedRange: NSRange(location: 0, length: 0), direction: .down))
    }

    func testMoveCaretAtCRLFBoundaryRemainsCollapsed() throws {
        let result = try XCTUnwrap(editorLineMove(in: "a\r\nb", selectedRange: NSRange(location: 2, length: 0), direction: .down))
        XCTAssertEqual(result.selectedRange, NSRange(location: 4, length: 0))
    }

    func testJoinWithoutSelectionJoinsCaretLineWithNextLine() throws {
        let output = try apply(.join, to: "first  \n   second\nthird", selection: NSRange(location: 2, length: 0))
        XCTAssertEqual(output.text, "first second\nthird")
        XCTAssertEqual(output.selection, NSRange(location: 5, length: 0))
    }

    func testJoinSelectedLinesKeepsIndentAndOtherLines() throws {
        let source = "keep\n  a\n\n  b\nkeep"
        let output = try apply(.join, to: source, selection: NSRange(location: 5, length: 8))
        XCTAssertEqual(output.text, "keep\n  a b\nkeep")
    }

    func testJoinOnLastLineDoesNothing() {
        XCTAssertNil(editorLineTransform(in: "a\nb", selectedRange: NSRange(location: 3, length: 0), transform: .join))
    }

    func testJoinKeepsCarriageReturnOfLastJoinedLine() throws {
        XCTAssertEqual(try apply(.join, to: "a\r\nb\r\nc", selection: NSRange(location: 0, length: 0)).text, "a b\r\nc")
    }

    // MARK: Trim trailing whitespace

    func testTrimTrailingWhitespaceKeepsIndentationAndLineEndings() {
        XCTAssertEqual(
            ContentView.trimmingTrailingWhitespace("    indented  \n\tline\t\r\nlast   "),
            "    indented\n\tline\r\nlast"
        )
    }

    // MARK: Transform: lines

    func testReverseLinesKeepsCRLFAtEachPosition() throws {
        let output = try apply(.reverse, to: "a\r\nb\r\nc", selection: NSRange(location: 0, length: 7))
        XCTAssertEqual(output.text, "c\r\nb\r\na")
    }

    func testRemoveDuplicatesKeepsFirstOccurrenceOrder() throws {
        let output = try apply(.removeDuplicates, to: "b\na\nb\nc\na\nend", selection: NSRange(location: 0, length: 9))
        XCTAssertEqual(output.text, "b\na\nc\nend")
    }

    func testRemoveBlankLinesDropsWhitespaceOnlyLines() throws {
        let output = try apply(.removeBlankLines, to: "a\n\n  \n\tb\nc", selection: NSRange(location: 0, length: 8))
        XCTAssertEqual(output.text, "a\n\tb\nc")
    }

    func testRemoveBlankLinesRemovesBlankOnlyBlockWithItsLineBreak() throws {
        XCTAssertEqual(try apply(.removeBlankLines, to: "a\n\n \nb", selection: NSRange(location: 2, length: 2)).text, "a\nb")
        XCTAssertEqual(try apply(.removeBlankLines, to: "a\r\n\r\n ", selection: NSRange(location: 3, length: 3)).text, "a")
        XCTAssertEqual(ContentView.documentLineTransform("\n  \n\t\n", transform: .removeBlankLines), "")
    }

    func testLineCleanupTargetsDocumentWithoutSelectionOrWithWholeDocumentSelected() {
        for transform in [EditorLineTransform.reverse, .removeDuplicates, .removeBlankLines] {
            XCTAssertTrue(editorLineTransformTargetsDocument(transform, selection: NSRange(location: 5, length: 0), documentLength: 20))
            XCTAssertTrue(editorLineTransformTargetsDocument(transform, selection: NSRange(location: 0, length: 20), documentLength: 20))
            XCTAssertFalse(editorLineTransformTargetsDocument(transform, selection: NSRange(location: 2, length: 8), documentLength: 20))
        }
        XCTAssertFalse(editorLineTransformTargetsDocument(.sort, selection: NSRange(location: 5, length: 0), documentLength: 20))
        XCTAssertFalse(editorLineTransformTargetsDocument(.base64Encode, selection: NSRange(location: 0, length: 0), documentLength: 20))
    }

    func testRemoveBlankLinesWithCaretInMarkdownChangesWholeDocument() throws {
        let text = "# Title\n\nText\n\n- item\n"
        let caret = NSRange(location: 3, length: 0)
        XCTAssertTrue(editorLineTransformTargetsDocument(.removeBlankLines, selection: caret, documentLength: (text as NSString).length))
        XCTAssertNil(editorLineTransform(in: text, selectedRange: caret, transform: .removeBlankLines))
        let output = try apply(.removeBlankLines, to: text, selection: NSRange(location: 0, length: (text as NSString).length))
        XCTAssertEqual(output.text, "# Title\nText\n- item\n")
    }

    func testRemoveDuplicatesKeepsBlankLinesBetweenParagraphs() {
        XCTAssertEqual(
            ContentView.documentLineTransform("# A\n\npara\n\n# B\n\npara\n", transform: .removeDuplicates),
            "# A\n\npara\n\n# B\n\n"
        )
    }

    func testRemoveBlankLinesInMarkdownDocumentKeepsFinalLineBreak() {
        XCTAssertEqual(
            ContentView.documentLineTransform("# Title\n\nText\n   \n- item\n\n", transform: .removeBlankLines),
            "# Title\nText\n- item\n"
        )
        XCTAssertEqual(
            ContentView.documentLineTransform("# Title\r\n\r\nText\r\n \r\n", transform: .removeBlankLines),
            "# Title\r\nText\r\n"
        )
    }

    func testLineTransformsWithoutMultiLineSelectionChangeNothing() {
        XCTAssertNil(editorLineTransform(in: "b\na", selectedRange: NSRange(location: 0, length: 0), transform: .reverse))
    }

    func testDocumentLineTransformAppliesToWholeDocumentAndKeepsFinalLineBreak() {
        XCTAssertEqual(ContentView.documentLineTransform("x\ny\nx\n", transform: .removeDuplicates), "x\ny\n")
        XCTAssertEqual(ContentView.documentLineTransform("1\n2\n3", transform: .reverse), "3\n2\n1")
        XCTAssertNil(ContentView.documentLineTransform("only", transform: .reverse))
    }

    // MARK: Transform: case styles and encodings

    func testIdentifierWordsSplitCamelAcronymsAndSeparators() {
        XCTAssertEqual(editorIdentifierWords("HTTPServer_url-path name2Go"), ["HTTP", "Server", "url", "path", "name2", "Go"])
    }

    func testCaseStylesConvertSelection() throws {
        let text = "user profile ID"
        let all = NSRange(location: 0, length: (text as NSString).length)
        XCTAssertEqual(try apply(.camelCase, to: text, selection: all).text, "userProfileId")
        XCTAssertEqual(try apply(.snakeCase, to: text, selection: all).text, "user_profile_id")
        XCTAssertEqual(try apply(.kebabCase, to: text, selection: all).text, "user-profile-id")
        XCTAssertEqual(try apply(.titleCase, to: "hello wide world", selection: NSRange(location: 0, length: 16)).text, "Hello Wide World")
    }

    func testCaseStyleWithoutSelectionConvertsWordAtCaret() throws {
        let output = try apply(.snakeCase, to: "let userName = 1", selection: NSRange(location: 6, length: 0))
        XCTAssertEqual(output.text, "let user_name = 1")
        XCTAssertEqual(output.selection, NSRange(location: 13, length: 0))
    }

    func testCaseStyleKeepsIndentationAndLineEndsPerLine() throws {
        let text = "  fooBar\r\n\tbazQux"
        let output = try apply(.snakeCase, to: text, selection: NSRange(location: 0, length: (text as NSString).length))
        XCTAssertEqual(output.text, "  foo_bar\r\n\tbaz_qux")
    }

    func testBase64RoundTripsUnicodeAndAcceptsMissingPadding() throws {
        let encoded = try apply(.base64Encode, to: "Grüße ✓", selection: NSRange(location: 0, length: 7)).text
        XCTAssertEqual(encoded, "R3LDvMOfZSDinJM=")
        XCTAssertEqual(try apply(.base64Decode, to: encoded, selection: NSRange(location: 0, length: 16)).text, "Grüße ✓")
        XCTAssertEqual(editorTextTransform("aGk", transform: .base64Decode), "hi")
    }

    func testInvalidBase64LeavesTextUnchanged() {
        XCTAssertNil(editorLineTransform(in: "not base64!", selectedRange: NSRange(location: 0, length: 11), transform: .base64Decode))
    }

    func testURLEncodingWithoutSelectionUsesCaretLineAndKeepsCRLF() throws {
        let output = try apply(.urlEncode, to: "a b&c=d\r\nnext", selection: NSRange(location: 2, length: 0))
        XCTAssertEqual(output.text, "a%20b%26c%3Dd\r\nnext")
        XCTAssertEqual(try apply(.urlDecode, to: "a%20b%26c", selection: NSRange(location: 0, length: 9)).text, "a b&c")
    }
}
