import SwiftUI

#if os(macOS)
import AppKit
#endif

extension ContentView {
    @ViewBuilder
    var projectStructureSidebarPanel: some View {
#if os(macOS)
        projectStructureSidebarBody
            .frame(
                minWidth: clampedProjectSidebarWidth,
                idealWidth: clampedProjectSidebarWidth,
                maxWidth: clampedProjectSidebarWidth
            )
            .background(macSidebarColumnBackground)
#else
        projectStructureSidebarBody
            .frame(
                minWidth: clampedProjectSidebarWidth,
                idealWidth: clampedProjectSidebarWidth,
                maxWidth: clampedProjectSidebarWidth
            )
            .background(editorSurfaceBackgroundStyle)
#endif
    }

    var projectSidebarResizeHandle: some View {
        let drag = DragGesture(minimumDistance: 0)
            .onChanged { value in
                let startWidth = projectSidebarResizeStartWidth ?? clampedProjectSidebarWidth
                if projectSidebarResizeStartWidth == nil {
                    projectSidebarResizeStartWidth = startWidth
                }
                let delta = value.translation.width
                let proposed: CGFloat
                switch projectNavigatorPlacement {
                case .leading:
                    proposed = startWidth + delta
                case .trailing:
                    proposed = startWidth - delta
                }
                let clamped = min(max(proposed, minimumProjectSidebarWidth), maximumProjectSidebarWidth)
                projectSidebarWidth = Double(clamped)
            }
            .onEnded { _ in
                projectSidebarResizeStartWidth = nil
#if os(macOS)
                isProjectSidebarResizeHandleHovered = false
                MacSidebarResizeCursor.reset(ownerID: "project-sidebar")
#endif
            }

#if os(macOS)
        return MacSidebarResizeDivider(
            visibleWidth: projectSidebarResizeHandleWidth,
            hitTargetWidth: projectSidebarResizeHitTargetWidth,
            cursorOwnerID: "project-sidebar",
            accentWidth: projectSidebarResizeHandleAccentWidth,
            accentColor: projectSidebarHandleAccentColor,
            surfaceStyle: projectSidebarHandleSurfaceStyle,
            topSurfaceStyle: macToolbarBackgroundStyle,
            isActive: projectSidebarResizeHandleIsActive,
            isDragging: projectSidebarResizeStartWidth != nil,
            isHovered: $isProjectSidebarResizeHandleHovered,
            drag: drag,
            accessibilityLabel: "Resize Project Sidebar",
            accessibilityHint: "Drag left or right to adjust project sidebar width",
            accessibilityAdjust: { direction in
                let delta: CGFloat = direction == .increment ? 24 : -24
                let adjusted = min(
                    max(CGFloat(projectSidebarWidth) + delta, minimumProjectSidebarWidth),
                    maximumProjectSidebarWidth
                )
                projectSidebarWidth = Double(adjusted)
            }
        )
#else
        return ZStack {
            Rectangle()
                .fill(Color.clear)
            Rectangle()
                .fill(projectSidebarHandleAccentColor)
                .frame(width: projectSidebarResizeHandleAccentWidth)
                .clipShape(Capsule())
                .padding(.vertical, projectSidebarResizeHandleIsActive ? 30 : 0)
                .frame(maxWidth: .infinity, alignment: .center)
        }
        .frame(width: projectSidebarResizeHandleWidth)
        .background(projectSidebarHandleSurfaceStyle)
        .contentShape(Rectangle())
        .gesture(drag)
        .accessibilityElement()
        .accessibilityLabel("Resize Project Sidebar")
        .accessibilityHint("Drag left or right to adjust project sidebar width")
#endif
    }

    var projectSidebarHandleAccentColor: Color {
#if os(macOS)
        return projectSidebarResizeHandleIsActive
            ? Color.accentColor.opacity(0.55)
            : Color.clear
#else
        let isActive = projectSidebarResizeHandleIsActive
        if isActive { return Color.accentColor.opacity(0.70) }
        // iPad shows no resting divider line; it appears only while resizing.
        return UIDevice.current.userInterfaceIdiom == .pad ? Color.clear : projectSidebarHandleDividerColor
#endif
    }

    var projectSidebarResizeHandleAccentWidth: CGFloat {
#if os(macOS)
        projectSidebarResizeHandleIsActive ? 2 : 0
#else
        projectSidebarResizeHandleIsActive ? 2.5 : 1.5
#endif
    }

    var projectSidebarHandleDividerColor: Color {
        colorScheme == .dark ? Color.white.opacity(0.30) : Color.black.opacity(0.22)
    }

    var projectSidebarResizeHandleIsActive: Bool {
#if os(macOS)
        isProjectSidebarResizeHandleHovered || projectSidebarResizeStartWidth != nil
#else
        projectSidebarResizeStartWidth != nil
#endif
    }

