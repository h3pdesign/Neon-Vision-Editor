import SwiftUI
import Foundation
import Combine
import Observation
import ImageIO
import PDFKit
import UniformTypeIdentifiers

#if os(macOS)
import AppKit
#elseif canImport(UIKit)
import UIKit
#endif

enum MarkdownProjectPreviewMode: String, CaseIterable, Identifiable {
    case grid
    case stack

    var id: String { rawValue }
    /// Stacked cards are one column, so they need less room than the grid.
    var defaultPaneWidth: Double { self == .stack ? 420 : 500 }
    var minimumPaneWidth: Double { self == .stack ? 400 : 480 }
    var title: String {
        self == .grid
            ? NSLocalizedString("Grid", comment: "Markdown project preview layout")
            : NSLocalizedString("Stack", comment: "Markdown project preview layout")
    }
}

enum MarkdownProjectPreviewContentFilter: String, CaseIterable, Identifiable {
    case markdown
    case pdf
    case both

    var id: String { rawValue }

    var title: String {
        switch self {
        case .markdown: return NSLocalizedString("Markdown", comment: "Project preview content filter")
        case .pdf: return "PDF"
        case .both: return NSLocalizedString("Markdown + PDF", comment: "Project preview content filter")
        }
    }

    var includesMarkdown: Bool { self == .markdown || self == .both }
    var includesPDF: Bool { self == .pdf || self == .both }
}

enum MarkdownProjectPreviewFileKind: String, Sendable, Hashable {
    case markdown
    case pdf
}

enum MarkdownProjectPreviewSortOrder: String, CaseIterable, Identifiable, Sendable {
    case name
    case lastEdited

    var id: String { rawValue }

    var title: String {
        switch self {
        case .name: return NSLocalizedString("Name", comment: "Project preview sort order")
        case .lastEdited: return NSLocalizedString("Last Edited", comment: "Project preview sort order")
        }
    }
}

enum MarkdownProjectPreviewPlacement: String, CaseIterable, Identifiable {
    /// Left of the editor, so cards and the Markdown preview frame the text.
    case editorLeading
    case leading
    case trailing

    /// Used until the person picks a Cards position; a stored choice is kept.
    static let defaultPlacement: Self = .editorLeading

    /// The stored setting, or the default when none (or an unknown value) is stored.
    static func resolved(_ rawValue: String) -> Self {
        Self(rawValue: rawValue) ?? defaultPlacement
    }

    var id: String { rawValue }
    var title: String {
        switch self {
        case .editorLeading: return NSLocalizedString("Left of Editor", comment: "Project preview position")
        case .leading: return NSLocalizedString("Left of Markdown Preview", comment: "Project preview position")
        case .trailing: return NSLocalizedString("Right of Markdown Preview", comment: "Project preview position")
        }
    }
}

struct MarkdownProjectPreviewCardData: Identifiable, Sendable, Hashable {
    let id: String
    let url: URL
    let relativePath: String
    let title: String?
    let excerpt: String
    let fileSize: Int64?
    let modificationDate: Date?
    let headingCount: Int
    let pageCount: Int?
    let imageData: Data?
    let isLargeFile: Bool
    let fileKind: MarkdownProjectPreviewFileKind

    nonisolated var displayTitle: String { title?.isEmpty == false ? title! : url.deletingPathExtension().lastPathComponent }
    var sizeLabel: String {
        guard let fileSize else { return NSLocalizedString("Size unavailable", comment: "Project card file size") }
        return ByteCountFormatter.string(fromByteCount: fileSize, countStyle: .file)
    }

    var metricLabel: String {
        if let pageCount, fileKind == .pdf {
            let format = pageCount == 1
                ? NSLocalizedString("%lld page", comment: "PDF page count")
                : NSLocalizedString("%lld pages", comment: "PDF page count")
            return String.localizedStringWithFormat(format, Int64(pageCount))
        }
        if fileKind == .pdf { return "PDF" }
        let format = headingCount == 1
            ? NSLocalizedString("%lld heading", comment: "Markdown heading count")
            : NSLocalizedString("%lld headings", comment: "Markdown heading count")
        return String.localizedStringWithFormat(format, Int64(headingCount))
    }

    var typeLabel: String { fileKind == .pdf ? "PDF" : "MD" }

    /// Standardized paths of the files open in editor tabs, for marking their cards.
    static func openTabPaths(from fileURLs: [URL?]) -> Set<String> {
        Set(fileURLs.compactMap { $0?.standardizedFileURL.path })
    }

    func isOpen(inTabPaths openTabPaths: Set<String>) -> Bool {
        openTabPaths.contains(url.standardizedFileURL.path)
    }

    func withoutArtwork() -> Self {
        Self(id: id, url: url, relativePath: relativePath, title: title, excerpt: excerpt,
             fileSize: fileSize, modificationDate: modificationDate, headingCount: headingCount,
             pageCount: pageCount, imageData: nil, isLargeFile: isLargeFile, fileKind: fileKind)
    }
}

/// Cards of one folder, in display order. `id` is the folder's path relative to
/// the project root; the project root itself is "".
struct MarkdownProjectPreviewFolderSection: Identifiable, Hashable, Sendable {
    let id: String
    let range: Range<Int>

    var isProjectRoot: Bool { id.isEmpty }

    /// The project root and its direct subfolders; deeper folders are nested.
    var isMainFolder: Bool { !id.contains("/") }

    /// The folder part of a card's relative path: "" for files in the project root.
    nonisolated static func folderPath(forRelativePath relativePath: String) -> String {
        guard let slash = relativePath.lastIndex(of: "/") else { return "" }
        return String(relativePath[..<slash])
    }

    /// Project root first, then subfolders by path, so a folder's subfolders follow it.
    nonisolated static func folderPrecedes(_ lhs: String, _ rhs: String) -> Bool {
        if lhs.isEmpty != rhs.isEmpty { return lhs.isEmpty }
        return lhs.localizedStandardCompare(rhs) == .orderedAscending
    }

    /// Sections over cards that are already sorted by folder, in one pass.
    nonisolated static func sections(for cards: [MarkdownProjectPreviewCardData]) -> [Self] {
        var sections: [Self] = []
        var start = 0
        var currentFolder: String?
        for (index, card) in cards.enumerated() {
            let folder = folderPath(forRelativePath: card.relativePath)
            if folder != currentFolder {
                if let currentFolder { sections.append(Self(id: currentFolder, range: start..<index)) }
                currentFolder = folder
                start = index
            }
        }
        if let currentFolder { sections.append(Self(id: currentFolder, range: start..<cards.count)) }
        return sections
    }
}

/// Project browsing belongs to the window group, not to a selected document.
@Observable @MainActor
final class MarkdownProjectPreviewSession {
    let model = MarkdownProjectPreviewModel()
    var isPresented = false
    /// The width the person dragged the cards to. Until then each layout
    /// uses its own default width.
    var width: Double = 500 { didSet { isWidthCustomized = true } }
    private(set) var isWidthCustomized = false
#if os(macOS)
    @ObservationIgnored let nativePane = MacProjectCardsPane()
#endif
    private(set) var projectRoot: URL?
    var indexedFileCount = 0
    var isIndexReady = false
    @ObservationIgnored var lastRefreshSignature: String?
#if os(macOS)
    /// The project browser state the group's tabs last finished building. A
    /// new native tab is a new window with its own sidebar; it starts from this
    /// instead of rescanning the folder, so its sidebars and cards appear at
    /// once and no second tree, index and Git scan competes with the editor.
    @ObservationIgnored private(set) var workspace: ProjectWorkspaceSnapshot?
    /// Increases with every recorded change, so a tab can tell whether the
    /// group's state is newer than its own.
    @ObservationIgnored private(set) var workspaceRevision = 0
    /// One Git model per tab group: each tab shows the same repository.
    @ObservationIgnored let gitViewModel = GitViewModel()

