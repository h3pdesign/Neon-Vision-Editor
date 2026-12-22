import SwiftUI

extension ContentView {
    /// Project cards are a persistent split surface on regular-width layouts,
    /// but a modal sheet on iPhone. Do not reopen that sheet as a side effect of
    /// app activation or project-index refresh; the toolbar remains the explicit
    /// entry point on compact layouts.
    var shouldAutomaticallyPresentMarkdownProjectPreview: Bool {
#if os(iOS)
        usesRegularIOSLayout
#else
        true
#endif
    }

    var markdownProjectPreviewMode: MarkdownProjectPreviewMode {
        get { MarkdownProjectPreviewMode(rawValue: markdownProjectPreviewModeRaw) ?? .grid }
        nonmutating set { markdownProjectPreviewModeRaw = newValue.rawValue }
    }

    var markdownProjectPreviewContentFilter: MarkdownProjectPreviewContentFilter {
        get { MarkdownProjectPreviewContentFilter(rawValue: markdownProjectPreviewContentFilterRaw) ?? .markdown }
        nonmutating set { markdownProjectPreviewContentFilterRaw = newValue.rawValue }
    }

    var markdownProjectPreviewPlacement: MarkdownProjectPreviewPlacement {
        MarkdownProjectPreviewPlacement.resolved(markdownProjectPreviewPlacementRaw)
    }

    var markdownProjectPreviewSortOrder: MarkdownProjectPreviewSortOrder {
        get { MarkdownProjectPreviewSortOrder(rawValue: markdownProjectPreviewSortOrderRaw) ?? .name }
        nonmutating set {
            markdownProjectPreviewSortOrderRaw = newValue.rawValue
            markdownProjectPreviewModel.setSortOrder(newValue)
        }
    }

    var isMarkdownProjectPreviewVisible: Bool {
        markdownProjectPreviewEnabled &&
        isMarkdownProjectPreviewPresented &&
        markdownProjectPreviewRoot != nil &&
        !isSafeModeActive &&
        !brainDumpLayoutEnabled &&
        !focusModeEnabled
    }

    private var markdownProjectPreviewRoot: URL? {
#if os(macOS)
        markdownProjectPreviewSession.projectRoot
#else
        projectRootFolderURL
#endif
    }

    var hasMarkdownOrPDFProjectPreviewFiles: Bool {
        guard projectFileIndexHasCompleted else { return false }
        return projectFileIndexSnapshot.entries.contains { entry in
            let pathExtension = entry.url.pathExtension.lowercased()
            return ["md", "markdown", "mdown", "mkdn", "mdx", "pdf"].contains(pathExtension)
        }
    }

    private var availableMarkdownProjectPreviewFilter: MarkdownProjectPreviewContentFilter {
        let hasMarkdown = projectFileIndexSnapshot.entries.contains { entry in
            ["md", "markdown", "mdown", "mkdn", "mdx"].contains(entry.url.pathExtension.lowercased())
        }
        let hasPDF = projectFileIndexSnapshot.entries.contains { entry in
            entry.url.pathExtension.lowercased() == "pdf"
        }
        switch (hasMarkdown, hasPDF) {
        case (true, true): return .both
        case (false, true): return .pdf
        default: return .markdown
        }
    }

    func toggleMarkdownProjectPreviewFromToolbar() {
        let shouldShow = !isMarkdownProjectPreviewPresented
        if shouldShow {
            hasManuallyHiddenMarkdownProjectPreview = false
            presentMarkdownProjectPreviewIfAvailable()
        } else {
            hasManuallyHiddenMarkdownProjectPreview = true
            isMarkdownProjectPreviewPresented = false
        }
    }

    func presentMarkdownProjectPreviewIfAvailable() {
        guard !hasManuallyHiddenMarkdownProjectPreview else { return }
        guard hasMarkdownOrPDFProjectPreviewFiles else { return }
        if !markdownProjectPreviewContentFilterMatchesAvailableFiles {
            markdownProjectPreviewContentFilter = availableMarkdownProjectPreviewFilter
        }
        isMarkdownProjectPreviewPresented = true
        markdownProjectPreviewEnabled = true
        refreshMarkdownProjectPreview()
    }

    private var markdownProjectPreviewContentFilterMatchesAvailableFiles: Bool {
        projectFileIndexSnapshot.entries.contains { entry in
            let pathExtension = entry.url.pathExtension.lowercased()
            let isMarkdown = ["md", "markdown", "mdown", "mkdn", "mdx"].contains(pathExtension)
            let isPDF = pathExtension == "pdf"
            return (isMarkdown && markdownProjectPreviewContentFilter.includesMarkdown)
                || (isPDF && markdownProjectPreviewContentFilter.includesPDF)
        }
    }