    var projectSidebarHandleSurfaceStyle: AnyShapeStyle {
#if os(macOS)
        return macResizeHandleSurfaceStyle
#else
        if enableTranslucentWindow {
            return editorSurfaceBackgroundStyle
        }
        return useIOSUnifiedSolidSurfaces
            ? AnyShapeStyle(iOSNonTranslucentSurfaceColor)
            : AnyShapeStyle(Color.clear)
#endif
    }

    /// The resize hit target must use the same surface as the adjacent panes.
    /// Keeping the material here avoids a visible strip or desktop bleed-through
    /// at the 11-point interaction boundary.
    var macResizeHandleSurfaceStyle: AnyShapeStyle {
#if os(macOS)
        editorSurfaceBackgroundStyle
#else
        AnyShapeStyle(Color.clear)
#endif
    }

    func utilitySidebarHeader(integratedIntoProjectCard: Bool = false) -> some View {
        // iPhone landscape has little height: only the Project/AI switch stays.
        let compact = usesPhoneLandscapeChrome
        return VStack(alignment: .leading, spacing: 8) {
            if !compact {
            HStack(spacing: 10) {
                Image(systemName: utilitySidebarMode.symbolName)
                    .font(.headline.weight(.semibold))
                    .foregroundStyle(.tint)
                    .frame(width: 32, height: 32)
                    .background(
                        Color.accentColor.opacity(0.12),
                        in: RoundedRectangle(cornerRadius: 10, style: .continuous)
                    )

                VStack(alignment: .leading, spacing: 2) {
                    Text(utilitySidebarMode.headerTitle)
                        .font(.headline.weight(.semibold))
                    Text(utilitySidebarMode.subtitle)
                        .font(.subheadline)
                        .foregroundStyle(.secondary)
                        .lineLimit(1)
                }

                Spacer(minLength: 8)
            }
            }

            Picker("Sidebar Content", selection: Binding(
                get: { utilitySidebarMode },
                set: { utilitySidebarModeRaw = $0.rawValue }
            )) {
                ForEach(UtilitySidebarMode.allCases) { mode in
                    Text(mode.title)
                        .tag(mode)
                }
            }
            .pickerStyle(.segmented)
            .controlSize(compact ? .small : .regular)
            .tint(.accentColor)
            .frame(maxWidth: .infinity)
        }
        .padding(.horizontal, compact ? 10 : 16)
        .padding(.top, compact ? 6 : 10)
        .padding(.bottom, integratedIntoProjectCard ? 2 : (compact ? 4 : 10))
        .accessibilityElement(children: .contain)
        .accessibilityLabel("Sidebar Content")
        .accessibilityHint("Choose Project or AI Assistant")
    }

    var utilitySidebarHeaderTopInset: CGFloat {
#if os(macOS)
        8
#else
        0
#endif
    }

    /// Keeps the AI tab on the same inset card surface as the project browser.
    /// The project browser owns this treatment internally, while the AI view is
    /// composed from a header and chat body and therefore needs the same shell
    /// at this level.
    var aiChatSidebarPanelContent: some View {
        VStack(spacing: 0) {
            utilitySidebarHeader()
                .padding(.top, utilitySidebarHeaderTopInset)
            aiChatSidebarBody
                .padding(.top, 8)
        }
        .background(
            utilitySidebarSurfaceFill,
            in: RoundedRectangle(cornerRadius: utilitySidebarCornerRadius, style: .continuous)
        )
        .overlay {
            RoundedRectangle(cornerRadius: utilitySidebarCornerRadius, style: .continuous)
                .stroke(utilitySidebarSurfaceStroke, lineWidth: 1.2)
        }
        .clipShape(RoundedRectangle(cornerRadius: utilitySidebarCornerRadius, style: .continuous))
        .padding(utilitySidebarOuterPadding)
    }

    /// Matches ProjectStructureSidebarView's fill in each platform and window
    /// translucency mode, so switching between Project and AI does not change
    /// the panel surface.
    private var utilitySidebarSurfaceFill: AnyShapeStyle {
        if enableTranslucentWindow {
#if os(macOS)
            return AnyShapeStyle(Color.clear)
#else
            return AnyShapeStyle(.ultraThinMaterial)
#endif
        }
#if os(macOS)
        return AnyShapeStyle(.ultraThinMaterial)
#else
        return AnyShapeStyle(currentEditorTheme(colorScheme: colorScheme).background)
#endif
    }

    private var utilitySidebarSurfaceStroke: Color {
        colorScheme == .dark
            ? Color.white.opacity(0.12)
            : Color.black.opacity(0.08)
    }

