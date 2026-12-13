import SwiftUI
#if !os(macOS)
import UniformTypeIdentifiers
#endif

// MARK: - Folder Compare Models

struct FolderComparison: Identifiable {
    let id = UUID()
    let added: [FolderCompareFile]
    let removed: [FolderCompareFile]
    let modified: [FolderCompareFile]
    let unchanged: [FolderCompareFile]

    var totalChanges: Int { added.count + removed.count + modified.count }
}

struct FolderCompareFile: Identifiable, Hashable {
    let relativePath: String
    let leftURL: URL?
    let rightURL: URL?
    let leftModDate: Date?
    let rightModDate: Date?
    var id: String { relativePath }
}

enum FolderCompareFilter: String, CaseIterable {
    case all = "All"
    case added = "Added"
    case removed = "Removed"
    case modified = "Modified"
}

// MARK: - Folder Compare View

struct FolderCompareView: View {
    @Environment(\.dismiss) private var dismiss
    @Environment(\.colorScheme) private var colorScheme

    let onOpenFile: (URL) -> Void
    let onShowDiff: (DocumentDiffPresentation) -> Void

    @State private var leftFolderURL: URL?
    @State private var rightFolderURL: URL?
    @State private var comparison: FolderComparison?
    @State private var isScanning = false
    @State private var scanError: String?
    @State private var searchQuery = ""
    @State private var selectedFilter: FolderCompareFilter = .all
    @State private var selectedFile: FolderCompareFile?

#if !os(macOS)
    // The folder picker returns security-scoped URLs. Access is held while the
    // sheet is open so scanning and per-file diffs can read the folders' files.
    @State private var pendingFolderSelection: Binding<URL?>?
    @State private var isFolderImporterPresented = false
    @State private var accessedFolderURLs: [URL] = []
#endif

    private let pageSize = 50
    @State private var currentPage = 0

    var body: some View {
        NavigationStack {
            VStack(spacing: 0) {
                if comparison == nil {
                    folderSelectionView
                } else {
                    resultsView
                }
            }
            .background(editorSurfaceBackground)
#if os(macOS)
            .toolbarBackground(editorSurfaceBackground, for: .windowToolbar)
            .modifier(MacToolbarVisibilityModifier())
#endif
            .navigationTitle("Folder Compare")
            .toolbar {
                ToolbarItem(placement: .cancellationAction) {
                    Button("Done") { dismiss() }
                }
                if comparison != nil {
                    ToolbarItem(placement: .primaryAction) {
                        Button("New Comparison") {
                            comparison = nil
                            leftFolderURL = nil
                            rightFolderURL = nil
                        }
                    }
                }
            }
        }
#if os(macOS)
        .frame(minWidth: 700, minHeight: 500)
#else
        .presentationDetents([.large])
        .presentationDragIndicator(.visible)
        .fileImporter(isPresented: $isFolderImporterPresented, allowedContentTypes: [.folder]) { result in
            defer { pendingFolderSelection = nil }
            guard case .success(let selected) = result else { return }
            if selected.startAccessingSecurityScopedResource() {
                accessedFolderURLs.append(selected)
            }
            pendingFolderSelection?.wrappedValue = selected
        }
        .onDisappear {
            accessedFolderURLs.forEach { $0.stopAccessingSecurityScopedResource() }
            accessedFolderURLs.removeAll()
        }
#endif
    }

    private var editorSurfaceBackground: Color {
        currentEditorTheme(colorScheme: colorScheme).background
    }

    // MARK: - Folder Selection

    private var folderSelectionView: some View {
        VStack(spacing: 24) {
            Spacer()

            VStack(spacing: 16) {
                folderPickerRow(title: "Left Folder", url: $leftFolderURL)
                folderPickerRow(title: "Right Folder", url: $rightFolderURL)
            }
            .padding(.horizontal, 24)

            if let error = scanError {
                Text(error)
                    .font(.callout)
                    .foregroundStyle(.red)
                    .padding(.horizontal)
            }

            Button(action: startComparison) {
                if isScanning {
                    ProgressView()
                        .controlSize(.small)
                } else {
                    Text("Compare Folders")
                }
            }
            .buttonStyle(.borderedProminent)
            .disabled(leftFolderURL == nil || rightFolderURL == nil || isScanning)
            .controlSize(.large)

            Spacer()
        }
    }