    private var markdownProjectPreviewRefreshSignature: String {
        let rootPath = projectRootFolderURL?.standardizedFileURL.path ?? ""
        let fileSignature = projectFileIndexSnapshot.entries
            .filter { entry in
                let pathExtension = entry.url.pathExtension.lowercased()
                let isMarkdown = ["md", "markdown", "mdown", "mkdn", "mdx"].contains(pathExtension)
                let isPDF = pathExtension == "pdf"
                return (isMarkdown && markdownProjectPreviewContentFilter.includesMarkdown)
                    || (isPDF && markdownProjectPreviewContentFilter.includesPDF)
            }
            .map { entry in
                "\(entry.standardizedPath)|\(entry.contentModificationDate?.timeIntervalSinceReferenceDate ?? -1)|\(entry.fileSize ?? -1)"
            }
            .sorted()
            .joined(separator: "\n")
        return "\(rootPath)\n\(markdownProjectPreviewContentFilter.rawValue)\n\(fileSignature)"
    }

    func refreshMarkdownProjectPreview(force: Bool = false) {
        guard isMarkdownProjectPreviewVisible,
              markdownProjectPreviewRoot != nil else {
            cancelMarkdownProjectPreviewRefresh()
            return
        }
        // A new document has not installed its local project index yet. It
        // must not cancel the existing group's prepared cards while doing so.
        guard projectFileIndexHasCompleted else { return }
        markdownProjectPreviewSession.isIndexReady = true
        markdownProjectPreviewSession.indexedFileCount = projectFileIndexSnapshot.entries.count
        let signature = markdownProjectPreviewRefreshSignature
        guard force || signature != markdownProjectPreviewLastRefreshSignature else { return }
        markdownProjectPreviewLastRefreshSignature = signature
        markdownProjectPreviewModel.setSortOrder(markdownProjectPreviewSortOrder)
        markdownProjectPreviewModel.refresh(
            entries: projectFileIndexSnapshot.entries,
            projectRoot: projectRootFolderURL,
            contentFilter: markdownProjectPreviewContentFilter,
            force: force,
            reason: force ? "Manual refresh: preparing" : "Project files changed: updating"
        )
    }

    func cancelMarkdownProjectPreviewRefresh(windowDisappeared: Bool = false) {
#if os(macOS)
        // The coordinator releases group-owned work when its final owner
        // closes. Hiding one tab or its local focus layout is not that event.
        if windowDisappeared || focusModeEnabled || brainDumpLayoutEnabled { return }
#endif
        markdownProjectPreviewLastRefreshSignature = nil
        if windowDisappeared {
            markdownProjectPreviewModel.stopLoadingWork()
            return
        }
        markdownProjectPreviewModel.cancel()
    }

    func openMarkdownProjectPreviewFile(_ url: URL) {
        _ = viewModel.openFile(url: url)
#if os(iOS)
        // The compact card browser is a sheet on iPhone, so dismiss it after
        // selecting a file. On iPad the cards are a persistent split pane and
        // must remain visible while the editor selection changes.
        if usesCompactIOSLayout {
            isMarkdownProjectPreviewPresented = false
        }
#endif
    }

    private var markdownProjectPreviewCurrentURL: URL? {
#if os(macOS)
        return viewModel.selectedTab?.fileURL
#elseif os(iOS)
        // The compact card browser is a sheet rather than the split preview,
        // so the selected editor tab is the persistent marker source while
        // the sheet is open.
        return viewModel.selectedTab?.fileURL
#else
        return isMarkdownPreviewSplitVisible ? viewModel.selectedTab?.fileURL : nil
#endif
    }

    /// Files open in editor tabs. On the Mac each native tab is a window with
    /// its own model, so the whole tab group counts, as in Compare Open Tabs.
    private var markdownProjectPreviewOpenTabPaths: Set<String> {
#if os(macOS)
        _ = nativeTabGroupRevision
        let tabs = MacDocumentWindowTabs.shared.openDocuments(inGroupOf: viewModel)
#else
        let tabs = viewModel.tabs
#endif
        return MarkdownProjectPreviewCardData.openTabPaths(from: tabs.map(\.fileURL))
    }

    @ViewBuilder
    var markdownProjectPreviewPanel: some View {
#if os(macOS)
        MacSharedProjectCards(pane: markdownProjectPreviewSession.nativePane,
                              content: AnyView(markdownProjectPreviewPanelContent))
#else
        markdownProjectPreviewPanelContent
#endif
    }

