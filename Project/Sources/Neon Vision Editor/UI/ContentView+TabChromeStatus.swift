import SwiftUI
import Foundation
#if canImport(UIKit)
import UIKit
#endif
#if os(macOS)
import AppKit
#endif

 #if os(iOS) || os(visionOS)
private struct FileTabBarScrollFadeMask<Mask: View>: ViewModifier {
    let mask: Mask

    @ViewBuilder
    func body(content: Content) -> some View {
        content.mask(mask)
    }
}
#endif

/// Where the iPad editor toolbar sits. Top is the default.
enum IPadToolbarPlacement: String, CaseIterable {
    case top
    case bottom

    static let storageKey = "SettingsIPadToolbarPlacement"
}

/// Sizes of the collapsed iPad toolbar that sits in the tab row.
enum IPadTopToolbarMetrics {
    static let buttonSize: CGFloat = 44
    /// Row height of the top toolbar; lower than the button width so the
    /// glass capsule stays slim while icons get bigger.
    static let rowHeight: CGFloat = 36
    static let languageWidth: CGFloat = 96
    static let spacing: CGFloat = 2
    static let horizontalPadding: CGFloat = 8

    static func contentWidth(actionCount: Int, hasOverflow: Bool) -> CGFloat {
        let buttons = CGFloat(actionCount + 1 + (hasOverflow ? 1 : 0))
        let items = buttons + 1
        return buttons * buttonSize + languageWidth + max(0, items - 1) * spacing + horizontalPadding * 2
    }
}

enum IPadInlineToolbarMetrics {
    static let buttonWidth: CGFloat = 38
    static let buttonCount: CGFloat = 4
    static let horizontalPadding: CGFloat = 4
    static let trailingPadding: CGFloat = 8
    static var capsuleWidth: CGFloat { buttonWidth * buttonCount + horizontalPadding * 2 }
    /// Capsule plus a small gap before New Tab; the bar's own trailing margin
    /// already matches the capsule's trailing padding.
    static var reservedWidth: CGFloat { capsuleWidth + 4 }
}

/// The iPad shortcut bar is well under 120 pt; a software keyboard is taller.
enum IPadKeyboardShortcutBarPolicy {
    nonisolated static func isShortcutBarOnly(keyboardHeight: CGFloat) -> Bool {
        keyboardHeight > 0 && keyboardHeight < 120
    }
}

/// An iPhone held in landscape has little height, so its chrome is compact:
/// the toolbar shares the tab row, the status shows only the caret, and the
/// project sidebar takes about a third of the width.
enum PhoneLandscapeChromePolicy {
    nonisolated static let sidebarWidthFraction: CGFloat = 0.34
    nonisolated static let minimumSidebarWidth: CGFloat = 240
    nonisolated static let toolbarButtonSize: CGFloat = 40

    nonisolated static func isActive(isPhone: Bool, compactHeight: Bool) -> Bool {
        isPhone && compactHeight
    }

    nonisolated static func projectSidebarWidth(storedWidth: CGFloat, containerWidth: CGFloat) -> CGFloat {
        guard containerWidth > 0 else { return storedWidth }
        let cap = max(minimumSidebarWidth, (containerWidth * sidebarWidthFraction).rounded())
        return min(storedWidth, cap)
    }
}

extension ContentView {
    /// iPhone in landscape (compact height). iPad, the unfolded iPhone Duo
    /// and iPhone portrait report a regular height and keep their layout.
    var usesPhoneLandscapeChrome: Bool {
#if os(iOS)
        PhoneLandscapeChromePolicy.isActive(
            isPhone: UIDevice.current.userInterfaceIdiom == .phone,
            compactHeight: verticalSizeClass == .compact
        )
#else
        false
#endif
    }

#if os(iOS) || os(visionOS)
    var usesIPhoneBottomToolbar: Bool {
#if os(iOS)
        IOSAdaptiveLayoutPolicy.usesCompactPhoneToolbar(
            isPhone: UIDevice.current.userInterfaceIdiom == .phone,
            regularLayout: usesRegularIOSLayout
        )
#else
        false
#endif
    }

    /// An iPad, or an unfolded iPhone Duo (a phone in the regular layout),
    /// gets the iPad chrome. A folded Duo keeps the iPhone look.
    var usesIPadChrome: Bool {
#if os(iOS)
        UIDevice.current.userInterfaceIdiom == .pad ||
            (UIDevice.current.userInterfaceIdiom == .phone && usesRegularIOSLayout)
#else
        false
#endif
    }

    var usesIPadBottomToolbar: Bool {
#if os(iOS)
        usesIPadChrome && IPadToolbarPlacement(rawValue: iPadToolbarPlacementRaw) == .bottom
#else
        false
#endif
    }

    /// iPad chrome shows its toolbar at the top unless Settings moves it to the bottom.
    var usesIPadTopToolbar: Bool {
#if os(iOS)
        usesIPadChrome && !usesIPadBottomToolbar
#else
        false
#endif
    }

#if os(iOS)
    /// The top toolbar on iPad starts with the Standard preset, the same set
    /// of items the Mac shows. Applied once, so a later choice is kept.
    func applyIPadTopToolbarDefaultsOnce() {
        let key = "IPadTopToolbarStandardPresetApplied"
        guard usesIPadChrome,
              !UserDefaults.standard.bool(forKey: key) else { return }
        UserDefaults.standard.set(true, forKey: key)
        toolbarUseCustomFiveIOS = false
        toolbarPresetIOSRaw = ToolbarPreset.standard.rawValue
        isIPadTopToolbarCollapsed = true
    }
#endif

    /// The iPad top toolbar always has its own row above the tabs, so no
    /// toolbar buttons sit inside the tab row any more.
    /// Exception: an iPhone in landscape puts the collapsed toolbar in the
    /// tab row, so tabs and toolbar take one row instead of two.
    var showsIPadInlineToolbar: Bool {
#if os(iOS)
        usesPhoneLandscapeChrome && usesIPadTopToolbar && isIPadTopToolbarCollapsed
#else
        false
#endif
    }

    var showsIOSTopToolbarRow: Bool {
        !usesIOSBottomToolbar && !showsIPadInlineToolbar
    }

    var usesIOSBottomToolbar: Bool {
        usesIPhoneBottomToolbar || usesIPadBottomToolbar
    }

