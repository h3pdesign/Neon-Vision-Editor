import XCTest
@testable import Neon_Vision_Editor

@MainActor
final class ProjectTreePerformanceTests: XCTestCase {
    func testCancellingCallerStopsDetachedIndexWorkerAndRetainsPreviousSnapshot() async throws {
        let root = FileManager.default.temporaryDirectory.appendingPathComponent("cancel-index-\(UUID())")
        try FileManager.default.createDirectory(at: root, withIntermediateDirectories: true)
        defer { try? FileManager.default.removeItem(at: root) }
        for index in 0..<100 { try Data().write(to: root.appendingPathComponent("\(index).unknown")) }
        let previous = await ProjectFileIndex.buildSnapshot(at: root, supportedOnly: false) { _ in true }
        let started = expectation(description: "index callback entered")
        let gate = DispatchSemaphore(value: 0)
        let visits = NVELock(0)
        let task = Task {
            await ProjectFileIndex.refreshSnapshot(previous, at: root, supportedOnly: true) { _ in
                let count = visits.withLock { $0 += 1; return $0 }
                if count == 1 { started.fulfill(); gate.wait() }
                return true
            }
        }
        await fulfillment(of: [started], timeout: 3)
        task.cancel()
        gate.signal()
        let result = await task.value
        XCTAssertEqual(visits.withLock { $0 }, 1, "Parent cancellation must reach the detached enumerator")
        XCTAssertEqual(result.entries, previous.entries)
    }

    func testTableOfContentsTextSizeScalesEntriesAndKeepsDefault() {
        XCTAssertEqual(SidebarView.defaultFontSize, 13)
        XCTAssertEqual(SidebarView.scaledFontSize(13, baseSize: 13), 13, "The default keeps the original sizes")
        XCTAssertEqual(SidebarView.scaledFontSize(12.5, baseSize: 13), 12.5)
        XCTAssertEqual(SidebarView.scaledFontSize(13, baseSize: 10), 10)
        XCTAssertLessThan(SidebarView.scaledFontSize(12, baseSize: 10), SidebarView.scaledFontSize(13, baseSize: 10),
                          "Smaller sizes keep the heading hierarchy")
        XCTAssertEqual(SidebarView.scaledFontSize(13, baseSize: 2), SidebarView.scaledFontSize(13, baseSize: 9),
                       "Out-of-range preferences clamp to the supported range")
        XCTAssertEqual(SidebarView.scaledFontSize(13, baseSize: 40), SidebarView.scaledFontSize(13, baseSize: 18))
    }

    func testInitialProjectTreeOnlyLoadsRootLevelChildren() throws {
        let root = FileManager.default.temporaryDirectory
            .appendingPathComponent("project-tree-\(UUID().uuidString)", isDirectory: true)
        defer { try? FileManager.default.removeItem(at: root) }

        let nested = root.appendingPathComponent("Sources/Ada", isDirectory: true)
        try FileManager.default.createDirectory(at: nested, withIntermediateDirectories: true)
        try Data("with Ada.Text_IO;\n".utf8)
            .write(to: nested.appendingPathComponent("Huge.adb"))

        let rootNodes = ContentView.projectTreeNodesForTesting(
            at: root,
            supportedOnly: false,
            includeHidden: false,
            ignoredFolderNames: []
        )

        XCTAssertEqual(rootNodes.map(\.url.lastPathComponent), ["Sources"])
        XCTAssertTrue(rootNodes[0].children.isEmpty, "Initial sidebar load must not recurse into descendants")
        XCTAssertFalse(rootNodes[0].childrenLoaded, "An empty child list must remain distinguishable from a loaded empty directory.")

        let sourceNodes = ContentView.projectTreeChildrenForTesting(
            at: root.appendingPathComponent("Sources", isDirectory: true),
            supportedOnly: false,
            includeHidden: false,
            ignoredFolderNames: []
        )

        XCTAssertEqual(sourceNodes.map(\.url.lastPathComponent), ["Ada"])
        XCTAssertTrue(sourceNodes[0].children.isEmpty, "Directory expansion should load one level at a time")

        let refreshed = ContentView.projectTreeNodesReplacingChildren(
            replacingChildrenOf: rootNodes[0].url,
            with: sourceNodes,
            in: rootNodes
        )
        XCTAssertTrue(refreshed[0].childrenLoaded, "Expanding a directory must mark its child list as loaded even when it is empty.")
        XCTAssertEqual(refreshed[0].children.map(\.url.lastPathComponent), ["Ada"])
    }