    private func folderPickerRow(title: String, url: Binding<URL?>) -> some View {
        HStack(spacing: 12) {
            Text(title)
                .font(.headline)
                .frame(width: 100, alignment: .leading)
            Text(url.wrappedValue?.lastPathComponent ?? "Not selected")
                .font(.subheadline)
                .foregroundStyle(.secondary)
                .frame(maxWidth: .infinity, alignment: .leading)
            Button("Browse…") {
                selectFolder(url: url)
            }
            .buttonStyle(.bordered)
            .controlSize(.small)
            if url.wrappedValue != nil {
                Button { url.wrappedValue = nil } label: {
                    Image(systemName: "xmark.circle.fill")
                        .foregroundStyle(.secondary)
                }
                .buttonStyle(.plain)
                .accessibilityLabel("Clear")
                .help("Clear")
            }
        }
    }

    private func selectFolder(url: Binding<URL?>) {
        #if os(macOS)
        let panel = NSOpenPanel()
        panel.canChooseDirectories = true
        panel.canChooseFiles = false
        panel.allowsMultipleSelection = false
        panel.canCreateDirectories = false
        panel.begin { response in
            if response == .OK, let selected = panel.url {
                url.wrappedValue = selected
            }
        }
        #else
        pendingFolderSelection = url
        isFolderImporterPresented = true
        #endif
    }

    private func startComparison() {
        guard let left = leftFolderURL, let right = rightFolderURL else { return }
        isScanning = true
        scanError = nil
        Task {
            let result = await Self.scanFolders(left: left, right: right)
            await MainActor.run {
                comparison = result
                isScanning = false
                currentPage = 0
            }
        }
    }

    private static func scanFolders(left: URL, right: URL) async -> FolderComparison {
        await Task.detached(priority: .userInitiated) {
            let didAccessLeft = left.startAccessingSecurityScopedResource()
            let didAccessRight = right.startAccessingSecurityScopedResource()
            defer {
                if didAccessRight { right.stopAccessingSecurityScopedResource() }
                if didAccessLeft { left.stopAccessingSecurityScopedResource() }
            }

            let leftFiles = Self.indexFolderContents(at: left)
            let rightFiles = Self.indexFolderContents(at: right)

            var added: [FolderCompareFile] = []
            var removed: [FolderCompareFile] = []
            var modified: [FolderCompareFile] = []
            var unchanged: [FolderCompareFile] = []
            for (relPath, leftInfo) in leftFiles {
                if let rightInfo = rightFiles[relPath] {
                    let isModified = leftInfo.modDate != rightInfo.modDate
                    let file = FolderCompareFile(
                        relativePath: relPath,
                        leftURL: leftInfo.url,
                        rightURL: rightInfo.url,
                        leftModDate: leftInfo.modDate,
                        rightModDate: rightInfo.modDate
                    )
                    if isModified { modified.append(file) }
                    else { unchanged.append(file) }
                } else {
                    removed.append(FolderCompareFile(
                        relativePath: relPath, leftURL: leftInfo.url, rightURL: nil,
                        leftModDate: leftInfo.modDate, rightModDate: nil
                    ))
                }
            }
            for (relPath, rightInfo) in rightFiles where !leftFiles.keys.contains(relPath) {
                added.append(FolderCompareFile(
                    relativePath: relPath, leftURL: nil, rightURL: rightInfo.url,
                    leftModDate: nil, rightModDate: rightInfo.modDate
                ))
            }

            let sortKey: (FolderCompareFile) -> String = { $0.relativePath }
            return FolderComparison(
                added: added.sorted { sortKey($0) < sortKey($1) },
                removed: removed.sorted { sortKey($0) < sortKey($1) },
                modified: modified.sorted { sortKey($0) < sortKey($1) },
                unchanged: unchanged.sorted { sortKey($0) < sortKey($1) }
            )
        }.value
    }

    struct FileInfo {
        let url: URL
        let modDate: Date?
    }

    nonisolated static func indexFolderContents(at root: URL) -> [String: FileInfo] {
        let fm = FileManager.default
        let rootPath = root.standardizedFileURL.path
        var result: [String: FileInfo] = [:]
        guard let enumerator = fm.enumerator(
            at: root, includingPropertiesForKeys: [.contentModificationDateKey],
            options: [.skipsHiddenFiles, .skipsPackageDescendants]
        ) else { return result }
        for case let fileURL as URL in enumerator {
            var isDir: ObjCBool = false
            guard fm.fileExists(atPath: fileURL.path, isDirectory: &isDir), !isDir.boolValue else { continue }
            let filePath = fileURL.standardizedFileURL.path
            guard filePath.hasPrefix(rootPath) else { continue }
            let relPath = String(filePath.dropFirst(rootPath.count + 1))
            let modDate = try? fileURL.resourceValues(forKeys: [.contentModificationDateKey]).contentModificationDate
            result[relPath] = FileInfo(url: fileURL, modDate: modDate)
        }
        return result
    }