    struct IPhoneFullWidthModifier: ViewModifier {
        @ViewBuilder
        func body(content: Content) -> some View {
            content
        }
    }

    @ViewBuilder
    var iOSUnifiedToolbarHost: some View {
#if os(iOS)
        if usesIPadTopToolbar && isIPadToolbarLayout {
            // Shares the title-bar line with the window controls.
            Group {
                if isIPadTopToolbarCollapsed {
                    iPadInlineToolbarCapsule(height: IPadTopToolbarMetrics.rowHeight)
                } else {
                    iPadTopToolbarExpandedRow(availableWidth: liveContainerWidth)
                }
            }
                .frame(maxWidth: .infinity, alignment: .trailing)
                // Right-aligned so it ends exactly where the last tab ends,
                // clear of the window controls on the left.
                .padding(.leading, 88)
                .padding(.trailing, iPadTabBarTrailingEdgeInset)
                .padding(.top, 2)
                .padding(.bottom, 4)
        } else if isIPadToolbarLayout {
            iPadUnifiedToolbarRow(availableWidth: liveContainerWidth)
                .padding(.horizontal, 8)
                .padding(.vertical, 6)
        } else {
            iPhoneUnifiedToolbarHostRow
        }
#else
        if isIPadToolbarLayout {
            iPadUnifiedToolbarRow(availableWidth: liveContainerWidth)
                .padding(.horizontal, 8)
                .padding(.vertical, 6)
        } else {
            GlassSurface(
                enabled: enableTranslucentWindow || visionOSSystemGlassEnabled,
                material: primaryGlassMaterial,
                fallbackColor: iOSNonTranslucentSurfaceColor,
                shape: .capsule,
                chromeStyle: .single
            ) {
                iPhoneUnifiedToolbarRow
            }
            .padding(.horizontal, 8)
            .padding(.vertical, 6)
        }
#endif
    }

#if os(iOS)
    private var iPhoneUnifiedToolbarHostRow: some View {
        GlassSurface(
            enabled: enableTranslucentWindow || visionOSSystemGlassEnabled,
            material: primaryGlassMaterial,
            fallbackColor: iOSNonTranslucentSurfaceColor,
            shape: .capsule,
            chromeStyle: .single
        ) {
            iPhoneUnifiedToolbarRow
        }
        .padding(.horizontal, 8)
        .padding(.vertical, 6)
    }
#endif

    var iOSUnifiedDocumentChromeHost: some View {
        VStack(spacing: 0) {
            tabBarView
                .padding(.bottom, tabBarBottomSpacing)
            if shouldPlaceMarkdownFormattingBelowTabs {
                iPhoneMarkdownFormattingTopChrome
            }
        }
        .overlay(alignment: .bottom) {
            if IOSFloatingStatusPolicy.isVisible(
                brainDumpLayoutEnabled: brainDumpLayoutEnabled,
                shouldPinToTop: shouldPinFloatingStatusToTop,
                findPresented: showFindReplace,
                pinnedPresentation: true
            ) {
                iOSPinnedEditingStatusRow
                    // Align the status below the chrome using its measured height
                    // instead of assuming a fixed toolbar height.
                    .alignmentGuide(.bottom) { dimensions in
                        dimensions[.top]
                    }
            }
        }
    }

    private var tabBarBottomSpacing: CGFloat {
#if os(iOS)
        usesCollapsibleIPadTabBar ? 4 : 8
#else
        8
#endif
    }

    var iOSUnifiedTopChromeHost: some View {
        VStack(spacing: 0) {
            if showsIOSTopToolbarRow {
                iOSUnifiedToolbarHost
            }
            iOSUnifiedDocumentChromeHost
        }
    }

    private var iPhoneMarkdownFormattingTopChrome: some View {
        // Keep the iPad toolbar visually identical to the iPhone control:
        // both use the same glass capsule, tint, padding, and accessibility
        // treatment instead of exposing the unwrapped toolbar directly.
        iPhoneMarkdownFormattingChrome
            // Collapsed chrome stays compact. Expanded chrome accepts the
            // available width so its action row can scroll horizontally.
            .fixedSize(horizontal: markdownFormattingToolbarCollapsed, vertical: false)
            .frame(maxWidth: .infinity, alignment: .trailing)
            .padding(.top, 12)
            .tint(iOSToolbarForegroundColor)
    }

    private var iOSPinnedEditingStatusRow: some View {
        VStack(alignment: .trailing, spacing: 4) {
            if shouldEmbedMarkdownFormattingInMobileStatusRow {
                iPhoneMarkdownFormattingStatusControl
            }
            floatingStatusPill
        }
        .frame(maxWidth: .infinity, alignment: .trailing)
        .padding(.top, 8)
        .padding(.horizontal, 12)
        .padding(.bottom, 8)
    }

    private var isPhoneCompactStatusMode: Bool {
        usesCompactIOSLayout && (isPhoneEditorFocused || isPhoneSoftwareKeyboardVisible)
    }

    private var shouldUseEditingMobileStatusPreset: Bool {
        usesCompactIOSLayout
        && mobileEditingStatusPresetEnabled
        && isPhoneCompactStatusMode
    }

    var shouldPinFloatingStatusToTop: Bool {
        IOSFloatingStatusPolicy.shouldPinToTop(
            isPhoneBottomToolbar: usesIOSBottomToolbar,
            compactLayout: usesCompactIOSLayout,
            keyboardVisible: isPhoneSoftwareKeyboardVisible
        )
    }

    private var floatingStatusPillText: String {
        if let externalStatus = viewModel.externalFileRefreshStatus {
            return externalStatus.message
        }
        if !projectRefreshStatusMessage.isEmpty {
            return projectRefreshStatusMessage
        }
        if shouldUseEditingMobileStatusPreset {
            let items = editingMobileStatusItems
            let maxItemCount = isPhoneStatusBarExpanded ? items.count : 1
            return statusBarText(for: items, maxItemCount: maxItemCount)
        }
        let maxItemCount = IOSFloatingStatusPolicy.itemLimit(
            // iPhone landscape shows only line and column until tapped.
            isPhoneBottomToolbar: usesIOSBottomToolbar || usesPhoneLandscapeChrome,
            compactEditing: isPhoneCompactStatusMode,
            expanded: isPhoneStatusBarExpanded,
            regularLimit: mobileStatusBarMaxItemCount
        )
        let suffixes = [largeFileStatusBadgeText, remoteSessionStatusBadgeText].filter { !$0.isEmpty }
        if usesIOSBottomToolbar {
            return statusBarText(for: statusBarItems() + suffixes, maxItemCount: maxItemCount)
        }
        let base = statusBarText(maxItemCount: maxItemCount)
        if suffixes.isEmpty {
            return base
        }
        return "\(base) • \(suffixes.joined(separator: " • "))"
    }