    func testReadFolderIsFoundWhenTheTreePathIsNotStandardized() throws {
        // On CI the project sits under /private/var, and a standardized URL
        // drops the /private, so the tree's path and the read folder's key differ.
        let folder = URL(fileURLWithPath: "/private/var/tmp", isDirectory: true)
        try XCTSkipUnless(folder.standardizedFileURL.path != folder.path, "This Mac standardizes the path unchanged.")
        let nodes = [ProjectTreeNode(url: folder, isDirectory: true, children: [])]
        let child = ProjectTreeNode(url: folder.appendingPathComponent("a.txt"), isDirectory: false, children: [])

        let refreshed = ContentView.projectTreeNodesReplacingChildren(
            replacingChildrenOf: folder,
            with: [child],
            in: nodes
        )
        XCTAssertTrue(refreshed.first?.childrenLoaded == true)
        XCTAssertEqual(refreshed.first?.children.map(\.url.lastPathComponent), ["a.txt"])
    }

    func testRefreshingSubtreePreservesFileNodesAsFiles() throws {
        let root = FileManager.default.temporaryDirectory
            .appendingPathComponent("project-tree-file-kind-\(UUID().uuidString)", isDirectory: true)
        defer { try? FileManager.default.removeItem(at: root) }

        let sources = root.appendingPathComponent("Sources", isDirectory: true)
        try FileManager.default.createDirectory(at: sources, withIntermediateDirectories: true)
        let sourceFile = sources.appendingPathComponent("TEST.swift")
        try Data("print(\"test\")\n".utf8).write(to: sourceFile)

        let rootNodes = ContentView.projectTreeNodesForTesting(
            at: root,
            supportedOnly: false,
            includeHidden: false,
            ignoredFolderNames: []
        )
        let children = ContentView.projectTreeChildrenForTesting(
            at: sources,
            supportedOnly: false,
            includeHidden: false,
            ignoredFolderNames: []
        )
        let refreshed = ContentView.projectTreeNodesReplacingChildren(
            replacingChildrenOf: sources,
            with: children,
            in: rootNodes
        )

        let refreshedSources = try XCTUnwrap(refreshed.first)
        let refreshedFile = try XCTUnwrap(refreshedSources.children.first)
        XCTAssertTrue(refreshedSources.isDirectory)
        XCTAssertFalse(refreshedFile.isDirectory)
        XCTAssertEqual(refreshedFile.url.lastPathComponent, "TEST.swift")
    }

    func testExpandAllSnapshotLoadsDescendantsInOneTree() throws {
        let root = FileManager.default.temporaryDirectory
            .appendingPathComponent("project-tree-expand-all-\(UUID().uuidString)", isDirectory: true)
        defer { try? FileManager.default.removeItem(at: root) }

        let nested = root.appendingPathComponent("Sources/Ada/Deep", isDirectory: true)
        try FileManager.default.createDirectory(at: nested, withIntermediateDirectories: true)
        try Data("with Ada.Text_IO;\n".utf8)
            .write(to: nested.appendingPathComponent("Main.adb"))

        let snapshot = ContentView.projectTreeNodesRecursivelyForTesting(
            at: root,
            supportedOnly: false,
            includeHidden: false,
            ignoredFolderNames: []
        )

        let sources = try XCTUnwrap(snapshot.first)
        let ada = try XCTUnwrap(sources.children.first)
        let deep = try XCTUnwrap(ada.children.first)
        XCTAssertTrue(sources.childrenLoaded)
        XCTAssertTrue(ada.childrenLoaded)
        XCTAssertTrue(deep.childrenLoaded)
        XCTAssertEqual(deep.children.map(\.url.lastPathComponent), ["Main.adb"])
    }

    func testTOCSidebarBoundsLargeLineCount() {
        let content = String(repeating: "procedure Ada_Line is null;\n", count: 10_000)
        let items = SidebarView.tocItemsForTesting(content: content, language: "ada")

        XCTAssertEqual(items.count, 1)
        XCTAssertNil(items[0].line)
        XCTAssertTrue(items[0].title.contains("TOC disabled"))
    }

    /// The sidebar builds its table of contents off the main actor, so generation must be nonisolated.
    func testTOCGenerationRunsOffMainActor() async {
        let content = "struct Editor {\n    func open() {}\n}\n"
        let items = await Task.detached {
            SidebarView.tocItemsForTesting(content: content, language: "swift")
        }.value

        XCTAssertEqual(items.map(\.line), [1, 2])
        XCTAssertEqual(items.map(\.title), ["struct Editor {", "func open() {}"])
    }