    func workspace(for root: URL, optionsKey: String) -> ProjectWorkspaceSnapshot? {
        guard let workspace, workspace.root == root.standardizedFileURL,
              workspace.optionsKey == optionsKey else { return nil }
        return workspace
    }

    /// Records what one tab finished building, for the tabs opened after it.
    func updateWorkspace(root: URL, optionsKey: String,
                         _ update: (inout ProjectWorkspaceSnapshot) -> Void) {
        let root = root.standardizedFileURL
        guard root == projectRoot?.standardizedFileURL else { return }
        var snapshot = workspace(for: root, optionsKey: optionsKey)
            ?? ProjectWorkspaceSnapshot(root: root, optionsKey: optionsKey)
        update(&snapshot)
        workspace = snapshot
        workspaceRevision &+= 1
    }
#endif

    func setProjectRoot(_ root: URL?) {
        guard projectRoot?.standardizedFileURL != root?.standardizedFileURL else { return }
        projectRoot = root
        lastRefreshSignature = nil
        indexedFileCount = 0
        isIndexReady = false
#if os(macOS)
        workspace = nil
#endif
        model.cancel()
        if root == nil { isPresented = false }
    }
}

#if os(macOS)
/// A finished project tree and file index, shared by the tabs of one group.
struct ProjectWorkspaceSnapshot {
    let root: URL
    /// Settings the tree and index were built with; a change rebuilds.
    let optionsKey: String
    var treeNodes: [ProjectTreeNode]?
    var quickSwitcherFileURLs: [URL]?
    var fileIndex: ProjectFileIndex.Snapshot?
}
#endif

@MainActor
final class MarkdownProjectPreviewModel: ObservableObject {
    @Published private(set) var cards: [MarkdownProjectPreviewCardData] = []
    /// Folder groups over `cards`, replaced together with `cards` so one change
    /// publishes once. Artwork updates keep the order and the sections.
    private(set) var folderSections: [MarkdownProjectPreviewFolderSection] = []
    @Published private(set) var isLoading = false
    @Published private(set) var loadingStatus = ""
    private(set) var sortOrder: MarkdownProjectPreviewSortOrder = .name
    private var refreshTask: Task<Void, Never>?
    private var artworkTasks: [String: Task<Void, Never>] = [:]
    private var queuedArtwork: [(id: String, url: URL, isPDF: Bool)] = []
    private var missingArtwork: Set<String> = []
    /// Cards whose in-flight load was cancelled when they scrolled away. The
    /// task may still finish, so its result is dropped unless the card returns.
    private var releasedArtwork: Set<String> = []
    /// Released cards that reappeared before their cancelled task finished.
    private var reloadAfterCancelledArtwork: Set<String> = []
    private var activeArtworkLoads = 0
    private var refreshGeneration = 0
    @Published private(set) var artworkRevision = 0
    private var currentProjectRoot: URL?
    private var metadataCache: [ProjectFileIndex.Entry: MarkdownProjectPreviewCardData] = [:]

    func setSortOrder(_ sortOrder: MarkdownProjectPreviewSortOrder) {
        guard self.sortOrder != sortOrder else { return }
        self.sortOrder = sortOrder
        setSortedCards(cards)
    }

    func refresh(
        entries: [ProjectFileIndex.Entry],
        projectRoot: URL?,
        contentFilter: MarkdownProjectPreviewContentFilter = .markdown,
        force: Bool = false,
        reason: String
    ) {
        stopLoadingWork()
        artworkRevision &+= 1
        let generation = refreshGeneration
        guard let projectRoot else {
            metadataCache.removeAll()
            setSortedCards([])
            isLoading = false
            loadingStatus = ""
            return
        }

        let changedProject = currentProjectRoot?.standardizedFileURL != projectRoot.standardizedFileURL
        currentProjectRoot = projectRoot
        if changedProject || force {
            metadataCache.removeAll()
        } else {
            let currentEntries = Set(entries)
            metadataCache = metadataCache.filter { currentEntries.contains($0.key) }
        }

        let previewEntries = entries.filter { entry in
            let pathExtension = entry.url.pathExtension.lowercased()
            let isMarkdown = ["md", "markdown", "mdown", "mkdn", "mdx"].contains(pathExtension)
            let isPDF = pathExtension == "pdf"
            return (isMarkdown && contentFilter.includesMarkdown) || (isPDF && contentFilter.includesPDF)
        }.sorted { $0.standardizedPath.localizedCaseInsensitiveCompare($1.standardizedPath) == .orderedAscending }
        if changedProject {
            setSortedCards([])
        } else {
            cards = cards.map { $0.withoutArtwork() }
        }
        isLoading = true
        loadingStatus = previewEntries.isEmpty ? "No matching preview files found" : "\(reason) \(previewEntries.count) previews…"
        // PDFKit page rendering is substantially more expensive than reading
        // card metadata. Artwork is loaded lazily by visible PDF cards.
        let cachedCards = previewEntries.compactMap { metadataCache[$0] }
        let entriesToLoad = previewEntries.filter { metadataCache[$0] == nil }
        let sortOrder = self.sortOrder
        refreshTask = Task.detached(priority: .utility) { [weak self] in
            var lastPublication = ContinuousClock.now
            // Every publication re-renders the editor window and the card
            // grid, so space them further apart as the list grows.
            var publicationInterval: Duration = .milliseconds(150)
            var loadedCards = cachedCards
            loadedCards.reserveCapacity(previewEntries.count)
            var updatedMetadata: [(ProjectFileIndex.Entry, MarkdownProjectPreviewCardData)] = []
            var hasPublished = false
            await withTaskGroup(of: (ProjectFileIndex.Entry, MarkdownProjectPreviewCardData)?.self) { group in
                // Limit concurrent file reads. An unbounded task per
                // Markdown file competes with the editor's own file and layout
                // work, especially in large repositories.
                var pendingEntries = entriesToLoad.makeIterator()
                let workerCount = min(2, entriesToLoad.count)
                for _ in 0..<workerCount {
                    guard let entry = pendingEntries.next() else { break }
                    group.addTask {
                        guard !Task.isCancelled else { return nil }
                        return (entry, MarkdownProjectPreviewLoader.load(entry))
                    }
                }
                while let result = await group.next() {
                    guard !Task.isCancelled else {
                        group.cancelAll()
                        return
                    }
                    guard let (entry, card) = result else {
                        group.cancelAll()
                        return
                    }
                    loadedCards.append(card)
                    if entry.contentModificationDate != nil, entry.fileSize != nil,
                       card.excerpt != MarkdownProjectPreviewLoader.noPreviewText {
                        updatedMetadata.append((entry, card))
                    }
                    if let nextEntry = pendingEntries.next() {
                        group.addTask {
                            guard !Task.isCancelled else { return nil }
                            return (nextEntry, MarkdownProjectPreviewLoader.load(nextEntry))
                        }
                    }
                    // Send the first batch immediately, then give the grid time
                    // to lay out the cards before replacing the list again.
                    if loadedCards.count < previewEntries.count,
                       !hasPublished || lastPublication.duration(to: .now) >= publicationInterval {
                        if hasPublished {
                            publicationInterval = min(publicationInterval * 2, .seconds(2))
                        }
                        hasPublished = true
                        // Sort and group here, off the main thread.
                        let sorted = MarkdownProjectPreviewModel.sortedCards(loadedCards, by: sortOrder)
                        let sections = MarkdownProjectPreviewFolderSection.sections(for: sorted)
                        await self?.publish(
                            sortedCards: sorted,
                            sections: sections,
                            sortOrder: sortOrder,
                            totalCount: previewEntries.count,
                            generation: generation
                        )
                        lastPublication = .now
                    }
                }
            }
            guard !Task.isCancelled else { return }
            let sorted = MarkdownProjectPreviewModel.sortedCards(loadedCards, by: sortOrder)
            let sections = MarkdownProjectPreviewFolderSection.sections(for: sorted)
            await self?.finish(
                sortedCards: sorted,
                sections: sections,
                sortOrder: sortOrder,
                updatedMetadata: updatedMetadata,
                generation: generation
            )
        }
    }