    var floatingStatusPill: some View {
        floatingStatusPillSurface
            .contentShape(Rectangle())
            .onTapGesture {
                guard usesIOSBottomToolbar || isPhoneCompactStatusMode || usesPhoneLandscapeChrome else { return }
                isPhoneStatusBarExpanded.toggle()
                if isPhoneStatusBarExpanded {
                    schedulePhoneStatusAutoCollapse()
                } else {
                    cancelPhoneStatusAutoCollapse()
                }
            }
            .accessibilityLabel("Editor status")
            .accessibilityValue(floatingStatusPillText)
            .accessibilityHint(usesIOSBottomToolbar || isPhoneCompactStatusMode || usesPhoneLandscapeChrome ? "Double tap to expand or collapse editor status details" : "")
    }

    @ViewBuilder
    private var floatingStatusPillSurface: some View {
#if os(iOS)
        if usesIOSBottomToolbar {
            floatingStatusPillLabel
                .background {
                    IOSAdaptiveChromeBackground(enabled: shouldUseLiquidGlass)
                        .clipShape(Capsule())
                }
        } else {
            floatingStatusMaterialPill
        }
#else
        floatingStatusMaterialPill
#endif
    }

    private var floatingStatusMaterialPill: some View {
        GlassSurface(
            enabled: shouldUseLiquidGlass,
            material: primaryGlassMaterial,
            fallbackColor: toolbarFallbackColor,
            shape: .capsule,
            chromeStyle: .single
        ) {
            floatingStatusPillLabel
        }
    }

    private var floatingStatusPillLabel: some View {
        Text(floatingStatusPillText)
            .font(.system(size: 12, weight: .medium, design: .monospaced))
            .lineLimit(1)
            .minimumScaleFactor(0.85)
            .foregroundStyle(iOSToolbarForegroundColor)
            .padding(.horizontal, 12)
            .padding(.vertical, 8)
    }

    var iOSToolbarForegroundColor: Color {
        if toolbarIconsBlueIOS {
            return NeonUIStyle.accentBlue
        }
        return colorScheme == .dark ? Color.white.opacity(0.95) : Color.primary.opacity(0.92)
    }
#endif

    private var macStatusBarText: String {
        statusBarText(maxItemCount: nil)
    }

    private func statusBarText(maxItemCount: Int?) -> String {
        statusBarText(for: statusBarItems(), maxItemCount: maxItemCount)
    }

    private func statusBarText(for allItems: [String], maxItemCount: Int?) -> String {
        var items = allItems
        var hiddenItemCount = 0
        if let maxItemCount {
            hiddenItemCount = max(0, allItems.count - maxItemCount)
            items = Array(allItems.prefix(maxItemCount))
        }
        if items.isEmpty {
            items = ["Ready"]
        }
        if hiddenItemCount > 0 {
            items.append("+\(hiddenItemCount)")
        }
        return "\(items.joined(separator: " • "))\(vimStatusSuffix)"
    }

    private var editingMobileStatusItems: [String] {
        var items: [String] = [caretStatus]
        if let selection = selectionStatusText {
            items.append(selection)
        }
        if !largeFileStatusBadgeText.isEmpty {
            items.append(largeFileStatusBadgeText)
        }
        return items
    }

#if os(iOS) || os(visionOS)
    /// An iPad with a hardware keyboard reports only its shortcut bar as the
    /// keyboard. Reserving that height left an empty band under the editor,
    /// preview and sidebar, so the layout ignores it.
    @MainActor
    func updateIPadKeyboardShortcutBarState(_ notification: Notification) {
        guard UIDevice.current.userInterfaceIdiom == .pad,
              let frame = notification.userInfo?[UIResponder.keyboardFrameEndUserInfoKey] as? CGRect else {
            if isIPadKeyboardShortcutBarOnly { isIPadKeyboardShortcutBarOnly = false }
            return
        }
        let isShortcutBarOnly = IPadKeyboardShortcutBarPolicy.isShortcutBarOnly(keyboardHeight: frame.height)
        if isIPadKeyboardShortcutBarOnly != isShortcutBarOnly {
            isIPadKeyboardShortcutBarOnly = isShortcutBarOnly
        }
    }
#endif

#if os(iOS) || os(visionOS)
    @MainActor
    func handlePhoneKeyboardVisibilityChange(isVisible: Bool) {
        isPhoneSoftwareKeyboardVisible = isVisible
        cancelPhoneStatusAutoCollapse()
        isPhoneStatusBarExpanded = false
        if isVisible {
            markdownFormattingToolbarCollapsed = true
        }
    }

    @MainActor
    func schedulePhoneStatusAutoCollapse() {
        cancelPhoneStatusAutoCollapse()
        guard usesIOSBottomToolbar || isPhoneCompactStatusMode || usesPhoneLandscapeChrome else { return }
        phoneStatusAutoCollapseTask = Task { @MainActor in
            try? await Task.sleep(nanoseconds: 4_000_000_000)
            guard !Task.isCancelled else { return }
            isPhoneStatusBarExpanded = false
            phoneStatusAutoCollapseTask = nil
        }
    }

    @MainActor
    func cancelPhoneStatusAutoCollapse() {
        phoneStatusAutoCollapseTask?.cancel()
        phoneStatusAutoCollapseTask = nil
    }
#endif

    private func statusBarItems() -> [String] {
        var items: [String] = []
        if statusBarShowCursor {
            items.append(caretStatus)
        }
        if statusBarShowLineCount {
            items.append("Lines: \(statusLineCount)")
        }
        if statusBarShowWordCount && !effectiveLargeFileModeEnabled {
            items.append("Words: \(statusWordCount)")
        }
        if statusBarShowEncoding {
#if !os(macOS)
            items.append(viewModel.selectedTab?.fileEncoding.displayName ?? "UTF-8")
#endif
        }
        if statusBarShowLineEndings {
            items.append(lineEndingStatusText)
        }
        if statusBarShowIndentation {
            items.append(indentationStatusText)
        }
        if statusBarShowSelection, let selection = selectionStatusText {
            items.append(selection)
        }
        if statusBarShowFileSize {
            items.append(fileSizeStatusText)
        }
        if statusBarShowGit, let git = gitStatusText {
            items.append(git)
        }
        return items
    }

#if os(iOS) || os(visionOS)
    private var mobileStatusBarMaxItemCount: Int {
        usesRegularIOSLayout ? 5 : 3
    }
#endif