    private var markdownProjectPreviewPanelContent: some View {
        MarkdownProjectPreviewPanel(
            cards: markdownProjectPreviewModel.cards,
            folderSections: markdownProjectPreviewModel.folderSections,
            projectRootName: projectRootFolderURL?.lastPathComponent,
            artworkRevision: markdownProjectPreviewModel.artworkRevision,
            currentPreviewURL: markdownProjectPreviewCurrentURL,
            openTabPaths: markdownProjectPreviewOpenTabPaths,
            isIndexing: !markdownProjectPreviewSession.isIndexReady && isProjectFileIndexing,
            isIndexReady: markdownProjectPreviewSession.isIndexReady,
            indexedFileCount: markdownProjectPreviewSession.indexedFileCount,
            isPreparingPreviews: markdownProjectPreviewModel.isLoading,
            previewStatus: markdownProjectPreviewModel.loadingStatus,
            translucentBackgroundEnabled: enableTranslucentWindow,
            mode: Binding(
                get: { markdownProjectPreviewMode },
                set: { markdownProjectPreviewMode = $0 }
            ),
            contentFilter: Binding(
                get: { markdownProjectPreviewContentFilter },
                set: {
                    markdownProjectPreviewContentFilter = $0
                    refreshMarkdownProjectPreview()
                }
            ),
            sortOrder: Binding(
                get: { markdownProjectPreviewSortOrder },
                set: { markdownProjectPreviewSortOrder = $0 }
            ),
            onOpen: openMarkdownProjectPreviewFile,
            onLoadArtwork: markdownProjectPreviewModel.loadArtwork,
            onReleaseArtwork: markdownProjectPreviewModel.releaseArtwork,
            onReveal: revealProjectItem,
            onRefresh: { refreshMarkdownProjectPreview(force: true) }
        )
        .background(editorSurfaceBackgroundStyle)
    }

    var clampedMarkdownProjectPreviewWidthIfAvailable: CGFloat {
#if os(macOS)
        clampedMarkdownProjectPreviewWidth
#else
        300
#endif
    }

#if os(macOS)
    // The header contains sort, layout, and file filters. Keeping the whole
    // card surface above this width prevents the title and controls from
    // collapsing into a character-by-character vertical column.
    var minimumMarkdownProjectPreviewWidth: CGFloat { CGFloat(markdownProjectPreviewMode.minimumPaneWidth) }
    var maximumMarkdownProjectPreviewWidth: CGFloat {
        guard previewPaneAvailableWidth > 0 else { return 520 }
        let previewReservation = (isMarkdownPreviewSplitVisible || isWebPreviewSplitVisible)
            ? previewPaneResizeHandleWidth + minimumPreviewPaneWidth
            : 0
        let available = previewPaneAvailableWidth
            - minimumEditorPaneWidth
            - previewReservation
            - macOSResizeHitTargetWidth
        return max(minimumMarkdownProjectPreviewWidth, min(560, available))
    }

    var clampedMarkdownProjectPreviewWidth: CGFloat {
        min(
            max(CGFloat(markdownProjectPreviewWidth), minimumMarkdownProjectPreviewWidth),
            maximumMarkdownProjectPreviewWidth
        )
    }

    var markdownProjectPreviewReservedWidth: CGFloat {
        isMarkdownProjectPreviewVisible
            ? clampedMarkdownProjectPreviewWidth + macOSResizeHitTargetWidth
            : 0
    }

    var markdownProjectPreviewResizeHandle: some View {
        let drag = DragGesture(minimumDistance: 0)
            .onChanged { value in
                let startWidth = markdownProjectPreviewResizeStartWidth ?? clampedMarkdownProjectPreviewWidth
                if markdownProjectPreviewResizeStartWidth == nil {
                    markdownProjectPreviewResizeStartWidth = startWidth
                }
                let proposed = markdownProjectPreviewPlacement == .trailing
                    ? startWidth - value.translation.width
                    : startWidth + value.translation.width
                markdownProjectPreviewWidth = Double(min(max(proposed, minimumMarkdownProjectPreviewWidth), maximumMarkdownProjectPreviewWidth))
            }
            .onEnded { _ in
                markdownProjectPreviewResizeStartWidth = nil
                isMarkdownProjectPreviewResizeHandleHovered = false
                MacSidebarResizeCursor.reset(ownerID: "markdown-project-preview")
            }

        return MacSidebarResizeDivider(
            visibleWidth: macOSResizeHitTargetWidth,
            hitTargetWidth: macOSResizeHitTargetWidth,
            cursorOwnerID: "markdown-project-preview",
            accentWidth: isMarkdownProjectPreviewResizeHandleHovered || markdownProjectPreviewResizeStartWidth != nil ? 2 : 0,
            accentColor: Color.accentColor.opacity(0.55),
            surfaceStyle: macResizeHandleSurfaceStyle,
            topSurfaceStyle: macToolbarBackgroundStyle,
            isActive: isMarkdownProjectPreviewResizeHandleHovered || markdownProjectPreviewResizeStartWidth != nil,
            isDragging: markdownProjectPreviewResizeStartWidth != nil,
            isHovered: $isMarkdownProjectPreviewResizeHandleHovered,
            drag: drag,
            accessibilityLabel: "Resize Markdown project preview",
            accessibilityHint: "Drag left or right to adjust the Markdown card panel width",
            accessibilityAdjust: { direction in
                let delta: CGFloat = direction == .increment ? 24 : -24
                markdownProjectPreviewWidth = Double(min(max(clampedMarkdownProjectPreviewWidth + delta, minimumMarkdownProjectPreviewWidth), maximumMarkdownProjectPreviewWidth))
            }
        )
    }
#endif
}