    func loadArtwork(for url: URL) {
        if let index = cards.firstIndex(where: { $0.url == url }),
           artworkTasks[cards[index].id] != nil,
           releasedArtwork.remove(cards[index].id) != nil {
            // The cancelled task still owns a load slot: load again once it ends.
            reloadAfterCancelledArtwork.insert(cards[index].id)
            return
        }
        guard let index = cards.firstIndex(where: { $0.url == url }),
              cards[index].imageData == nil,
              !missingArtwork.contains(cards[index].id),
              artworkTasks[cards[index].id] == nil,
              !queuedArtwork.contains(where: { $0.id == cards[index].id }) else { return }

        let cardID = cards[index].id
        queuedArtwork.append((id: cardID, url: url, isPDF: cards[index].fileKind == .pdf))
        startQueuedArtworkLoads()
    }

    func releaseArtwork(for url: URL) {
        guard let index = cards.firstIndex(where: { $0.url == url }) else { return }
        let cardID = cards[index].id
        if let task = artworkTasks[cardID] {
            task.cancel()
            releasedArtwork.insert(cardID)
            reloadAfterCancelledArtwork.remove(cardID)
        }
        queuedArtwork.removeAll { $0.id == cardID }
        if cards[index].imageData != nil {
            cards[index] = cards[index].withoutArtwork()
        }
    }

    private func startQueuedArtworkLoads() {
        guard let projectRoot = currentProjectRoot else { return }
        while activeArtworkLoads < 2, !queuedArtwork.isEmpty {
            let next = queuedArtwork.removeFirst()
            activeArtworkLoads += 1
            let generation = refreshGeneration
            artworkTasks[next.id] = Task.detached(priority: .utility) { [weak self] in
                guard !Task.isCancelled else {
                    await self?.finishCancelledArtworkLoad(for: next.id, generation: generation)
                    return
                }
                let artwork = next.isPDF
                    ? MarkdownProjectPreviewLoader.loadPDFArtwork(from: next.url)
                    : (nil, MarkdownProjectPreviewLoader.loadMarkdownArtwork(from: next.url, projectRoot: projectRoot))
                guard !Task.isCancelled else {
                    await self?.finishCancelledArtworkLoad(for: next.id, generation: generation)
                    return
                }
                await self?.applyArtwork(artwork, for: next.id, generation: generation)
            }
        }
    }

    private func finishCancelledArtworkLoad(for cardID: String, generation: Int) {
        guard generation == refreshGeneration else { return }
        guard artworkTasks[cardID] != nil else { return }
        artworkTasks[cardID] = nil
        releasedArtwork.remove(cardID)
        activeArtworkLoads = max(0, activeArtworkLoads - 1)
        if reloadAfterCancelledArtwork.remove(cardID) != nil,
           let card = cards.first(where: { $0.id == cardID }), card.imageData == nil {
            queuedArtwork.append((id: cardID, url: card.url, isPDF: card.fileKind == .pdf))
        }
        startQueuedArtworkLoads()
    }

    private func applyArtwork(
        _ artwork: (pageCount: Int?, imageData: Data?),
        for cardID: String,
        generation: Int
    ) {
        guard generation == refreshGeneration else { return }
        guard artworkTasks[cardID] != nil else { return }
        defer {
            artworkTasks[cardID] = nil
            reloadAfterCancelledArtwork.remove(cardID)
            activeArtworkLoads = max(0, activeArtworkLoads - 1)
            startQueuedArtworkLoads()
        }
        // The card was released after the task's last cancellation check.
        guard releasedArtwork.remove(cardID) == nil else { return }
        guard let index = cards.firstIndex(where: { $0.id == cardID }) else { return }
        if artwork.imageData == nil {
            missingArtwork.insert(cardID)
            if artwork.pageCount == nil { return }
        }
        let card = cards[index]
        cards[index] = MarkdownProjectPreviewCardData(
            id: card.id,
            url: card.url,
            relativePath: card.relativePath,
            title: card.title,
            excerpt: artwork.pageCount.map { count in
                String.localizedStringWithFormat(
                    count == 1
                        ? NSLocalizedString("PDF document with %lld page.", comment: "Project preview PDF excerpt")
                        : NSLocalizedString("PDF document with %lld pages.", comment: "Project preview PDF excerpt"),
                    Int64(count)
                )
            } ?? card.excerpt,
            fileSize: card.fileSize,
            modificationDate: card.modificationDate,
            headingCount: card.headingCount,
            pageCount: artwork.pageCount,
            imageData: artwork.imageData,
            isLargeFile: card.isLargeFile,
            fileKind: card.fileKind
        )
    }

    private func publish(
        sortedCards: [MarkdownProjectPreviewCardData],
        sections: [MarkdownProjectPreviewFolderSection],
        sortOrder: MarkdownProjectPreviewSortOrder,
        totalCount: Int,
        generation: Int
    ) {
        guard generation == refreshGeneration else { return }
        mergeLoadedCards(sortedCards, sections: sections, sortOrder: sortOrder)
        loadingStatus = "Preparing \(sortedCards.count) of \(totalCount) previews…"
    }

    /// `loaded` arrives sorted for `sortOrder` with its sections. Keeping
    /// existing artwork does not change the order, so the sections still fit.
    private func mergeLoadedCards(
        _ loaded: [MarkdownProjectPreviewCardData],
        sections: [MarkdownProjectPreviewFolderSection],
        sortOrder: MarkdownProjectPreviewSortOrder
    ) {
        let withArtwork = Dictionary(uniqueKeysWithValues: cards.lazy
            .filter { $0.imageData != nil || $0.pageCount != nil }.map { ($0.id, $0) })
        let merged = loaded.map { card in
            guard let existing = withArtwork[card.id], existing.modificationDate == card.modificationDate,
                  existing.fileSize == card.fileSize else { return card }
            return existing
        }
        guard sortOrder == self.sortOrder else {
            // The order changed while loading: sort again for the new order.
            setSortedCards(merged)
            return
        }
        folderSections = sections
        cards = merged
    }

