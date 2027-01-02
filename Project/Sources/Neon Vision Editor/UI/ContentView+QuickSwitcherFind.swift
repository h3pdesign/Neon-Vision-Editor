import SwiftUI

struct FindInFilesReplacementPreview: Identifiable {
    let id = UUID()
    let matches: [FindInFilesMatch]
    let query: String
    let replacement: String
    let options: ProjectSearchOptions

    var matchCount: Int { matches.count }
    var fileCount: Int { Set(matches.map { $0.fileURL.standardizedFileURL.path }).count }
}

/// Holds Quick Open's recent files between query keystrokes. Loading them
/// reads preferences, checks each path on disk, and resolves bookmarks, so it
/// only reruns when the recents change or the switcher is opened again.
final class QuickSwitcherRecentFilesCache {
    private var token: UUID?
    private var items: [RecentFilesStore.Item] = []

    func items(for token: UUID) -> [RecentFilesStore.Item] {
        if self.token != token {
            items = RecentFilesStore.items(limit: 12)
            self.token = token
        }
        return items
    }

    func invalidate() {
        token = nil
    }
}

// MARK: - Quick Switcher, Compare, and Find in Files

extension ContentView {
    // MARK: - Navigation Sources

    var currentDocumentTextForNavigation: String {
        currentContentBinding.wrappedValue
    }

    var currentDocumentLineCount: Int {
        Self.lineCount(for: currentDocumentTextForNavigation)
    }

    var currentCaretLineNumber: Int? {
        let status = caretStatus
        guard let range = status.range(of: "Ln ") else { return nil }
        let suffix = status[range.upperBound...]
        let digits = suffix.prefix { $0.isNumber }
        return Int(digits)
    }

    var documentSymbols: [DocumentSymbolItem] {
        DocumentSymbolNavigator.symbols(content: currentDocumentTextForNavigation, language: currentLanguage)
    }

    var filteredDocumentSymbols: [DocumentSymbolItem] {
        let query = goToSymbolQuery.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !query.isEmpty else { return goToSymbolItems }
        return goToSymbolItems.filter { item in
            item.title.localizedCaseInsensitiveContains(query)
                || (item.line.map { String($0).contains(query) } ?? false)
        }
    }