    private var lineEndingStatusText: String {
        viewModel.selectedTab?.lineEnding.displayName ?? "LF"
    }

    private var indentationStatusText: String {
        let label = indentStyle == "tabs"
            ? NSLocalizedString("Tabs", comment: "Indentation status")
            : NSLocalizedString("Spaces", comment: "Indentation status")
        return String.localizedStringWithFormat(NSLocalizedString("%@: %lld", comment: "Indentation status"), label, Int64(indentWidth))
    }

    private var selectionStatusText: String? {
        guard !currentSelectionSnapshotText.isEmpty else { return nil }
        let lines = selectionLineCount(for: currentSelectionSnapshotText)
        let base: String
        if lines > 1 {
            base = String.localizedStringWithFormat(NSLocalizedString("Sel: %lld lines", comment: "Selection status"), Int64(lines))
        } else {
            let count = currentSelectionSnapshotText.count
            let format = count == 1
                ? NSLocalizedString("Sel: %lld char", comment: "Selection status")
                : NSLocalizedString("Sel: %lld chars", comment: "Selection status")
            base = String.localizedStringWithFormat(format, Int64(count))
        }
        guard let reading = markdownSelectionReadingText else { return base }
        return "\(base), \(reading)"
    }

    /// Word count and reading time of the selection in Markdown documents.
    private var markdownSelectionReadingText: String? {
        guard currentLanguage == "markdown",
              currentSelectionSnapshotText.utf16.count <= 500_000 else { return nil }
        let words = EditorViewModel.wordCount(for: currentSelectionSnapshotText)
        guard words > 1 else { return nil }
        let minutes = MarkdownEditing.readingMinutes(forWordCount: words)
        let wordText = String.localizedStringWithFormat(
            NSLocalizedString("%lld words", comment: "Selection word count"), Int64(words)
        )
        let minuteText = String.localizedStringWithFormat(
            NSLocalizedString("%lld min read", comment: "Selection reading time"), Int64(minutes)
        )
        return "\(wordText), \(minuteText)"
    }

    private func selectionLineCount(for text: String) -> Int {
        guard !text.isEmpty else { return 1 }
        var count = 1
        for codeUnit in text.utf16 where codeUnit == 10 {
            count += 1
        }
        return count
    }

    private var fileSizeStatusText: String {
        let byteCount = viewModel.selectedTab?.fileByteCount ?? currentContent.utf8.count
        return ByteCountFormatter.string(fromByteCount: Int64(byteCount), countStyle: .file)
    }

    private var gitStatusText: String? {
        guard gitViewModel.isRepo else { return nil }
        let branch = gitViewModel.branch.trimmingCharacters(in: .whitespacesAndNewlines)
        let branchText = branch.isEmpty ? "Git" : branch
        let changedCount = gitViewModel.entries.count
        if changedCount > 0 {
            return "\(branchText): \(changedCount) changes"
        }
        return branchText
    }

#if os(macOS)
    private var encodingStatusMenu: some View {
        Menu {
            Section("Save Encoding") {
            let selectedEncoding = viewModel.selectedTab?.fileEncoding
            ForEach(TextEncodingDescriptor.all) { encoding in
                Button {
                    guard let tabID = viewModel.selectedTab?.id else { return }
                    guard viewModel.selectedTab?.usesFileBackedStorage != true else {
                        viewModel.fileEncodingErrorMessage = "Changing text encoding is not available for large virtual documents yet."
                        return
                    }
                    guard encoding.encodedData(
                        for: (viewModel.selectedTab?.lineEnding ?? .lf).applying(to: currentContent)
                    ) != nil else {
                        viewModel.fileEncodingErrorMessage =
                            "\(encoding.displayName) cannot represent every character in this document. Choose a Unicode encoding to avoid data loss."
                        return
                    }
                    viewModel.saveFile(tabID: tabID, using: encoding)
                } label: {
                    HStack {
                        Text("Save Using \(encoding.displayName)")
                        if selectedEncoding == encoding {
                            Image(systemName: "checkmark")
                        }
                    }
                }
                .disabled(viewModel.selectedTab?.isReadOnlyPreview != false || viewModel.selectedTab?.usesFileBackedStorage == true)
            }
            }

            Section("Line Endings") {
                let selectedLineEnding = viewModel.selectedTab?.lineEnding
                Button {
                    guard let tabID = viewModel.selectedTab?.id else { return }
                    viewModel.setLineEnding(tabID: tabID, lineEnding: .lf)
                } label: {
                    Label("LF (Unix)", systemImage: selectedLineEnding == .lf ? "checkmark" : "")
                }
                Button {
                    guard let tabID = viewModel.selectedTab?.id else { return }
                    viewModel.setLineEnding(tabID: tabID, lineEnding: .crlf)
                } label: {
                    Label("CRLF (Windows)", systemImage: selectedLineEnding == .crlf ? "checkmark" : "")
                }
            }

            Divider()

            Button("Reopen and Detect Encoding") {
                guard let tabID = viewModel.selectedTab?.id else { return }
                viewModel.reopenFileWithAutomaticEncoding(tabID: tabID)
            }
            .disabled(!canReopenSelectedTabWithEncoding)

            Button("Reopen with Selected Encoding") {
                guard let tabID = viewModel.selectedTab?.id else { return }
                viewModel.reopenFileWithSelectedEncoding(tabID: tabID)
            }
            .disabled(!canReopenSelectedTabWithEncoding)
        } label: {
            HStack(spacing: 5) {
                Image(systemName: "textformat.abc")
                Text(
                    "\(viewModel.selectedTab?.fileEncoding.displayName ?? "UTF-8") · " +
                    "\(viewModel.selectedTab?.lineEnding.displayName ?? "LF")"
                )
                Image(systemName: "chevron.up")
                    .font(.caption2.weight(.semibold))
            }
            .font(.system(size: 12, weight: .semibold))
            .foregroundStyle(NeonUIStyle.accentBlue)
            .contentShape(Rectangle())
        }
        .menuStyle(.borderlessButton)
        .fixedSize()
        .accessibilityLabel("Document format")
        .accessibilityValue(
            "\(viewModel.selectedTab?.fileEncoding.displayName ?? "UTF-8"), " +
            "\(viewModel.selectedTab?.lineEnding.displayName ?? "LF")"
        )
        .accessibilityHint("Opens encoding, byte order mark, and line-ending choices above the status bar.")
    }