    // MARK: - Results UI

    private var resultsView: some View {
        VStack(spacing: 0) {
            summaryHeader
            filterAndSearchBar
            fileList
        }
    }

    private var summaryHeader: some View {
        guard let c = comparison else { return AnyView(EmptyView()) }
        return AnyView(
            HStack(spacing: 16) {
                statBadge(count: c.added.count, label: "Added", color: .green)
                statBadge(count: c.removed.count, label: "Removed", color: .red)
                statBadge(count: c.modified.count, label: "Modified", color: .orange)
                statBadge(count: c.unchanged.count, label: "Unchanged", color: .secondary)
                Spacer()
                Text(String.localizedStringWithFormat(
                    c.totalChanges == 1
                        ? NSLocalizedString("%lld change", comment: "Folder compare change count")
                        : NSLocalizedString("%lld changes", comment: "Folder compare change count"),
                    Int64(c.totalChanges)
                ))
                    .font(.caption)
                    .foregroundStyle(.secondary)
            }
            .padding(.horizontal, 16)
            .padding(.vertical, 10)
            .background(editorSurfaceBackground.opacity(0.9))
        )
    }

    private func statBadge(count: Int, label: String, color: Color) -> some View {
        HStack(spacing: 4) {
            Text("\(count)")
                .font(.subheadline.monospacedDigit().weight(.bold))
                .foregroundStyle(color)
            Text(label)
                .font(.caption)
                .foregroundStyle(.secondary)
        }
        .padding(.horizontal, 8)
        .padding(.vertical, 4)
        .background(color.opacity(0.1), in: Capsule())
    }

    private var filterAndSearchBar: some View {
        HStack(spacing: 8) {
            Picker("Filter", selection: $selectedFilter) {
                ForEach(FolderCompareFilter.allCases, id: \.self) { f in
                    Text(f.rawValue).tag(f)
                }
            }
            .pickerStyle(.segmented)
            .labelsHidden()

            HStack(spacing: 4) {
                Image(systemName: "magnifyingglass")
                    .foregroundStyle(.secondary)
                    .font(.caption)
                TextField("Filter files…", text: $searchQuery)
                    .textFieldStyle(.plain)
                    .font(.subheadline)
            }
            .padding(.horizontal, 8)
            .padding(.vertical, 4)
            .background(Color.secondary.opacity(0.1), in: RoundedRectangle(cornerRadius: 6))
            .frame(maxWidth: 220)
        }
        .padding(.horizontal, 16)
        .padding(.vertical, 8)
    }

    private var filteredFiles: [FolderCompareFile] {
        guard let c = comparison else { return [] }
        var files: [FolderCompareFile] = []
        switch selectedFilter {
        case .all:
            files = c.added + c.removed + c.modified
        case .added: files = c.added
        case .removed: files = c.removed
        case .modified: files = c.modified
        }
        if !searchQuery.isEmpty {
            files = files.filter { $0.relativePath.localizedCaseInsensitiveContains(searchQuery) }
        }
        return files
    }

    private var fileList: some View {
        let files = filteredFiles
        let pageFiles = Array(files.prefix((currentPage + 1) * pageSize))

        return Group {
            if files.isEmpty {
                ContentUnavailableView("No files match", systemImage: "magnifyingglass")
            } else {
                List {
                    ForEach(pageFiles) { file in
                        fileRow(file)
                    }
                    if pageFiles.count < files.count {
                        Button("Show more... (\(files.count - pageFiles.count) remaining)") {
                            currentPage += 1
                        }
                        .buttonStyle(.plain)
                        .font(.subheadline)
                        .frame(maxWidth: .infinity, alignment: .center)
                        .padding(.vertical, 8)
                    }
                }
                .listStyle(.plain)
                .scrollContentBackground(.hidden)
                .background(Color.clear)
            }
        }
    }