    var quickSwitcherItems: [QuickFileSwitcherPanel.Item] {
        let recentFiles = quickSwitcherRecentFilesCache.items(for: recentFilesRefreshToken)
        var items: [QuickFileSwitcherPanel.Item] = []
        let fileURLSet = Set(viewModel.tabs.compactMap { $0.fileURL?.standardizedFileURL.path })
        let commandItems: [QuickFileSwitcherPanel.Item] = [
            .init(id: "cmd:new_tab", title: "New Tab", subtitle: "Create a new empty tab", isPinned: false, canTogglePin: false),
            .init(id: "cmd:open_file", title: "Open File", subtitle: "Open files from disk", isPinned: false, canTogglePin: false),
            .init(id: "cmd:save_file", title: "Save", subtitle: "Save current tab", isPinned: false, canTogglePin: false),
            .init(id: "cmd:save_as", title: "Save As", subtitle: "Save current tab to a new file", isPinned: false, canTogglePin: false),
            .init(id: "cmd:find_replace", title: "Find and Replace", subtitle: "Search and replace in current document", isPinned: false, canTogglePin: false),
            .init(id: "cmd:find_in_files", title: "Find in Files", subtitle: "Search across project files", isPinned: false, canTogglePin: false),
            .init(id: "cmd:goto_line", title: "Go to Line", subtitle: "Jump to a line in the current document", isPinned: false, canTogglePin: false),
            .init(id: "cmd:goto_symbol", title: "Go to Symbol", subtitle: "Jump to a symbol in the current document", isPinned: false, canTogglePin: false),
            .init(id: "cmd:compare_disk", title: "Compare with Disk", subtitle: "Compare current tab against the saved file", isPinned: false, canTogglePin: false),
            .init(id: "cmd:compare_tabs", title: "Compare Open Tabs", subtitle: "Compare current tab with another open tab", isPinned: false, canTogglePin: false),
            .init(id: "cmd:toggle_sidebar", title: "Toggle Sidebar", subtitle: "Show or hide the outline sidebar", isPinned: false, canTogglePin: false),
            .init(id: "cmd:open_plist_structure", title: "Open plist Structure", subtitle: "Switch to structured plist mode when a plist is active", isPinned: false, canTogglePin: false),
            .init(id: "cmd:duplicate_line", title: "Duplicate Line", subtitle: "Duplicate the current line or selection", isPinned: false, canTogglePin: false),
            .init(id: "cmd:move_line_up", title: "Move Line Up", subtitle: "Move the current line or selected lines upward", isPinned: false, canTogglePin: false),
            .init(id: "cmd:move_line_down", title: "Move Line Down", subtitle: "Move the current line or selected lines downward", isPinned: false, canTogglePin: false),
            .init(id: "cmd:delete_line", title: "Delete Line", subtitle: "Delete the current line", isPinned: false, canTogglePin: false),
            .init(id: "cmd:toggle_comment", title: "Toggle Comment", subtitle: "Comment or uncomment the current line or selection", isPinned: false, canTogglePin: false),
            .init(id: "cmd:uppercase", title: "Convert to Uppercase", subtitle: "Convert selection to uppercase", isPinned: false, canTogglePin: false),
            .init(id: "cmd:lowercase", title: "Convert to Lowercase", subtitle: "Convert selection to lowercase", isPinned: false, canTogglePin: false),
            .init(id: "cmd:copy_reference", title: "Copy Editor Reference", subtitle: "Copy the current file, line, and column", isPinned: false, canTogglePin: false),
            .init(id: "cmd:sort_lines", title: "Sort Lines", subtitle: "Sort selected lines alphabetically", isPinned: false, canTogglePin: false),
            .init(id: "cmd:sort_unique_lines", title: "Sort and Deduplicate Lines", subtitle: "Sort lines and remove duplicate entries", isPinned: false, canTogglePin: false),
            .init(id: "cmd:reverse_lines", title: "Reverse Lines", subtitle: "Reverse the order of the selected lines", isPinned: false, canTogglePin: false),
            .init(id: "cmd:remove_duplicate_lines", title: "Remove Duplicate Lines", subtitle: "Remove repeated lines and keep their order", isPinned: false, canTogglePin: false),
            .init(id: "cmd:remove_blank_lines", title: "Remove Blank Lines", subtitle: "Remove empty and whitespace-only lines", isPinned: false, canTogglePin: false),
            .init(id: "cmd:title_case", title: "Convert to Title Case", subtitle: "Capitalize each word of the selection", isPinned: false, canTogglePin: false),
            .init(id: "cmd:camel_case", title: "Convert to camelCase", subtitle: "Convert the selection or the word at the caret", isPinned: false, canTogglePin: false),
            .init(id: "cmd:snake_case", title: "Convert to snake_case", subtitle: "Convert the selection or the word at the caret", isPinned: false, canTogglePin: false),
            .init(id: "cmd:kebab_case", title: "Convert to kebab-case", subtitle: "Convert the selection or the word at the caret", isPinned: false, canTogglePin: false),
            .init(id: "cmd:base64_encode", title: "Base64 Encode", subtitle: "Encode the selection or the current line as Base64", isPinned: false, canTogglePin: false),
            .init(id: "cmd:base64_decode", title: "Base64 Decode", subtitle: "Decode Base64 in the selection or the current line", isPinned: false, canTogglePin: false),
            .init(id: "cmd:url_encode", title: "URL Encode", subtitle: "Percent-encode the selection or the current line", isPinned: false, canTogglePin: false),
            .init(id: "cmd:url_decode", title: "URL Decode", subtitle: "Decode percent-encoding in the selection or the current line", isPinned: false, canTogglePin: false),
            .init(id: "cmd:indent_spaces", title: "Convert Indentation to Spaces", subtitle: "Replace leading tabs, using the indent width", isPinned: false, canTogglePin: false),
            .init(id: "cmd:indent_tabs", title: "Convert Indentation to Tabs", subtitle: "Replace leading spaces, using the indent width", isPinned: false, canTogglePin: false),
            .init(id: "cmd:trim_whitespace", title: "Trim Trailing Whitespace", subtitle: "Remove trailing whitespace from all lines", isPinned: false, canTogglePin: false),
            .init(id: "cmd:join_lines", title: "Join Lines", subtitle: "Join selected lines into a single line", isPinned: false, canTogglePin: false),
            .init(id: "cmd:folder_compare", title: "Folder Compare…", subtitle: "Compare two folders and review changes", isPinned: false, canTogglePin: false),
            .init(id: "cmd:toggle_git_changes", title: "Toggle Git Changes", subtitle: "Show or hide the Git changes editor", isPinned: false, canTogglePin: false),
            .init(id: "cmd:open_diagnostics", title: "Open Diagnostics", subtitle: "Open local troubleshooting and performance details", isPinned: false, canTogglePin: false),
            .init(id: "cmd:toggle_preview", title: "Toggle Preview", subtitle: "Show or hide the current document preview", isPinned: false, canTogglePin: false),
            .init(id: "cmd:toggle_markdown_cards", title: "Toggle Markdown Project Cards", subtitle: "Show or hide the project Markdown card panel", isPinned: false, canTogglePin: false),
            .init(id: "cmd:preset_balanced", title: "Performance: Balanced", subtitle: "Use the default editor responsiveness preset", isPinned: false, canTogglePin: false),
            .init(id: "cmd:preset_large_files", title: "Performance: Large Files", subtitle: "Prioritize responsiveness for large documents", isPinned: false, canTogglePin: false),
            .init(id: "cmd:preset_battery", title: "Performance: Battery", subtitle: "Reduce background work for lower power use", isPinned: false, canTogglePin: false)
        ]
        items.append(contentsOf: commandItems)

        for tab in viewModel.tabs {
            let subtitle = tab.fileURL?.path ?? "Open tab"
            items.append(
                QuickFileSwitcherPanel.Item(
                    id: "tab:\(tab.id.uuidString)",
                    title: tab.name,
                    subtitle: subtitle,
                    isPinned: false,
                    canTogglePin: false,
                    isDirty: tab.isDirty,
                    isCurrent: tab.id == viewModel.selectedTabID
                )
            )
        }

        // Tracks appended "file:" IDs so project-file deduplication stays O(1)
        // per entry instead of rescanning `items` for every indexed file.
        var fileItemIDs = Set<String>()
        for recent in recentFiles {
            let standardized = recent.url.standardizedFileURL.path
            if fileURLSet.contains(standardized) { continue }
            fileItemIDs.insert("file:\(standardized)")
            items.append(
                QuickFileSwitcherPanel.Item(
                    id: "file:\(standardized)",
                    title: recent.title,
                    subtitle: recent.subtitle,
                    isPinned: recent.isPinned,
                    canTogglePin: true
                )
            )
        }

        if projectFileIndexSnapshot.entries.isEmpty {
            for url in quickSwitcherProjectFileURLs {
                let standardized = url.standardizedFileURL.path
                if fileURLSet.contains(standardized) { continue }
                guard fileItemIDs.insert("file:\(standardized)").inserted else { continue }
                items.append(
                    QuickFileSwitcherPanel.Item(
                        id: "file:\(standardized)",
                        title: url.lastPathComponent,
                        subtitle: standardized,
                        isPinned: false,
                        canTogglePin: true
                    )
                )
            }
        } else {
            for entry in projectFileIndexSnapshot.entries {
                let standardized = entry.standardizedPath
                let subtitle = entry.relativePath == entry.displayName ? standardized : entry.relativePath
                if fileURLSet.contains(standardized) { continue }
                guard fileItemIDs.insert("file:\(standardized)").inserted else { continue }
                items.append(
                    QuickFileSwitcherPanel.Item(
                        id: "file:\(standardized)",
                        title: entry.displayName,
                        subtitle: subtitle,
                        isPinned: false,
                        canTogglePin: true
                    )
                )
            }
        }

        // Resolve recency once instead of scanning the recents list per sort comparison.
        let recencyScores = Dictionary(
            quickSwitcherRecentItemIDs.enumerated().map { ($0.element, max(0, 120 - ($0.offset * 5))) },
            uniquingKeysWith: { first, _ in first }
        )
        // "Name.swift:12" finds the file; ":12" is a line in this document.
        let (query, reference) = EditorLineReference.split(query: quickSwitcherQuery)
        if let reference {
            if query.isEmpty {
                let place = [reference.line, reference.column].compactMap { $0 }.map(String.init).joined(separator: ":")
                return [.init(id: "goto:\(place)", title: "Go to Line \(place)", subtitle: "Jump to a line in the current document", isPinned: false, canTogglePin: false)]
            }
            items.removeAll { $0.id.hasPrefix("cmd:") }
        }
        if query.isEmpty {
            return Array(
                items
                    .sorted {
                        let leftPinned = $0.isPinned ? 1 : 0
                        let rightPinned = $1.isPinned ? 1 : 0
                        if leftPinned != rightPinned {
                            return leftPinned > rightPinned
                        }
                        return recencyScores[$0.id, default: 0] > recencyScores[$1.id, default: 0]
                    }
                    .prefix(300)
            )
        }

        // One word matches only where its letters appear in order, so most
        // files of a large project are ruled out without scoring them.
        let word = quickSwitcherQueryTokens(for: query).count == 1 ? query.lowercased() : nil
        var matches = items.compactMap { item -> (QuickFileSwitcherPanel.Item, Int)? in
            if let word, !Self.mayFuzzyMatch(word, item.title), !Self.mayFuzzyMatch(word, item.subtitle) { return nil }
            guard let score = quickSwitcherMatchScore(for: item, query: query) else { return nil }
            let pinBoost = item.isPinned ? 400 : 0
            return (item, score + recencyScores[item.id, default: 0] + pinBoost)
        }
        // Names are compared only for the matches that can still be shown.
        if matches.count > 300 {
            let cutoff = matches.map(\.1).sorted(by: >)[299]
            matches.removeAll { $0.1 < cutoff }
        }
        let ranked = matches.sorted {
            if $0.1 == $1.1 {
                return $0.0.title.localizedCaseInsensitiveCompare($1.0.title) == .orderedAscending
            }
            return $0.1 > $1.1
        }

        return Array(ranked.prefix(300).map(\.0))
    }

