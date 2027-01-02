import XCTest
@testable import Neon_Vision_Editor

@MainActor
final class ProjectTextSearchTests: XCTestCase {
    private let url = URL(fileURLWithPath: "/tmp/project-text-search.txt")

    private func matches(
        _ query: String,
        in data: Data,
        options: ProjectSearchOptions = .init(),
        limit: Int = 100
    ) -> [ProjectTextSearch.FileMatch] {
        ProjectTextSearch.matches(in: data, fileURL: url, query: query, options: options, limit: limit)
    }

    private func replace(
        _ query: String,
        with replacement: String,
        in data: Data,
        options: ProjectSearchOptions = .init()
    ) throws -> Data {
        let ranges = matches(query, in: data, options: options).map(\.range)
        let result = try XCTUnwrap(ProjectTextSearch.replacing(
            ranges, in: data, fileURL: url, query: query, replacement: replacement, options: options
        ))
        XCTAssertEqual(result.appliedMatches, ranges.count)
        return result.data
    }

    func testPositionsFollowTheEditorText() {
        let data = Data([0xEF, 0xBB, 0xBF]) + Data("é😀 foo foo\r\n\r\nbar foo".utf8)
        let found = matches("foo", in: data)

        XCTAssertEqual(found.map(\.range.location), [4, 8, 17])
        XCTAssertEqual(found.map(\.line), [1, 1, 3])
        XCTAssertEqual(found.map(\.column), [5, 9, 5])
        XCTAssertEqual(found.last?.snippet, "bar foo")
        XCTAssertEqual(matches("foo", in: data, limit: 2).count, 2)
    }

    func testOptions() {
        let data = Data("cat Cat concat cat1".utf8)
        XCTAssertEqual(matches("cat", in: data).count, 4)
        XCTAssertEqual(matches("cat", in: data, options: .init(caseSensitive: true)).count, 3)
        XCTAssertEqual(matches("cat", in: data, options: .init(wholeWord: true)).count, 2)
        XCTAssertEqual(matches("cat\\d", in: data, options: .init(useRegex: true)).count, 1)
        XCTAssertFalse(ProjectTextSearch.isValidPattern("(", options: .init(useRegex: true)))
        XCTAssertTrue(ProjectTextSearch.isValidPattern("(", options: .init()))
    }

    func testLongLineSnippetStaysShortAndShowsTheMatch() throws {
        let data = Data((String(repeating: "a", count: 5_000) + "needle" + String(repeating: "b", count: 5_000)).utf8)
        let snippet = try XCTUnwrap(matches("needle", in: data).first?.snippet)
        XCTAssertLessThan(snippet.count, 500)
        XCTAssertTrue(snippet.contains("needle"))
    }

    func testReplaceKeepsLineEndingsAndByteOrderMark() throws {
        let data = Data([0xEF, 0xBB, 0xBF]) + Data("é foo\r\nfoo\nfoo foo\r\n".utf8)
        XCTAssertEqual(
            try replace("foo", with: "x", in: data),
            Data([0xEF, 0xBB, 0xBF]) + Data("é x\r\nx\nx x\r\n".utf8)
        )
    }

    func testReplaceKeepsTextEncoding() throws {
        let latin = try XCTUnwrap("Größe für alle, Größe".data(using: .windowsCP1252))
        XCTAssertEqual(
            try replace("für", with: "ohne", in: latin),
            "Größe ohne alle, Größe".data(using: .windowsCP1252)
        )
        // The Cyrillic text has no form in this file's encoding.
        XCTAssertNil(ProjectTextSearch.replacing(
            matches("alle", in: latin).map(\.range), in: latin, fileURL: url,
            query: "alle", replacement: "все", options: .init()
        ))
    }

    func testReplaceWithRegexGroupsAndLookbehind() throws {
        XCTAssertEqual(
            try replace("(?<=id-)([0-9]+)", with: "<$1>", in: Data("id-12\r\nid-3 4".utf8), options: .init(useRegex: true)),
            Data("id-<12>\r\nid-<3> 4".utf8)
        )
    }

    func testReplaceChecksWholeWordsInTheCurrentText() throws {
        let data = Data("concat cat".utf8)
        let ranges = matches("cat", in: data).map(\.range)
        let result = try XCTUnwrap(ProjectTextSearch.replacing(
            ranges, in: data, fileURL: url, query: "cat", replacement: "$0", options: .init(wholeWord: true)
        ))
        XCTAssertEqual(result.data, Data("concat $0".utf8))
        XCTAssertEqual(result.skippedMatches, 1)
    }

    func testLimitIgnoresEmptyRegexMatches() {
        XCTAssertEqual(matches("a*", in: Data("bbbaab a".utf8), options: .init(useRegex: true), limit: 2).map(\.range.location), [3, 7])
    }

    func testReplaceSkipsTextThatChangedSinceTheSearch() throws {
        let ranges = matches("foo", in: Data("foo foo".utf8)).map(\.range)
        let result = try XCTUnwrap(ProjectTextSearch.replacing(
            ranges, in: Data("bar foo".utf8), fileURL: url, query: "foo", replacement: "x", options: .init()
        ))
        XCTAssertEqual(result.data, Data("bar x".utf8))
        XCTAssertEqual(result.skippedMatches, 1)
    }
}