    private func fileRow(_ file: FolderCompareFile) -> some View {
        let isAdded = comparison?.added.contains(file) ?? false
        let isRemoved = comparison?.removed.contains(file) ?? false
        let isModified = comparison?.modified.contains(file) ?? false
        let statusColor: Color = isAdded ? .green : isRemoved ? .red : isModified ? .orange : .secondary
        let statusIcon = isAdded ? "plus.circle" : isRemoved ? "minus.circle" : isModified ? "pencil.circle" : "checkmark.circle"

        return Button {
            if isModified, let leftURL = file.leftURL, let rightURL = file.rightURL {
                selectedFile = file
                compareFiles(file, leftURL: leftURL, rightURL: rightURL)
            } else if let singleURL = file.leftURL ?? file.rightURL {
                openFile(singleURL)
            }
        } label: {
            HStack(spacing: 10) {
                Image(systemName: statusIcon)
                    .foregroundStyle(statusColor)
                    .font(.subheadline)
                Text(file.relativePath)
                    .font(.subheadline.monospacedDigit())
                    .lineLimit(1)
                Spacer()
                if isAdded || isRemoved {
                    Text(isAdded ? "Added" : "Removed")
                        .font(.caption)
                        .foregroundStyle(.secondary)
                }
            }
        }
        .buttonStyle(.plain)
#if !os(macOS)
        // Files opened from here would lose access once the folder scope is
        // released, so only diffs are offered on iPhone and iPad.
        .disabled(!isModified)
#endif
    }

    // MARK: - File Actions

    private func compareFiles(_ file: FolderCompareFile, leftURL: URL, rightURL: URL) {
        let relativePath = file.relativePath
        Task {
            let presentation = await Self.compareFilePresentation(
                relativePath: relativePath,
                leftURL: leftURL,
                rightURL: rightURL
            )
            await MainActor.run {
                onShowDiff(presentation)
#if !os(macOS)
                // The diff opens in the editor area, which this full-height sheet covers.
                dismiss()
#endif
            }
        }
    }

    private nonisolated static func compareFilePresentation(
        relativePath: String,
        leftURL: URL,
        rightURL: URL
    ) async -> DocumentDiffPresentation {
        await Task.detached(priority: .userInitiated) {
            let didAccessLeft = leftURL.startAccessingSecurityScopedResource()
            let didAccessRight = rightURL.startAccessingSecurityScopedResource()
            defer {
                if didAccessRight { rightURL.stopAccessingSecurityScopedResource() }
                if didAccessLeft { leftURL.stopAccessingSecurityScopedResource() }
            }

            if let skippedDiff = Self.largeFileSkippedDiff(leftURL: leftURL, rightURL: rightURL) {
                return DocumentDiffPresentation(
                    title: relativePath,
                    leftTitle: leftURL.lastPathComponent,
                    rightTitle: rightURL.lastPathComponent,
                    diff: skippedDiff
                )
            }

            let leftContent = Self.compareFileText(from: leftURL)
            let rightContent = Self.compareFileText(from: rightURL)
            let diff = DocumentDiffBuilder.build(leftContent: leftContent, rightContent: rightContent)
            return DocumentDiffPresentation(
                title: relativePath,
                leftTitle: leftURL.lastPathComponent,
                rightTitle: rightURL.lastPathComponent,
                diff: diff
            )
        }.value
    }

    private nonisolated static func largeFileSkippedDiff(leftURL: URL, rightURL: URL) -> DocumentDiff? {
        let limit = 2_500_000
        let leftSize = fileSize(leftURL)
        let rightSize = fileSize(rightURL)
        guard max(leftSize, rightSize) > limit else { return nil }
        let message = "Large file diff skipped to keep the app responsive. Left: \(byteCount(leftSize)), Right: \(byteCount(rightSize))."
        return DocumentDiff(
            rows: [
                DocumentDiff.Row(
                    id: 0,
                    leftLineNumber: nil,
                    rightLineNumber: nil,
                    leftText: "",
                    rightText: message,
                    kind: .changed
                )
            ],
            hunks: [DocumentDiff.Hunk(id: 0, startRowID: 0, rowCount: 1)]
        )
    }

    private nonisolated static func fileSize(_ url: URL) -> Int {
        let values = try? url.resourceValues(forKeys: [.fileSizeKey])
        return values?.fileSize ?? 0
    }

    private nonisolated static func byteCount(_ bytes: Int) -> String {
        ByteCountFormatter.string(fromByteCount: Int64(bytes), countStyle: .file)
    }

    private nonisolated static func compareFileText(from url: URL) -> String {
        (try? String(contentsOf: url, encoding: .utf8)) ?? ""
    }

    private func openFile(_ url: URL) {
        onOpenFile(url)
    }
}