    var quickSwitcherStatusMessage: String {
        guard projectRootFolderURL != nil else { return NSLocalizedString("No project folder is open.", comment: "Quick Open status") }
        if isProjectFileIndexing {
            if projectFileIndexSnapshot.entries.isEmpty {
                return NSLocalizedString("Indexing project files for Quick Open…", comment: "Quick Open status")
            }
            return NSLocalizedString("Refreshing indexed project files…", comment: "Quick Open status")
        }
        if !projectFileIndexSnapshot.entries.isEmpty {
            let fileCount = projectFileIndexSnapshot.entries.count
            let format = NSLocalizedString("Using indexed project files (%lld).", comment: "Quick Open status")
            return String.localizedStringWithFormat(format, Int64(fileCount))
        }
        if !quickSwitcherProjectFileURLs.isEmpty {
            return NSLocalizedString("Using the current project tree until indexing is available.", comment: "Quick Open status")
        }
        return NSLocalizedString("Project files will appear here after the folder is indexed.", comment: "Quick Open status")
    }

    var comparableOpenTabs: [TabData] {
        guard let selectedID = viewModel.selectedTab?.id else { return [] }
#if os(macOS)
        // Each native tab is a window with its own model; offer the documents
        // of the whole tab group, not only this window's.
        _ = nativeTabGroupRevision
        return MacDocumentWindowTabs.shared.openDocuments(inGroupOf: viewModel).filter { $0.id != selectedID }
#else
        return viewModel.tabs.filter { $0.id != selectedID }
#endif
    }

    var compareSheetBackgroundStyle: AnyShapeStyle {
#if os(macOS)
        if enableTranslucentWindow {
            switch macTranslucencyModeRaw {
            case "subtle":
                return AnyShapeStyle(Material.thickMaterial.opacity(0.86))
            case "vibrant":
                return AnyShapeStyle(Material.ultraThinMaterial.opacity(0.76))
            default:
                return AnyShapeStyle(Material.regularMaterial.opacity(0.82))
            }
        }
        return AnyShapeStyle(Color(nsColor: .windowBackgroundColor))
#else
        if enableTranslucentWindow {
            return AnyShapeStyle(Material.ultraThinMaterial)
        }
        return AnyShapeStyle(Color(uiColor: .systemBackground))
#endif
    }

    // MARK: - Quick Switcher Items and Commands

    func selectQuickSwitcherItem(_ item: QuickFileSwitcherPanel.Item) {
        if item.id.hasPrefix("goto:") {
            if let reference = EditorLineReference(String(item.id.dropFirst(5))) {
                submitGoToLine(reference.line, column: reference.column)
            }
            return
        }
        rememberQuickSwitcherSelection(item.id)
        if item.id.hasPrefix("cmd:") {
            performQuickSwitcherCommand(item.id)
            return
        }
        if item.id.hasPrefix("tab:") {
            let raw = String(item.id.dropFirst(4))
            if let id = UUID(uuidString: raw) {
                viewModel.selectTab(id: id)
                if let reference = EditorLineReference.split(query: quickSwitcherQuery).reference {
                    if let fileURL = viewModel.selectedTab?.fileURL {
                        openQuickSwitcherFile(fileURL)
                    } else {
                        submitGoToLine(reference.line, column: reference.column)
                    }
                }
            }
            return
        }
        if item.id.hasPrefix("file:") {
            let path = String(item.id.dropFirst(5))
            openQuickSwitcherFile(URL(fileURLWithPath: path))
        }
    }

    /// Opens the file at the place typed after its name, as in "Name.swift:12".
    private func openQuickSwitcherFile(_ url: URL) {
        guard let reference = EditorLineReference.split(query: quickSwitcherQuery).reference else {
            openProjectFile(url: url)
            return
        }
        var userInfo: [String: Any] = [:]
        userInfo[EditorCommandUserInfo.column] = reference.column
        openProjectFile(at: url, revealing: .moveCursorToLine, object: reference.line, userInfo: userInfo)
    }

    func toggleQuickSwitcherPin(_ item: QuickFileSwitcherPanel.Item) {
        guard item.canTogglePin, item.id.hasPrefix("file:") else { return }
        let path = String(item.id.dropFirst(5))
        RecentFilesStore.togglePinned(URL(fileURLWithPath: path))
        recentFilesRefreshToken = UUID()
    }

    var canCreateCodeSnapshot: Bool {
        !normalizedCodeSnapshotSelection().isEmpty
    }

    func presentCodeSnapshotComposer() {
        let selection = normalizedCodeSnapshotSelection()
        guard !selection.isEmpty else { return }
        let title = viewModel.selectedTab?.name ?? "Code Snapshot"
        codeSnapshotPayload = CodeSnapshotPayload(
            title: title,
            language: currentLanguage,
            text: selection
        )
    }

    func normalizedCodeSnapshotSelection() -> String {
        currentSelectionSnapshotText.trimmingCharacters(in: .whitespacesAndNewlines)
    }