    private func finish(
        sortedCards: [MarkdownProjectPreviewCardData],
        sections: [MarkdownProjectPreviewFolderSection],
        sortOrder: MarkdownProjectPreviewSortOrder,
        updatedMetadata: [(ProjectFileIndex.Entry, MarkdownProjectPreviewCardData)],
        generation: Int
    ) {
        guard generation == refreshGeneration else { return }
        for (entry, card) in updatedMetadata {
            metadataCache[entry] = card
        }
        mergeLoadedCards(sortedCards, sections: sections, sortOrder: sortOrder)
        isLoading = false
        loadingStatus = ""
        refreshTask = nil
    }

    /// Teardown may run inside SwiftUI's removal/update transaction. Invalidate
    /// producers without publishing into a surface that is being dismantled.
    func stopLoadingWork() {
        refreshGeneration &+= 1
        refreshTask?.cancel()
        refreshTask = nil
        artworkTasks.values.forEach { $0.cancel() }
        artworkTasks.removeAll()
        queuedArtwork.removeAll()
        missingArtwork.removeAll()
        releasedArtwork.removeAll()
        reloadAfterCancelledArtwork.removeAll()
        activeArtworkLoads = 0
    }

    func cancel() {
        stopLoadingWork()
        metadataCache.removeAll()
        if !cards.isEmpty { setSortedCards([]) }
        if isLoading { isLoading = false }
        if !loadingStatus.isEmpty { loadingStatus = "" }
    }

    private func setSortedCards(_ unsorted: [MarkdownProjectPreviewCardData]) {
        let sorted = sortedCards(unsorted)
        folderSections = MarkdownProjectPreviewFolderSection.sections(for: sorted)
        cards = sorted
    }

    /// Groups by folder (project root first), then applies the chosen order
    /// inside each folder. Folder paths are computed once per card.
    func sortedCards(_ cards: [MarkdownProjectPreviewCardData]) -> [MarkdownProjectPreviewCardData] {
        Self.sortedCards(cards, by: sortOrder)
    }

    nonisolated static func sortedCards(
        _ cards: [MarkdownProjectPreviewCardData],
        by sortOrder: MarkdownProjectPreviewSortOrder
    ) -> [MarkdownProjectPreviewCardData] {
        let keyed = cards.map { (folder: MarkdownProjectPreviewFolderSection.folderPath(forRelativePath: $0.relativePath), card: $0) }
        return keyed.sorted { lhsEntry, rhsEntry in
            if lhsEntry.folder != rhsEntry.folder {
                return MarkdownProjectPreviewFolderSection.folderPrecedes(lhsEntry.folder, rhsEntry.folder)
            }
            let lhs = lhsEntry.card
            let rhs = rhsEntry.card
            switch sortOrder {
            case .name:
                let titleOrder = lhs.displayTitle.localizedCaseInsensitiveCompare(rhs.displayTitle)
                return titleOrder == .orderedSame
                    ? lhs.relativePath.localizedCaseInsensitiveCompare(rhs.relativePath) == .orderedAscending
                    : titleOrder == .orderedAscending
            case .lastEdited:
                let lhsDate = lhs.modificationDate ?? .distantPast
                let rhsDate = rhs.modificationDate ?? .distantPast
                if lhsDate != rhsDate { return lhsDate > rhsDate }
                return lhs.relativePath.localizedCaseInsensitiveCompare(rhs.relativePath) == .orderedAscending
            }
        }.map(\.card)
    }
}

private enum MarkdownProjectPreviewLoader {
    nonisolated static let maxTextBytes = 96 * 1024
    nonisolated static let maxImageBytes = 4 * 1024 * 1024
    nonisolated static let largeFileThreshold: Int64 = 100 * 1024 * 1024
    nonisolated static let noPreviewText = "No preview text available."

    nonisolated static func load(_ entry: ProjectFileIndex.Entry) -> MarkdownProjectPreviewCardData {
        if entry.url.pathExtension.lowercased() == "pdf" {
            return loadPDFMetadata(entry)
        }
        let textData = readPrefix(from: entry.url, maxBytes: maxTextBytes)
        let text = String(decoding: textData, as: UTF8.self)
        var title: String?
        var headingCount = 0
        var excerptLines: [String] = []
        // A scalar scan avoids segmenting the full prefix into Swift Characters.
        // These are the Unicode line breaks recognized by Character.isNewline.
        let lines = text.unicodeScalars.split { scalar in
            switch scalar.value {
            case 0x0A...0x0D, 0x85, 0x2028, 0x2029: true
            default: false
            }
        }
        for line in lines {
            if excerptLines.count < 5 {
                let excerptLine = String(line)
                if !excerptLine.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty {
                    excerptLines.append(excerptLine)
                }
            }
            let firstNonIndent = line.drop { $0 == " " || $0 == "\t" }
            guard firstNonIndent.first == "#" else { continue }
            let heading = String(line)
            // Use character-based parsing on candidate lines to preserve titles
            // around combining marks and other multi-scalar characters.
            let trimmed = heading.drop { $0 == " " || $0 == "\t" }
            guard trimmed.hasPrefix("#"), !trimmed.hasPrefix("#if") else { continue }
            if title == nil {
                title = String(heading.drop { $0 == "#" || $0 == " " || $0 == "\t" })
                    .trimmingCharacters(in: .whitespacesAndNewlines)
            }
            headingCount += 1
        }

        return MarkdownProjectPreviewCardData(
            id: entry.standardizedPath,
            url: entry.url,
            relativePath: entry.relativePath,
            title: title,
            excerpt: excerptLines.isEmpty ? noPreviewText : excerptLines.joined(separator: "\n"),
            fileSize: entry.fileSize,
            modificationDate: entry.contentModificationDate,
            headingCount: headingCount,
            pageCount: nil,
            imageData: nil,
            isLargeFile: (entry.fileSize ?? 0) >= largeFileThreshold,
            fileKind: .markdown
        )
    }

    nonisolated private static func loadPDFMetadata(_ entry: ProjectFileIndex.Entry) -> MarkdownProjectPreviewCardData {
        return MarkdownProjectPreviewCardData(
            id: entry.standardizedPath,
            url: entry.url,
            relativePath: entry.relativePath,
            title: nil,
            excerpt: "PDF preview available. Open to view the document.",
            fileSize: entry.fileSize,
            modificationDate: entry.contentModificationDate,
            headingCount: 0,
            pageCount: nil,
            imageData: nil,
            isLargeFile: (entry.fileSize ?? 0) >= largeFileThreshold,
            fileKind: .pdf
        )
    }

    nonisolated static func loadPDFArtwork(from url: URL) -> (pageCount: Int?, imageData: Data?) {
        let document = PDFDocument(url: url)
        let pageCount = document?.pageCount
        let imageData = document?.page(at: 0).flatMap { pdfThumbnailData(for: $0) }
        return (pageCount, imageData)
    }

    nonisolated static func loadMarkdownArtwork(from url: URL, projectRoot: URL) -> Data? {
        let text = String(decoding: readPrefix(from: url, maxBytes: maxTextBytes), as: UTF8.self)
        return firstLocalImageData(in: text, markdownURL: url, projectRoot: projectRoot)
    }

    nonisolated private static func readPrefix(from url: URL, maxBytes: Int) -> Data {
        guard let handle = try? FileHandle(forReadingFrom: url) else { return Data() }
        defer { try? handle.close() }
        return (try? handle.read(upToCount: maxBytes)) ?? Data()
    }

