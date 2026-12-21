import XCTest
@testable import Neon_Vision_Editor

final class FileHistoryStoreTests: XCTestCase {
    private var root: URL!
    private var store: FileHistoryStore!
    private let file = URL(fileURLWithPath: "/tmp/NVE History/notes.md")

    override func setUpWithError() throws {
        root = FileManager.default.temporaryDirectory.appendingPathComponent("NVE-History-\(UUID().uuidString)")
        store = FileHistoryStore(rootURL: root)
    }

    override func tearDownWithError() throws {
        try? FileManager.default.removeItem(at: root)
    }

    func testRecordsVersionsNewestFirstAndSkipsUnchangedSaves() throws {
        let start = Date(timeIntervalSince1970: 1_800_000_000)
        XCTAssertNotNil(try store.record("one", for: file, at: start))
        XCTAssertNil(try store.record("one", for: file, at: start.addingTimeInterval(5)), "An unchanged save adds nothing")
        XCTAssertNotNil(try store.record("two", for: file, at: start.addingTimeInterval(10)))

        let snapshots = store.snapshots(for: file)
        XCTAssertEqual(snapshots.count, 2)
        XCTAssertEqual(try store.content(of: snapshots[0]), "two")
        XCTAssertEqual(try store.content(of: snapshots[1]), "one")
        XCTAssertEqual(snapshots[0].date.timeIntervalSince1970, start.addingTimeInterval(10).timeIntervalSince1970, accuracy: 0.001)
    }

    func testKeepsOnlyTheNewestVersions() throws {
        let start = Date(timeIntervalSince1970: 1_800_000_000)
        for index in 0..<(FileHistoryStore.maximumSnapshots + 5) {
            try store.record("version \(index)", for: file, at: start.addingTimeInterval(Double(index)))
        }
        let snapshots = store.snapshots(for: file)
        XCTAssertEqual(snapshots.count, FileHistoryStore.maximumSnapshots)
        XCTAssertEqual(try store.content(of: snapshots[0]), "version \(FileHistoryStore.maximumSnapshots + 4)")
    }

    func testSameSecondSavesGetDistinctSnapshotsAndFilesAreSeparate() throws {
        let now = Date(timeIntervalSince1970: 1_800_000_000.5)
        try store.record("a", for: file, at: now)
        try store.record("b", for: file, at: now)
        XCTAssertEqual(store.snapshots(for: file).count, 2)
        XCTAssertTrue(store.snapshots(for: URL(fileURLWithPath: "/tmp/other.md")).isEmpty)

        try store.removeHistory(for: file)
        XCTAssertTrue(store.snapshots(for: file).isEmpty)
    }

    func testSkipsFilesOverTheSizeLimit() throws {
        let large = String(repeating: "x", count: FileHistoryStore.maximumBytes + 1)
        XCTAssertNil(try store.record(large, for: file))
        XCTAssertTrue(store.snapshots(for: file).isEmpty)
    }
}