    func performQuickSwitcherCommand(_ commandID: String) {
        switch commandID {
        case "cmd:new_tab":
            viewModel.addNewTab()
        case "cmd:open_file":
            openFileFromToolbar()
        case "cmd:save_file":
            saveCurrentTabFromToolbar()
        case "cmd:save_as":
            saveCurrentTabAsFromToolbar()
        case "cmd:find_replace":
            showFindReplace = true
        case "cmd:find_in_files":
            showFindInFiles = true
        case "cmd:goto_line":
            goToLineInput = currentCaretLineNumber.map(String.init) ?? ""
            showGoToLine = true
        case "cmd:goto_symbol":
            goToSymbolQuery = ""
            goToSymbolItems = documentSymbols
            showGoToSymbol = true
        case "cmd:compare_disk":
            compareCurrentTabAgainstDisk()
        case "cmd:compare_tabs":
            presentCompareTabsPicker()
        case "cmd:toggle_sidebar":
            viewModel.showSidebar.toggle()
        case "cmd:open_plist_structure":
            if isPlistDocument {
                plistViewMode = .structure
            } else {
                findStatusMessage = NSLocalizedString("Open a plist document to use structured plist mode.", comment: "Find status")
            }
        case "cmd:duplicate_line":
            duplicateCurrentLine()
        case "cmd:move_line_up":
            moveSelectedLines(.up)
        case "cmd:move_line_down":
            moveSelectedLines(.down)
        case "cmd:delete_line":
            deleteCurrentLine()
        case "cmd:toggle_comment":
            toggleLineComment()
        case "cmd:uppercase":
            convertSelectionCase(to: .upper)
        case "cmd:lowercase":
            convertSelectionCase(to: .lower)
        case "cmd:copy_reference":
            copyCurrentEditorReference()
        case "cmd:sort_lines":
            sortSelectedLines()
        case "cmd:sort_unique_lines":
            sortSelectedLinesUniquely()
        case "cmd:reverse_lines":
            transformSelectedLinesOrDocument(.reverse)
        case "cmd:remove_duplicate_lines":
            transformSelectedLinesOrDocument(.removeDuplicates)
        case "cmd:remove_blank_lines":
            transformSelectedLinesOrDocument(.removeBlankLines)
        case "cmd:title_case":
            transformSelectedLines(.titleCase)
        case "cmd:camel_case":
            transformSelectedLines(.camelCase)
        case "cmd:snake_case":
            transformSelectedLines(.snakeCase)
        case "cmd:kebab_case":
            transformSelectedLines(.kebabCase)
        case "cmd:base64_encode":
            transformSelectedLines(.base64Encode)
        case "cmd:base64_decode":
            transformSelectedLines(.base64Decode)
        case "cmd:url_encode":
            transformSelectedLines(.urlEncode)
        case "cmd:url_decode":
            transformSelectedLines(.urlDecode)
        case "cmd:indent_spaces":
            transformSelectedLinesOrDocument(.indentWithSpaces)
        case "cmd:indent_tabs":
            transformSelectedLinesOrDocument(.indentWithTabs)
        case "cmd:trim_whitespace":
            trimTrailingWhitespaceInDocument()
        case "cmd:join_lines":
            joinSelectedLines()
        case "cmd:focus_mode":
            focusModeEnabled.toggle()
        case "cmd:folder_compare":
            showFolderCompare = true
        case "cmd:toggle_git_changes":
            showGitChangesEditor.toggle()
        case "cmd:open_diagnostics":
            showSettingsSheet = true
        case "cmd:toggle_preview":
            togglePreviewFromToolbar()
        case "cmd:toggle_markdown_cards":
            guard projectRootFolderURL != nil, isMarkdownPreviewDocument else { return }
            toggleMarkdownProjectPreviewFromToolbar()
        case "cmd:preset_balanced":
            performancePresetRaw = PerformancePreset.balanced.rawValue
        case "cmd:preset_large_files":
            performancePresetRaw = PerformancePreset.largeFiles.rawValue
        case "cmd:preset_battery":
            performancePresetRaw = PerformancePreset.battery.rawValue
        default:
            break
        }
    }

    // MARK: - Diff and Split Editor Commands

    func compareCurrentTabAgainstDisk() {
        guard let tab = viewModel.selectedTab, tab.fileURL != nil else { return }
        Task {
            guard let snapshot = await viewModel.compareCurrentTabAgainstDiskSnapshot(tabID: tab.id) else { return }
            await presentDocumentDiff(snapshot)
        }
    }

    @MainActor
    func presentCompareTabsPicker() {
        guard viewModel.selectedTab != nil else { return }
        showCompareTabsPicker = true
    }

    @MainActor
    func compareSelectedTab(with tabID: UUID) {
        guard let selected = viewModel.selectedTab, let other = tabForID(tabID),
              let snapshot = EditorViewModel.compareTabsSnapshot(left: selected, right: other) else { return }
        showCompareTabsPicker = false
        let ignoresWhitespace = UserDefaults.standard.bool(forKey: DocumentDiffPresentation.ignoresWhitespaceDefaultsKey)
        Task { @MainActor in
            let presentation = await Task.detached(priority: .userInitiated) {
                DocumentDiffPresentation.make(
                    title: snapshot.title,
                    leftTitle: snapshot.leftTitle,
                    rightTitle: snapshot.rightTitle,
                    leftContent: snapshot.leftContent,
                    rightContent: snapshot.rightContent,
                    ignoresWhitespace: ignoresWhitespace
                )
            }.value
            await Task.yield()
            editorDiffPresentation = presentation
#if os(iOS) || os(visionOS)
            dismissKeyboard()
#endif
        }
    }

    var canOpenSplitEditor: Bool {
        viewModel.selectedTab != nil && comparableOpenTabs.isEmpty == false
    }

    func toggleSplitEditorFromToolbar() {
        if splitSecondaryTabID != nil {
            splitSecondaryTabID = nil
            return
        }
        let candidates = comparableOpenTabs
        if candidates.count == 1 {
            splitSecondaryTabID = candidates[0].id
        } else {
            // Several documents to choose from, or none: the picker explains.
            showSplitTabPicker = true
        }
    }

    @MainActor
    func openSplitEditor(with tabID: UUID) {
        showSplitTabPicker = false
        guard tabID != viewModel.selectedTabID, tabForID(tabID) != nil else { return }
        splitSecondaryTabID = tabID
    }

    @MainActor
    func presentDocumentDiff(_ snapshot: EditorViewModel.DocumentComparisonSnapshot) async {
        let ignoresWhitespace = UserDefaults.standard.bool(forKey: DocumentDiffPresentation.ignoresWhitespaceDefaultsKey)
        editorDiffPresentation = await Task.detached(priority: .userInitiated) {
            DocumentDiffPresentation.make(
                title: snapshot.title,
                leftTitle: snapshot.leftTitle,
                rightTitle: snapshot.rightTitle,
                leftContent: snapshot.leftContent,
                rightContent: snapshot.rightContent,
                ignoresWhitespace: ignoresWhitespace
            )
        }.value
#if os(iOS) || os(visionOS)
        dismissKeyboard()
#endif
    }