    private var canReopenSelectedTabWithEncoding: Bool {
        guard let tab = viewModel.selectedTab else { return false }
        return tab.fileURL != nil && !tab.isReadOnlyPreview && !tab.isLoadingContent
    }

    private var syncChangesMenu: some View {
        Menu {
            ForEach(viewModel.recentExternalSyncChanges) { change in
                Menu {
                    Button("Open Tab") {
                        viewModel.selectTab(id: change.tabID)
                    }
                    if change.kind == .needsReview {
                        Button("Review Diff") {
                            viewModel.selectTab(id: change.tabID)
                            Task {
                                guard let snapshot = await viewModel.compareCurrentTabAgainstDiskSnapshot(
                                    tabID: change.tabID
                                ) else { return }
                                await presentDocumentDiff(snapshot)
                            }
                        }
                    }
                    if let url = viewModel.tabs.first(where: { $0.id == change.tabID })?.fileURL {
                        Button("Reveal in Finder") {
                            NSWorkspace.shared.activateFileViewerSelecting([url])
                        }
                    }
                } label: {
                    Label(syncChangeMenuTitle(change), systemImage: syncChangeSystemImage(change.kind))
                }
            }
            Divider()
            Button("Clear History", role: .destructive) {
                viewModel.clearRecentExternalSyncChanges()
            }
        } label: {
            HStack(spacing: 5) {
                Image(systemName: "arrow.triangle.2.circlepath")
                Text("Sync: \(viewModel.recentExternalSyncChanges.count)")
                Image(systemName: "chevron.up")
                    .font(.caption2.weight(.semibold))
            }
            .font(.system(size: 12, weight: .semibold))
            .foregroundStyle(syncChangesNeedsReview ? Color.orange : NeonUIStyle.accentBlue)
            .contentShape(Rectangle())
        }
        .menuStyle(.borderlessButton)
        .fixedSize()
        .accessibilityLabel("Sync changes")
        .accessibilityValue(
            syncChangesNeedsReview
                ? "\(viewModel.recentExternalSyncChanges.count) recent changes, review required"
                : "\(viewModel.recentExternalSyncChanges.count) recent changes"
        )
        .accessibilityHint("Opens the ten latest external file sync changes above the status bar.")
    }

    private func syncChangeMenuTitle(_ change: EditorViewModel.ExternalSyncChange) -> String {
        let state = change.kind == .needsReview ? "Needs review" : "Refreshed"
        let timestamp = change.timestamp.formatted(.relative(presentation: .named))
        return "\(state): \(change.fileName) — \(timestamp)"
    }

    private var syncChangesNeedsReview: Bool {
        viewModel.recentExternalSyncChanges.contains { $0.kind == .needsReview }
    }

    private func syncChangeSystemImage(_ kind: EditorViewModel.ExternalSyncChangeKind) -> String {
        switch kind {
        case .refreshed: return "checkmark.circle"
        case .needsReview: return "exclamationmark.triangle"
        }
    }
#endif

    private var externalFileRefreshStatusSystemImage: String {
        switch viewModel.externalFileRefreshStatus?.kind {
        case .refreshing: return "arrow.clockwise"
        case .refreshed: return "checkmark.circle"
        case .needsReview: return "exclamationmark.triangle"
        case nil: return "arrow.clockwise"
        }
    }

    @ViewBuilder
    var wordCountView: some View {
        HStack(spacing: 10) {
            if let externalStatus = viewModel.externalFileRefreshStatus {
                Label(
                    externalStatus.message,
                    systemImage: externalFileRefreshStatusSystemImage
                )
                .font(.system(size: 11, weight: .medium))
                .foregroundStyle(externalStatus.kind == .needsReview ? Color.orange : Color.secondary)
                .lineLimit(1)
                .accessibilityLabel("External file refresh status")
                .accessibilityValue(externalStatus.message)
                .padding(.leading, 12)
            }

            if !projectRefreshStatusMessage.isEmpty {
                Label(
                    projectRefreshStatusMessage,
                    systemImage: isProjectFileIndexing ? "arrow.clockwise" : "checkmark.circle"
                )
                .font(.system(size: 11, weight: .medium))
                .foregroundStyle(.secondary)
                .lineLimit(1)
                .accessibilityLabel("Project refresh status")
                .accessibilityValue(projectRefreshStatusMessage)
                .padding(.leading, 12)
            }

            if droppedFileLoadInProgress {
                HStack(spacing: 8) {
                    if droppedFileProgressDeterminate {
                        ProgressView(value: droppedFileLoadProgress)
                            .progressViewStyle(.linear)
                            .frame(width: 130)
                    } else {
                        ProgressView()
                            .frame(width: 18)
                    }
                    Text(droppedFileProgressDeterminate ? "\(droppedFileLoadLabel) \(importProgressPercentText)" : "\(droppedFileLoadLabel) Loading…")
                        .font(.system(size: 11))
                        .foregroundColor(.secondary)
                        .lineLimit(1)
                }
                .padding(.leading, 12)
            }

            if !remoteSessionStatusBadgeText.isEmpty {
                remoteSessionBadge
            }
            if !selectedRemoteDocumentBadgeText.isEmpty {
                selectedRemoteDocumentBadge
            }
            Spacer()
            HStack(spacing: 8) {
                Text(macStatusBarText)
                    .font(.system(size: 12))
                    .foregroundColor(.secondary)
                    .lineLimit(1)
                    .truncationMode(.middle)
                if statusBarShowCursor {
                    Button(action: copyCurrentEditorReference) {
                        Image(systemName: "doc.on.doc")
                    }
                    .buttonStyle(.plain)
                    .help("Copy current editor reference")
                    .accessibilityLabel("Copy current editor reference")
                }
                if shouldPresentLargeFileSessionUI {
                    largeFileSessionBadge
                }
#if os(macOS)
                if statusBarShowEncoding, viewModel.selectedTab != nil {
                    encodingStatusMenu
                }
                if !viewModel.recentExternalSyncChanges.isEmpty {
                    syncChangesMenu
                }
#endif
            }
            .padding(.bottom, 8)
            .padding(.trailing, 16)
        }
        .background(editorSurfaceBackgroundStyle)
    }