    nonisolated private static func readImageData(from url: URL, maxBytes: Int) -> Data {
        guard let fileSize = try? url.resourceValues(forKeys: [.fileSizeKey]).fileSize,
              fileSize <= maxBytes else { return Data() }
        return (try? Data(contentsOf: url, options: [.mappedIfSafe])) ?? Data()
    }

    nonisolated private static func firstLocalImageData(in text: String, markdownURL: URL, projectRoot: URL) -> Data? {
        let pattern = #"!\[[^\]]*\]\(([^)\s]+)(?:\s+[^)]*)?\)|<img\b[^>]*\bsrc=[\"']([^\"']+)[\"']"#
        guard let regex = try? NSRegularExpression(pattern: pattern, options: [.caseInsensitive]) else { return nil }
        let range = NSRange(text.startIndex..<text.endIndex, in: text)
        for match in regex.matches(in: text, range: range) {
            for index in 1...2 {
                guard match.range(at: index).location != NSNotFound,
                      let sourceRange = Range(match.range(at: index), in: text) else { continue }
                let source = String(text[sourceRange])
                if source.lowercased().hasPrefix("data:image/"),
                   let separator = source.firstIndex(of: ","),
                   source[..<separator].lowercased().contains(";base64") {
                    let encoded = String(source[source.index(after: separator)...])
                    if let data = Data(base64Encoded: encoded), data.count <= maxImageBytes, !data.isEmpty {
                        return thumbnailData(from: data)
                    }
                    continue
                }
                guard !source.contains("://") else { continue }
                let candidate = URL(fileURLWithPath: source, relativeTo: markdownURL.deletingLastPathComponent()).standardizedFileURL
                guard candidate.path == projectRoot.standardizedFileURL.path || candidate.path.hasPrefix(projectRoot.standardizedFileURL.path + "/") else { continue }
                guard candidate.pathExtension.lowercased() != "svg" else { continue }
                let data = readImageData(from: candidate, maxBytes: maxImageBytes)
                if !data.isEmpty { return thumbnailData(from: data) }
            }
        }
        return nil
    }

    /// Decode and downsample before publishing card data so SwiftUI never has to
    /// decode a full-size project image while laying out the panel.
    nonisolated private static func thumbnailData(from data: Data) -> Data? {
        let output = NSMutableData()
        guard let source = CGImageSourceCreateWithData(data as CFData, nil),
              let image = CGImageSourceCreateThumbnailAtIndex(
                  source,
                  0,
                  [
                      kCGImageSourceCreateThumbnailFromImageAlways: true,
                      kCGImageSourceCreateThumbnailWithTransform: true,
                      kCGImageSourceThumbnailMaxPixelSize: 640
                  ] as CFDictionary
              ),
              let destination = CGImageDestinationCreateWithData(
                  output as CFMutableData,
                  UTType.jpeg.identifier as CFString,
                  1,
                  nil
              ) else { return nil }

        CGImageDestinationAddImage(destination, image, [kCGImageDestinationLossyCompressionQuality: 0.82] as CFDictionary)
        guard CGImageDestinationFinalize(destination) else { return nil }
        return output as Data
    }

    nonisolated private static func pdfThumbnailData(for page: PDFPage) -> Data? {
        let image = page.thumbnail(of: CGSize(width: 640, height: 840), for: .mediaBox)
#if os(macOS)
        return image.tiffRepresentation.flatMap { thumbnailData(from: $0) }
#else
        return image.pngData().flatMap { thumbnailData(from: $0) }
#endif
    }
}

struct MarkdownProjectPreviewPanel: View {
    @Environment(\.horizontalSizeClass) private var horizontalSizeClass

    let cards: [MarkdownProjectPreviewCardData]
    let folderSections: [MarkdownProjectPreviewFolderSection]
    let projectRootName: String?
    let artworkRevision: Int
    let currentPreviewURL: URL?
    /// Files open in editor tabs; their cards are tinted.
    let openTabPaths: Set<String>
    let isIndexing: Bool
    let isIndexReady: Bool
    let indexedFileCount: Int
    let isPreparingPreviews: Bool
    let previewStatus: String
    let translucentBackgroundEnabled: Bool
    @Binding var mode: MarkdownProjectPreviewMode
    @Binding var contentFilter: MarkdownProjectPreviewContentFilter
    @Binding var sortOrder: MarkdownProjectPreviewSortOrder
    /// The card last scrolled into view, so loading more cards does not
    /// pull the list back after the person scrolls away.
    @State private var revealedPreviewCardID: String?
    let onOpen: (URL) -> Void
    let onLoadArtwork: (URL) -> Void
    let onReleaseArtwork: (URL) -> Void
    let onReveal: (URL) -> Void
    let onRefresh: () -> Void

    private var headerBackgroundStyle: AnyShapeStyle {
        AnyShapeStyle(Color.clear)
    }

#if os(macOS)
    private var layoutPicker: some View {
        Picker("Layout", selection: $mode) {
            ForEach(MarkdownProjectPreviewMode.allCases) { value in
                Text(value.title).tag(value)
            }
        }
        .pickerStyle(.menu)
        .fixedSize(horizontal: true, vertical: false)
        .accessibilityLabel("Markdown project preview layout")
        .accessibilityValue(Text(verbatim: mode.title))
    }

    private var filesPicker: some View {
        Picker("Files", selection: $contentFilter) {
            ForEach(MarkdownProjectPreviewContentFilter.allCases) { value in
                Text(value.title).tag(value)
            }
        }
        .pickerStyle(.menu)
        .fixedSize(horizontal: true, vertical: false)
        .accessibilityLabel("Project preview files")
        .accessibilityValue(Text(verbatim: contentFilter.title))
    }
#endif

    init(
        cards: [MarkdownProjectPreviewCardData],
        folderSections: [MarkdownProjectPreviewFolderSection]? = nil,
        projectRootName: String? = nil,
        artworkRevision: Int = 0,
        currentPreviewURL: URL?,
        openTabPaths: Set<String> = [],
        isIndexing: Bool,
        isIndexReady: Bool = true,
        indexedFileCount: Int,
        isPreparingPreviews: Bool,
        previewStatus: String,
        translucentBackgroundEnabled: Bool = false,
        mode: Binding<MarkdownProjectPreviewMode>,
        contentFilter: Binding<MarkdownProjectPreviewContentFilter>,
        sortOrder: Binding<MarkdownProjectPreviewSortOrder>,
        onOpen: @escaping (URL) -> Void,
        onLoadArtwork: @escaping (URL) -> Void,
        onReleaseArtwork: @escaping (URL) -> Void,
        onReveal: @escaping (URL) -> Void,
        onRefresh: @escaping () -> Void
    ) {
        self.cards = cards
        self.folderSections = folderSections ?? MarkdownProjectPreviewFolderSection.sections(for: cards)
        self.projectRootName = projectRootName
        self.artworkRevision = artworkRevision
        self.currentPreviewURL = currentPreviewURL
        self.openTabPaths = openTabPaths
        self.isIndexing = isIndexing
        self.isIndexReady = isIndexReady
        self.indexedFileCount = indexedFileCount
        self.isPreparingPreviews = isPreparingPreviews
        self.previewStatus = previewStatus
        self.translucentBackgroundEnabled = translucentBackgroundEnabled
        self._mode = mode
        self._contentFilter = contentFilter
        self._sortOrder = sortOrder
        self.onOpen = onOpen
        self.onLoadArtwork = onLoadArtwork
        self.onReleaseArtwork = onReleaseArtwork
        self.onReveal = onReveal
        self.onRefresh = onRefresh
    }