    func submitGoToLine(_ line: Int, column: Int? = nil) {
        guard line > 0 else { return }
        var userInfo: [String: Any] = [:]
        userInfo[EditorCommandUserInfo.column] = column
#if os(macOS)
        if let hostWindowNumber {
            userInfo[EditorCommandUserInfo.windowNumber] = hostWindowNumber
        }
#endif
        DispatchQueue.main.async {
            NotificationCenter.default.post(name: .moveCursorToLine, object: line, userInfo: userInfo)
        }
    }

    func selectDocumentSymbol(_ item: DocumentSymbolItem) {
        guard let line = item.line, line > 0 else { return }
        submitGoToLine(line)
    }

    func rememberQuickSwitcherSelection(_ itemID: String) {
        quickSwitcherRecentItemIDs.removeAll { $0 == itemID }
        quickSwitcherRecentItemIDs.insert(itemID, at: 0)
        if quickSwitcherRecentItemIDs.count > 30 {
            quickSwitcherRecentItemIDs = Array(quickSwitcherRecentItemIDs.prefix(30))
        }
        UserDefaults.standard.set(quickSwitcherRecentItemIDs, forKey: quickSwitcherRecentsDefaultsKey)
    }

    func quickSwitcherPathComponents(for item: QuickFileSwitcherPanel.Item) -> [String] {
        item.subtitle
            .split(separator: "/")
            .map { String($0).lowercased() }
            .filter { !$0.isEmpty }
    }

    func quickSwitcherTitleStem(for item: QuickFileSwitcherPanel.Item) -> String {
        URL(fileURLWithPath: item.title).deletingPathExtension().lastPathComponent.lowercased()
    }

    func quickSwitcherTokenPrefixScore(for query: String, in value: String, score: Int) -> Int? {
        let separators = CharacterSet.alphanumerics.inverted
        let tokens = value
            .components(separatedBy: separators)
            .filter { !$0.isEmpty }
        return tokens.contains(where: { $0.hasPrefix(query) }) ? score : nil
    }

    func quickSwitcherQueryTokens(for query: String) -> [String] {
        query
            .lowercased()
            .split(whereSeparator: { $0.isWhitespace || $0 == "/" || $0 == "_" || $0 == "-" || $0 == "." })
            .map(String.init)
            .filter { !$0.isEmpty }
    }

    func quickSwitcherMultiTokenScore(
        tokens: [String],
        title: String,
        subtitle: String,
        pathComponents: [String]
    ) -> Int? {
        guard tokens.count > 1 else { return nil }

        let titleTokens = title
            .components(separatedBy: CharacterSet.alphanumerics.inverted)
            .filter { !$0.isEmpty }
        let subtitleTokens = subtitle
            .components(separatedBy: CharacterSet.alphanumerics.inverted)
            .filter { !$0.isEmpty }

        let allTitlePrefix = tokens.allSatisfy { queryToken in
            titleTokens.contains(where: { $0.hasPrefix(queryToken) })
        }
        if allTitlePrefix {
            return 390
        }

        let allPathPrefix = tokens.allSatisfy { queryToken in
            pathComponents.contains(where: { $0.hasPrefix(queryToken) })
        }
        if allPathPrefix {
            return 340
        }

        let allDistributedPrefix = tokens.allSatisfy { queryToken in
            titleTokens.contains(where: { $0.hasPrefix(queryToken) }) ||
            subtitleTokens.contains(where: { $0.hasPrefix(queryToken) }) ||
            pathComponents.contains(where: { $0.hasPrefix(queryToken) })
        }
        if allDistributedPrefix {
            return 300
        }

        return nil
    }

    func quickSwitcherMatchScore(for item: QuickFileSwitcherPanel.Item, query: String) -> Int? {
        let normalizedQuery = query.lowercased()
        let queryTokens = quickSwitcherQueryTokens(for: query)
        let title = item.title.lowercased()
        let subtitle = item.subtitle.lowercased()
        let titleStem = quickSwitcherTitleStem(for: item)
        let pathComponents = quickSwitcherPathComponents(for: item)
        if title == normalizedQuery {
            return 420
        }
        if titleStem == normalizedQuery {
            return 400
        }
        if let score = quickSwitcherMultiTokenScore(
            tokens: queryTokens,
            title: title,
            subtitle: subtitle,
            pathComponents: pathComponents
        ) {
            return score
        }
        if let score = quickSwitcherTokenPrefixScore(for: normalizedQuery, in: title, score: 370) {
            return score
        }
        if title.hasPrefix(normalizedQuery) {
            return 350
        }
        if pathComponents.contains(normalizedQuery) {
            return 320
        }
        if pathComponents.contains(where: { $0.hasPrefix(normalizedQuery) }) {
            return 290
        }
        if title.contains(normalizedQuery) {
            return 240
        }
        if let score = quickSwitcherTokenPrefixScore(for: normalizedQuery, in: subtitle, score: 210) {
            return score
        }
        if subtitle.contains(normalizedQuery) {
            return 180
        }
        if isFuzzyMatch(needle: normalizedQuery, haystack: title) {
            return 120
        }
        if isFuzzyMatch(needle: normalizedQuery, haystack: subtitle) {
            return 90
        }
        return nil
    }

    /// A quick byte check before `isFuzzyMatch`: false only when the letters of
    /// the lowercase `needle` can't appear in order in `haystack`. Anything but
    /// ASCII returns true, because it needs the full comparison.
    nonisolated static func mayFuzzyMatch(_ needle: String, _ haystack: String) -> Bool {
        var remaining = needle.utf8.makeIterator()
        guard var wanted = remaining.next() else { return true }
        guard needle.utf8.allSatisfy({ $0 < 0x80 }) else { return true }
        for byte in haystack.utf8 {
            if byte >= 0x80 { return true }
            guard (byte >= 65 && byte <= 90 ? byte | 0x20 : byte) == wanted else { continue }
            guard let next = remaining.next() else { return true }
            wanted = next
        }
        return false
    }

    func isFuzzyMatch(needle: String, haystack: String) -> Bool {
        if needle.isEmpty { return true }
        var cursor = haystack.startIndex
        for ch in needle {
            var found = false
            while cursor < haystack.endIndex {
                if haystack[cursor] == ch {
                    found = true
                    cursor = haystack.index(after: cursor)
                    break
                }
                cursor = haystack.index(after: cursor)
            }
            if !found { return false }
        }
        return true
    }

    // MARK: - Find in Files