    private var utilitySidebarCornerRadius: CGFloat {
#if os(macOS)
        22
#else
        20
#endif
    }

    private var utilitySidebarOuterPadding: EdgeInsets {
#if os(macOS)
        EdgeInsets(top: 8, leading: 8, bottom: 8, trailing: 8)
#else
        EdgeInsets()
#endif
    }

    /// iPad lays its content out under the bottom safe area, where the
    /// floating status pill (and the bottom toolbar, when enabled) also sits.
    /// Reserve that space so the last project rows can scroll into view.
    private var projectSidebarListBottomContentMargin: CGFloat {
#if os(iOS)
        if usesIOSBottomToolbar {
            return MobileToolbarPresentationPolicy.standardHeight + 96
        }
        return usesIPadTopToolbar ? 80 : 0
#else
        0
#endif
    }

    var projectStructureSidebarBody: some View {
        VStack(spacing: 0) {
            if utilitySidebarMode == .assistant {
                aiChatSidebarPanelContent
            } else {
                ProjectStructureSidebarView(
                    rootFolderURL: projectRootFolderURL,
                    nodes: projectTreeNodes,
                    selectedFileURL: viewModel.selectedTab?.fileURL,
                    showSupportedFilesOnly: showSupportedProjectFilesOnly,
                    showHiddenFiles: showHiddenProjectFiles,
                    ignoredFolderNamesRaw: $projectIgnoredFolderNamesRaw,
                    translucentBackgroundEnabled: enableTranslucentWindow,
                    boundaryEdge: projectNavigatorPlacement == .leading ? .trailing : .leading,
                    onOpenFile: { openFileFromToolbar() },
                    onOpenFolder: { openProjectFolder() },
                    onCloseProjectFolder: { closeProjectFolder() },
                    onCloseProjectFolderAndTabs: { requestCloseProjectFolderAndTabs() },
                    onOpenProjectFolder: { setProjectFolder($0) },
                    onToggleSupportedFilesOnly: { showSupportedProjectFilesOnly = $0 },
                    onToggleHiddenFiles: { showHiddenProjectFiles = $0 },
                    onOpenProjectFile: { url in
                        Task { @MainActor in
                            openProjectFileFromProjectSidebar(url: url)
                        }
                    },
                    onRefreshTree: { refreshProjectBrowserState(showsStatusFeedback: true) },
                    onRevealInFinder: { revealProjectItemInFileBrowser($0) },
                    onCopyPath: { copyProjectItemPath($0) },
                    onCreateProjectFile: { startProjectItemCreation(kind: .file, in: $0) },
                    onCreateProjectFolder: { startProjectItemCreation(kind: .folder, in: $0) },
                    onCreatePythonProject: { startPythonProjectTemplate() },
                    onRenameProjectItem: { startProjectItemRename($0) },
                    onDuplicateProjectItem: { duplicateProjectItem($0) },
                    onDeleteProjectItem: { requestDeleteProjectItem($0) },
                    findInFilesQuery: $findInFilesQuery,
                    findInFilesCaseSensitive: $findInFilesCaseSensitive,
                    findInFilesReplaceQuery: $findInFilesReplaceQuery,
                    findInFilesSelectedMatchIDs: $findInFilesSelectedMatchIDs,
                    findInFilesResults: findInFilesResults,
                    findInFilesStatusMessage: findInFilesStatusMessage,
                    findInFilesSourceMessage: findInFilesSourceMessage,
                    isApplyingFindInFilesReplace: isApplyingFindInFilesReplace,
                    onFindInFilesSearch: { startFindInFiles() },
                    onFindInFilesClear: { clearFindInFiles() },
                    onToggleFindInFilesSelection: { toggleFindInFilesMatchSelection($0) },
                    onSelectAllFindInFilesMatches: { selectAllFindInFilesMatches() },
                    onSelectNoFindInFilesMatches: { clearFindInFilesSelection() },
                    onApplyFindInFilesReplace: { applyProjectWideReplaceFromFindInFiles() },
                    onCancelFindInFilesReplace: { cancelProjectWideReplaceFromFindInFiles() },
                    onSelectFindInFilesMatch: { selectFindInFilesMatch($0) },
                    activateFindInFilesToken: projectSidebarFindInFilesRequestToken,
                    activateTerminalToken: projectSidebarTerminalRequestToken,
                    compareDiffPresentation: sidebarCompareDiffPresentation,
                    onCloseCompareDiff: { sidebarCompareDiffPresentation = nil },
                    revealURL: projectTreeRevealURL,
                    activateFilesToken: projectSidebarRevealRequestToken,
                    gitFileStatusMap: gitViewModel.fileStatusMap,
                    embeddedHeader: AnyView(utilitySidebarHeader(integratedIntoProjectCard: true)),
                    listBottomContentMargin: projectSidebarListBottomContentMargin,
                    compactChrome: usesPhoneLandscapeChrome,
                    onLoadDirectory: { directory, completion in
                        refreshProjectTreeSubtree(at: directory, completion: completion)
                    }
                )
            }
        }
    }

#if os(macOS)
    @MainActor
    func showTerminalInProjectSidebar() {
        showProjectStructureSidebar = true
        projectSidebarTerminalRequestToken &+= 1
    }
#endif
}

