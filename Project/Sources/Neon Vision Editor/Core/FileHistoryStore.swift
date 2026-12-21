import CryptoKit
import Foundation

/// Keeps a copy of a local file each time it is saved, so earlier versions can
/// be compared and restored (Tools > Browse File History…).
///
/// Copies live in Application Support/File History/<hash of the path>/, one
/// UTF-8 file per save, named by save time. Only text up to `maximumBytes`
/// is kept, an unchanged save adds nothing, and each file keeps its newest
/// `maximumSnapshots` versions.
nonisolated struct FileHistoryStore: Sendable {
    nonisolated static let enabledDefaultsKey = "SettingsKeepFileHistory"
    nonisolated static let maximumSnapshots = 50
    nonisolated static let maximumBytes = 4 * 1024 * 1024

    nonisolated struct Snapshot: Identifiable, Hashable, Sendable {
        let url: URL
        let date: Date
        let byteCount: Int
        var id: URL { url }
    }

    let rootURL: URL

    nonisolated init(rootURL: URL) {
        self.rootURL = rootURL
    }

    nonisolated static var standard: FileHistoryStore {
        let base = FileManager.default.urls(for: .applicationSupportDirectory, in: .userDomainMask).first
            ?? FileManager.default.temporaryDirectory
        let bundle = Bundle.main.bundleIdentifier ?? "Neon Vision Editor"
        return FileHistoryStore(rootURL: base.appendingPathComponent(bundle, isDirectory: true)
            .appendingPathComponent("File History", isDirectory: true))
    }

    /// History is on unless turned off, and never while unit tests save
    /// temporary files.
    nonisolated static var isEnabled: Bool {
        guard ProcessInfo.processInfo.environment["XCTestConfigurationFilePath"] == nil else { return false }
        return UserDefaults.standard.object(forKey: enabledDefaultsKey) as? Bool ?? true
    }

    nonisolated func folder(for fileURL: URL) -> URL {
        let path = fileURL.standardizedFileURL.resolvingSymlinksInPath().path
        let digest = SHA256.hash(data: Data(path.utf8))
        let name = digest.prefix(16).map { String(format: "%02x", $0) }.joined()
        return rootURL.appendingPathComponent(name, isDirectory: true)
    }

    /// Records `content` as the newest version of `fileURL`. Returns the new
    /// snapshot, or nil when nothing was stored.
    @discardableResult
    nonisolated func record(_ content: String, for fileURL: URL, at date: Date = Date()) throws -> Snapshot? {
        let data = Data(content.utf8)
        guard data.count <= Self.maximumBytes else { return nil }
        let folder = folder(for: fileURL)
        let manager = FileManager.default
        try manager.createDirectory(at: folder, withIntermediateDirectories: true)
        let existing = snapshots(for: fileURL)
        if let newest = existing.first, (try? Data(contentsOf: newest.url)) == data { return nil }

        // Remember which file the folder belongs to, for people looking on disk.
        let sourceNote = folder.appendingPathComponent("source.txt")
        if !manager.fileExists(atPath: sourceNote.path) {
            try? Data(fileURL.standardizedFileURL.path.utf8).write(to: sourceNote, options: .atomic)
        }

        var stamp = Self.fileName(for: date)
        var url = folder.appendingPathComponent(stamp)
        var suffix = 1
        while manager.fileExists(atPath: url.path) {
            stamp = Self.fileName(for: date, suffix: suffix)
            url = folder.appendingPathComponent(stamp)
            suffix += 1
        }
        try data.write(to: url, options: .atomic)

        for old in existing.dropFirst(Self.maximumSnapshots - 1) {
            try? manager.removeItem(at: old.url)
        }
        return Snapshot(url: url, date: date, byteCount: data.count)
    }

    /// Saved versions of `fileURL`, newest first.
    nonisolated func snapshots(for fileURL: URL) -> [Snapshot] {
        let folder = folder(for: fileURL)
        guard let urls = try? FileManager.default.contentsOfDirectory(
            at: folder, includingPropertiesForKeys: [.fileSizeKey], options: [.skipsHiddenFiles]
        ) else { return [] }
        return urls.compactMap { url -> Snapshot? in
            guard url.pathExtension == "txt", let date = Self.date(fromFileName: url.lastPathComponent) else { return nil }
            let size = (try? url.resourceValues(forKeys: [.fileSizeKey]).fileSize) ?? 0
            return Snapshot(url: url, date: date, byteCount: size)
        }
        .sorted { $0.date > $1.date }
    }

    nonisolated func content(of snapshot: Snapshot) throws -> String {
        try String(contentsOf: snapshot.url, encoding: .utf8)
    }

    nonisolated func removeHistory(for fileURL: URL) throws {
        let folder = folder(for: fileURL)
        if FileManager.default.fileExists(atPath: folder.path) {
            try FileManager.default.removeItem(at: folder)
        }
    }

    // Names sort by time: 20261221-220512-345.txt (UTC).
    nonisolated private static func fileName(for date: Date, suffix: Int = 0) -> String {
        let milliseconds = Int64((date.timeIntervalSince1970 * 1000).rounded(.down))
        let base = formatter.string(from: date) + String(format: "-%03lld", milliseconds % 1000)
        return suffix == 0 ? base + ".txt" : base + "-\(suffix).txt"
    }

    nonisolated private static func date(fromFileName name: String) -> Date? {
        let stem = name.replacingOccurrences(of: ".txt", with: "")
        let parts = stem.split(separator: "-")
        guard parts.count >= 3, let base = formatter.date(from: "\(parts[0])-\(parts[1])"),
              let milliseconds = Double(parts[2]) else { return nil }
        return base.addingTimeInterval(milliseconds / 1000)
    }

    nonisolated private static var formatter: DateFormatter {
        let formatter = DateFormatter()
        formatter.locale = Locale(identifier: "en_US_POSIX")
        formatter.timeZone = TimeZone(identifier: "UTC")
        formatter.dateFormat = "yyyyMMdd-HHmmss"
        return formatter
    }
}
