import XCTest
@testable import Neon_Vision_Editor

#if os(macOS)
final class GitServiceTests: XCTestCase {
    private var repositoryURL: URL!

    override func setUpWithError() throws {
        repositoryURL = FileManager.default.temporaryDirectory
            .appendingPathComponent(UUID().uuidString, isDirectory: true)
        try FileManager.default.createDirectory(at: repositoryURL, withIntermediateDirectories: true)
        try runGit(["init"])
        try runGit(["config", "user.name", "Neon Vision Editor Tests"])
        try runGit(["config", "user.email", "tests@example.invalid"])
    }

    override func tearDownWithError() throws {
        if let repositoryURL {
            try? FileManager.default.removeItem(at: repositoryURL)
        }
        repositoryURL = nil
    }

    func testCommitDiffUsesAlreadyLoadedDetail() async throws {
        let document = repositoryURL.appendingPathComponent("notes.md")
        try "first\n".write(to: document, atomically: true, encoding: .utf8)
        try runGit(["add", "notes.md"])
        try runGit(["commit", "-m", "Initial notes"])
        try "second\n".write(to: document, atomically: true, encoding: .utf8)
        try runGit(["commit", "-am", "Update notes"])

        let service = try XCTUnwrap(GitService(projectURL: repositoryURL))
        let history = await service.historyGraph(count: 1)
        let hash = try await MainActor.run { try XCTUnwrap(history.first?.hash) }
        let detail = try await service.commitDetail(hash: hash)
        let diff = try await service.commitDiff(detail: detail)
        let result = await MainActor.run {
            (title: diff.title, leftContent: diff.leftContent, rightContent: diff.rightContent, shortHash: detail.shortHash)
        }

        XCTAssertEqual(result.title, "Commit \(result.shortHash)")
        XCTAssertTrue(result.leftContent.contains("first"))
        XCTAssertTrue(result.rightContent.contains("second"))
    }

    func testStageAndDiffTreatLeadingDashAsFilePath() async throws {
        let filename = "--neon-vision-editor-path.md"
        let document = repositoryURL.appendingPathComponent(filename)
        try "first\n".write(to: document, atomically: true, encoding: .utf8)

        let service = try XCTUnwrap(GitService(projectURL: repositoryURL))
        try await service.stage(filename)
        let stagedDiff = try await service.diff(file: filename, staged: true)
        XCTAssertTrue(stagedDiff.contains("first"))

        try "second\n".write(to: document, atomically: true, encoding: .utf8)
        let unstagedDiff = try await service.diff(file: filename, staged: false)
        XCTAssertTrue(unstagedDiff.contains("second"))
    }

    func testStatusAndFileDiffFollowRenamesAndStaging() async throws {
        let original = repositoryURL.appendingPathComponent("Übersicht.md")
        let renamed = repositoryURL.appendingPathComponent("café.md")
        let lines = (1...20).map { "line \($0)\n" }.joined()
        try lines.write(to: original, atomically: true, encoding: .utf8)
        try runGit(["add", "."])
        try runGit(["commit", "-m", "Initial"])
        try runGit(["mv", "Übersicht.md", "café.md"])
        try (lines + "working\n").write(to: renamed, atomically: true, encoding: .utf8)

        let service = try XCTUnwrap(GitService(projectURL: repositoryURL))
        let entries = await service.status()
        let (staged, unstaged) = try await MainActor.run {
            (try XCTUnwrap(entries.first { $0.staged }), try XCTUnwrap(entries.first { !$0.staged }))
        }
        let stagedDiff = await service.fileDiff(for: staged)
        let unstagedDiff = await service.fileDiff(for: unstaged)

        await MainActor.run {
            XCTAssertEqual(staged.path.precomposedStringWithCanonicalMapping, "café.md")
            XCTAssertEqual(staged.previousPath?.precomposedStringWithCanonicalMapping, "Übersicht.md")
            XCTAssertEqual(unstaged.path.precomposedStringWithCanonicalMapping, "café.md")
        }
        XCTAssertEqual(stagedDiff.left, lines)
        XCTAssertEqual(stagedDiff.right, lines)
        XCTAssertEqual(unstagedDiff.left, lines)
        XCTAssertEqual(unstagedDiff.right, lines + "working\n")
    }

    private func runGit(_ arguments: [String]) throws {
        let process = Process()
        let errorPipe = Pipe()
        process.executableURL = URL(fileURLWithPath: "/Library/Developer/CommandLineTools/usr/bin/git")
        process.arguments = arguments
        process.currentDirectoryURL = repositoryURL
        process.standardError = errorPipe
        try process.run()
        process.waitUntilExit()
        let error = String(data: errorPipe.fileHandleForReading.readDataToEndOfFile(), encoding: .utf8) ?? ""
        XCTAssertEqual(process.terminationStatus, 0, "git \(arguments.joined(separator: " ")) failed: \(error)")
    }
}
#endif