    /// `keepsStatus` leaves the current messages in place, so the result of a
    /// replace stays readable while its matches are refreshed.
    func startFindInFiles(keepsStatus: Bool = false) {
        guard let root = projectRootFolderURL else {
            findInFilesResults = []
            findInFilesSelectedMatchIDs = []
            findInFilesStatusMessage = NSLocalizedString("Open a project folder first.", comment: "Find in Files status")
            findInFilesSourceMessage = ""
            return
        }
        let query = findInFilesQuery.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !query.isEmpty else {
            findInFilesResults = []
            findInFilesSelectedMatchIDs = []
            findInFilesStatusMessage = NSLocalizedString("Enter a search query.", comment: "Find in Files status")
            findInFilesSourceMessage = ""
            return
        }
        let options = findInFilesOptions
        guard ProjectTextSearch.isValidPattern(query, options: options) else {
            findInFilesTask?.cancel()
            findInFilesResults = []
            findInFilesSelectedMatchIDs = []
            findInFilesStatusMessage = NSLocalizedString("Invalid regular expression", comment: "Find in Files status")
            findInFilesSourceMessage = ""
            return
        }
#if os(iOS) || os(visionOS)
        dismissKeyboard()
#endif

        findInFilesTask?.cancel()
        // Sidebar indexes may omit unknown extensions or reflect older ignore rules.
        // Search the live tree off the main actor with current folder exclusions.
        let candidateFiles: [URL]? = nil
        let searchSourceMessage = NSLocalizedString("Searching the live project tree with .gitignore and Ignored Folders exclusions.", comment: "Find in Files source")
        if !keepsStatus {
            findInFilesStatusMessage = NSLocalizedString("Searching…", comment: "Find in Files status")
            findInFilesSourceMessage = searchSourceMessage
        }

        let ignoredFolderNames = ProjectIgnoredFolders.names(from: projectIgnoredFolderNamesRaw)
        findInFilesTask = Task {
            let results = await ContentView.findInFiles(
                root: root,
                candidateFiles: candidateFiles,
                query: query,
                caseSensitive: options.caseSensitive,
                maxResults: 500,
                ignoredFolderNames: ignoredFolderNames,
                wholeWord: options.wholeWord,
                useRegex: options.useRegex,
                filePatterns: options.filePatterns
            )
            guard !Task.isCancelled else { return }
            findInFilesResults = results
            findInFilesResultsSearch = (query, options)
            findInFilesSelectedMatchIDs = []
            guard !keepsStatus else { return }
            if results.isEmpty {
                findInFilesStatusMessage = NSLocalizedString("No matches found.", comment: "Find in Files status")
            } else {
                findInFilesStatusMessage = String.localizedStringWithFormat(
                    NSLocalizedString("%lld matches", comment: ""),
                    Int64(results.count)
                )
            }
            findInFilesSourceMessage = searchSourceMessage
        }
    }

    func clearFindInFiles() {
        findInFilesTask?.cancel()
        findInFilesReplaceTask?.cancel()
        findInFilesReplaceRunID = nil
        isApplyingFindInFilesReplace = false
        findInFilesQuery = ""
        findInFilesReplaceQuery = ""
        findInFilesResults = []
        findInFilesSelectedMatchIDs = []
        findInFilesStatusMessage = ""
        findInFilesSourceMessage = ""
    }

    func toggleFindInFilesMatchSelection(_ matchID: String) {
        if findInFilesSelectedMatchIDs.contains(matchID) {
            findInFilesSelectedMatchIDs.remove(matchID)
        } else {
            findInFilesSelectedMatchIDs.insert(matchID)
        }
    }

    func selectAllFindInFilesMatches() {
        findInFilesSelectedMatchIDs = Set(findInFilesResults.map(\.id))
    }

    func clearFindInFilesSelection() {
        findInFilesSelectedMatchIDs = []
    }

    func cancelProjectWideReplaceFromFindInFiles() {
        findInFilesReplaceTask?.cancel()
        findInFilesStatusMessage = NSLocalizedString("Canceling replace…", comment: "Find in Files status")
    }

    private struct FindInFilesReplaceOutcome {
        let changedFiles: [URL]
        let appliedMatches: Int
        let skippedMatches: Int
        let skippedLargeFiles: Int
        let canceled: Bool
    }

    private nonisolated static let projectReplaceLargeFileByteLimit = 2_000_000

    private nonisolated static func applySelectedFindInFilesReplacements(
        selectedMatches: [FindInFilesMatch],
        query: String,
        replacement: String,
        options: ProjectSearchOptions
    ) async -> FindInFilesReplaceOutcome {
        let replace = Task.detached(priority: .userInitiated) { () -> FindInFilesReplaceOutcome in
            var matchesByFile: [String: [FindInFilesMatch]] = [:]
            for match in selectedMatches {
                matchesByFile[match.fileURL.standardizedFileURL.path, default: []].append(match)
            }

            var changedFiles: [URL] = []
            var appliedMatches = 0
            var skippedMatches = 0
            var skippedLargeFiles = 0
            var canceled = false

            for (_, fileMatches) in matchesByFile {
                if Task.isCancelled {
                    canceled = true
                    break
                }
                guard let fileURL = fileMatches.first?.fileURL else { continue }
                let didStartScopedAccess = fileURL.startAccessingSecurityScopedResource()
                defer {
                    if didStartScopedAccess {
                        fileURL.stopAccessingSecurityScopedResource()
                    }
                }

                let fileSize = (try? fileURL.resourceValues(forKeys: [.fileSizeKey]).fileSize) ?? 0
                if fileSize >= projectReplaceLargeFileByteLimit {
                    skippedLargeFiles += 1
                    skippedMatches += fileMatches.count
                    continue
                }
                guard let data = try? Data(contentsOf: fileURL),
                      let result = ProjectTextSearch.replacing(
                        fileMatches.map {
                            ProjectTextSearch.FileMatch(
                                line: $0.line,
                                column: $0.column,
                                snippet: $0.snippet,
                                range: NSRange(location: $0.rangeLocation, length: $0.rangeLength)
                            )
                        },
                        in: data,
                        fileURL: fileURL,
                        query: query,
                        replacement: replacement,
                        options: options
                      ) else {
                    skippedMatches += fileMatches.count
                    continue
                }
                skippedMatches += result.skippedMatches
                guard result.appliedMatches > 0 else { continue }
                do {
                    try result.data.write(to: fileURL, options: .atomic)
                    appliedMatches += result.appliedMatches
                    changedFiles.append(fileURL)
                } catch {
                    skippedMatches += result.appliedMatches
                }
            }

            return FindInFilesReplaceOutcome(
                changedFiles: changedFiles,
                appliedMatches: appliedMatches,
                skippedMatches: skippedMatches,
                skippedLargeFiles: skippedLargeFiles,
                canceled: canceled
            )
        }
        return await withTaskCancellationHandler {
            await replace.value
        } onCancel: {
            replace.cancel()
        }
    }

