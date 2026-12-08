import XCTest
@testable import Neon_Vision_Editor

@MainActor
final class ProjectSidebarExpansionStoreTests: XCTestCase {
    func testDecodesExpansionPerProjectRoot() {
        let stored = ProjectSidebarExpansionStore.decode(#"{"/p/a":["/p/a/src","/p/a/src/ui"],"/p/b":[]}"#)
        XCTAssertEqual(stored["/p/a"], ["/p/a/src", "/p/a/src/ui"])
        XCTAssertEqual(stored["/p/b"], [])
    }

    func testEmptyOrMalformedValueDecodesToNoExpansion() {
        XCTAssertTrue(ProjectSidebarExpansionStore.decode("").isEmpty)
        XCTAssertTrue(ProjectSidebarExpansionStore.decode("not json").isEmpty)
        XCTAssertTrue(ProjectSidebarExpansionStore.decode(#"{"/p":"x"}"#).isEmpty)
    }

    func testRevealFollowsOnlyTheActiveFilePathThroughLazyFolders() {
        let root = URL(fileURLWithPath: "/p")
        let source = root.appendingPathComponent("src")
        let nested = source.appendingPathComponent("ui")
        let file = nested.appendingPathComponent("editor.swift")
        let sibling = ProjectTreeNode(url: root.appendingPathComponent("docs"), isDirectory: true, children: [])
        var sourceNode = ProjectTreeNode(url: source, isDirectory: true, children: [])

        func target() -> ProjectTreeNode.RevealTarget? {
            ProjectTreeNode.revealTarget(for: file, in: root, nodes: [sibling, sourceNode])
        }

        XCTAssertEqual(target()?.directoryIDs, [source.path])
        XCTAssertEqual(target()?.unloadedDirectory?.id, source.path)
        XCTAssertNil(target()?.fileID)

        sourceNode.childrenLoaded = true
        sourceNode.children = [ProjectTreeNode(url: nested, isDirectory: true, children: [])]
        XCTAssertEqual(target()?.directoryIDs, [source.path, nested.path])
        XCTAssertEqual(target()?.unloadedDirectory?.id, nested.path)

        sourceNode.children[0].childrenLoaded = true
        XCTAssertNil(target(), "A loaded but empty folder must not be loaded again")

        sourceNode.children[0].children = [ProjectTreeNode(url: file, isDirectory: false, children: [])]
        XCTAssertEqual(target()?.directoryIDs, [source.path, nested.path])
        XCTAssertEqual(target()?.fileID, file.path)
        XCTAssertNil(target()?.unloadedDirectory)

        let nodes = [sibling, sourceNode]
        XCTAssertEqual(
            ProjectTreeNode.visibleRows(in: nodes, expanded: [source.path]).map(\.id),
            [sibling.id, source.path, nested.path]
        )
        let revealedRows = ProjectTreeNode.visibleRows(in: nodes, expanded: [source.path, nested.path])
        XCTAssertEqual(revealedRows.map(\.id), [sibling.id, source.path, nested.path, file.path])
        XCTAssertEqual(revealedRows.map(\.level), [0, 0, 1, 2])
    }

    func testRevealHandlesRootFilesAndDoesNotOpenFoldersForUnrelatedFiles() {
        let root = URL(fileURLWithPath: "/p")
        let file = root.appendingPathComponent("README.md")
        let folder = root.appendingPathComponent("src")
        let nodes = [
            ProjectTreeNode(url: file, isDirectory: false, children: []),
            ProjectTreeNode(url: folder, isDirectory: true, children: [], childrenLoaded: true)
        ]
        XCTAssertEqual(ProjectTreeNode.revealTarget(for: file, in: root, nodes: nodes)?.fileID, file.path)
        XCTAssertEqual(ProjectTreeNode.revealTarget(for: folder, in: root, nodes: nodes)?.directoryIDs, [folder.path])
        XCTAssertNil(ProjectTreeNode.revealTarget(for: nil, in: root, nodes: nodes))
        XCTAssertNil(ProjectTreeNode.revealTarget(for: file, in: nil, nodes: nodes))
        XCTAssertNil(ProjectTreeNode.revealTarget(for: root, in: root, nodes: nodes))
        XCTAssertNil(ProjectTreeNode.revealTarget(for: URL(fileURLWithPath: "/project/README.md"), in: root, nodes: nodes))
    }

    func testActiveFileRemainsVisibleWhenSidebarFilterWouldHideIt() {
        let root = URL(fileURLWithPath: "/p")
        let source = root.appendingPathComponent("src", isDirectory: true)
        let activeFile = source.appendingPathComponent("active.swift")
        let revealFile = source.appendingPathComponent("reveal.txt")
        let matchingFile = source.appendingPathComponent("notes.md")
        let filteredFile = source.appendingPathComponent("other.txt")
        let nodes = [
            ProjectTreeNode(
                url: source,
                isDirectory: true,
                children: [
                    ProjectTreeNode(url: activeFile, isDirectory: false, children: []),
                    ProjectTreeNode(url: revealFile, isDirectory: false, children: []),
                    ProjectTreeNode(url: matchingFile, isDirectory: false, children: []),
                    ProjectTreeNode(url: filteredFile, isDirectory: false, children: [])
                ],
                childrenLoaded: true
            )
        ]

        let filtered = ProjectTreeNode.filtered(in: nodes, keepingFilesAt: [activeFile.path, revealFile.path]) {
            $0.url.pathExtension == "md"
        }

        XCTAssertEqual(
            ProjectTreeNode.visibleRows(in: filtered, expanded: [source.path]).map(\.id),
            [source.path, activeFile.path, revealFile.path, matchingFile.path]
        )
    }

    func testFilterRetainsCaseAliasForSameFileOnCaseInsensitiveVolume() throws {
        let directory = FileManager.default.temporaryDirectory.appendingPathComponent(UUID().uuidString)
        try FileManager.default.createDirectory(at: directory, withIntermediateDirectories: true)
        defer { try? FileManager.default.removeItem(at: directory) }

        let actualFile = directory.appendingPathComponent("Active.swift")
        try Data().write(to: actualFile)
        let aliasURL = directory.appendingPathComponent("active.swift")
        let volumeValues = try actualFile.resourceValues(forKeys: [.volumeSupportsCaseSensitiveNamesKey])
        guard let isCaseSensitive = volumeValues.volumeSupportsCaseSensitiveNames else {
            throw XCTSkip("The temporary volume does not report case-sensitivity support")
        }
        let nodes = [ProjectTreeNode(
            url: actualFile,
            isDirectory: false,
            children: [],
            volumeSupportsCaseSensitiveNames: isCaseSensitive
        )]

        let filtered = ProjectTreeNode.filtered(in: nodes, keepingFilesAt: [aliasURL.path]) { _ in false }

        XCTAssertEqual(filtered.map(\.url), isCaseSensitive ? [] : [actualFile])
    }

    func testFilterRetainsRevealedDirectoryWhenAllChildrenAreFiltered() {
        let directory = URL(fileURLWithPath: "/p/empty")
        let nodes = [ProjectTreeNode(url: directory, isDirectory: true, children: [], childrenLoaded: true)]

        let filtered = ProjectTreeNode.filtered(in: nodes, keepingFilesAt: [directory.path]) { _ in false }

        XCTAssertEqual(filtered.map(\.url), [directory])
    }

    func testRevealMatchesCaseAliasOnCaseInsensitiveVolume() {
        let root = URL(fileURLWithPath: "/p")
        let file = root.appendingPathComponent("Active.swift")
        let nodes = [ProjectTreeNode(
            url: file,
            isDirectory: false,
            children: [],
            volumeSupportsCaseSensitiveNames: false
        )]

        XCTAssertEqual(
            ProjectTreeNode.revealTarget(for: root.appendingPathComponent("active.swift"), in: root, nodes: nodes)?.fileID,
            file.path
        )
        XCTAssertTrue(ProjectTreeNode.pathsMatch(file, root.appendingPathComponent("active.swift"), caseSensitiveVolume: false))
    }

    func testFilterConservativelyRetainsCaseAliasWhenVolumeBehaviorIsUnknown() {
        let file = URL(fileURLWithPath: "/p/Active.swift")
        let nodes = [ProjectTreeNode(url: file, isDirectory: false, children: [])]

        let filtered = ProjectTreeNode.filtered(in: nodes, keepingFilesAt: [URL(fileURLWithPath: "/p/active.swift").path]) { _ in false }

        XCTAssertEqual(filtered.map(\.url), [file])
    }

#if os(macOS)
    /// Native Mac tabs are separate windows; a file opened from the sidebar
    /// lands in a new tab, which must read the same expansion state.
    func testMacUsesAppWideStorageKey() {
        XCTAssertEqual(ProjectSidebarExpansionStore.sharedStorageKey, "ProjectSidebarExpandedDirectories.shared.v1")
    }
#endif
}
