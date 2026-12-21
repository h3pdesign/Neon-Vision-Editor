#if os(macOS)
import SwiftUI

/// What the path bar shows: the folders from the project root (or the file's
/// parent folder) to the file, then the symbol at the caret.
enum EditorPathBarModel {
    static let storageKey = "SettingsShowEditorPathBar"

    struct Folder: Hashable {
        let name: String
        let url: URL
    }

    /// Folders between `projectRoot` and the file, starting with the root
    /// itself. A file outside the project shows only its parent folder.
    static func folders(for fileURL: URL, projectRoot: URL?) -> [Folder] {
        let file = fileURL.standardizedFileURL
        let parent = file.deletingLastPathComponent()
        if let root = projectRoot?.standardizedFileURL {
            let rootComponents = root.pathComponents
            let parentComponents = parent.pathComponents
            if parentComponents.count >= rootComponents.count,
               Array(parentComponents.prefix(rootComponents.count)) == rootComponents {
                var result: [Folder] = []
                var url = root
                result.append(Folder(name: root.lastPathComponent, url: root))
                for component in parentComponents.dropFirst(rootComponents.count) {
                    url.appendPathComponent(component, isDirectory: true)
                    result.append(Folder(name: component, url: url))
                }
                return result
            }
        }
        return [Folder(name: parent.lastPathComponent, url: parent)]
    }

    /// The symbol whose line is the last one at or above `line`.
    static func symbol(atLine line: Int, in symbols: [DocumentSymbolItem]) -> DocumentSymbolItem? {
        symbols.last { ($0.line ?? .max) <= line }
    }

    /// "private func load() -> Int {  (Line 12)" becomes "func load()".
    static func displayTitle(for symbol: DocumentSymbolItem) -> String {
        var title = symbol.title
        if let range = title.range(of: " (Line ", options: .backwards) {
            title = String(title[..<range.lowerBound])
        }
        title = String(DocumentSymbolNavigator.droppingSwiftModifiers(title.trimmingCharacters(in: .whitespaces)))
        for marker in [" -> ", " where ", " throws", " async"] {
            if let range = title.range(of: marker) { title = String(title[..<range.lowerBound]) }
        }
        title = title.trimmingCharacters(in: .whitespaces)
        while let last = title.last, last == "{" || last == ":" {
            title.removeLast()
            title = title.trimmingCharacters(in: .whitespaces)
        }
        return title.count > 80 ? String(title.prefix(79)) + "…" : title
    }

    typealias Entry = (url: URL, isFolder: Bool)
    private static var contentsCache: [URL: (date: Date, items: [Entry])] = [:]

    /// Visible files and folders in `folder`, folders first, at most `limit`.
    /// SwiftUI may build menu content on every redraw of the bar, so listings
    /// are kept for a few seconds instead of being read from disk each time.
    static func contents(of folder: URL, limit: Int = 300, now: Date = Date()) -> [Entry] {
        if let cached = contentsCache[folder], now.timeIntervalSince(cached.date) < 5 {
            return cached.items
        }
        if contentsCache.count > 64 { contentsCache.removeAll() }
        let items = readContents(of: folder, limit: limit)
        contentsCache[folder] = (now, items)
        return items
    }

    private static func readContents(of folder: URL, limit: Int) -> [Entry] {
        let keys: [URLResourceKey] = [.isDirectoryKey]
        guard let urls = try? FileManager.default.contentsOfDirectory(
            at: folder,
            includingPropertiesForKeys: keys,
            options: [.skipsHiddenFiles, .skipsPackageDescendants]
        ) else { return [] }
        let items = urls.map { url in
            (url: url, isFolder: (try? url.resourceValues(forKeys: Set(keys)).isDirectory) == true)
        }
        return Array(items.sorted { lhs, rhs in
            if lhs.isFolder != rhs.isFolder { return lhs.isFolder }
            return lhs.url.lastPathComponent.localizedStandardCompare(rhs.url.lastPathComponent) == .orderedAscending
        }.prefix(limit))
    }
}

/// A thin bar above the editor: project › folder › file › symbol. Each folder
/// opens a menu of its files; the symbol opens a menu of the document's symbols.
struct EditorPathBar: View {
    let fileURL: URL?
    let fileName: String
    let projectRoot: URL?
    let caretLine: Int
    let symbolSourceKey: String
    let loadSymbols: () -> [DocumentSymbolItem]
    let onOpenFile: (URL) -> Void
    let onSelectSymbol: (DocumentSymbolItem) -> Void

    @State private var symbols: [DocumentSymbolItem] = []

    private var navigableSymbols: [DocumentSymbolItem] {
        symbols.filter { $0.line != nil }
    }