    private var largeFileStatusBadge: some View {
        Text(largeFileStatusBadgeText)
            .font(.system(size: 11, weight: .semibold))
            .foregroundColor(.secondary)
            .padding(.horizontal, 8)
            .padding(.vertical, 3)
            .background(
                Capsule(style: .continuous)
                    .fill(Color.secondary.opacity(0.16))
            )
            .accessibilityLabel("Large file mode")
            .accessibilityValue(currentLargeFileOpenModeAccessibilityLabel)
            .accessibilityHint(largeFileModeFeatureDetails)
    }

    private var remoteSessionBadge: some View {
        Text(remoteSessionStatusBadgeText)
            .font(.system(size: 11, weight: .semibold))
            .foregroundColor(remoteSessionBadgeForegroundColor)
            .padding(.horizontal, 8)
            .padding(.vertical, 3)
            .background(
                Capsule(style: .continuous)
                    .fill(remoteSessionBadgeBackgroundColor)
            )
            .accessibilityLabel("Remote session status")
            .accessibilityValue(remoteSessionBadgeAccessibilityValue)
    }

    private var selectedRemoteDocumentBadgeText: String {
        guard let tab = viewModel.selectedTab, tab.isRemoteDocument else { return "" }
        return tab.isReadOnlyPreview ? "Remote Document • Read-Only" : "Remote Document • Editable"
    }

    private var selectedRemoteDocumentBadge: some View {
        Text(selectedRemoteDocumentBadgeText)
            .font(.system(size: 11, weight: .semibold))
            .foregroundColor(.secondary)
            .padding(.horizontal, 8)
            .padding(.vertical, 3)
            .background(
                Capsule(style: .continuous)
                    .fill(Color.secondary.opacity(0.16))
            )
            .accessibilityLabel("Selected document status")
            .accessibilityValue(selectedRemoteDocumentBadgeText)
    }

    var largeFileSessionBadge: some View {
        Menu {
            largeFileOpenModeMenuContent
        } label: {
            HStack(spacing: 8) {
                Image(systemName: "bolt.horizontal.circle.fill")
                    .font(.system(size: 12, weight: .semibold))
                    .foregroundStyle(NeonUIStyle.accentBlue)
                Text(largeFileStatusBadgeText)
                    .font(.system(size: 11, weight: .semibold))
                    .foregroundStyle(.primary)
                    .lineLimit(1)
                Image(systemName: "chevron.down")
                    .font(.system(size: 10, weight: .semibold))
                    .foregroundStyle(.secondary)
            }
            .padding(.horizontal, 10)
            .padding(.vertical, 7)
            .background {
#if os(macOS) || os(iOS)
                if #available(macOS 26.0, iOS 26.0, *) {
                    Color.clear.glassEffect(.regular, in: Capsule(style: .continuous))
                } else {
                    Color.clear.background(.ultraThinMaterial, in: Capsule(style: .continuous))
                }
#else
                Color.clear.background(.ultraThinMaterial, in: Capsule(style: .continuous))
#endif
            }
        }
        .menuStyle(.borderlessButton)
        .accessibilityLabel("Large file session")
        .accessibilityValue(currentLargeFileOpenModeAccessibilityLabel)
        .accessibilityHint("\(largeFileModeFeatureDetails) Open large file mode options.")
    }

    @ViewBuilder
    private var largeFileOpenModeMenuContent: some View {
        Section("Large File Mode") {
            Text("\(currentDocumentFileSizeText) • \(viewModel.selectedTab?.isPartialFilePreview == true ? "Read-Only" : "Editable")")
            Text(largeFileModeFeatureDetails)
        }
        Divider()
        Button {
            largeFileOpenModeRaw = "standard"
        } label: {
            largeFileOpenModeMenuLabel(title: "Standard", isSelected: largeFileOpenModeRaw == "standard")
        }
        Button {
            largeFileOpenModeRaw = "deferred"
        } label: {
            largeFileOpenModeMenuLabel(title: "Responsive", isSelected: largeFileOpenModeRaw == "deferred")
        }
        Button {
            largeFileOpenModeRaw = "plainText"
        } label: {
            largeFileOpenModeMenuLabel(title: "Plain Text", isSelected: largeFileOpenModeRaw == "plainText")
        }
    }

    private func largeFileOpenModeMenuLabel(title: String, isSelected: Bool) -> some View {
        HStack {
            Text(title)
            Spacer(minLength: 10)
            if isSelected {
                Image(systemName: "checkmark")
            }
        }
    }

    @ViewBuilder
    private func tabRemoteBadge(for tab: TabData) -> some View {
        if tab.isRemoteDocument {
            Text("Remote")
                .font(.system(size: 9, weight: .semibold))
                .foregroundStyle(viewModel.selectedTabID == tab.id ? Color.accentColor : Color.secondary)
                .padding(.horizontal, 5)
                .padding(.vertical, 2)
                .background(
                    Capsule(style: .continuous)
                        .fill(Color.accentColor.opacity(viewModel.selectedTabID == tab.id ? 0.16 : 0.10))
                )
        }
    }

    private func tabAccessibilityLabel(for tab: TabData) -> String {
        var parts: [String] = [tab.displayName]
        if tab.isRemoteDocument {
            parts.append(tab.isReadOnlyPreview ? "remote read only document" : "remote editable document")
        } else {
            parts.append("local document")
        }
        if tab.isDirty {
            parts.append("unsaved changes")
        }
        return parts.joined(separator: ", ")
    }

    @ViewBuilder
    var tabBarView: some View {
#if os(macOS)
        // AppKit owns the document tab bar outside the SwiftUI editor content.
        EmptyView()
#else
        VStack(spacing: 0) {
#if os(iOS)
            // The strip's background below follows window translucency. Only
            // the selected tab is highlighted: a glass panel around the whole
            // strip turns it into one grey bar on iOS 26 and later.
            MobileNativeFileTabBar(
                tabs: viewModel.tabs.map {
                    MobileNativeFileTabSnapshot(
                        id: $0.id,
                        title: $0.displayName,
                        isDirty: $0.isDirty,
                        isRemote: $0.isRemoteDocument,
                        isReadOnly: $0.isReadOnlyPreview,
                        canRename: $0.fileURL == nil && !$0.isRemoteDocument && !$0.isLoadingContent
                    )
                },
                selectedTabID: viewModel.selectedTabID,
                isCollapsed: usesCollapsibleIPadTabBar && isIPadTabBarCollapsed,
                trailingAccessoryWidth: showsIPadInlineToolbar ? inlineTabRowToolbarReservedWidth : 0,
                transitionColor: UIColor(iOSNonTranslucentSurfaceColor),
                transitionOpacity: enableTranslucentWindow ? 0.35 : 1,
                onTrailingEdgeInsetChange: { inset in
                    if iPadTabBarTrailingEdgeInset != inset {
                        iPadTabBarTrailingEdgeInset = inset
                    }
                },
                onSelect: { tabID in
                    // Tapping the current tab of the collapsed bar expands it.
                    if usesCollapsibleIPadTabBar,
                       isIPadTabBarCollapsed,
                       tabID == viewModel.selectedTabID {
                        withAnimation(.snappy(duration: 0.22)) {
                            isIPadTabBarCollapsed = false
                        }
                        return
                    }
                    viewModel.selectTab(id: tabID)
                },
                onClose: { tabID in
                    guard let tab = viewModel.tabs.first(where: { $0.id == tabID }) else { return }
                    requestCloseTab(tab)
                },
                onMove: { sourceID, destinationID, insertBefore in
                    reorderDroppedTab(
                        draggedTabID: sourceID,
                        destinationTabID: destinationID,
                        insertBefore: insertBefore
                    )
                },
                onAdd: { viewModel.addNewTab() },
                onRename: { tabID in
                    viewModel.selectTab(id: tabID)
                    viewModel.beginRenamingSelectedTab()
                }
            )
            .overlay(alignment: .trailing) {
                if showsIPadInlineToolbar {
                    Group {
                        if usesPhoneLandscapeChrome {
                            phoneLandscapeToolbarCapsule(height: max(0, iOSTabBarHeight - 8))
                                .onGeometryChange(for: CGFloat.self) { $0.size.width } action: { width in
                                    if abs(phoneLandscapeToolbarWidth - width) > 0.5 {
                                        phoneLandscapeToolbarWidth = width
                                    }
                                }
                        } else {
                            iPadInlineToolbarCapsule(height: max(0, iOSTabBarHeight - 4))
                        }
                    }
                    .padding(.trailing, IPadInlineToolbarMetrics.trailingPadding)
                    .transition(.opacity)
                }
            }
#elseif os(visionOS)
            GlassSurface(
                enabled: visionOSSystemGlassEnabled,
                material: primaryGlassMaterial,
                fallbackColor: iOSNonTranslucentSurfaceColor,
                shape: .rounded(14),
                chromeStyle: .single
            ) {
                scrollableFileTabBar
            }
#else
            EmptyView()
#endif
        }
#if os(iOS)
        .frame(height: iOSTabBarHeight, alignment: .center)
        .clipped()
        .modifier(IOSTopEdgeTabGapModifier())
        .background(
            enableTranslucentWindow
                ? AnyShapeStyle(.ultraThinMaterial)
                : AnyShapeStyle(iOSNonTranslucentSurfaceColor)
        )
#else
        .frame(height: min(max(mobileTabBarHeight, 42), 60), alignment: .center)
        .background(
            enableTranslucentWindow
            ? AnyShapeStyle(.ultraThinMaterial)
            : (useIOSUnifiedSolidSurfaces ? AnyShapeStyle(iOSNonTranslucentSurfaceColor) : AnyShapeStyle(Color.clear))
        )
        .contentShape(Rectangle())
        .zIndex(10)
#endif
#endif
    }