    func testProjectFileIndexSkipsGeneratedBuildDirectoryByDefault() async throws {
        let root = FileManager.default.temporaryDirectory
            .appendingPathComponent("project-index-\(UUID().uuidString)", isDirectory: true)
        defer { try? FileManager.default.removeItem(at: root) }
        let sourceDirectory = root.appendingPathComponent("Sources", isDirectory: true)
        let buildDirectory = root.appendingPathComponent("build/Debug", isDirectory: true)
        try FileManager.default.createDirectory(at: sourceDirectory, withIntermediateDirectories: true)
        try FileManager.default.createDirectory(at: buildDirectory, withIntermediateDirectories: true)
        try Data("print(\"source\")".utf8).write(to: sourceDirectory.appendingPathComponent("App.swift"))
        try Data("generated".utf8).write(to: buildDirectory.appendingPathComponent("Generated.swift"))

        let snapshot = await ProjectFileIndex.buildSnapshot(
            at: root,
            supportedOnly: false,
            isSupportedFile: { _ in true }
        )

        XCTAssertEqual(snapshot.entries.map(\.relativePath), ["Sources/App.swift"])
    }

    func testProjectFileIndexNormalizesTheRootOnceForNativeURLScanning() async throws {
        let root = FileManager.default.temporaryDirectory
            .appendingPathComponent("project-index-normalized-\(UUID().uuidString)", isDirectory: true)
        defer { try? FileManager.default.removeItem(at: root) }
        let sources = root.appendingPathComponent("Sources", isDirectory: true)
        try FileManager.default.createDirectory(at: sources, withIntermediateDirectories: true)
        let source = sources.appendingPathComponent("App.swift")
        try Data("print(\"native URL scan\")".utf8).write(to: source)

        let nonstandardRoot = sources.appendingPathComponent("..", isDirectory: true)
        let snapshot = await ProjectFileIndex.buildSnapshot(
            at: nonstandardRoot,
            supportedOnly: false,
            isSupportedFile: { _ in true }
        )

        let entry = try XCTUnwrap(snapshot.entries.first)
        XCTAssertEqual(snapshot.entries.count, 1)
        XCTAssertEqual(entry.relativePath, "Sources/App.swift")
        XCTAssertEqual(entry.standardizedPath, source.standardizedFileURL.path)
    }

    func testReadingSeveralFoldersReplacesTheirChildrenInOnePass() {
        func folder(_ path: String, _ children: [ProjectTreeNode] = [], loaded: Bool = false) -> ProjectTreeNode {
            ProjectTreeNode(url: URL(fileURLWithPath: path, isDirectory: true), isDirectory: true,
                            children: children, childrenLoaded: loaded)
        }
        func file(_ path: String) -> ProjectTreeNode {
            ProjectTreeNode(url: URL(fileURLWithPath: path), isDirectory: false, children: [])
        }
        let tree = [
            folder("/v/A", [folder("/v/A/Inner")], loaded: true),
            folder("/v/B"),
            folder("/v/Untouched", [file("/v/Untouched/x.md")], loaded: true)
        ]
        let refreshed = ContentView.projectTreeNodesReplacingChildren(
            [
                "/v/A/Inner": [file("/v/A/Inner/deep.md")],
                "/v/B": [folder("/v/B/Sub")],
                "/v/B/Sub": [file("/v/B/Sub/nested.md")]
            ],
            in: tree
        )
        XCTAssertEqual(refreshed[0].children[0].children.map(\.url.lastPathComponent), ["deep.md"])
        XCTAssertTrue(refreshed[0].children[0].childrenLoaded)
        XCTAssertTrue(refreshed[1].childrenLoaded)
        XCTAssertEqual(refreshed[1].children.map(\.url.lastPathComponent), ["Sub"])
        XCTAssertTrue(refreshed[1].children[0].childrenLoaded, "A subfolder read in the same batch as its parent goes in too.")
        XCTAssertEqual(refreshed[1].children[0].children.map(\.url.lastPathComponent), ["nested.md"])
        XCTAssertEqual(refreshed[2].children.map(\.id), tree[2].children.map(\.id))
    }

    func testOnlyVisibleOpenFoldersAreReadNext() {
        func folder(_ path: String, _ children: [ProjectTreeNode] = [], loaded: Bool = false) -> ProjectTreeNode {
            ProjectTreeNode(url: URL(fileURLWithPath: path, isDirectory: true), isDirectory: true,
                            children: children, childrenLoaded: loaded)
        }
        let tree = [
            folder("/v/Open", [folder("/v/Open/Unread"), folder("/v/Open/Closed")], loaded: true),
            folder("/v/Collapsed", [folder("/v/Collapsed/RememberedOpen")], loaded: true)
        ]
        let expanded: Set<String> = ["/v/Open", "/v/Open/Unread", "/v/Collapsed/RememberedOpen"]
        let next = ProjectStructureSidebarView.visibleUnloadedExpandedDirectories(in: tree, expanded: expanded)
        XCTAssertEqual(next.map(\.id), ["/v/Open/Unread"],
                       "A folder left open inside a closed folder waits until its parent opens.")
    }
}