    var body: some View {
        ScrollView(.horizontal, showsIndicators: false) {
            HStack(spacing: 2) {
                if let fileURL {
                    ForEach(EditorPathBarModel.folders(for: fileURL, projectRoot: projectRoot), id: \.self) { folder in
                        folderMenu(folder)
                        separator
                    }
                }
                Label(fileName, systemImage: "doc.text")
                    .labelStyle(.titleAndIcon)
                    .lineLimit(1)
                    .padding(.horizontal, 4)
                    .accessibilityLabel("File \(fileName)")
                if !navigableSymbols.isEmpty {
                    separator
                    symbolMenu
                }
            }
            .font(.system(size: 11))
            .padding(.horizontal, 8)
        }
        .frame(height: 24)
        .frame(maxWidth: .infinity, alignment: .leading)
        .overlay(alignment: .bottom) { Divider() }
        .accessibilityElement(children: .contain)
        .accessibilityLabel("Path bar")
        .task(id: symbolSourceKey) {
            // Symbols come from the whole document, so wait for typing to pause.
            try? await Task.sleep(for: .milliseconds(250))
            guard !Task.isCancelled else { return }
            symbols = loadSymbols()
        }
    }

    private var separator: some View {
        Image(systemName: "chevron.right")
            .font(.system(size: 8, weight: .semibold))
            .foregroundStyle(.tertiary)
            .accessibilityHidden(true)
    }

    private func folderMenu(_ folder: EditorPathBarModel.Folder) -> some View {
        Menu {
            FolderContentsMenu(folder: folder.url, onOpenFile: onOpenFile)
        } label: {
            Label(folder.name, systemImage: "folder")
                .labelStyle(.titleAndIcon)
                .lineLimit(1)
        }
        .menuStyle(.borderlessButton)
        .menuIndicator(.hidden)
        .fixedSize()
        .foregroundStyle(.secondary)
        .help(folder.url.path)
        .accessibilityLabel("Folder \(folder.name)")
        .accessibilityHint("Shows the files in this folder.")
    }

    private var symbolMenu: some View {
        let current = EditorPathBarModel.symbol(atLine: caretLine, in: navigableSymbols)
        return Menu {
            ForEach(navigableSymbols) { symbol in
                Button {
                    onSelectSymbol(symbol)
                } label: {
                    if symbol.id == current?.id {
                        Label(EditorPathBarModel.displayTitle(for: symbol), systemImage: "checkmark")
                    } else {
                        Text(EditorPathBarModel.displayTitle(for: symbol))
                    }
                }
            }
        } label: {
            Label(
                current.map(EditorPathBarModel.displayTitle(for:)) ?? String(localized: "Symbols"),
                systemImage: "curlybraces"
            )
            .labelStyle(.titleAndIcon)
            .lineLimit(1)
        }
        .menuStyle(.borderlessButton)
        .menuIndicator(.hidden)
        .fixedSize()
        .foregroundStyle(.secondary)
        .accessibilityLabel("Symbol")
        .accessibilityValue(current.map(EditorPathBarModel.displayTitle(for:)) ?? "")
        .accessibilityHint("Shows the symbols in this document.")
    }
}

extension ContentView {
    var editorPathBar: some View {
        let tab = viewModel.selectedTab
        let tabID = tab?.id
        let language = currentLanguage
        let sourceKey = "\(tabID?.uuidString ?? "none")|\(tab?.contentRevision ?? 0)|\(tab?.externalContentRevision ?? 0)|\(language)"
        return EditorPathBar(
            fileURL: tab?.fileURL,
            fileName: tab?.name ?? "Untitled",
            projectRoot: projectRootFolderURL,
            caretLine: caretLine,
            symbolSourceKey: sourceKey,
            loadSymbols: { [weak viewModel] in
                // Large virtual documents stay bounded; they get no symbols.
                guard let tab = viewModel?.selectedTab, tab.id == tabID,
                      tab.usesFileBackedStorage != true, !tab.isLoadingContent else { return [] }
                return DocumentSymbolNavigator.symbols(content: tab.document.string(), language: language)
            },
            onOpenFile: { url in _ = viewModel.openFile(url: url) },
            onSelectSymbol: { selectDocumentSymbol($0) }
        )
    }
}

/// A folder's files. Subfolders become submenus, two levels deep, because
/// SwiftUI builds the whole menu tree at once and a deep tree (for example
/// node_modules) would be read from disk in full.
private struct FolderContentsMenu: View {
    let folder: URL
    var depth = 0
    let onOpenFile: (URL) -> Void

    var body: some View {
        let items = EditorPathBarModel.contents(of: folder)
        if items.isEmpty {
            Text("No Files")
        }
        ForEach(items, id: \.url) { item in
            if item.isFolder {
                if depth < 1 {
                    Menu(item.url.lastPathComponent) {
                        FolderContentsMenu(folder: item.url, depth: depth + 1, onOpenFile: onOpenFile)
                    }
                }
            } else {
                Button(item.url.lastPathComponent) { onOpenFile(item.url) }
            }
        }
    }
}
#endif