#if os(iOS)
    /// iPad collapses its tab bar to a slim strip; iPhone keeps a fixed bar.
    var usesCollapsibleIPadTabBar: Bool {
        usesIPadChrome
    }

    /// Room the tab strip leaves for the toolbar in the tab row. The iPhone
    /// landscape toolbar changes with the document, so it is measured.
    private var inlineTabRowToolbarReservedWidth: CGFloat {
        guard usesPhoneLandscapeChrome else { return IPadInlineToolbarMetrics.reservedWidth }
        let estimate = PhoneLandscapeChromePolicy.toolbarButtonSize * 5 + IPadTopToolbarMetrics.horizontalPadding * 2
        let width = phoneLandscapeToolbarWidth > 0 ? phoneLandscapeToolbarWidth : estimate
        return width + 4
    }

    private var iOSTabBarHeight: CGFloat {
        guard usesCollapsibleIPadTabBar else {
            return min(max(mobileTabBarHeight, 42), 60)
        }
        // The tab row keeps the height confirmed on TestFlight 1232.
        return min(max(mobileTabBarHeight + 2, 44), 56)
    }

    private func reorderDroppedTab(
        draggedTabID: UUID,
        destinationTabID: UUID,
        insertBefore: Bool
    ) {
        guard draggedTabID != destinationTabID else { return }
        if insertBefore {
            viewModel.moveTab(tabID: draggedTabID, beforeTabID: destinationTabID)
        } else {
            viewModel.moveTab(tabID: draggedTabID, afterTabID: destinationTabID)
        }
    }
#endif