    var body: some View {
        VStack(spacing: 0) {
#if os(macOS)
            PreviewPaneHeader(
                title: "Project Previews",
                iconName: "square.grid.2x2",
                metadata: nil,
                backgroundStyle: headerBackgroundStyle
            ) {
                Button(action: onRefresh) {
                    Image(systemName: "arrow.clockwise")
                }
                .buttonStyle(.plain)
                .accessibilityLabel("Refresh Markdown project previews")
                Menu {
                    ForEach(MarkdownProjectPreviewSortOrder.allCases) { value in
                        Button {
                            sortOrder = value
                        } label: {
                            if sortOrder == value {
                                Label(value.title, systemImage: "checkmark")
                            } else {
                                Text(value.title)
                            }
                        }
                    }
                } label: {
                    Image(systemName: "arrow.up.arrow.down")
                        .frame(width: 24, height: 24)
                }
                .menuStyle(.borderlessButton)
                .help("Sort Markdown cards")
                .accessibilityLabel("Sort Markdown cards")
            }
            ViewThatFits(in: .horizontal) {
                HStack(spacing: 12) {
                    layoutPicker
                    filesPicker
                }
                VStack(alignment: .leading, spacing: 8) {
                    layoutPicker
                    filesPicker
                }
            }
            .padding(.horizontal, 12)
            .padding(.bottom, 9)
            .frame(maxWidth: .infinity, alignment: .leading)
            .background(headerBackgroundStyle)
#else
            VStack(alignment: .leading, spacing: 8) {
                PreviewPaneHeader(
                    title: "Project Previews",
                    iconName: "square.grid.2x2",
                    metadata: nil,
                    backgroundStyle: AnyShapeStyle(Color.clear)
                ) {
                    Button(action: onRefresh) {
                        Image(systemName: "arrow.clockwise")
                    }
                    .buttonStyle(.plain)
                    .accessibilityLabel("Refresh Markdown project previews")
                    Menu {
                        ForEach(MarkdownProjectPreviewSortOrder.allCases) { value in
                            Button {
                                sortOrder = value
                            } label: {
                                if sortOrder == value {
                                    Label(value.title, systemImage: "checkmark")
                                } else {
                                    Text(value.title)
                                }
                            }
                        }
                    } label: {
                        Image(systemName: "arrow.up.arrow.down")
                            .frame(width: 28, height: 28)
                    }
                    .menuStyle(.borderlessButton)
                    .accessibilityLabel("Sort Markdown cards")
                }
                if horizontalSizeClass != .regular {
                    HStack(spacing: 8) {
                        Menu {
                            ForEach(MarkdownProjectPreviewMode.allCases) { value in
                                Button {
                                    mode = value
                                } label: {
                                    if mode == value {
                                        Label(value.title, systemImage: "checkmark")
                                    } else {
                                        Text(value.title)
                                    }
                                }
                            }
                        } label: {
                            Label(mode.title, systemImage: "square.grid.2x2")
                                .lineLimit(1)
                                .minimumScaleFactor(0.8)
                        }
                        .frame(maxWidth: .infinity)
                        .accessibilityLabel("Markdown project preview layout")
                        .accessibilityValue(Text(verbatim: mode.title))

                        Menu {
                            ForEach(MarkdownProjectPreviewContentFilter.allCases) { value in
                                Button {
                                    contentFilter = value
                                } label: {
                                    if contentFilter == value {
                                        Label(value.title, systemImage: "checkmark")
                                    } else {
                                        Text(value.title)
                                    }
                                }
                            }
                        } label: {
                            Label(contentFilter.title, systemImage: "doc.text")
                                .lineLimit(1)
                                .minimumScaleFactor(0.8)
                        }
                        .frame(maxWidth: .infinity)
                        .accessibilityLabel("Project preview files")
                        .accessibilityValue(Text(verbatim: contentFilter.title))
                    }
                    .buttonStyle(.bordered)
                    .padding(.horizontal, 12)
                } else {
                    HStack(spacing: 8) {
                        Picker("Layout", selection: $mode) {
                            ForEach(MarkdownProjectPreviewMode.allCases) { value in
                                Text(value.title).tag(value)
                            }
                        }
                        .pickerStyle(.menu)
                        .frame(maxWidth: .infinity)
                        .accessibilityLabel("Markdown project preview layout")
                        .accessibilityValue(Text(verbatim: mode.title))
                        Picker("Files", selection: $contentFilter) {
                            ForEach(MarkdownProjectPreviewContentFilter.allCases) { value in
                                Text(value.title).tag(value)
                            }
                        }
                        .pickerStyle(.menu)
                        .frame(maxWidth: .infinity)
                        .accessibilityLabel("Project preview files")
                        .accessibilityValue(Text(verbatim: contentFilter.title))
                    }
                    .padding(.horizontal, 12)
                }
            }
            .padding(.bottom, 9)
            .background(headerBackgroundStyle)
#endif

            let isPreparing = !isIndexReady || isIndexing || isPreparingPreviews
            if cards.isEmpty && isPreparing {
                VStack(spacing: 10) {
                    ProgressView()
                        Text(!isIndexReady || isIndexing ? "Indexing project files…" : previewStatus)
                        .font(.headline)
                    Text(!isIndexReady || isIndexing
                         ? (indexedFileCount > 0
                            ? "Using \(indexedFileCount) indexed files while the project refreshes."
                            : "Scanning the project for preview files…")
                         : "Preparing the first previews…")
                        .font(.subheadline)
                        .foregroundStyle(.secondary)
                }
                .multilineTextAlignment(.center)
                .frame(maxWidth: .infinity, maxHeight: .infinity)
                .padding(24)
            } else if cards.isEmpty {
                ContentUnavailableView("No matching files", systemImage: "doc.text.magnifyingglass", description: Text("Change the project preview filter or open a project containing Markdown or PDF files."))
                    .frame(maxWidth: .infinity, maxHeight: .infinity)
            } else {
                ScrollViewReader { proxy in
                ScrollView {
                    if mode == .grid {
                        LazyVGrid(columns: [GridItem(.adaptive(minimum: 190), spacing: 10)], spacing: 10) {
                            ForEach(folderSections) { section in
                                Section {
                                    ForEach(cards[cardRange(for: section)]) { card in
                                        MarkdownProjectPreviewCard(card: card, artworkRevision: artworkRevision, compact: false, isCurrentPreview: isCurrentPreview(card), isOpenInTab: card.isOpen(inTabPaths: openTabPaths), onOpen: onOpen, onLoadArtwork: onLoadArtwork, onReleaseArtwork: onReleaseArtwork, onReveal: onReveal, onRefresh: onRefresh)
                                            .id(card.id)
                                    }
                                } header: {
                                    folderHeader(for: section)
                                }
                            }
                        }
                    } else {
                        LazyVStack(spacing: 10) {
                            ForEach(folderSections) { section in
                                Section {
                                    ForEach(cards[cardRange(for: section)]) { card in
                                        MarkdownProjectPreviewCard(card: card, artworkRevision: artworkRevision, compact: true, isCurrentPreview: isCurrentPreview(card), isOpenInTab: card.isOpen(inTabPaths: openTabPaths), onOpen: onOpen, onLoadArtwork: onLoadArtwork, onReleaseArtwork: onReleaseArtwork, onReveal: onReveal, onRefresh: onRefresh)
                                            .id(card.id)
                                    }
                                } header: {
                                    folderHeader(for: section)
                                }
                            }
                        }
                    }
                }
                .padding(10)
                .scrollIndicators(.never)
                .onAppear { revealCurrentPreviewCard(with: proxy, animated: false) }
                .onChange(of: currentPreviewURL) { _, _ in
                    revealedPreviewCardID = nil
                    revealCurrentPreviewCard(with: proxy, animated: true)
                }
                // Cards can arrive after the new tab is selected; reveal once they do.
                .onChange(of: cards.count) { _, _ in revealCurrentPreviewCard(with: proxy, animated: false) }
                .onChange(of: mode) { _, _ in
                    revealedPreviewCardID = nil
                    revealCurrentPreviewCard(with: proxy, animated: false)
                }
                }
            }
        }
        .safeAreaInset(edge: .bottom, spacing: 0) {
            if !isIndexReady || isIndexing || isPreparingPreviews {
                HStack(spacing: 8) {
                    ProgressView()
                        .controlSize(.small)
                    Text(!isIndexReady || isIndexing ? "Indexing project files…" : previewStatus)
                        .font(.caption)
                        .foregroundStyle(.secondary)
                        .lineLimit(1)
                    Spacer(minLength: 0)
                }
                .padding(.horizontal, 12)
                .padding(.vertical, 7)
                .background {
                    if !translucentBackgroundEnabled {
                        Color.clear.background(.thinMaterial)
                    }
                }
                .accessibilityElement(children: .combine)
                .accessibilityLabel(!isIndexReady || isIndexing ? "Indexing project files" : previewStatus)
            }
        }
        .accessibilityElement(children: .contain)
        .accessibilityLabel("Markdown files in current project")
    }