#if os(macOS)
enum MacSidebarResizeCursor {
    private(set) static var activeOwnerID: String?
    private static var generation: UInt = 0

    static func set(ownerID: String) {
        generation &+= 1
        activeOwnerID = ownerID
        NSCursor.resizeLeftRight.set()
    }

    static func reset(ownerID: String) {
        guard activeOwnerID == ownerID else { return }
        generation &+= 1
        activeOwnerID = nil
        NSCursor.arrow.set()
    }

}

struct MacSidebarResizeDivider<ResizeGesture: Gesture>: View where ResizeGesture.Value == DragGesture.Value {
    let visibleWidth: CGFloat
    let hitTargetWidth: CGFloat
    let cursorOwnerID: String
    let accentWidth: CGFloat
    let accentColor: Color
    let surfaceStyle: AnyShapeStyle
    let topSurfaceStyle: AnyShapeStyle
    let isActive: Bool
    let isDragging: Bool
    @Binding var isHovered: Bool
    let drag: ResizeGesture
    let accessibilityLabel: String
    let accessibilityHint: String
    let accessibilityAdjust: ((AccessibilityAdjustmentDirection) -> Void)?

    var body: some View {
        ZStack {
            Rectangle()
                .fill(surfaceStyle)

            VStack(spacing: 0) {
                Rectangle()
                    .fill(topSurfaceStyle)
                    .frame(height: 42)
                Spacer(minLength: 0)
            }

            Rectangle()
                .fill(accentColor)
                .frame(width: accentWidth)
                .clipShape(Capsule())
                .padding(.vertical, isActive ? 26 : 8)
                .frame(maxWidth: .infinity, alignment: .center)
        }
        .frame(width: visibleWidth)
        .overlay {
            MacSidebarResizeCursorTrackingView(
                isHovered: $isHovered,
                isDragging: isDragging,
                cursorOwnerID: cursorOwnerID
            )
                .frame(width: hitTargetWidth)
                .contentShape(Rectangle())
                .gesture(drag)
        }
        .onDisappear {
            isHovered = false
            MacSidebarResizeCursor.reset(ownerID: cursorOwnerID)
        }
        .accessibilityElement()
        .accessibilityLabel(accessibilityLabel)
        .accessibilityHint(accessibilityHint)
        .accessibilityAdjustableAction { direction in
            accessibilityAdjust?(direction)
        }
    }
}

private struct MacSidebarResizeCursorTrackingView: NSViewRepresentable {
    @Binding var isHovered: Bool
    let isDragging: Bool
    let cursorOwnerID: String

    func makeNSView(context: Context) -> TrackingView {
        let view = TrackingView()
        view.onHoverChanged = { hovering in
            isHovered = hovering
        }
        view.isDragging = isDragging
        view.cursorOwnerID = cursorOwnerID
        return view
    }

    func updateNSView(_ nsView: TrackingView, context: Context) {
        nsView.onHoverChanged = { hovering in
            isHovered = hovering
        }
        nsView.isDragging = isDragging
        nsView.cursorOwnerID = cursorOwnerID
        if isDragging || isHovered {
            MacSidebarResizeCursor.set(ownerID: cursorOwnerID)
        }
    }

    final class TrackingView: NSView {
        var onHoverChanged: ((Bool) -> Void)?
        var isDragging: Bool = false
        var cursorOwnerID: String = "resize-handle"
        private var trackingArea: NSTrackingArea?

        override func updateTrackingAreas() {
            super.updateTrackingAreas()
            if let trackingArea {
                removeTrackingArea(trackingArea)
            }
            let options: NSTrackingArea.Options = [
                .mouseEnteredAndExited,
                .activeInActiveApp,
                .inVisibleRect
            ]
            let area = NSTrackingArea(rect: .zero, options: options, owner: self, userInfo: nil)
            addTrackingArea(area)
            trackingArea = area
        }

        override func mouseEntered(with event: NSEvent) {
            onHoverChanged?(true)
            MacSidebarResizeCursor.set(ownerID: cursorOwnerID)
        }

        override func mouseExited(with event: NSEvent) {
            onHoverChanged?(false)
            guard !isDragging else { return }

            MacSidebarResizeCursor.reset(ownerID: cursorOwnerID)
        }
    }
}
#endif