#if os(visionOS)
    private var scrollableFileTabBar: some View {
        ScrollViewReader { proxy in
            ScrollView(.horizontal, showsIndicators: false) {
                fileTabBarContent
                    .padding(5)
                    .background(
                        fileTabBarContainerShape
                            .fill(visionOSSystemGlassEnabled ? Color.clear : Color.secondary.opacity(0.065))
                    )
                    .overlay(
                        fileTabBarContainerShape
                            .stroke(Color.secondary.opacity(0.10), lineWidth: 1)
                    )
                    .clipShape(fileTabBarContainerShape)
                    .padding(.leading, tabBarLeadingPadding)
                    .padding(.trailing, 10)
                    .padding(.vertical, 6)
            }
            .onChange(of: viewModel.selectedTabID) { _, selectedTabID in
                guard let selectedTabID else { return }
                proxy.scrollTo(selectedTabID)
            }
        }
        .modifier(FileTabBarScrollFadeMask(mask: fileTabBarScrollMask))
    }

    private var fileTabBarContent: some View {
        HStack(spacing: 6) {
            if viewModel.tabs.isEmpty {
                emptyFileTabButton
            } else {
                ForEach(viewModel.tabs) { tab in
                    fileTabItem(for: tab)
                        .id(tab.id)
                }
            }
        }
    }

    private var emptyFileTabButton: some View {
        Button {
            viewModel.addNewTab()
        } label: {
            HStack(spacing: 6) {
                Text("Untitled 1")
                    .lineLimit(1)
                    .font(.system(size: 12, weight: .semibold))
                Image(systemName: "plus")
                    .font(.system(size: 10, weight: .bold))
                    .foregroundStyle(NeonUIStyle.accentBlue)
            }
            .padding(.horizontal, 10)
            .padding(.vertical, 6)
            .background(
                RoundedRectangle(cornerRadius: 8, style: .continuous)
                    .fill(Color.accentColor.opacity(0.18))
            )
        }
        .buttonStyle(.plain)
    }

    private func fileTabItem(for tab: TabData) -> some View {
        let isSelected = viewModel.selectedTabID == tab.id
        return HStack(spacing: 8) {
            fileTabSelectButton(for: tab, isSelected: isSelected)
            fileTabCloseButton(for: tab)
        }
        .background(
            RoundedRectangle(cornerRadius: 8, style: .continuous)
                .fill(isSelected ? Color.accentColor.opacity(0.24) : Color.secondary.opacity(0.07))
        )
        .contentShape(RoundedRectangle(cornerRadius: 8, style: .continuous))
    }

    private func fileTabSelectButton(for tab: TabData, isSelected: Bool) -> some View {
        Button {
            viewModel.selectTab(id: tab.id)
        } label: {
            fileTabTitleContent(for: tab, isSelected: isSelected)
                .padding(.leading, 10)
                .padding(.vertical, 6)
                .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .accessibilityLabel(tabAccessibilityLabel(for: tab))
        .accessibilityHint("Selects this editor tab.")
#if os(macOS)
        .simultaneousGesture(
            TapGesture(count: 2)
                .onEnded { requestCloseTab(tab) }
        )
#elseif os(iOS)
        .simultaneousGesture(
            TapGesture(count: 2)
                .onEnded { requestCloseTab(tab) }
        )
#endif
    }

    private func fileTabTitleContent(for tab: TabData, isSelected: Bool) -> some View {
        HStack(spacing: 6) {
            tabRemoteBadge(for: tab)
            Text(tab.displayName + (tab.isDirty ? " •" : ""))
                .lineLimit(1)
                .font(.system(size: 12, weight: isSelected ? .semibold : .regular))
            if tab.isReadOnlyPreview {
                Image(systemName: "lock.fill")
                    .font(.system(size: 9, weight: .semibold))
                    .foregroundStyle(.secondary)
            }
        }
    }

    private func fileTabCloseButton(for tab: TabData) -> some View {
        Button {
            requestCloseTab(tab)
        } label: {
            Image(systemName: "xmark")
                .font(.system(size: 10, weight: .bold))
                .padding(.trailing, 10)
        }
        .buttonStyle(.plain)
        .contentShape(Rectangle())
        .help("Close \(tab.name)")
    }

    private var usesMarkdownPreviewTabTransition: Bool {
        isMarkdownPreviewSplitVisible
    }

    private var usesTrailingTabTransition: Bool {
        usesMarkdownPreviewTabTransition
    }

    @ViewBuilder
    private var fileTabBarScrollMask: some View {
        if usesTrailingTabTransition {
            LinearGradient(
                stops: [
                    .init(color: .black, location: 0),
                    .init(color: .black, location: 0.035),
                    .init(color: .black, location: 0.965),
                    .init(color: usesTrailingTabTransition ? .clear : .black, location: 1)
                ],
                startPoint: .leading,
                endPoint: .trailing
            )
        } else {
            Rectangle()
        }
    }


    private var fileTabBarContainerShape: RoundedRectangle {
        RoundedRectangle(cornerRadius: 14, style: .continuous)
    }
#endif

    private var vimStatusSuffix: String {
#if os(macOS)
        guard vimModeEnabled else { return " • Vim: OFF" }
        return vimInsertMode ? " • Vim: INSERT" : " • Vim: NORMAL"
#else
        guard usesRegularIOSLayout else { return "" }
        guard !usesPhoneLandscapeChrome || isPhoneStatusBarExpanded else { return "" }
        guard vimModeEnabled else { return " • Vim: OFF" }
        return vimInsertMode ? " • Vim: INSERT" : " • Vim: NORMAL"
#endif
    }

    var importProgressPercentText: String {
        let clamped = min(max(droppedFileLoadProgress, 0), 1)
        if clamped > 0, clamped < 0.01 { return "1%" }
        return "\(Int(clamped * 100))%"
    }
}

#if os(iOS)
/// Where the system puts the status bar on a side edge (iPhone Duo's outer
/// display) the window has no top safe-area inset and the tabs would touch the
/// screen edge. Keep a small gap above them there.
enum IOSTopEdgeTabGapPolicy {
    nonisolated static let gap: CGFloat = 22

    /// An iPhone in landscape (compact height) has no status bar at the top
    /// either, but nothing to clear there, so it gets no gap.
    nonisolated static func topPadding(topSafeAreaInset: CGFloat, isPhone: Bool, compactHeight: Bool = false) -> CGFloat {
        isPhone && !compactHeight && topSafeAreaInset < 1 ? gap : 0
    }
}

private struct IOSTopEdgeTabGapModifier: ViewModifier {
    @State private var topInset: CGFloat = -1
    @Environment(\.verticalSizeClass) private var verticalSizeClass

    func body(content: Content) -> some View {
        content
            .padding(.top, topInset < 0 ? 0 : IOSTopEdgeTabGapPolicy.topPadding(
                topSafeAreaInset: topInset,
                isPhone: UIDevice.current.userInterfaceIdiom == .phone,
                compactHeight: verticalSizeClass == .compact
            ))
            .onGeometryChange(for: CGFloat.self) { $0.safeAreaInsets.top } action: { topInset = $0 }
    }
}
#endif
