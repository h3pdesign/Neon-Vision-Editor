import XCTest
@testable import Neon_Vision_Editor

#if os(macOS)
@MainActor
final class EditorPathBarTests: XCTestCase {
    func testFoldersRunFromProjectRootToFileParent() {
        let root = URL(fileURLWithPath: "/tmp/Project", isDirectory: true)
        let file = URL(fileURLWithPath: "/tmp/Project/Sources/App/main.swift")
        let folders = EditorPathBarModel.folders(for: file, projectRoot: root)
        XCTAssertEqual(folders.map(\.name), ["Project", "Sources", "App"])
        XCTAssertEqual(folders.last?.url.standardizedFileURL.path, "/tmp/Project/Sources/App")
    }

    func testFileOutsideProjectShowsOnlyItsFolder() {
        let root = URL(fileURLWithPath: "/tmp/Project", isDirectory: true)
        let file = URL(fileURLWithPath: "/tmp/ProjectNotes/todo.md")
        XCTAssertEqual(EditorPathBarModel.folders(for: file, projectRoot: root).map(\.name), ["ProjectNotes"])
        XCTAssertEqual(EditorPathBarModel.folders(for: file, projectRoot: nil).map(\.name), ["ProjectNotes"])
    }

    func testSymbolAtCaretIsTheLastOneAbove() {
        let symbols = DocumentSymbolNavigator.symbols(
            content: "struct A {\n  func one() {\n  }\n  func two() {\n  }\n}\n",
            language: "swift"
        )
        XCTAssertEqual(EditorPathBarModel.symbol(atLine: 1, in: symbols).map(EditorPathBarModel.displayTitle(for:)), "struct A")
        XCTAssertEqual(EditorPathBarModel.symbol(atLine: 3, in: symbols).map(EditorPathBarModel.displayTitle(for:)), "func one()")
        XCTAssertEqual(EditorPathBarModel.symbol(atLine: 6, in: symbols).map(EditorPathBarModel.displayTitle(for:)), "func two()")
    }

    func testSwiftSymbolsIncludeDeclarationsWithModifiers() {
        let symbols = DocumentSymbolNavigator.symbols(
            content: "@MainActor\nfinal class A {\n  private(set) static func load() async throws -> Int {\n  }\n  public init(x: Int) {}\n}\nextension A {}\n",
            language: "swift"
        )
        XCTAssertEqual(symbols.map(EditorPathBarModel.displayTitle(for:)), ["class A", "func load()", "init(x: Int) {}", "extension A {}"])
    }

    func testFolderContentsListFoldersFirstAndSkipHiddenFiles() throws {
        let folder = FileManager.default.temporaryDirectory.appendingPathComponent("NVE-PathBar-\(UUID().uuidString)")
        try FileManager.default.createDirectory(at: folder.appendingPathComponent("zeta"), withIntermediateDirectories: true)
        try "".write(to: folder.appendingPathComponent("b.txt"), atomically: true, encoding: .utf8)
        try "".write(to: folder.appendingPathComponent("a.txt"), atomically: true, encoding: .utf8)
        try "".write(to: folder.appendingPathComponent(".hidden"), atomically: true, encoding: .utf8)
        defer { try? FileManager.default.removeItem(at: folder) }
        let names = EditorPathBarModel.contents(of: folder).map { $0.url.lastPathComponent }
        XCTAssertEqual(names, ["zeta", "a.txt", "b.txt"])
    }
}
#endif