    /// Scrolls the card of the selected document into view, for example after
    /// a card opened its file in a new tab.
    private func revealCurrentPreviewCard(with proxy: ScrollViewProxy, animated: Bool) {
        guard let currentPreviewURL else { return }
        let path = currentPreviewURL.standardizedFileURL.path
        guard let card = cards.first(where: { $0.url.standardizedFileURL.path == path }),
              card.id != revealedPreviewCardID else { return }
        revealedPreviewCardID = card.id
        if animated {
            withAnimation(.easeInOut(duration: 0.2)) { proxy.scrollTo(card.id, anchor: .center) }
        } else {
            proxy.scrollTo(card.id, anchor: .center)
        }
    }

    /// A section's cards, clamped so a section can never index past `cards`.
    private func cardRange(for section: MarkdownProjectPreviewFolderSection) -> Range<Int> {
        section.range.clamped(to: cards.indices)
    }

    /// The project root shows its folder name; a subfolder shows only its
    /// path relative to the project root.
    private func folderHeader(for section: MarkdownProjectPreviewFolderSection) -> some View {
        let title = section.isProjectRoot
            ? (projectRootName ?? NSLocalizedString("Project Folder", comment: "Project preview root folder section"))
            : section.id
        let count = cardRange(for: section).count
        let isMainFolder = section.isMainFolder
        let isFirstSection = section.range.lowerBound == 0
        return VStack(alignment: .leading, spacing: 8) {
            // Main folders are set apart from the previous main folder's cards.
            if isMainFolder && !isFirstSection {
                Divider()
            }
            HStack(spacing: 6) {
                Image(systemName: section.isProjectRoot ? "folder.fill" : "folder")
                    .foregroundStyle(.secondary)
                Text(verbatim: title)
                    .font(isMainFolder ? .title3.weight(.bold) : .subheadline.weight(.semibold))
                    .lineLimit(1)
                    .truncationMode(.head)
                Text(verbatim: "\(count)")
                    .font(isMainFolder ? .callout : .caption)
                    .foregroundStyle(.secondary)
                Spacer(minLength: 0)
            }
        }
        .padding(.top, isFirstSection ? 0 : (isMainFolder ? 14 : 6))
        .accessibilityElement(children: .combine)
        .accessibilityLabel(Text(verbatim: title))
        .accessibilityValue(Text(String.localizedStringWithFormat(
            NSLocalizedString("%lld files", comment: "Project preview folder file count"), Int64(count))))
        .accessibilityAddTraits(.isHeader)
    }

    private func isCurrentPreview(_ card: MarkdownProjectPreviewCardData) -> Bool {
        guard let currentPreviewURL else { return false }
        return card.url.standardizedFileURL == currentPreviewURL.standardizedFileURL
    }
}

#if os(macOS)
/// One physical card surface per native document group. Moving the retained
/// host preserves native scroll/focus state; hidden documents cannot lay out or
/// scroll a competing copy of the pane.
@Observable @MainActor
final class MacProjectCardsPane {
    @ObservationIgnored private(set) var host: NSHostingView<MacProjectCardsSurface>?
    @ObservationIgnored private let containers = NSHashTable<MacProjectCardsContainer>.weakObjects()
    @ObservationIgnored private var isReleased = false
    var content = AnyView(EmptyView())

    func register(_ container: MacProjectCardsContainer) {
        containers.add(container)
    }

    func activate(_ container: MacProjectCardsContainer) {
        guard !isReleased, let window = container.window else { return }
        let isSelected = window.tabGroup.map { $0.selectedWindow === window }
            ?? (window.isVisible || host?.superview == nil)
        guard isSelected else { return }
        content = container.root
        if let host {
            if host.superview !== container {
                host.removeFromSuperview()
                host.frame = container.bounds
                container.addSubview(host)
            }
        } else {
            let host = NSHostingView(rootView: MacProjectCardsSurface(pane: self))
            host.sizingOptions = []
            host.frame = container.bounds
            host.autoresizingMask = [.width, .height]
            container.addSubview(host)
            self.host = host
        }
    }

    func release() {
        isReleased = true
        for container in containers.allObjects { container.stopObserving() }
        host?.removeFromSuperview()
        host = nil
        content = AnyView(EmptyView())
        containers.removeAllObjects()
    }
}

struct MacProjectCardsSurface: View {
    let pane: MacProjectCardsPane
    var body: some View { pane.content }
}

@MainActor
final class MacProjectCardsContainer: NSView {
    let pane: MacProjectCardsPane
    var root: AnyView
    private var windowObservation: NSKeyValueObservation?
    private var selectionObservation: NSKeyValueObservation?

    init(pane: MacProjectCardsPane, root: AnyView) {
        self.pane = pane
        self.root = root
        super.init(frame: .zero)
        pane.register(self)
    }

    required init?(coder: NSCoder) { nil }

    override func viewDidMoveToWindow() {
        super.viewDidMoveToWindow()
        stopObserving()
        guard let window else { return }
        windowObservation = window.observe(\.tabGroup, options: [.initial, .new]) { [weak self] _, _ in
            MainActor.assumeIsolated { self?.observeSelection() }
        }
    }

    private func observeSelection() {
        selectionObservation = window?.tabGroup?.observe(\.selectedWindow, options: [.initial, .new]) { [weak self] _, _ in
            MainActor.assumeIsolated {
                guard let self else { return }
                self.pane.activate(self)
            }
        }
        pane.activate(self)
    }

    func stopObserving() {
        windowObservation = nil
        selectionObservation = nil
    }
}

struct MacSharedProjectCards: NSViewRepresentable {
    let pane: MacProjectCardsPane
    let content: AnyView