    func refreshOpenTabsAfterProjectReplace(changedFiles: [URL]) {
        guard !changedFiles.isEmpty else { return }
        let changedKeys = Set(changedFiles.map { $0.standardizedFileURL.path })
#if os(macOS)
        // Each native tab is a window with its own model.
        let models = MacDocumentWindowTabs.shared.models(inGroupOf: viewModel)
#else
        let models = [viewModel]
#endif
        for model in models {
            for tab in model.tabs {
                guard let fileURL = tab.fileURL,
                      changedKeys.contains(fileURL.standardizedFileURL.path),
                      !tab.isReadOnlyPreview, !tab.isDirty else { continue }

                let didStartScopedAccess = fileURL.startAccessingSecurityScopedResource()
                defer {
                    if didStartScopedAccess {
                        fileURL.stopAccessingSecurityScopedResource()
                    }
                }

                guard let data = try? Data(contentsOf: fileURL, options: [.mappedIfSafe]) else { continue }
                let text = EditorLoadHelper.decodeFileText(
                    data,
                    fileURL: fileURL,
                    preferredLanguageHint: nil,
                    isLargeCandidate: false,
                    preferredEncoding: tab.fileEncoding
                ).text
                model.updateTabContent(
                    tabID: tab.id,
                    content: EditorLoadHelper.sanitizeTextForFileLoad(text, useFastPath: true)
                )
                model.markTabSaved(tabID: tab.id, fileURL: fileURL)
            }
        }
    }

    func applyProjectWideReplaceFromFindInFiles() {
        guard !isApplyingFindInFilesReplace else { return }
        let query = findInFilesQuery.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !query.isEmpty else {
            findInFilesStatusMessage = NSLocalizedString("Enter a search query first.", comment: "Find in Files status")
            return
        }

        // The matches belong to the search that found them.
        guard let search = findInFilesResultsSearch,
              search.query == query, search.options == findInFilesOptions else {
            startFindInFiles()
            return
        }

        let selectedMatches = findInFilesResults.filter { findInFilesSelectedMatchIDs.contains($0.id) }
        guard !selectedMatches.isEmpty else {
            findInFilesStatusMessage = NSLocalizedString("Select at least one match to replace.", comment: "Find in Files status")
            return
        }

        pendingFindInFilesReplacement = FindInFilesReplacementPreview(
            matches: selectedMatches,
            query: query,
            replacement: findInFilesReplaceQuery,
            options: findInFilesOptions
        )
    }

    func applyProjectWideReplace(_ preview: FindInFilesReplacementPreview) {
        guard !isApplyingFindInFilesReplace else { return }
        isApplyingFindInFilesReplace = true
        findInFilesStatusMessage = NSLocalizedString("Applying replace to selected matches…", comment: "Find in Files status")

        let runID = UUID()
        findInFilesReplaceRunID = runID
        let previousReplace = findInFilesReplaceTask
        previousReplace?.cancel()
        findInFilesReplaceTask = Task {
            // A canceled replace can still be writing its last file.
            await previousReplace?.value
            let outcome = await Self.applySelectedFindInFilesReplacements(
                selectedMatches: preview.matches,
                query: preview.query,
                replacement: preview.replacement,
                options: preview.options
            )
            // Files that changed before a cancel need the refresh as well.
            refreshProjectBrowserState()
            refreshOpenTabsAfterProjectReplace(changedFiles: outcome.changedFiles)
            // Clear ends the run; it has nothing left to report.
            guard findInFilesReplaceRunID == runID else { return }
            isApplyingFindInFilesReplace = false

            if outcome.canceled {
                findInFilesStatusMessage = String.localizedStringWithFormat(
                    NSLocalizedString("Replace canceled after %lld changes.", comment: ""),
                    Int64(outcome.appliedMatches)
                )
            } else {
                findInFilesStatusMessage = String.localizedStringWithFormat(
                    NSLocalizedString("Replaced %lld matches in %lld files.", comment: ""),
                    Int64(outcome.appliedMatches),
                    Int64(outcome.changedFiles.count)
                )
            }
            if outcome.skippedLargeFiles > 0 {
                findInFilesSourceMessage = String.localizedStringWithFormat(
                    NSLocalizedString("%lld matches skipped in %lld large files.", comment: ""),
                    Int64(outcome.skippedMatches),
                    Int64(outcome.skippedLargeFiles)
                )
            } else if outcome.skippedMatches > 0 {
                findInFilesSourceMessage = String.localizedStringWithFormat(
                    NSLocalizedString("%lld skipped because file contents changed.", comment: ""),
                    Int64(outcome.skippedMatches)
                )
            } else {
                findInFilesSourceMessage = ""
            }

            startFindInFiles(keepsStatus: true)
        }
    }

    func selectFindInFilesMatch(_ match: FindInFilesMatch) {
        openProjectFile(at: match.fileURL, revealing: .moveCursorToRange, userInfo: [
            EditorCommandUserInfo.rangeLocation: match.rangeLocation,
            EditorCommandUserInfo.rangeLength: match.rangeLength,
            EditorCommandUserInfo.focusEditor: true
        ])
    }

    /// Opens a file and sends its editor a navigation command once the text is
    /// loaded. The command names the document, because on the Mac the file can
    /// open in another window than this one.
    func openProjectFile(at url: URL, revealing command: Notification.Name, object: Int? = nil, userInfo: [String: Any]) {
        fileNavigationTask?.cancel()
        guard openProjectFile(url: url) else { return }
        let path = url.resolvingSymlinksInPath().path
        fileNavigationTask = Task { @MainActor in
            // Up to a minute, for large files and files that download first.
            for _ in 0..<1_200 {
#if os(macOS)
                let documents = MacDocumentWindowTabs.shared.openDocuments(inGroupOf: viewModel)
#else
                let documents = viewModel.tabs
#endif
                if let tab = documents.first(where: { $0.fileURL?.resolvingSymlinksInPath().path == path }),
                   !tab.isLoadingContent {
                    var targetedInfo = userInfo
                    targetedInfo[EditorCommandUserInfo.documentID] = tab.id.uuidString
                    // A new editor may not be on screen yet, so send it twice.
                    for delay in [80, 350] {
                        try? await Task.sleep(for: .milliseconds(delay))
                        guard !Task.isCancelled else { return }
                        NotificationCenter.default.post(name: command, object: object, userInfo: targetedInfo)
                    }
                    return
                }
                try? await Task.sleep(for: .milliseconds(50))
                if Task.isCancelled { return }
            }
        }
    }

    // MARK: - Editor Utility Commands

    func moveSelectedLines(_ direction: EditorLineMoveDirection) {
        var userInfo: [String: Any] = [:]
        if let documentID = viewModel.selectedTab?.id {
            userInfo[EditorCommandUserInfo.documentID] = documentID.uuidString
        }
#if os(macOS)
        if let hostWindowNumber {
            userInfo[EditorCommandUserInfo.windowNumber] = hostWindowNumber
        }
#endif
        NotificationCenter.default.post(
            name: .moveSelectedLinesRequested,
            object: direction.rawValue,
            userInfo: userInfo
        )
    }

    /// Line commands edit only the lines the selection touches, in the editor,
    /// so they keep the selection and register a single undo step.
    func transformSelectedLines(_ transform: EditorLineTransform) {
        var userInfo: [String: Any] = [EditorCommandUserInfo.language: currentLanguage]
        if let documentID = viewModel.selectedTab?.id {
            userInfo[EditorCommandUserInfo.documentID] = documentID.uuidString
        }
#if os(macOS)
        if let hostWindowNumber {
            userInfo[EditorCommandUserInfo.windowNumber] = hostWindowNumber
        }
#endif
        NotificationCenter.default.post(
            name: .transformSelectedLinesRequested,
            object: transform.rawValue,
            userInfo: userInfo
        )
    }

    func duplicateCurrentLine() {
        transformSelectedLines(.duplicate)
    }

    func deleteCurrentLine() {
        transformSelectedLines(.delete)
    }

    func toggleLineComment() {
        transformSelectedLines(.toggleComment)
    }

    func convertSelectionCase(to target: CaseConverter) {
        transformSelectedLines(target == .upper ? .uppercase : .lowercase)
    }

    enum CaseConverter { case upper, lower }

    /// Sorts the selected lines, or the whole document without a selection.
    func sortSelectedLines() {
        if hasMultiLineEditorSelection {
            transformSelectedLines(.sort)
            return
        }
        guard !requiresMaterializedEditorTransform() else { return }
        currentContentBinding.wrappedValue = Self.sortedLines(currentContentBinding.wrappedValue)
    }

    func sortSelectedLinesUniquely() {
        if hasMultiLineEditorSelection {
            transformSelectedLines(.sortUnique)
            return
        }
        guard !requiresMaterializedEditorTransform() else { return }
        currentContentBinding.wrappedValue = Self.sortedUniqueLines(currentContentBinding.wrappedValue)
    }

    /// Applies a line transform to the selected lines, or to the whole
    /// document when nothing is selected. The editor decides, so the edit
    /// lands in the focused pane and can be undone.
    func transformSelectedLinesOrDocument(_ transform: EditorLineTransform) {
        transformSelectedLines(transform)
    }

    static func documentLineTransform(_ source: String, transform: EditorLineTransform) -> String? {
        let length = (source as NSString).length
        guard let result = editorLineTransform(
            in: source,
            selectedRange: NSRange(location: 0, length: length),
            transform: transform
        ) else { return nil }
        return (source as NSString).replacingCharacters(in: result.replacementRange, with: result.replacement)
    }

    private var hasMultiLineEditorSelection: Bool {
        guard currentSelectionSnapshotTabID == viewModel.selectedTabID,
              let range = currentSelectionSnapshotRange,
              range.length > 0 else { return false }
        return currentSelectionSnapshotText.contains("\n")
    }

    static func sortedUniqueLines(_ source: String) -> String {
        sortedLines(source, unique: true)
    }

    /// Sorts the lines of a whole document. Each line break (LF, CRLF or CR)
    /// stays at its position, so CRLF, CR-only and mixed documents keep their
    /// line endings instead of gaining blank lines or turning into LF.
    static func sortedLines(_ source: String, unique: Bool = false) -> String {
        var bodies: [String] = []
        var lineEnds: [String] = []
        var current = ""
        for character in source {
            if character == "\r\n" || character == "\n" || character == "\r" {
                bodies.append(current)
                lineEnds.append(String(character))
                current = ""
            } else {
                current.append(character)
            }
        }
        bodies.append(current)
        bodies.sort { $0.localizedCaseInsensitiveCompare($1) == .orderedAscending }
        if unique {
            var seen = Set<String>()
            bodies = bodies.filter { seen.insert($0).inserted }
        }
        var result = ""
        for (index, body) in bodies.enumerated() {
            result += body
            if index < bodies.count - 1 {
                result += lineEnds[index]
            }
        }
        return result
    }

    func joinSelectedLines() {
        transformSelectedLines(.join)
    }

    func trimTrailingWhitespaceInDocument() {
        guard !requiresMaterializedEditorTransform() else { return }
        let source = currentContentBinding.wrappedValue
        let trimmed = Self.trimmingTrailingWhitespace(source)
        guard trimmed != source else { return }
        currentContentBinding.wrappedValue = trimmed
    }

    /// Removes spaces and tabs at the end of each line. Indentation and line
    /// endings stay as they are.
    static func trimmingTrailingWhitespace(_ source: String) -> String {
        source.replacingOccurrences(of: "[ \\t]+(?=\\r?\\n|\\r|$)", with: "", options: .regularExpression)
    }

    func scheduleWordCountRefresh(for text: String) {
        let snapshot = text
        let shouldSkipWordCount = effectiveLargeFileModeEnabled || currentDocumentUTF16Length >= 300_000
        let expectedTabID = viewModel.selectedTabID
        let expectedContentRevision = viewModel.selectedTab?.contentRevision
        let delay: UInt64 = performancePreset == .battery ? 800_000_000 : 80_000_000
        wordCountTask?.cancel()
        wordCountTask = Task(priority: .utility) {
            try? await Task.sleep(nanoseconds: delay)
            guard !Task.isCancelled else { return }
            // Count off the main actor; documents here can reach 280K UTF-16 units.
            let (lineCount, wordCount) = await Task.detached(priority: .utility) {
                (Self.lineCount(for: snapshot), shouldSkipWordCount ? 0 : EditorViewModel.wordCount(for: snapshot))
            }.value
            guard !Task.isCancelled else { return }
            await MainActor.run {
                guard viewModel.selectedTabID == expectedTabID else { return }
                if let expectedContentRevision,
                   viewModel.selectedTab?.contentRevision != expectedContentRevision {
                    return
                }
                statusLineCount = lineCount
                statusWordCount = wordCount
            }
        }
    }
}