    func makeNSView(context: Context) -> MacProjectCardsContainer {
        MacProjectCardsContainer(pane: pane, root: hostedContent(context.environment))
    }

    func updateNSView(_ view: MacProjectCardsContainer, context: Context) {
        view.root = hostedContent(context.environment)
        pane.activate(view)
    }

    private func hostedContent(_ environment: EnvironmentValues) -> AnyView {
        // Forward presentation preferences, not a document's private scene
        // identity/storage environment into the group-owned surface.
        AnyView(content
            .environment(\.locale, environment.locale)
            .environment(\.colorScheme, environment.colorScheme)
            .environment(\.layoutDirection, environment.layoutDirection)
            .environment(\.dynamicTypeSize, environment.dynamicTypeSize)
            .font(environment.font)
            .tint(.blue))
    }
}
#endif

private struct MarkdownProjectPreviewCard: View {
    let card: MarkdownProjectPreviewCardData
    let artworkRevision: Int
    let compact: Bool
    let isCurrentPreview: Bool
    let isOpenInTab: Bool
    let onOpen: (URL) -> Void
    let onLoadArtwork: (URL) -> Void
    let onReleaseArtwork: (URL) -> Void
    let onReveal: (URL) -> Void
    let onRefresh: () -> Void
    @State private var isHovered = false

    /// Open tabs get their own color; the previewed card keeps the accent color.
    private static let openTabColor = Color.teal

    private var backgroundColor: Color {
        if isCurrentPreview { return Color.accentColor.opacity(0.16) }
        if isOpenInTab { return Self.openTabColor.opacity(isHovered ? 0.18 : 0.12) }
        return isHovered ? Color.accentColor.opacity(0.10) : Color.clear
    }

    private var borderColor: Color {
        if isCurrentPreview { return Color.accentColor.opacity(0.72) }
        if isOpenInTab { return Self.openTabColor.opacity(0.62) }
        return isHovered ? Color.accentColor.opacity(0.48) : Color.secondary.opacity(0.14)
    }

    private var previewIsAvailable: Bool {
        card.excerpt != "No preview text available."
    }

    var body: some View {
        Button { onOpen(card.url) } label: {
            VStack(alignment: .leading, spacing: 8) {
                if let image = markdownPreviewImage(from: card.imageData) {
                    image
                        .resizable()
                        .scaledToFill()
                        .frame(maxWidth: .infinity, minHeight: compact ? 48 : 60, maxHeight: compact ? 64 : 76)
                        .clipped()
                        .clipShape(RoundedRectangle(cornerRadius: 10, style: .continuous))
                }
                Text(card.displayTitle)
                    .font(.headline)
                    .lineLimit(1)
                Text(card.relativePath)
                    .font(.callout)
                    .foregroundStyle(.secondary)
                    .lineLimit(1)
                    .truncationMode(.middle)
                Group {
                    if let renderedExcerpt = try? AttributedString(markdown: card.excerpt) {
                        Text(renderedExcerpt)
                    } else {
                        Text(card.excerpt)
                    }
                }
                .font(.callout)
                .foregroundStyle(.secondary)
                .multilineTextAlignment(.leading)
                .lineLimit(compact ? 2 : 3)
                Spacer(minLength: 4)
                HStack(spacing: 5) {
                    MarkdownPreviewBadge(text: card.typeLabel, color: card.fileKind == .pdf ? .red : .accentColor, systemImage: card.fileKind == .pdf ? "doc.richtext" : "doc.text")
                    MarkdownPreviewBadge(text: card.sizeLabel, color: .secondary, systemImage: "internaldrive")
                    MarkdownPreviewBadge(text: card.metricLabel, color: .purple, systemImage: card.fileKind == .pdf ? "book.pages" : "text.alignleft")
                    MarkdownPreviewBadge(
                        text: previewIsAvailable ? "Ready" : "No preview",
                        color: previewIsAvailable ? .green : .secondary,
                        systemImage: previewIsAvailable ? "checkmark.circle.fill" : "minus.circle"
                    )
                    if isCurrentPreview {
                        MarkdownPreviewBadge(text: "Previewing", color: .accentColor, systemImage: "eye.fill")
                    } else if isOpenInTab {
                        MarkdownPreviewBadge(
                            text: NSLocalizedString("Open in Tab", comment: "Project preview card badge for a file open in an editor tab"),
                            color: Self.openTabColor,
                            systemImage: "macwindow"
                        )
                    }
                    if card.isLargeFile {
                        MarkdownPreviewBadge(text: "Large file", color: .orange, systemImage: "exclamationmark.triangle.fill")
                    }
                }
                .lineLimit(1)
            }
            .frame(maxWidth: .infinity, alignment: .leading)
            .frame(
                minHeight: card.imageData == nil
                    ? (compact ? 132 : 150)
                    : (compact ? 190 : 220),
                alignment: .topLeading
            )
            .padding(10)
            .background(backgroundColor, in: RoundedRectangle(cornerRadius: 14, style: .continuous))
            .overlay {
                RoundedRectangle(cornerRadius: 14, style: .continuous)
                    .stroke(borderColor, lineWidth: isCurrentPreview || isOpenInTab || isHovered ? 1.4 : 1)
            }
        }
        .buttonStyle(.plain)
        .task(id: artworkRevision) { onLoadArtwork(card.url) }
        .onDisappear { onReleaseArtwork(card.url) }
#if os(macOS)
        .onHover { isHovered = $0 }
#endif
        .contextMenu {
            Button("Open") { onOpen(card.url) }
            Button("Reveal in Project") { onReveal(card.url) }
            Button("Copy Path") { copyMarkdownPath(card.url) }
            Button("Refresh Preview") { onRefresh() }
        }
        .accessibilityLabel("\(card.displayTitle), \(card.relativePath), \(card.sizeLabel), \(card.metricLabel), \(previewIsAvailable ? "preview ready" : "preview unavailable")\(isCurrentPreview ? ", currently previewing" : (isOpenInTab ? ", open in a tab" : ""))")
        .accessibilityHint("Opens this \(card.fileKind == .pdf ? "PDF" : "Markdown") file in the editor")
    }
}

private struct MarkdownPreviewBadge: View {
    let text: String
    let color: Color
    let systemImage: String?

    init(text: String, color: Color, systemImage: String? = nil) {
        self.text = text
        self.color = color
        self.systemImage = systemImage
    }

    var body: some View {
        Label {
            Text(text)
        } icon: {
            if let systemImage {
                Image(systemName: systemImage)
            }
        }
            .font(.caption2.weight(.semibold))
            .foregroundStyle(color)
            .padding(.horizontal, 5)
            .padding(.vertical, 3)
            .background(color.opacity(0.12), in: Capsule())
    }
}

private func copyMarkdownPath(_ url: URL) {
#if os(macOS)
    NSPasteboard.general.clearContents()
    NSPasteboard.general.setString(url.path, forType: .string)
#elseif canImport(UIKit)
    UIPasteboard.general.string = url.path
#endif
}

private func markdownPreviewImage(from data: Data?) -> Image? {
    guard let data else { return nil }
#if os(macOS)
    guard let image = NSImage(data: data) else { return nil }
    return Image(nsImage: image)
#elseif canImport(UIKit)
    guard let image = UIImage(data: data) else { return nil }
    return Image(uiImage: image)
#else
    return nil
#endif
}
