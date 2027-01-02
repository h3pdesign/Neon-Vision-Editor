// ContentView.swift
// Main SwiftUI container for Neon Vision Editor. Hosts the single-document editor UI,
// toolbar actions, AI integration, syntax highlighting, line numbers, and sidebar TOC.

// MARK: - Imports
import SwiftUI
import Combine
import Foundation
import Observation
import UniformTypeIdentifiers
import OSLog
import Dispatch
#if os(macOS)
import AppKit
#elseif canImport(UIKit)
import UIKit
#endif

#if os(macOS)

@MainActor
struct MacWindowBackdropView: NSViewRepresentable {
    let enabled: Bool
    let modeRaw: String
    let isDarkMode: Bool

    func makeNSView(context: Context) -> NSVisualEffectView {
        let view = NSVisualEffectView(frame: .zero)
        view.blendingMode = .behindWindow
        view.state = .active
        view.isEmphasized = true
        Self.configure(view, enabled: enabled, modeRaw: modeRaw, isDarkMode: isDarkMode)
        return view
    }

    func updateNSView(_ nsView: NSVisualEffectView, context: Context) {
        Self.configure(nsView, enabled: enabled, modeRaw: modeRaw, isDarkMode: isDarkMode)
    }

    static func configure(
        _ view: NSVisualEffectView,
        enabled: Bool,
        modeRaw: String,
        isDarkMode: Bool
    ) {
        let kind = ContentView.MacEditorSurfacePolicy.translucentSurfaceKind(modeRaw: modeRaw)
        view.wantsLayer = true
        view.blendingMode = .behindWindow
        view.state = .active
        view.isEmphasized = true
        view.isHidden = !enabled
        let tintAlpha: CGFloat
        switch kind {
        case .stronglyFrosted:
            view.material = .underWindowBackground
            view.alphaValue = 1
            tintAlpha = 0.55
        case .frosted:
            view.material = .underWindowBackground
            view.alphaValue = 0.98
            tintAlpha = 0.48
        case .balanced:
            view.material = .underWindowBackground
            view.alphaValue = 0.96
            tintAlpha = 0.42
        case .light:
            view.material = .underWindowBackground
            view.alphaValue = 0.94
            tintAlpha = 0.36
        case .transparent:
            view.material = .underWindowBackground
            view.alphaValue = 0.92
            tintAlpha = 0.30
        }
        let tintWhite: CGFloat = isDarkMode ? 0.06 : 0.96
        view.layer?.backgroundColor = NSColor(
            calibratedWhite: tintWhite,
            alpha: enabled ? tintAlpha : 0
        ).cgColor
        view.appearance = NSAppearance(named: isDarkMode ? .darkAqua : .aqua)
    }
}
#endif
#if USE_FOUNDATION_MODELS && canImport(FoundationModels)
import FoundationModels
#endif

#if os(macOS)
final class WindowCloseConfirmationDelegate: NSObject, NSWindowDelegate {
    nonisolated(unsafe) weak var forwardedDelegate: NSWindowDelegate?
    var shouldConfirm: (() -> Bool)?
    var hasDirtyTabs: (() -> Bool)?
    var saveAllDirtyTabs: (() -> Bool)?
    var saveAllDirtyTabsAsync: (() async -> Bool)?
    var dialogTitle: (() -> String)?
    var dialogMessage: (() -> String)?
    var onWindowWillClose: (() -> Void)?

    private var isPromptInFlight = false
    func windowShouldClose(_ sender: NSWindow) -> Bool {
        let needsPrompt = shouldConfirm?() == true && hasDirtyTabs?() == true
        if !needsPrompt {
            return forwardedDelegate?.windowShouldClose?(sender) ?? true
        }

        if isPromptInFlight {
            return false
        }
        isPromptInFlight = true

        let alert = NSAlert()
        alert.messageText = dialogTitle?() ?? "Save changes before closing?"
        alert.informativeText = dialogMessage?() ?? "One or more tabs have unsaved changes."
        alert.alertStyle = .warning
        alert.addButton(withTitle: "Save")
        alert.addButton(withTitle: "Don't Save")
        alert.addButton(withTitle: "Cancel")
        alert.beginSheetModal(for: sender) { [weak self] response in
            guard let self else { return }
            switch response {
            case .alertFirstButtonReturn:
                if let save = self.saveAllDirtyTabsAsync {
                    Task { @MainActor in
                        let didSave = await save()
                        self.isPromptInFlight = false
                        if didSave { self.closeConfirmedWindow(sender) }
                    }
                    return
                }
                self.isPromptInFlight = false
                if self.saveAllDirtyTabs?() == true {
                    self.closeConfirmedWindow(sender)
                }
            case .alertSecondButtonReturn:
                self.isPromptInFlight = false
                self.closeConfirmedWindow(sender)
            default:
                self.isPromptInFlight = false
                break
            }
        }
        return false
    }

    private func closeConfirmedWindow(_ window: NSWindow) {
        guard forwardedDelegate?.windowShouldClose?(window) ?? true else { return }
        window.close()
    }

    func window(_ window: NSWindow, willEncodeRestorableState state: NSCoder) {
        forwardedDelegate?.window?(window, willEncodeRestorableState: state)
    }

    func window(_ window: NSWindow, didDecodeRestorableState state: NSCoder) {
        forwardedDelegate?.window?(window, didDecodeRestorableState: state)
    }

    func windowWillClose(_ notification: Notification) {
        onWindowWillClose?()
        forwardedDelegate?.windowWillClose?(notification)
    }

}
#endif

private struct ContentViewWidthPreferenceKey: PreferenceKey {
    static var defaultValue: CGFloat = 0

    static func reduce(value: inout CGFloat, nextValue: () -> CGFloat) {
        value = nextValue()
    }
}

enum IOSSplitChromePolicy {
    nonisolated static func usesAppOwnedChrome(
        usesUnifiedTopHost: Bool,
        usesSplitView: Bool
    ) -> Bool {
        usesUnifiedTopHost && usesSplitView
    }
}

enum IOSAdaptiveLayoutPolicy {
    nonisolated static func usesCompactPhoneToolbar(isPhone: Bool, regularLayout: Bool) -> Bool {
        isPhone && !regularLayout
    }

    nonisolated static func usesRegularLayout(
        horizontalSizeClass: UserInterfaceSizeClass?,
        containerWidth: CGFloat
    ) -> Bool {
        if let horizontalSizeClass {
            return horizontalSizeClass == .regular
        }
        return containerWidth >= 600
    }

    nonisolated static func secondaryPaneIdealWidth(containerWidth: CGFloat) -> CGFloat {
        guard containerWidth > 0 else { return 300 }
        return min(max(containerWidth * 0.4, 280), 520)
    }
}

enum IOSVerticalToolbarPolicy {
    nonisolated static let minimumColumnWidth: CGFloat = 60
    nonisolated static let minimumColumnLength: CGFloat = 160
    nonisolated static let spacing: CGFloat = 8
    /// Length of the vertical status bar (clock, indicators and camera) on
    /// iPhone Duo's outer display, for when the system reports the bar's
    /// column as a safe-area inset but no occlusion region for it.
    nonisolated static let fallbackStatusBarLength: CGFloat = 174

    /// The column for a toolbar on the edge where the system presents vertical
    /// bars, in the coordinates of the safe-area-bounded container. The column
    /// fills that edge's safe-area inset and starts below the status bar and
    /// camera occlusions. Returns nil when bars are horizontal, when no
    /// status-bar occlusion is reported at the top of the column (its start
    /// cannot be placed safely, as on iPhone Duo's unfolded display), or when
    /// no usable column remains.
    nonisolated static func columnFrame(
        edge: HorizontalEdge?,
        containerSize: CGSize,
        safeAreaInsets: EdgeInsets,
        occlusions: [CGRect]
    ) -> CGRect? {
        guard let edge, containerSize.width > 0, containerSize.height > 0 else { return nil }
        let edgeInset = max(0, edge == .leading ? safeAreaInsets.leading : safeAreaInsets.trailing)
        let width = max(edgeInset, minimumColumnWidth)
        let minX = edge == .leading ? -edgeInset : containerSize.width + edgeInset - width
        let maxX = minX + width
        let midHeight = containerSize.height / 2
        var top: CGFloat = 0
        var bottom = containerSize.height
        var reportsStatusBar = false
        for occlusion in occlusions where occlusion.maxX > minX && occlusion.minX < maxX {
            if occlusion.midY < midHeight {
                top = max(top, occlusion.maxY + spacing)
                // The status bar region starts at the top edge; a camera
                // cutout below it does not mark where the bar ends.
                if occlusion.minY <= 0 { reportsStatusBar = true }
            } else {
                bottom = min(bottom, occlusion.minY - spacing)
            }
        }
        // The system status bar shares this edge. Without its region the
        // column would start at the top and cover the clock and indicators.
        // When the edge has a real bar column (a safe-area inset at least a
        // toolbar wide) start below the bar's usual length instead, so the
        // toolbar still joins the other system controls on that edge.
        if !reportsStatusBar {
            guard edgeInset >= minimumColumnWidth else { return nil }
            top = max(top, fallbackStatusBarLength + spacing)
        }
        guard bottom - top >= minimumColumnLength else { return nil }
        return CGRect(x: minX, y: top, width: width, height: bottom - top)
    }
}

/// Aligns a trailing preview pane with a fold. On a foldable iPhone, the
/// system reports the crease as a vertical `.division` reserved region.
enum IOSHingeSplitPolicy {
    nonisolated static let minimumEditorWidth: CGFloat = 280
    nonisolated static let minimumPaneWidth: CGFloat = 280

    /// The frame width for a trailing pane whose outer edge, after
    /// `trailingInset`, starts at the trailing edge of the one vertical
    /// division that crosses the container. Returns nil when there is no such
    /// division, when several are reported, or when either side would be
    /// narrower than its minimum.
    nonisolated static func trailingPaneWidth(
        containerSize: CGSize,
        divisions: [CGRect],
        trailingInset: CGFloat
    ) -> CGFloat? {
        guard containerSize.width > 0, containerSize.height > 0 else { return nil }
        let crossing = divisions.filter { division in
            division.height > division.width &&
            division.minX > 0 && division.maxX < containerSize.width &&
            division.minY < containerSize.height && division.maxY > 0
        }
        guard crossing.count == 1, let division = crossing.first else { return nil }
        let paneWidth = containerSize.width - division.maxX - max(0, trailingInset)
        guard division.minX >= minimumEditorWidth, paneWidth >= minimumPaneWidth else { return nil }
        return paneWidth
    }
}

enum IOSFloatingStatusPolicy {
    /// On iPhone the keyboard shortcut bar is drawn inside the editor, above
    /// the keyboard, so the keyboard safe area does not include it. Lift the
    /// bottom status by the bar's height while it is shown. On iPad the bar is
    /// the keyboard's input accessory and is already part of that safe area.
    nonisolated static func bottomInset(
        isPhone: Bool,
        keyboardVisible: Bool,
        accessoryBarShown: Bool,
        accessoryBarHeight: CGFloat
    ) -> CGFloat {
        isPhone && keyboardVisible && accessoryBarShown ? accessoryBarHeight : 0
    }

    nonisolated static func isVisible(
        brainDumpLayoutEnabled: Bool,
        shouldPinToTop: Bool,
        findPresented: Bool,
        pinnedPresentation: Bool,
        phoneToolbarMinimized: Bool = false
    ) -> Bool {
        guard !brainDumpLayoutEnabled, !findPresented, !phoneToolbarMinimized else { return false }
        return shouldPinToTop == pinnedPresentation
    }

    nonisolated static func shouldPinToTop(
        isPhoneBottomToolbar: Bool,
        compactLayout: Bool,
        keyboardVisible: Bool
    ) -> Bool {
        !isPhoneBottomToolbar && compactLayout && keyboardVisible
    }

    nonisolated static func itemLimit(
        isPhoneBottomToolbar: Bool,
        compactEditing: Bool,
        expanded: Bool,
        regularLimit: Int
    ) -> Int? {
        if isPhoneBottomToolbar { return expanded ? nil : 1 }
        if compactEditing { return expanded ? regularLimit : 1 }
        return regularLimit
    }
}

#if os(iOS) || os(visionOS)
struct MobileFloatingStatusOverlayModifier: ViewModifier {
    let showsStatus: Bool
    let centered: Bool
    let bottomInset: CGFloat
    let status: AnyView
    var bottomToolbar: ((CGFloat) -> AnyView?)? = nil
    // Given the column length, returns the toolbar for a system vertical bar edge.
    var verticalToolbar: ((CGFloat) -> AnyView?)? = nil

    func body(content: Content) -> some View {
        content.overlay {
#if os(iOS) && IOS_27_1_DUO_LAYOUT
            if #available(iOS 27.1, *), let verticalToolbar {
                IOSVerticalEdgeToolbarOverlay(
                    verticalToolbar: verticalToolbar,
                    horizontalOverlay: { includesToolbar in AnyView(horizontalOverlay(includesToolbar: includesToolbar)) }
                )
            } else {
                horizontalOverlay(includesToolbar: true)
            }
#else
            horizontalOverlay(includesToolbar: true)
#endif
        }
    }

    private func horizontalOverlay(includesToolbar: Bool) -> some View {
        GeometryReader { proxy in
            VStack(spacing: 12) {
                if showsStatus { status }
                if includesToolbar, let toolbar = bottomToolbar?(proxy.size.width) { toolbar }
            }
            .padding(.trailing, centered ? 0 : 12)
            .padding(.bottom, (centered ? 8 : 12) + bottomInset)
            .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: centered ? .bottom : .bottomTrailing)
        }
    }
}

/// Publishes the preview pane width that lines the split up with a display
/// fold, or nil where the system reports none.
struct IOSHingeSplitReaderModifier: ViewModifier {
    @Binding var paneWidth: CGFloat?
    let trailingInset: CGFloat

    func body(content: Content) -> some View {
#if os(iOS) && IOS_27_1_DUO_LAYOUT
        if #available(iOS 27.1, *) {
            let trailingInset = trailingInset
            content.onGeometryChange(for: CGFloat?.self) { proxy in
                IOSHingeSplitPolicy.trailingPaneWidth(
                    containerSize: proxy.size,
                    divisions: proxy.reservedRegions(kind: .division).map(\.frame),
                    trailingInset: trailingInset
                )
            } action: { width in
                if paneWidth != width { paneWidth = width }
            }
        } else {
            content
        }
#else
        content
#endif
    }
}

#if os(iOS) && IOS_27_1_DUO_LAYOUT
/// Mounts the editor toolbar in the edge column where the system presents
/// vertical bars (for example below the status bar on iPhone Duo's outer display).
@available(iOS 27.1, *)
private struct IOSVerticalEdgeToolbarOverlay: View {
    @Environment(\.toolbarVerticalEdge) private var toolbarVerticalEdge
    let verticalToolbar: (CGFloat) -> AnyView?
    let horizontalOverlay: (Bool) -> AnyView

    var body: some View {
        GeometryReader { proxy in
            let column = IOSVerticalToolbarPolicy.columnFrame(
                edge: toolbarVerticalEdge,
                containerSize: proxy.size,
                safeAreaInsets: proxy.safeAreaInsets,
                occlusions: proxy.reservedRegions(kind: .occlusion).map(\.frame)
            )
            if let column, let toolbar = verticalToolbar(column.height) {
                horizontalOverlay(false)
                toolbar
                    .frame(width: column.width, height: column.height, alignment: .top)
                    .position(x: column.midX, y: column.midY)
            } else {
                horizontalOverlay(true)
            }
        }
    }
}
#endif
#endif

private struct DroppedFileProgressOverlayModifier: ViewModifier {
    let isLoading: Bool
    let isDeterminate: Bool
    let progress: Double
    let label: String
    let percentText: String
    let topPadding: CGFloat

    func body(content: Content) -> some View {
        content.overlay(alignment: .topTrailing) {
            if isLoading {
                HStack(spacing: 8) {
                    if isDeterminate {
                        ProgressView(value: progress)
                            .progressViewStyle(.linear)
                            .frame(width: 120)
                    } else {
                        ProgressView()
                            .frame(width: 16)
                    }
                    Text(isDeterminate ? "\(label) \(percentText)" : "\(label) Loading…")
                        .font(.system(size: 11, weight: .medium))
                        .lineLimit(1)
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
                .padding(.top, topPadding)
                .padding(.trailing, 12)
            }
        }
    }
}

// Utility: quick width calculation for strings with a given font (AppKit-based)
extension String {
#if os(macOS)
    func width(usingFont font: NSFont) -> CGFloat {
        let attributes = [NSAttributedString.Key.font: font]
        let size = (self as NSString).size(withAttributes: attributes)
        return size.width
    }
#endif
}

// MARK: - Root View

// Manages the editor area, toolbar, popovers, and bridges to the view model for file I/O and metrics.
struct ContentView: View {
    enum EditorLayoutPreset: String, CaseIterable, Identifiable {
        case writing
        case code
        case markdown
        case review
        case pyDev

        var id: String { rawValue }

        var title: String {
            switch self {
            case .writing: return NSLocalizedString("Writing", comment: "Editor layout preset")
            case .code: return NSLocalizedString("Code", comment: "Editor layout preset")
            case .markdown: return NSLocalizedString("Markdown", comment: "Editor layout preset")
            case .review: return NSLocalizedString("Review", comment: "Editor layout preset")
            case .pyDev: return "PyDev"
            }
        }

        var symbol: String {
            switch self {
            case .writing: return "pencil.and.outline"
            case .code: return "chevron.left.forwardslash.chevron.right"
            case .markdown: return "doc.richtext"
            case .review: return "checkmark.seal"
            case .pyDev: return "terminal"
            }
        }

        var summary: String {
            switch self {
            case .writing: return NSLocalizedString("A clean, distraction-free canvas for prose.", comment: "Editor layout preset")
            case .code: return NSLocalizedString("Dense source editing with navigation and minimap support.", comment: "Editor layout preset")
            case .markdown: return NSLocalizedString("Wrapped Markdown editing with an optional rendered preview.", comment: "Editor layout preset")
            case .review: return NSLocalizedString("Source, project context, and preview together for review work.", comment: "Editor layout preset")
            case .pyDev: return NSLocalizedString("Python source, project files, tests, and terminal work in one layout.", comment: "Editor layout preset")
            }
        }

        var detailLines: [String] {
            switch self {
            case .writing: return [NSLocalizedString("Wrapped lines", comment: "Editor layout feature"), NSLocalizedString("Larger 16 pt editor", comment: "Editor layout feature"), NSLocalizedString("Sidebars and previews hidden", comment: "Editor layout feature")]
            case .code: return [NSLocalizedString("Unwrapped lines", comment: "Editor layout feature"), NSLocalizedString("Line numbers and minimap", comment: "Editor layout feature"), NSLocalizedString("Project navigation visible", comment: "Editor layout feature")]
            case .markdown: return [NSLocalizedString("Wrapped lines", comment: "Editor layout feature"), NSLocalizedString("Line numbers without minimap", comment: "Editor layout feature"), NSLocalizedString("Markdown preview when supported", comment: "Editor layout feature")]
            case .review: return [NSLocalizedString("Wrapped lines", comment: "Editor layout feature"), NSLocalizedString("Line numbers and project navigation", comment: "Editor layout feature"), NSLocalizedString("Keeps the current preview mode", comment: "Editor layout feature")]
            case .pyDev: return [NSLocalizedString("Unwrapped lines", comment: "Editor layout feature"), NSLocalizedString("Line numbers and minimap", comment: "Editor layout feature"), NSLocalizedString("Project navigation for src/tests", comment: "Editor layout feature")]
            }
        }

        var lineWrapEnabled: Bool {
            self != .code && self != .pyDev
        }

        var lineNumbersVisible: Bool {
            self != .writing
        }

        var minimapVisible: Bool {
            self == .code || self == .pyDev
        }

        var editorSidebarVisible: Bool {
            self != .writing && self != .markdown
        }

        var projectSidebarVisible: Bool {
            self == .code || self == .review || self == .pyDev
        }

        var editorFontSize: CGFloat {
            self == .writing ? 16 : 14
        }
    }

    enum PreviewMode: String, Equatable {
        case none
        case json
        case yaml
        case markdown
        case web
        case image
        case pdf

        func toggled(for requestedMode: PreviewMode?) -> PreviewMode {
            guard let requestedMode, requestedMode != .none else { return .none }
            return self == requestedMode ? .none : requestedMode
        }
    }

    enum UtilitySidebarMode: String, CaseIterable, Identifiable {
        case project
        case assistant

        var id: String { rawValue }

        var title: String {
            switch self {
            case .project: "Project"
            case .assistant: "AI"
            }
        }

        var headerTitle: String {
            switch self {
            case .project: "Project"
            case .assistant: "AI Assistant"
            }
        }

        var subtitle: String {
            switch self {
            case .project: "Browse and manage your files"
            case .assistant: "Ask questions about your project"
            }
        }

        var symbolName: String {
            switch self {
            case .project: "folder"
            case .assistant: "sparkles"
            }
        }
    }

    enum PerformancePreset: String, CaseIterable, Identifiable {
        case balanced
        case largeFiles
        case battery

        var id: String { rawValue }

        /// The chosen preset, or Battery while the device saves power.
        static func effective(
            rawValue: String,
            followsLowPowerMode: Bool,
            lowPowerModeEnabled: Bool
        ) -> PerformancePreset {
            if followsLowPowerMode, lowPowerModeEnabled { return .battery }
            return PerformancePreset(rawValue: rawValue) ?? .balanced
        }
    }

    enum DelimitedViewMode: String, CaseIterable, Identifiable {
        case table
        case text

        var id: String { rawValue }
    }

    enum PlistViewMode: String, CaseIterable, Identifiable {
        case structure
        case text

        var id: String { rawValue }
    }

    enum CrashReportViewMode: String, CaseIterable, Identifiable {
        case structure
        case text

        var id: String { rawValue }
    }

    enum LogViewMode: String, CaseIterable, Identifiable {
        case summary
        case text

        var id: String { rawValue }
    }

    enum ProjectSidebarCreationKind: String {
        case file
        case folder

        var title: String {
            switch self {
            case .file:
                return NSLocalizedString("New File", comment: "Project sidebar creation title for files")
            case .folder:
                return NSLocalizedString("New Folder", comment: "Project sidebar creation title for folders")
            }
        }

        var namePlaceholder: String {
            switch self {
            case .file:
                return NSLocalizedString("File name", comment: "Project sidebar file name placeholder")
            case .folder:
                return NSLocalizedString("Folder name", comment: "Project sidebar folder name placeholder")
            }
        }
    }

    struct DelimitedTableSnapshot: Sendable {
        var header: [String]
        var rows: [[String]]
        let totalRows: Int
        let displayedRows: Int
        let truncated: Bool
    }

    struct DelimitedCellPosition: Hashable {
        let rowIndex: Int?
        let columnIndex: Int
    }

    struct DelimitedTableParseError: LocalizedError {
        let message: String
        var errorDescription: String? { message }
    }

    struct PlistStructureNode: Identifiable, Hashable {
        let id: String
        let key: String
        let kind: String
        let value: String
        let children: [PlistStructureNode]

        var optionalChildren: [PlistStructureNode]? {
            children.isEmpty ? nil : children
        }
    }

    let startupBehavior: StartupBehavior
    let safeModeMessage: String?
    let windowFrameAutosaveName: String?
    let onWindowClosed: (() -> Void)?
    let initialEditorLayoutPresetRawValue: String?
    // Native document hosts now keep a permanent owner. Ordinary State retains
    // local presentation without replicating the shared-host fallback/box and
    // environment lookup in every property and captured ContentView value.
    @State var editorLayoutPresetOverride: EditorLayoutPreset?
    @State private var didApplyInitialEditorLayoutPreset = false

    init(
        startupBehavior: StartupBehavior = .standard,
        safeModeMessage: String? = nil,
        windowFrameAutosaveName: String? = nil,
        onWindowClosed: (() -> Void)? = nil,
        initialEditorLayoutPresetRawValue: String? = nil,
        markdownProjectPreviewSession: MarkdownProjectPreviewSession? = nil
    ) {
        self.startupBehavior = startupBehavior
        self.safeModeMessage = safeModeMessage
        self.windowFrameAutosaveName = windowFrameAutosaveName
        self.onWindowClosed = onWindowClosed
        self.initialEditorLayoutPresetRawValue = initialEditorLayoutPresetRawValue
        let previewSession = markdownProjectPreviewSession ?? MarkdownProjectPreviewSession()
        self._markdownProjectPreviewSession = State(initialValue: previewSession)
        self._markdownProjectPreviewModel = StateObject(wrappedValue: previewSession.model)
#if os(macOS)
        self._gitViewModel = State(initialValue: previewSession.gitViewModel)
#endif
    }

    var isSafeModeActive: Bool {
#if os(macOS)
        if viewModel.isSafeModeRecoveryWindow { return true }
#endif
        return startupBehavior == .safeMode
    }

    var effectiveShowCodeMinimap: Bool {
        showCodeMinimap && !isSafeModeActive && !focusModeEnabled
    }

    enum EditorPerformanceThresholds {
        static let largeFileBytes = 12_000_000
        static let largeFileBytesHTMLCSV = 4_000_000
        static let largeFileBytesMobile = 8_000_000
        static let largeFileBytesHTMLCSVMobile = 3_000_000
        static let heavyFeatureUTF16Length = 450_000
        static let tocMaterializationUTF16Length = 400_000
        static let delimitedPreviewByteBudget = 512_000

        static func shouldMaterializeTOC(
            isLargeFileModeEnabled: Bool,
            documentUTF16Length: Int,
            usesFileBackedStorage: Bool,
            fileByteCount: Int
        ) -> Bool {
            guard !isLargeFileModeEnabled,
                  documentUTF16Length < tocMaterializationUTF16Length else { return false }
            return !usesFileBackedStorage || fileByteCount <= tocMaterializationUTF16Length
        }

        static func shouldUseLargeDocumentOptimizations(
            byteCount: Int,
            lineCount: Int,
            byteThreshold: Int,
            lineThreshold: Int
        ) -> Bool {
            byteCount >= byteThreshold || (
                byteCount >= minimumBytesForLargeFileLineThreshold &&
                lineCount >= lineThreshold
            )
        }

        static func shouldPresentLargeFileSessionUI(
            isExcessiveFileCandidate: Bool,
            responsiveOptimizationsEnabled: Bool
        ) -> Bool {
            isExcessiveFileCandidate && responsiveOptimizationsEnabled
        }
        static let largeFileLineBreaks = 40_000
        static let largeFileLineBreaksHTMLCSV = 15_000
        static let largeFileLineBreaksMobile = 25_000
        static let largeFileLineBreaksHTMLCSVMobile = 10_000
        static let minimumBytesForLargeFileLineThreshold = 1_000_000
    }
    static let completionSignposter = OSSignposter(subsystem: "h3p.Neon-Vision-Editor", category: "InlineCompletion")
    nonisolated static func plistISO8601String(from date: Date) -> String {
        ISO8601DateFormatter().string(from: date)
    }

    struct CompletionCacheEntry {
        let suggestion: String
        let createdAt: Date
    }

    struct LargeFileEstimateCacheEntry {
        let tabID: UUID?
        let contentRevision: Int?
        let language: String
        let byteThreshold: Int
        let lineThreshold: Int
        let exceedsByteThreshold: Bool
        let exceedsLineThreshold: Bool
    }

    struct SavedDraftTabSnapshot: Codable {
        enum StorageMode: String, Codable, Equatable {
            case materialized
            case fileBacked
        }

        let name: String
        let content: String
        let language: String
        let fileURLString: String?
        let lineEndingRawValue: String?
        let fileEncodingIdentifierRawValue: String?
        let usesAutomaticFileEncoding: Bool?
        let storageMode: StorageMode?
        let fileBackedRestoreRecord: FileBackedTextDocument.RestoreRecord?
        let fileBackedSessionState: FileBackedTextDocument.SessionState?

        init(
            name: String,
            content: String,
            language: String,
            fileURLString: String?,
            lineEndingRawValue: String? = nil,
            fileEncodingIdentifierRawValue: String? = nil,
            usesAutomaticFileEncoding: Bool? = nil,
            storageMode: StorageMode? = nil,
            fileBackedRestoreRecord: FileBackedTextDocument.RestoreRecord? = nil,
            fileBackedSessionState: FileBackedTextDocument.SessionState? = nil
        ) {
            self.name = name
            self.content = content
            self.language = language
            self.fileURLString = fileURLString
            self.lineEndingRawValue = lineEndingRawValue
            self.fileEncodingIdentifierRawValue = fileEncodingIdentifierRawValue
            self.usesAutomaticFileEncoding = usesAutomaticFileEncoding
            self.storageMode = storageMode
            self.fileBackedRestoreRecord = fileBackedRestoreRecord
            self.fileBackedSessionState = fileBackedSessionState
        }
    }

    struct SavedDraftSnapshot: Codable {
        let tabs: [SavedDraftTabSnapshot]
        let selectedIndex: Int?
        let createdAt: Date
    }

    // Environment-provided view model and theme/error bindings
#if os(macOS)
    @EditorDocumentModel var viewModel
#else
    @Environment(EditorViewModel.self) var viewModel
#endif
    @EnvironmentObject private var supportPurchaseManager: SupportPurchaseManager
    @EnvironmentObject var appUpdateManager: AppUpdateManager
    @Environment(\.colorScheme) var colorScheme
#if os(macOS)
    @Environment(\.locale) private var documentAccessoryLocale
#endif
#if os(iOS) || os(visionOS)
    @Environment(\.horizontalSizeClass) var horizontalSizeClass
    @Environment(\.verticalSizeClass) var verticalSizeClass
    @ScaledMetric(relativeTo: .caption) var mobileTabBarHeight: CGFloat = 42
#endif
#if os(macOS)
    @Environment(\.openWindow) private var sceneOpenWindow
    @Environment(\.openSettings) private var sceneOpenSettingsAction
    @Environment(\.nativeEditorWindowActions) private var nativeEditorWindowActions
    var openWindow: OpenWindowAction { nativeEditorWindowActions?.openWindow ?? sceneOpenWindow }
    var openSettingsAction: OpenSettingsAction { nativeEditorWindowActions?.openSettings ?? sceneOpenSettingsAction }
#endif
    @Environment(\.showGrokError) var showGrokError
    @Environment(\.grokErrorMessage) var grokErrorMessage

    // Single-document fallback state (used when no tab model is selected)
    @AppStorage("SelectedAIModel") var selectedModelRaw: String = AIModel.appleIntelligence.rawValue
    @AppStorage(SettingsPreferenceKey.editorAgentAllowPrivateCloudCompute) var editorAgentAllowPrivateCloudCompute: Bool = false
    @State var singleContent: String = ""
    @State var singleLanguage: String = "plain"
    @State var caretStatus: String = "Ln 1, Col 1"
    @State var caretLine: Int = 1
    @State var caretColumn: Int = 1
    @AppStorage(SettingsPreferenceKey.editorFontSize) var editorFontSize: Double = 14
    @AppStorage(SettingsPreferenceKey.editorFontName) var editorFontName: String = ""
    @AppStorage(SettingsPreferenceKey.lineHeight) var editorLineHeight: Double = 1.0
    @AppStorage(SettingsPreferenceKey.showLineNumbers) var showLineNumbers: Bool = true
    @AppStorage("SettingsHighlightCurrentLine") var highlightCurrentLine: Bool = false
    @AppStorage("SettingsHighlightMatchingBrackets") var highlightMatchingBrackets: Bool = false
    @AppStorage("SettingsShowIndentationGuides") var showIndentationGuides: Bool = false
    @AppStorage("SettingsColumnGuide") var editorColumnGuide: Int = 0
    @AppStorage("SettingsShowScopeGuides") var showScopeGuides: Bool = false
    @AppStorage("SettingsHighlightScopeBackground") var highlightScopeBackground: Bool = false
    @AppStorage("SettingsShowCodeMinimap") var showCodeMinimap: Bool = false
#if os(macOS)
    @AppStorage(EditorPathBarModel.storageKey) var showEditorPathBar: Bool = true
#endif
    @AppStorage(SettingsPreferenceKey.lineWrapEnabled) var settingsLineWrapEnabled: Bool = true
    // Removed showHorizontalRuler and showVerticalRuler AppStorage properties
    @AppStorage(SettingsPreferenceKey.indentStyle) var indentStyle: String = "spaces"
    @AppStorage(SettingsPreferenceKey.indentWidth) var indentWidth: Int = 4
    @AppStorage("SettingsAutoIndent") var autoIndentEnabled: Bool = true
    @AppStorage("SettingsAutoCloseBrackets") var autoCloseBracketsEnabled: Bool = false
    @AppStorage("SettingsTrimTrailingWhitespace") var trimTrailingWhitespaceEnabled: Bool = false
    @AppStorage("SettingsCompletionEnabled") var isAutoCompletionEnabled: Bool = false
    @AppStorage("SettingsCompletionFromDocument") var completionFromDocument: Bool = false
    @AppStorage("SettingsCompletionFromSyntax") var completionFromSyntax: Bool = false
#if os(macOS)
    @AppStorage(SystemWordCompletion.enabledDefaultsKey) var isSystemWordCompletionEnabled: Bool = false
    @AppStorage(CompletionHeuristics.vocabularyCompletionDefaultsKey) var isVocabularyCompletionEnabled: Bool = true
#endif
#if os(macOS)
    @AppStorage(MeierScriptConsoleDefaults.visibleKey) var isMeierScriptConsoleVisible: Bool = true
    @AppStorage(MeierScriptConsoleDefaults.scriptVisibleKey) var isScriptConsoleVisible: Bool = false
    @State var meierScriptConsole = MeierScriptConsoleModel()
#endif
    @AppStorage("SettingsReopenLastSession") var reopenLastSession: Bool = true
    @AppStorage("SettingsOpenWithBlankDocument") var openWithBlankDocument: Bool = true
    @AppStorage("SettingsShowRecentFilesOnEmptyDocuments") var showRecentFilesOnEmptyDocuments: Bool = true
    @AppStorage("SettingsConfirmCloseDirtyTab") var confirmCloseDirtyTab: Bool = true
    @AppStorage("SettingsConfirmClearEditor") var confirmClearEditor: Bool = true
#if !os(macOS)
    @AppStorage(SettingsPreferenceKey.activeTab) var settingsActiveTab: String = "general"
#endif
    @AppStorage("ToolbarCollapsed") var startsWithToolbarCollapsed: Bool = false
    @State var isToolbarCollapsed: Bool = false
    @AppStorage("SettingsAppearance") var appearance: String = "system"
    @AppStorage(SettingsPreferenceKey.themeName) private var settingsThemeName: String = "Neon Glow"
    @AppStorage(SettingsPreferenceKey.themeColorIntensity) private var settingsThemeColorIntensity: String = ThemeColorIntensity.dimmed.rawValue
    @AppStorage(SettingsPreferenceKey.themeBoldKeywords) private var settingsThemeBoldKeywords: Bool = false
    @AppStorage(SettingsPreferenceKey.themeItalicComments) private var settingsThemeItalicComments: Bool = false
    @AppStorage(SettingsPreferenceKey.themeUnderlineLinks) private var settingsThemeUnderlineLinks: Bool = false
    @AppStorage(SettingsPreferenceKey.themeBoldMarkdownHeadings) private var settingsThemeBoldMarkdownHeadings: Bool = false
    @AppStorage("SettingsMarkdownFormattingToolbarCollapsed") var markdownFormattingToolbarCollapsed: Bool = true
#if os(macOS)
    @AppStorage(SettingsPreferenceKey.markdownFloatingFormattingBarMac) var showMarkdownFloatingFormattingBarMac: Bool = false
#endif
    @AppStorage(SettingsPreferenceKey.themeHexOverrides) private var settingsThemeHexOverridesData: Data = Data()
    @State var lastProviderUsed: String = "Apple"
    @State private var highlightRefreshToken: Int = 0
    @State var editorExternalMutationRevision: Int = 0
    @State private var secondaryContentContext: SecondaryContentContext?

    // Persisted API tokens for external providers
    @State var grokAPIToken: String = ""
    @State var openAIAPIToken: String = ""
    @State var geminiAPIToken: String = ""
    @State var anthropicAPIToken: String = ""
    @State var openCodeGoAPIToken: String = ""
    @AppStorage("OpenCodeGoModelID") var openCodeGoModelID: String = OpenCodeGoConfig.defaultModel
    @State var cheaperInferenceAPIToken: String = ""
    @AppStorage("CheaperInferenceModelID") var cheaperInferenceModelID: String = CheaperInferenceConfig.defaultModel
    @AppStorage(APIRouteConfig.modelDefaultsKey) var apiRouteModelID: String = APIRouteConfig.defaultModel

    // Debounce/cancellation handles for inline completion
    @State var completionDebounceTask: Task<Void, Never>?
    @State var completionTask: Task<Void, Never>?
    @State var lastCompletionTriggerSignature: String = ""
    @State var isApplyingCompletion: Bool = false
    @State var completionCache: [String: CompletionCacheEntry] = [:]
    @State var sessionPersistenceScheduler = SessionPersistenceScheduler()
    @State var pdfNoteAutoSaveTask: Task<Void, Never>?
    @State var pdfNoteAutoSaveRevision: Int?
    @State var lastPersistedSessionSignature: String = ""
    @State var lastPersistedSessionBookmarkSignature: String = ""
    @State var lastPersistedDraftSignature: String = ""
    @State private var largeFileEstimateCache: LargeFileEstimateCacheEntry?
#if os(iOS) || os(visionOS)
    @AppStorage("EnableTranslucentWindow") var enableTranslucentWindow: Bool = false
#else
    @AppStorage("EnableTranslucentWindow") var enableTranslucentWindow: Bool = false
#endif
#if os(macOS)
    @AppStorage("SettingsOpaqueEditorSurfaceMac") var opaqueEditorSurfaceMac: Bool = true
#endif
#if os(iOS) || os(visionOS)
    @State private var previousKeyboardAccessoryVisibility: Bool? = nil
    @State var markdownPreviewSheetDetent: PresentationDetent = .medium
#endif
#if os(macOS)
    @AppStorage("SettingsMacTranslucencyMode") var macTranslucencyModeRaw: String = "balanced"
#endif

    @State var showFindReplace: Bool = false
    @State var showSettingsSheet: Bool = false
    @State var showUpdateDialog: Bool = false
    @State var findQuery: String = ""
    @State var replaceQuery: String = ""
    @AppStorage("EditorFindUsesRegex") var findUsesRegex: Bool = false
    @AppStorage("EditorFindCaseSensitive") var findCaseSensitive: Bool = false
    @AppStorage("EditorFindWholeWord") var findWholeWord: Bool = false
    @State var findStatusMessage: String = ""
    @State var findMatchCount: Int = 0
    @State var findSession = EditorFindSessionState()
    @State var findRefreshTask: Task<Void, Never>?
    @State var findRefreshGeneration: Int = 0
    @State var findScope: SearchScope = .currentFile
    @State var findInFilesScope: SearchScope = .project
    @State var localShowProjectStructureSidebar: Bool = false
#if os(macOS)
    @AppStorage(MacDocumentTabPolicy.projectSidebarVisibilityPreferenceKey)
    var nativeTabsProjectSidebarVisible: Bool = false
#endif
    @AppStorage(JevContextRankingConfig.enabledDefaultsKey) var jevContextRankingEnabled = false
    @State var aiChatConversation = AIChatConversation()
    @State var showCompactSidebarSheet: Bool = false
    @State var showCompactProjectSidebarSheet: Bool = false
    @State var projectRootFolderURL: URL? = nil
    @State var gitViewModel = GitViewModel()
    @State var showGitChangesEditor: Bool = false
    @State var projectTreeNodes: [ProjectTreeNode] = []
    @State var projectTreeRefreshGeneration: Int = 0
    /// Folder reads asked for in the same moment are read and put into the tree together.
    @State var projectSubtreeLoadQueue = ProjectSubtreeLoadQueue()
    @State var projectTreeRevealURL: URL? = nil
    @AppStorage("SettingsShowSupportedProjectFilesOnly") var showSupportedProjectFilesOnly: Bool = true
    @AppStorage("SettingsShowHiddenProjectFiles") var showHiddenProjectFiles: Bool = false
    @AppStorage(ProjectIgnoredFolders.defaultsKey) var projectIgnoredFolderNamesRaw: String = ProjectIgnoredFolders.defaultRawValue
    @AppStorage(SettingsPreferenceKey.showInvisibleCharacters) var showInvisibleCharacters: Bool = false
    @State var projectOverrideIndentWidth: Int? = nil
    @State var projectOverrideLineWrapEnabled: Bool? = nil
    @State var showProjectFolderPicker: Bool = false
    @State var projectFolderSecurityURL: URL? = nil
    @State var pendingCloseTabID: UUID? = nil
    @State var showUnsavedCloseDialog: Bool = false
    @State var showCloseAllTabsDialog: Bool = false
    @State var showCloseProjectFolderAndTabsDialog: Bool = false
    @State private var showExternalConflictDialog: Bool = false
    @State private var showRemoteSaveIssueDialog: Bool = false
    @State private var showExternalConflictCompareSheet: Bool = false
    @State var externalConflictCompareSnapshot: EditorViewModel.ExternalFileComparisonSnapshot?
    @State var externalConflictDiff: DocumentDiff?
    @State private var showRemoteConflictCompareSheet: Bool = false
    @State var remoteConflictCompareSnapshot: EditorViewModel.RemoteConflictComparisonSnapshot?
    @State var remoteConflictDiff: DocumentDiff?
    @State var showCompareTabsPicker: Bool = false
    @State var editorDiffPresentation: DocumentDiffPresentation?
#if os(macOS)
    @State var showFileHistory = false
#endif
    @State var sidebarCompareDiffPresentation: DocumentDiffPresentation?
    @State var showFolderCompare: Bool = false
    @State var markdownConversionProposal: PlainTextMarkdownProposal? = nil
    @State var isConvertingTextToMarkdown: Bool = false
    @State var markdownConversionErrorMessage: String? = nil
    @State var markdownConversionTask: Task<Void, Never>? = nil
    @State var markdownConversionTimeoutTask: Task<Void, Never>? = nil
    @State var markdownConversionTimeoutSeconds: Int = 60
    @State var markdownConversionCompletedChunkCount: Int = 0
    @State var markdownConversionTotalChunkCount: Int = 0
    @State var markdownConversionRequestID: UUID? = nil
    @State var markdownConversionProviderName: String? = nil
    @State var markdownConversionTargetTabID: UUID? = nil
    @State var markdownConversionTargetRange: NSRange? = nil
    @State var jsonStructuringProposal: PlainTextJSONProposal? = nil
    @State var isStructuringTextAsJSON: Bool = false
    @State var jsonStructuringErrorMessage: String? = nil
    @State var jsonStructuringTask: Task<Void, Never>? = nil
    @State var jsonStructuringTimeoutTask: Task<Void, Never>? = nil
    @State var jsonStructuringMode: PlainTextJSONStructureMode = .automatic
    @State var jsonStructuringRequestID: UUID? = nil
    @State var jsonStructuringProviderName: String? = nil
    @State var jsonStructuringTargetTabID: UUID? = nil
    @State var jsonStructuringTargetRange: NSRange? = nil
    @State var showJSONStructuringOptions = false
    @State var showClearEditorConfirmDialog: Bool = false
    @State var pendingReplaceAllPreview: FindReplaceAllPreview? = nil
    @State var pendingFindInFilesReplacement: FindInFilesReplacementPreview? = nil
    @State var pendingAIChatReplacement: AIChatReplacementPreview? = nil
    @State var pendingEditorAgentVerificationPlan: EditorAgentVerificationPlan? = nil
    @State var editorAgentVerificationResult: EditorAgentVerificationResult? = nil
    @State var editorAgentVerificationTask: Task<Void, Never>? = nil
    @State var isEditorAgentVerificationRunning: Bool = false
    @State var showIOSFileImporter: Bool = false
    @State var showIOSFileExporter: Bool = false
    @State var showUnsupportedFileAlert: Bool = false
    @State var unsupportedFileName: String = ""
    @State var showProjectItemCreationPrompt: Bool = false
    @State var projectItemCreationNameDraft: String = ""
    @State var projectItemCreationKind: ProjectSidebarCreationKind = .file
    @State var projectItemCreationParentURL: URL? = nil
    @State var showPythonProjectTemplateSheet: Bool = false
    @State var pythonProjectTemplateDestinationURL: URL = {
#if os(macOS)
        FileManager.default.homeDirectoryForCurrentUser
#else
        FileManager.default.urls(for: .documentDirectory, in: .userDomainMask).first ?? URL(fileURLWithPath: "/")
#endif
    }()
    @State var showProjectItemRenamePrompt: Bool = false
    @State var projectItemRenameNameDraft: String = ""
    @State var projectItemRenameSourceURL: URL? = nil
    @State var showProjectItemDeleteConfirmation: Bool = false
    @State var projectItemDeleteTargetURL: URL? = nil
    @State var projectItemDeleteTargetName: String = ""
    @State var showProjectItemOperationErrorAlert: Bool = false
    @State var projectItemOperationErrorMessage: String = ""
    @State var iosExportDocument: PlainTextDocument = PlainTextDocument(text: "")
    @State var iosExportFilename: String = "Untitled.txt"
    @State var iosExportContentType: UTType = .text
    @State var iosExportTabID: UUID? = nil
    @State var showMarkdownPDFExporter: Bool = false
    @State var showMarkdownHTMLExporter: Bool = false
    @State var markdownHTMLExportDocument: HTMLExportDocument = HTMLExportDocument()
    @State var markdownHTMLExportFilename: String = "Markdown-Preview.html"
    @State var markdownPDFExportDocument: PDFExportDocument = PDFExportDocument()
    @State var markdownPDFExportFilename: String = "Markdown-Preview.pdf"
    @State var markdownPDFExportErrorMessage: String?
    @State var markdownExportErrorTitle: String = "PDF Export Failed"
    @State var markdownPreviewActionStatusMessage: String = ""
    @State var markdownPreviewActionStatusToken: UUID = UUID()
    @State var showQuickSwitcher: Bool = false
    @State var quickSwitcherQuery: String = ""
    @State var showGoToLine: Bool = false
    @State var goToLineInput: String = ""
    @State var showGoToSymbol: Bool = false
    @State var goToSymbolQuery: String = ""
    // Symbols are captured when Go to Symbol opens so each query keystroke
    // filters this list instead of rescanning the whole document.
    @State var goToSymbolItems: [DocumentSymbolItem] = []
    @State var quickSwitcherProjectFileURLs: [URL] = []
    @State var quickSwitcherProjectFileURLRefreshTask: Task<Void, Never>? = nil
    @State var projectFileIndexSnapshot: ProjectFileIndex.Snapshot = .empty
    @State var isProjectFileIndexing: Bool = false
    @State var projectFileIndexHasCompleted: Bool = false
    @State var projectFileIndexRefreshGeneration: Int = 0
    @State var projectFileIndexTask: Task<Void, Never>? = nil
    @State var markdownProjectPreviewSession: MarkdownProjectPreviewSession
    @StateObject var markdownProjectPreviewModel: MarkdownProjectPreviewModel
#if os(macOS)
    @State private var nativeSecondaryContentReadyResourceID: String?
    /// The group project state this tab last adopted or recorded.
    @State var adoptedProjectWorkspaceRevision = 0
    /// Set when a folder change arrived while this tab was in the background.
    @State var projectWorkspaceNeedsRefresh = false
    /// The tab group changed while this tab was in the background.
    @State var nativeTabGroupRevisionIsStale = false
#endif

    var canInstallMarkdownPreviewWebContent: Bool {
#if os(macOS)
        !isMarkdownPreviewDocument || isMarkdownPreviewReadingMode
            || nativeSecondaryContentReadyResourceID == documentResourceID(for: viewModel.selectedTabID)
#else
        true
#endif
    }

    func recordExplicitMarkdownReadingPresentation() {
#if os(macOS)
        // Reading mode deliberately has no editor to draw first. Keep an
        // already-presented preview alive when the user returns to split editing.
        if isMarkdownPreviewReadingMode {
            nativeSecondaryContentReadyResourceID = documentResourceID(for: viewModel.selectedTabID)
        }
#endif
    }
    var markdownProjectPreviewLastRefreshSignature: String? {
        get { markdownProjectPreviewSession.lastRefreshSignature }
        nonmutating set { markdownProjectPreviewSession.lastRefreshSignature = newValue }
    }
    var isMarkdownProjectPreviewPresented: Bool {
        get { markdownProjectPreviewSession.isPresented }
        nonmutating set { markdownProjectPreviewSession.isPresented = newValue }
    }
    @AppStorage("MarkdownProjectPreviewHiddenV1") var hasManuallyHiddenMarkdownProjectPreview: Bool = false
    @AppStorage(SettingsPreferenceKey.markdownProjectPreviewEnabled) var markdownProjectPreviewEnabled: Bool = true
    @AppStorage(SettingsPreferenceKey.markdownProjectPreviewMode) var markdownProjectPreviewModeRaw: String = MarkdownProjectPreviewMode.grid.rawValue
    @AppStorage(SettingsPreferenceKey.markdownProjectPreviewContentFilter) var markdownProjectPreviewContentFilterRaw: String = MarkdownProjectPreviewContentFilter.markdown.rawValue
    @AppStorage(SettingsPreferenceKey.markdownProjectPreviewPlacement) var markdownProjectPreviewPlacementRaw: String = MarkdownProjectPreviewPlacement.defaultPlacement.rawValue
    @AppStorage(SettingsPreferenceKey.markdownProjectPreviewSortOrder) var markdownProjectPreviewSortOrderRaw: String = MarkdownProjectPreviewSortOrder.name.rawValue
    @State var projectRefreshStatusMessage: String = ""
    @State var projectRefreshStatusTask: Task<Void, Never>? = nil
    @State var projectRefreshStatusGeneration: Int = 0
    @State var projectRefreshStatusIsPending: Bool = false
    @State var projectFolderMonitorSource: DispatchSourceFileSystemObject? = nil
    @State var pendingProjectFolderRefreshWorkItem: DispatchWorkItem? = nil
    @State var quickSwitcherRecentItemIDs: [String] = []
    @State var recentFilesRefreshToken: UUID = UUID()
    @State var quickSwitcherRecentFilesCache = QuickSwitcherRecentFilesCache()
    @State var sharedImportsRefreshToken: UUID = UUID()
    @State var currentSelectionSnapshotText: String = ""
    @State var currentSelectionSnapshotRange: NSRange? = nil
    @State var currentSelectionSnapshotTabID: UUID? = nil
    @State var selectionExpansionHistory = EditorSelectionExpansion.History()
    @State var codeSnapshotPayload: CodeSnapshotPayload?
    @State var showFindInFiles: Bool = false
    @State var findInFilesQuery: String = ""
    @State var findInFilesOptions = ProjectSearchOptions()
    @State var findInFilesReplaceQuery: String = ""
    @State var findInFilesResults: [FindInFilesMatch] = []
    @State var findInFilesSelectedMatchIDs: Set<String> = []
    @State var findInFilesStatusMessage: String = ""
    @State var findInFilesSourceMessage: String = ""
    @State var findInFilesTask: Task<Void, Never>?
    @State var findInFilesReplaceTask: Task<Void, Never>?
    @State var isApplyingFindInFilesReplace: Bool = false
    @State var findInFilesReplaceRunID: UUID?
    @State var findInFilesResultsSearch: (query: String, options: ProjectSearchOptions)?
    @State var fileNavigationTask: Task<Void, Never>?
    @State var projectSidebarFindInFilesRequestToken: Int = 0
    @State var projectSidebarRevealRequestToken: Int = 0
    @State var projectSidebarTerminalRequestToken: Int = 0
    @State var splitSecondaryTabID: UUID?
    @State var showSplitTabPicker: Bool = false
#if os(macOS)
    /// Read wherever another tab's document is resolved, so tab group
    /// membership changes re-evaluate the split and compare controls.
    @State var nativeTabGroupRevision: Int = 0
#endif
    @State var statusWordCount: Int = 0
    @State var statusLineCount: Int = 1
    @State var wordCountTask: Task<Void, Never>?
    @AppStorage("SettingsStatusBarShowCursor") var statusBarShowCursor: Bool = true
    @AppStorage("SettingsStatusBarShowLineCount") var statusBarShowLineCount: Bool = true
    @AppStorage("SettingsStatusBarShowWordCount") var statusBarShowWordCount: Bool = true
    @AppStorage("SettingsStatusBarShowEncoding") var statusBarShowEncoding: Bool = true
    @AppStorage("SettingsStatusBarShowLineEndings") var statusBarShowLineEndings: Bool = true
    @AppStorage("SettingsStatusBarShowIndentation") var statusBarShowIndentation: Bool = true
    @AppStorage("SettingsStatusBarShowSelection") var statusBarShowSelection: Bool = true
    @AppStorage("SettingsStatusBarShowFileSize") var statusBarShowFileSize: Bool = false
    @AppStorage("SettingsStatusBarShowGit") var statusBarShowGit: Bool = true
    @AppStorage("EditorVimModeEnabled") var vimModeEnabled: Bool = false
    @State var vimInsertMode: Bool = true
    @State var safeModeRecoveryPreparedForNextLaunch: Bool = false
    @State var droppedFileLoadInProgress: Bool = false
    @State var droppedFileProgressDeterminate: Bool = true
    @State var droppedFileLoadProgress: Double = 0
    @State var droppedFileLoadLabel: String = ""
    @State var largeFileModeEnabled: Bool = false
    @State var settingsSheetDetent: PresentationDetent = .large
    @EditorWindowStorage("ProjectSidebarWidth") var sceneProjectSidebarWidth: Double = 450
#if os(macOS)
    @AppStorage(MacDocumentTabPolicy.projectSidebarWidthPreferenceKey)
    var nativeTabsProjectSidebarWidth: Double = 450
    @AppStorage(MacDocumentTabPolicy.projectSidebarModePreferenceKey)
    var nativeTabsProjectSidebarModeRaw: String = UtilitySidebarMode.project.rawValue
#endif
    @EditorWindowStorage("ProjectSidebarMode") var sceneUtilitySidebarModeRaw: String = UtilitySidebarMode.project.rawValue
    @EditorWindowStorage("EditorFocusModeEnabled") var focusModeEnabled: Bool = false
    @State var projectSidebarResizeStartWidth: CGFloat? = nil

    /// Native AppKit tabs are distinct windows, so their project-sidebar chrome
    /// must use shared app preferences instead of per-scene state. The selected
    /// project URL and its security-scoped lease remain owned by each window.
    var showProjectStructureSidebar: Bool {
        get {
#if os(macOS)
            return nativeTabsProjectSidebarVisible
#else
            return localShowProjectStructureSidebar
#endif
        }
        nonmutating set {
#if os(macOS)
            nativeTabsProjectSidebarVisible = newValue
#else
            localShowProjectStructureSidebar = newValue
#endif
        }
    }

    var projectSidebarWidth: Double {
        get {
#if os(macOS)
            return nativeTabsProjectSidebarWidth
#else
            return sceneProjectSidebarWidth
#endif
        }
        nonmutating set {
#if os(macOS)
            nativeTabsProjectSidebarWidth = newValue
#else
            sceneProjectSidebarWidth = newValue
#endif
        }
    }

    var utilitySidebarModeRaw: String {
        get {
#if os(macOS)
            return nativeTabsProjectSidebarModeRaw
#else
            return sceneUtilitySidebarModeRaw
#endif
        }
        nonmutating set {
#if os(macOS)
            nativeTabsProjectSidebarModeRaw = newValue
#else
            sceneUtilitySidebarModeRaw = newValue
#endif
        }
    }
#if os(macOS)
    @EditorWindowStorage("TOCSidebarWidth") var tocSidebarWidth: Double = 250
    @State var tocSidebarResizeStartWidth: CGFloat? = nil
    @State var isTOCSidebarResizeHandleHovered: Bool = false
    @EditorWindowStorage("PreviewPaneWidthV3") var previewPaneWidth: Double = 0
    @State var previewPaneResizeStartWidth: CGFloat? = nil
    @State var previewPaneResizeMaximumWidth: CGFloat? = nil
    @State var isPreviewPaneResizeHandleHovered: Bool = false
    @State var previewPaneAvailableWidth: CGFloat = 0
    @EditorWindowStorage("MarkdownProjectPreviewWidthV1") var localMarkdownProjectPreviewWidth: Double = 500
    var markdownProjectPreviewWidth: Double {
        get {
#if os(macOS)
            markdownProjectPreviewSession.isWidthCustomized
                ? markdownProjectPreviewSession.width
                : markdownProjectPreviewMode.defaultPaneWidth
#else
            localMarkdownProjectPreviewWidth
#endif
        }
        nonmutating set {
#if os(macOS)
            markdownProjectPreviewSession.width = newValue
#else
            localMarkdownProjectPreviewWidth = newValue
#endif
        }
    }
    @State var markdownProjectPreviewResizeStartWidth: CGFloat? = nil
    @State var isMarkdownProjectPreviewResizeHandleHovered: Bool = false
#endif
    @AppStorage("SettingsDelimitedTableViewEnabled") var delimitedTableViewEnabled: Bool = true
    @State var delimitedViewMode: DelimitedViewMode = .table
    @State var delimitedTableSnapshot: DelimitedTableSnapshot? = nil
    @State var activeDelimitedCell: DelimitedCellPosition? = nil
    @State var delimitedColumnWidths: [Int: Double] = [:]
    @State var isBuildingDelimitedTable: Bool = false
    @State var delimitedTableStatus: String = ""
    @State var delimitedParseTask: Task<Void, Never>? = nil
    @State var plistViewMode: PlistViewMode = .structure
    @State var plistStructureNodes: [PlistStructureNode] = []
    @State var plistStructureStatus: String = ""
    @State var isBuildingPlistStructure: Bool = false
    @State var plistParseTask: Task<Void, Never>? = nil
    @State var crashReportViewMode: CrashReportViewMode = .structure
    @State var crashReportSections: [AppleCrashReportSection] = []
    @State var crashReportStatus: String = ""
    @State var isBuildingCrashReportStructure: Bool = false
    @State var crashReportParseTask: Task<Void, Never>? = nil
    @State var logViewMode: LogViewMode = .summary
    @State var structuredLogSnapshot: StructuredLogSnapshot? = nil
    @State var structuredLogStatus: String = ""
    @State var isBuildingStructuredLog: Bool = false
    @State var structuredLogParseTask: Task<Void, Never>? = nil
    @AppStorage("SettingsProjectNavigatorPlacement") var projectNavigatorPlacementRaw: String = ProjectNavigatorPlacement.trailing.rawValue
    @AppStorage("SettingsTOCSidebarPlacement") var tocSidebarPlacementRaw: String = ProjectNavigatorPlacement.leading.rawValue
    @AppStorage("SettingsPerformancePreset") var performancePresetRaw: String = PerformancePreset.balanced.rawValue
    @AppStorage("SettingsBatteryPresetInLowPowerMode") private var usesBatteryPresetInLowPowerMode: Bool = true
    @State private var lowPowerModeEnabled: Bool = ProcessInfo.processInfo.isLowPowerModeEnabled
    @AppStorage("SettingsLargeFileOpenMode") var largeFileOpenModeRaw: String = "deferred"
    @AppStorage("SettingsRemoteSessionsEnabled") private var remoteSessionsEnabled: Bool = false
    @AppStorage("SettingsRemotePreparedTarget") private var remotePreparedTarget: String = ""
    @State private var remoteSessionStore = RemoteSessionStore.shared
#if os(iOS) || os(visionOS)
    @AppStorage("SettingsForceLargeFileMode") var forceLargeFileMode: Bool = false
    @AppStorage("SettingsMobileEditingStatusPresetEnabled") var mobileEditingStatusPresetEnabled: Bool = false
    @AppStorage("SettingsShowKeyboardAccessoryBarIOS") var showKeyboardAccessoryBarIOS: Bool = true
#if os(iOS) || os(visionOS)
    @AppStorage("SettingsKeyboardShortcutAccessoryBarIOS") var keyboardShortcutAccessoryBarEnabledIOS: Bool = true
    @AppStorage(KeyboardAccessoryAction.storageKey) var keyboardShortcutAccessoryActionsIOS: String = KeyboardAccessoryAction.storageValue(for: KeyboardAccessoryAction.defaultActions)
#endif
    @AppStorage("SettingsShowBottomActionBarIOS") var showBottomActionBarIOS: Bool = true
    @AppStorage("SettingsUseLiquidGlassToolbarIOS") var shouldUseLiquidGlass: Bool = true
    @AppStorage("SettingsToolbarIconsBlueIOS") var toolbarIconsBlueIOS: Bool = false
    @AppStorage("SettingsToolbarButtonLabelsIOS") var toolbarButtonLabelsIOS: Bool = true
    @AppStorage("SettingsToolbarLargeSymbolsIOS") var toolbarLargeSymbolsIOS: Bool = false
    @AppStorage("SettingsToolbarShowSearchIOS") var toolbarShowSearchIOS: Bool = true
    @AppStorage("SettingsToolbarShowCompareIOS") var toolbarShowCompareIOS: Bool = true
    @AppStorage("SettingsToolbarShowEditorUtilityIOS") var toolbarShowEditorUtilityIOS: Bool = true
    @AppStorage("SettingsToolbarShowAppearanceIOS") var toolbarShowAppearanceIOS: Bool = true
    @AppStorage("SettingsToolbarFavoriteCountIOS") var toolbarFavoriteCountIOS: Int = 8
    @AppStorage("SettingsToolbarShowOpenFileIOS") var toolbarShowOpenFileIOS: Bool = true
    @AppStorage("SettingsToolbarShowUndoIOS") var toolbarShowUndoIOS: Bool = true
    @AppStorage("SettingsToolbarShowSettingsIOS") var toolbarShowSettingsIOS: Bool = true
    @AppStorage("SettingsToolbarShowHelpIOS") var toolbarShowHelpIOS: Bool = true
    @AppStorage("SettingsToolbarUseCustomFiveIOS") var toolbarUseCustomFiveIOS: Bool = false
    @AppStorage("SettingsToolbarCustomFiveIDsIOS") var toolbarCustomFiveIDsIOS: String = ""
    @AppStorage("SettingsToolbarPresetIOS") var toolbarPresetIOSRaw: String = ToolbarPreset.standard.rawValue
    @State var isPhoneEditorFocused: Bool = false
    @State var isPhoneSoftwareKeyboardVisible: Bool = false
    @State var isPhoneBottomToolbarMinimized: Bool = false
    /// The iPad document tab bar starts collapsed and collapses again on scroll.
    @State var isIPadTabBarCollapsed: Bool = true
    @AppStorage(IPadToolbarPlacement.storageKey) var iPadToolbarPlacementRaw: String = IPadToolbarPlacement.top.rawValue
    /// The top iPad toolbar starts collapsed to Settings and the sidebar buttons.
    @State var isIPadTopToolbarCollapsed: Bool = true
    @State var iPadTabBarTrailingEdgeInset: CGFloat = 8
    /// True while an iPad with a hardware keyboard shows only the slim
    /// shortcut bar. Its frame must not push the whole layout up.
    @State var isIPadKeyboardShortcutBarOnly: Bool = false
    @State var isPhoneToolbarExpanded: Bool = false
    @State var isPhoneStatusBarExpanded: Bool = false
    @State var phoneStatusAutoCollapseTask: Task<Void, Never>? = nil
    /// Measured width of the iPhone landscape toolbar in the tab row.
    @State var phoneLandscapeToolbarWidth: CGFloat = 0
    /// Width of the editor and sidebar row, for the iPhone landscape sidebar cap.
    @State var phoneLandscapeLayoutWidth: CGFloat = 0
#endif
    @AppStorage("HasSeenWelcomeTourV1") var hasSeenWelcomeTourV1: Bool = false
    @AppStorage("WelcomeTourSeenRelease") var welcomeTourSeenRelease: String = ""
    @AppStorage(SettingsPreferenceKey.showWelcomeTourAutomatically) var showWelcomeTourAutomatically: Bool = true
    @AppStorage("AppLaunchCountV1") var appLaunchCount: Int = 0
    @AppStorage("HasShownSupportPromptV1") var hasShownSupportPromptV1: Bool = false
    @AppStorage("SharedImportAccessAllowed") var sharedImportAccessAllowed: Bool = false
    @State var showWelcomeTour: Bool = false
    @State var showEditorHelp: Bool = false
    @State var editorHelpFocusSectionKey: String?
    @State var showInAppChangelog: Bool = false
    @State var showSupportPromptSheet: Bool = false
    @State var showSharedImportAccessExplanation: Bool = false
    @State var pendingSharedImportURL: URL? = nil
    @State var pendingSharedImportURLs: [URL] = []
    @State var showSharedImportDestinationDialog: Bool = false
    @State private var sharedImportNotificationObserver: SharedImportNotificationObserver? = nil
#if os(macOS)
    @State var hostWindowNumber: Int? = nil
    @State private var didConfigureWindowFrameAutosave = false
    @State private var didNotifyWindowClosed = false
    @AppStorage("ShowBracketHelperBarMac") var showBracketHelperBarMac: Bool = false
    @AppStorage("SettingsToolbarSymbolsColorMac") var toolbarSymbolsColorMacRaw: String = "blue"
    @AppStorage("SettingsToolbarUseCustomMac") var toolbarUseCustomMac: Bool = false
    @AppStorage("SettingsToolbarCustomIDsMac") var toolbarCustomIDsMac: String = ""
    @AppStorage("SettingsToolbarPresetMac") var toolbarPresetMacRaw: String = ToolbarPreset.standard.rawValue
    @State var isMarkdownPreviewReadingMode = false
    @State private var windowCloseConfirmationDelegate: WindowCloseConfirmationDelegate? = nil
#endif
    @State var previewMode: PreviewMode = .none
    @State var pdfNoteSourceURL: URL?
    @State var pdfNoteTabID: UUID?
    @State var isPDFNoteMarkdownPreviewVisible: Bool = false
    @State var showDetachedPreviewWindow: Bool = false
    @State var isEditorLayoutPresetPickerPresented: Bool = false
    @AppStorage("EditorLayoutPreset") var editorLayoutPresetRaw: String = EditorLayoutPreset.markdown.rawValue
#if os(macOS)
    @AppStorage("MarkdownPreviewTemplateMac") var markdownPreviewTemplateRaw: String = ContentView.defaultMarkdownPreviewTemplateID
#elseif os(visionOS)
    @AppStorage("MarkdownPreviewTemplateVision") var markdownPreviewTemplateRaw: String = "default"
    @AppStorage("MarkdownPreviewReaderStyleVision") var markdownPreviewReaderStyleVisionRaw: String = "systemGlass"
#elseif os(iOS)
    @AppStorage("MarkdownPreviewTemplateIOS") var markdownPreviewTemplateRaw: String = ContentView.defaultMarkdownPreviewTemplateID
#endif
    @AppStorage("MarkdownPreviewBackgroundStyle") var markdownPreviewBackgroundStyleRaw: String = "automatic"
    @AppStorage("MarkdownPreviewDialect") var markdownPreviewDialectRaw: String = ContentView.MarkdownPreviewDialect.gfm.rawValue
#if os(macOS)
    @AppStorage(SettingsPreferenceKey.markdownPreviewDefaultMode) var markdownPreviewDefaultModeRaw: String = MarkdownPreviewOpenMode.defaultMode.rawValue
#endif
    @AppStorage(SettingsPreferenceKey.markdownPreviewSynchronousScroll) var markdownPreviewSynchronousScroll: Bool = false
    @State var markdownPreviewEditorScrollFraction: CGFloat?
    @State var pendingMarkdownPreviewEditorScrollWorkItem: DispatchWorkItem?
    @AppStorage("MarkdownPreviewPDFExportMode") var markdownPDFExportModeRaw: String = "paginated-fit"
    @State var markdownPreviewRenderedHTML: String = ""
    @State var markdownPreviewRenderSignature: String = ""
    @State var markdownPreviewRenderTask: Task<Void, Never>? = nil
    @State var isMarkdownPreviewRendering: Bool = false
    @State var showLanguageSetupPrompt: Bool = false
    @State var languagePromptSelection: String = "plain"
    @State var languagePromptInsertTemplate: Bool = false
    @State var showLanguageSearchSheet: Bool = false
    @State private var whitespaceInspectorMessage: String? = nil
    @State var didApplyStartupBehavior: Bool = false
    @State private var didRunInitialWindowLayoutSetup: Bool = false
    @State private var pendingLargeFileModeReevaluation: DispatchWorkItem? = nil
    @State var liveContainerWidth: CGFloat = 0
    @State var hingeSplitPreviewPaneWidth: CGFloat? = nil
    @State var recoverySnapshotIdentifier: String = UUID().uuidString
    @AppStorage("SettingsRecoverUnsavedDrafts") var recoverUnsavedDrafts: Bool = true
    @State var lastCaretLocation: Int = 0
    @State private var caretLocationByTabID: [UUID: Int] = [:]
    @State var sessionCaretByFileURL: [String: Int] = [:]
#if os(macOS)
    @State var isProjectSidebarResizeHandleHovered: Bool = false
#endif
    let quickSwitcherRecentsDefaultsKey = "QuickSwitcherRecentItemsV1"

#if USE_FOUNDATION_MODELS && canImport(FoundationModels)
    var appleModelAvailable: Bool {
        AppleFM.isAvailable
    }
#else
    var appleModelAvailable: Bool { false }
#endif

    var activeProviderName: String {
        let trimmed = lastProviderUsed.trimmingCharacters(in: .whitespacesAndNewlines)
        if trimmed.isEmpty || trimmed == "Apple" {
            return selectedModel.displayName
        }
        return trimmed
    }

    var projectNavigatorPlacement: ProjectNavigatorPlacement {
        ProjectNavigatorPlacement(rawValue: projectNavigatorPlacementRaw) ?? .trailing
    }

    var performancePreset: PerformancePreset {
        .effective(
            rawValue: performancePresetRaw,
            followsLowPowerMode: usesBatteryPresetInLowPowerMode,
            lowPowerModeEnabled: lowPowerModeEnabled
        )
    }

    var minimumProjectSidebarWidth: CGFloat { 300 }
    var maximumProjectSidebarWidth: CGFloat { 680 }
#if os(macOS)
    /// Shared transparent interaction width for every macOS pane divider.
    var macOSResizeHitTargetWidth: CGFloat { 11 }
#endif
    var projectSidebarResizeHandleWidth: CGFloat {
#if os(macOS)
        11
#else
        16
#endif
    }
    var projectSidebarResizeHitTargetWidth: CGFloat {
#if os(macOS)
        macOSResizeHitTargetWidth
#else
        16
#endif
    }
#if os(macOS)
    var minimumTOCSidebarWidth: CGFloat { 200 }
    var maximumTOCSidebarWidth: CGFloat { 600 }
    var tocSidebarResizeHandleWidth: CGFloat { 11 }
    var tocSidebarResizeHitTargetWidth: CGFloat { macOSResizeHitTargetWidth }
#endif

    var clampedProjectSidebarWidth: CGFloat {
        let clamped = min(max(projectSidebarWidth, Double(minimumProjectSidebarWidth)), Double(maximumProjectSidebarWidth))
#if os(iOS)
        // An iPhone in landscape keeps the sidebar to about a third of the
        // width so the editor stays the main surface.
        if usesPhoneLandscapeChrome, phoneLandscapeLayoutWidth > 0 {
            return PhoneLandscapeChromePolicy.projectSidebarWidth(
                storedWidth: CGFloat(clamped),
                containerWidth: phoneLandscapeLayoutWidth
            )
        }
#endif
        return CGFloat(clamped)
    }

#if os(macOS)
    var clampedTOCSidebarWidth: CGFloat {
        let clamped = min(max(tocSidebarWidth, Double(minimumTOCSidebarWidth)), Double(maximumTOCSidebarWidth))
        return CGFloat(clamped)
    }

#endif

    var isDelimitedFileLanguage: Bool {
        let lower = currentLanguage.lowercased()
        return lower == "csv" || lower == "tsv"
    }

    var delimitedSeparator: Character {
        currentLanguage.lowercased() == "tsv" ? "\t" : ","
    }

    var shouldShowDelimitedTable: Bool {
        delimitedTableViewEnabled && isDelimitedFileLanguage && delimitedViewMode == .table
    }

    var isPlistDocument: Bool {
        if viewModel.selectedTab?.fileURL?.pathExtension.lowercased() == "plist" {
            return true
        }
        let lowerLanguage = currentLanguage.lowercased()
        if lowerLanguage == "plist" {
            return true
        }
        guard lowerLanguage == "xml" else { return false }
        let sample = currentDocumentPrefix(maxUTF16Length: 512).lowercased()
        return sample.contains("<plist")
    }

    var shouldShowPlistStructure: Bool {
        isPlistDocument && plistViewMode == .structure
    }

    var isAppleCrashReportDocument: Bool {
        let extensionName = viewModel.selectedTab?.fileURL?.pathExtension.lowercased()
        if extensionName == "crash" || extensionName == "ips" {
            return true
        }
        if currentLanguage.lowercased() == "crashlog" {
            return true
        }
        if let tab = viewModel.selectedTab { return tab.looksLikeAppleCrashReport }
        return AppleCrashReportParser.looksLikeAppleCrashReport(currentDocumentPrefix(maxUTF16Length: 16_000))
    }

    var shouldShowCrashReportStructure: Bool {
        isAppleCrashReportDocument && crashReportViewMode == .structure
    }

    var isLogDocument: Bool {
        !isAppleCrashReportDocument
            && (viewModel.selectedTab?.fileURL?.pathExtension.lowercased() == "log"
                || currentLanguage.lowercased() == "log")
    }

    var shouldShowLogSummary: Bool {
        isLogDocument && logViewMode == .summary
    }

    var selectedDelimitedViewModePersistenceKey: String? {
        guard let url = viewModel.selectedTab?.fileURL?.standardizedFileURL else { return nil }
        return url.path.isEmpty ? nil : url.path
    }

    func persistedDelimitedViewMode(for key: String) -> DelimitedViewMode? {
        let stored = UserDefaults.standard.dictionary(forKey: "DelimitedViewModeByFilePathV1") as? [String: String] ?? [:]
        guard let rawValue = stored[key] else { return nil }
        return DelimitedViewMode(rawValue: rawValue)
    }

    func persistDelimitedViewMode(_ mode: DelimitedViewMode, for key: String) {
        var stored = UserDefaults.standard.dictionary(forKey: "DelimitedViewModeByFilePathV1") as? [String: String] ?? [:]
        stored[key] = mode.rawValue
        UserDefaults.standard.set(stored, forKey: "DelimitedViewModeByFilePathV1")
    }

    func syncSecondaryViewModesForCurrentTab() {
        // Selection and language observers can both reach this method. Avoid
        // assigning an unchanged mode: each assignment invalidates SwiftUI and
        // can restart the corresponding parser during a tab transition.
        func assignIfChanged<Value: Equatable>(_ value: Value, to binding: Binding<Value>) {
            guard binding.wrappedValue != value else { return }
            binding.wrappedValue = value
        }

        if isDelimitedFileLanguage {
            if let key = selectedDelimitedViewModePersistenceKey,
               let persisted = persistedDelimitedViewMode(for: key) {
                assignIfChanged(persisted, to: $delimitedViewMode)
            } else {
                assignIfChanged(.table, to: $delimitedViewMode)
            }
        } else {
            assignIfChanged(.text, to: $delimitedViewMode)
        }

        if isPlistDocument {
            assignIfChanged(.structure, to: $plistViewMode)
        } else {
            assignIfChanged(.text, to: $plistViewMode)
        }

        if isAppleCrashReportDocument {
            assignIfChanged(.structure, to: $crashReportViewMode)
        } else {
            assignIfChanged(.text, to: $crashReportViewMode)
        }

        if isLogDocument {
            assignIfChanged(.summary, to: $logViewMode)
        } else {
            assignIfChanged(.text, to: $logViewMode)
        }
    }
#if os(macOS)
@objc private protocol MacWindowDragPerforming {
    func performWindowDragWithEvent(_ event: NSEvent)
}

    enum MacEditorSurfacePolicy {
        enum TranslucentSurfaceKind: Equatable {
            case stronglyFrosted
            case frosted
            case balanced
            case light
            case transparent
        }

        /// Allows empty areas of the native titlebar/toolbar to initiate a window drag.
        /// AppKit still routes clicks on toolbar controls to those controls.
        private static var dragMonitors: [Int: Any] = [:]

        static func configureWindowDragBehavior(_ window: NSWindow) {
            window.isMovableByWindowBackground = true
            if window.tabbingIdentifier == MacDocumentTabPolicy.tabbingIdentifier {
                if let monitor = dragMonitors.removeValue(forKey: window.windowNumber) {
                    NSEvent.removeMonitor(monitor)
                }
                // AppKit owns hit testing and drag/reorder gestures in its tab bar.
                return
            }
            guard dragMonitors[window.windowNumber] == nil else { return }
            let monitor = NSEvent.addLocalMonitorForEvents(matching: .leftMouseDown) { [weak window] event in
                guard let window,
                      event.window === window,
                      Self.isBlankTitlebarClick(event, in: window) else { return event }
                // The Swift 6 SDK does not expose this AppKit member on
                // NSWindow, but its Objective-C entry point remains available.
                window.perform(#selector(MacWindowDragPerforming.performWindowDragWithEvent(_:)), with: event)
                return nil
            }
            dragMonitors[window.windowNumber] = monitor
        }

        private static func isBlankTitlebarClick(_ event: NSEvent, in window: NSWindow) -> Bool {
            guard let closeButton = window.standardWindowButton(.closeButton) else { return false }
            var titlebarView = closeButton.superview
            while let candidate = titlebarView,
                  candidate.bounds.width < window.frame.width * 0.8 {
                titlebarView = candidate.superview
            }
            guard let titlebarView else { return false }
            let point = titlebarView.convert(event.locationInWindow, from: nil)
            guard titlebarView.bounds.contains(point) else { return false }
            // The transparent titlebar can extend over the editor content. Only
            // the upper chrome band is a drag surface; otherwise a click that
            // begins on selected text would be promoted to a window drag and
            // leave the editor selection visibly marked during the move.
            let dragBandHeight = min(88, max(44, titlebarView.bounds.height * 0.35))
            guard point.y >= titlebarView.bounds.maxY - dragBandHeight else { return false }
            guard let hitView = titlebarView.hitTest(point) else { return true }
            var candidate: NSView? = hitView
            while let view = candidate, view !== titlebarView {
                if view is NSControl { return false }
                let typeName = NSStringFromClass(type(of: view))
                if typeName.localizedCaseInsensitiveContains("Button")
                    || typeName.localizedCaseInsensitiveContains("Control")
                    || typeName.localizedCaseInsensitiveContains("ToolbarItem") {
                    return false
                }
                candidate = view.superview
            }
            return true
        }

        static func paneBackground(translucent: Bool, solid: Color) -> Color {
            translucent ? .clear : solid
        }

        static func translucentSurfaceKind(modeRaw: String) -> TranslucentSurfaceKind {
            switch modeRaw {
            case "frosted": return .stronglyFrosted
            case "subtle": return .frosted
            case "light": return .light
            case "vibrant": return .transparent
            default: return .balanced
            }
        }

        static func nativeTranslucencyEnabled(
            translucent: Bool,
            opaqueEditorCanvas: Bool
        ) -> Bool {
            translucent || !opaqueEditorCanvas
        }

        static func effectiveTranslucencyModeRaw(
            translucent: Bool,
            opaqueEditorCanvas: Bool,
            selectedModeRaw: String
        ) -> String {
            !translucent && !opaqueEditorCanvas ? "frosted" : selectedModeRaw
        }

        static func translucentSurfaceStyle(modeRaw: String) -> AnyShapeStyle {
            switch translucentSurfaceKind(modeRaw: modeRaw) {
            case .stronglyFrosted:
                return AnyShapeStyle(.thickMaterial)
            case .frosted:
                return AnyShapeStyle(.regularMaterial)
            case .balanced:
                return AnyShapeStyle(.thinMaterial)
            case .light:
                return AnyShapeStyle(.ultraThinMaterial)
            case .transparent:
                return AnyShapeStyle(Color.clear)
            }
        }

        static func interPaneBackground(
            translucent: Bool,
            opaqueEditorCanvas: Bool,
            editor: Color,
            solid: Color
        ) -> Color {
            if translucent {
                return .clear
            }
            return opaqueEditorCanvas ? editor : solid
        }

        static func windowBackground(translucent: Bool, modeRaw: String, isDarkMode: Bool) -> NSColor {
            if translucent {
                return .clear
            }
            let whiteLevel: CGFloat
            switch modeRaw {
            case "subtle":
                whiteLevel = isDarkMode ? 0.18 : 0.90
            case "vibrant":
                whiteLevel = isDarkMode ? 0.12 : 0.82
            default:
                whiteLevel = isDarkMode ? 0.15 : 0.86
            }
            return NSColor(calibratedWhite: whiteLevel, alpha: 1)
        }

        static func configureRegisteredWindowTranslucency(_ enabled: Bool,
            opaqueEditorCanvas: Bool, modeRaw: String, isDarkMode: Bool) {
        let nativeTranslucencyEnabled = ContentView.MacEditorSurfacePolicy.nativeTranslucencyEnabled(
            translucent: enabled,
            opaqueEditorCanvas: opaqueEditorCanvas
        )
        for window in NSApp.windows {
            // Apply only to editor windows registered by ContentView instances.
            guard WindowViewModelRegistry.shared.viewModel(for: window.windowNumber) != nil else {
                continue
            }
            let isOpaque = !nativeTranslucencyEnabled
            // Toolbars blend within the window. A clear window backing exposes
            // the desktop sharply above the content's behind-window backdrop.
            // Keep the native backing; the content NSVisualEffectView still
            // provides the user-selected behind-window translucency.
            let backgroundColor = NSColor.windowBackgroundColor
            if window.isOpaque != isOpaque {
                window.isOpaque = isOpaque
            }
            if window.backgroundColor != backgroundColor {
                window.backgroundColor = backgroundColor
            }
            if window.contentView?.wantsLayer != true {
                window.contentView?.wantsLayer = true
            }
            if window.contentView?.layer?.backgroundColor != NSColor.clear.cgColor {
                window.contentView?.layer?.backgroundColor = NSColor.clear.cgColor
            }
            // Native document chrome has one owner, including when content
            // translucency changes. Do not maintain a second styling policy here.
            MacDocumentTabPolicy.configureWindowChrome(window, translucent: nativeTranslucencyEnabled)
            if !window.styleMask.contains(.fullSizeContentView) {
                window.styleMask.insert(.fullSizeContentView)
            }
        }
        }
    }

    private let bracketHelperTokens: [String] = ["(", ")", "{", "}", "[", "]", "<", ">", "'", "\"", "`", "()", "{}", "[]", "\"\"", "''"]
    private var macUnifiedTranslucentMaterialStyle: AnyShapeStyle {
        AnyShapeStyle(Color.clear)
    }
    private var macNativeTranslucencyEnabled: Bool {
        MacEditorSurfacePolicy.nativeTranslucencyEnabled(
            translucent: enableTranslucentWindow,
            opaqueEditorCanvas: opaqueEditorSurfaceMac
        )
    }
    private var macEffectiveTranslucencyModeRaw: String {
        MacEditorSurfacePolicy.effectiveTranslucencyModeRaw(
            translucent: enableTranslucentWindow,
            opaqueEditorCanvas: opaqueEditorSurfaceMac,
            selectedModeRaw: macTranslucencyModeRaw
        )
    }
    private var macSolidSurfaceColor: Color {
        Color(
            MacEditorSurfacePolicy.windowBackground(
                translucent: false,
                modeRaw: macTranslucencyModeRaw,
                isDarkMode: colorScheme == .dark
            )
        )
    }
    private var macOpaqueEditorCanvasColor: Color {
        // Keep opaque-canvas mode readable while allowing a small amount of
        // the native window surface to blend through. This is intentionally
        // subtle; the editor remains visually solid without the hard slab
        // produced by a fully opaque theme color. Keep a little more of the
        // native surface visible so opaque-canvas chrome does not feel flat.
        currentEditorTheme(colorScheme: colorScheme).background.opacity(0.90)
    }
    private var macEditorSurfaceBackgroundStyle: AnyShapeStyle {
        if macNativeTranslucencyEnabled {
            return macUnifiedTranslucentMaterialStyle
        }
        if opaqueEditorSurfaceMac {
            return AnyShapeStyle(macOpaqueEditorCanvasColor)
        }
        return AnyShapeStyle(macSolidSurfaceColor)
    }
    private var macChromeBackgroundStyle: AnyShapeStyle {
        if macNativeTranslucencyEnabled {
            return macUnifiedTranslucentMaterialStyle
        }
        return AnyShapeStyle(macSolidSurfaceColor)
    }

    var macToolbarBackgroundStyle: AnyShapeStyle {
        if macNativeTranslucencyEnabled {
            // The NSWindow owns the translucent chrome surface. Keep SwiftUI
            // clear here so the toolbar and tab strip reveal that same window
            // material instead of stacking an opaque bar material over it.
            return macUnifiedTranslucentMaterialStyle
        }
        if opaqueEditorSurfaceMac {
            // Opaque editor mode uses the editor theme for the side columns as
            // well. Continue that surface through the toolbar and tab strip so
            // the upper chrome does not become a separate window-colored band.
            return macEditorSurfaceBackgroundStyle
        }
        return AnyShapeStyle(macSolidSurfaceColor)
    }

    var macSidebarColumnBackground: some View {
        ZStack(alignment: .top) {
            Rectangle().fill(editorSurfaceBackgroundStyle)
            Rectangle()
                .fill(macToolbarBackgroundStyle)
                .frame(height: 42)
        }
    }

    private var macInterPaneBackgroundStyle: AnyShapeStyle {
        AnyShapeStyle(
            MacEditorSurfacePolicy.interPaneBackground(
                translucent: macNativeTranslucencyEnabled,
                opaqueEditorCanvas: opaqueEditorSurfaceMac,
                editor: macOpaqueEditorCanvasColor,
                solid: macSolidSurfaceColor
            )
        )
    }
#elseif os(iOS) || os(visionOS)
    var primaryGlassMaterial: Material { effectiveEditorColorScheme == .dark ? .regularMaterial : .ultraThinMaterial }
    var toolbarFallbackColor: Color {
        // Keep mobile toolbar chrome on the active editor surface when the
        // solid fallback is used. System black/white made the toolbar look
        // detached from themed documents.
        iOSNonTranslucentSurfaceColor
    }
    var iOSNonTranslucentSurfaceColor: Color {
#if os(visionOS)
        if let readerStyle = VisionMarkdownPreviewReaderStyle(rawValue: markdownPreviewReaderStyleVisionRaw) {
            if readerStyle == .systemGlass {
                return .clear
            }
            if let readerSurface = readerStyle.editorSurfaceColor {
                return readerSurface
            }
        }
#endif
        return currentEditorTheme(colorScheme: effectiveEditorColorScheme).background
    }
    var useIOSUnifiedSolidSurfaces: Bool {
#if os(visionOS)
        if let readerStyle = VisionMarkdownPreviewReaderStyle(rawValue: markdownPreviewReaderStyleVisionRaw) {
            return readerStyle != .systemGlass && readerStyle.editorSurfaceColor != nil
        }
#endif
        return !enableTranslucentWindow
    }
    var visionOSSystemGlassEnabled: Bool {
#if os(visionOS)
        VisionMarkdownPreviewReaderStyle(rawValue: markdownPreviewReaderStyleVisionRaw) == .systemGlass
#else
        false
#endif
    }
    var toolbarDensityScale: CGFloat { 1.0 }
    var toolbarDensityOpacity: Double { 1.0 }

#endif

    var effectiveEditorColorScheme: ColorScheme {
#if os(visionOS)
        switch VisionMarkdownPreviewReaderStyle(rawValue: markdownPreviewReaderStyleVisionRaw) {
        case .dark, .ink:
            return .dark
        case .systemGlass, .paper, .slate, .none:
            return .light
        }
#else
        return colorScheme
#endif
    }

    var effectiveMobileTranslucencyEnabled: Bool {
#if os(iOS) || os(visionOS)
        enableTranslucentWindow || visionOSSystemGlassEnabled
#else
        enableTranslucentWindow
#endif
    }

    var editorSurfaceBackgroundStyle: AnyShapeStyle {
#if os(macOS)
        return macEditorSurfaceBackgroundStyle
#else
        if useIOSUnifiedSolidSurfaces {
            return AnyShapeStyle(iOSNonTranslucentSurfaceColor)
        }
        return (enableTranslucentWindow || visionOSSystemGlassEnabled)
            ? AnyShapeStyle(.ultraThinMaterial)
            : AnyShapeStyle(Color.clear)
#endif
    }

    var editorTranslucentBackgroundEnabled: Bool {
#if os(macOS)
        enableTranslucentWindow || !opaqueEditorSurfaceMac
#else
        effectiveMobileTranslucencyEnabled
#endif
    }

    private var settingsSheetDetents: Set<PresentationDetent> {
#if os(iOS) || os(visionOS)
        #if os(visionOS)
        return [.large]
        #else
        if usesRegularIOSLayout {
            return [.fraction(0.72), .large]
        }
        return [.large]
        #endif
#else
        return [.large]
#endif
    }

#if os(visionOS)
    private var visionSettingsSheetSize: (width: CGFloat, height: CGFloat) {
        switch settingsActiveTab {
        case "appearance":
            return (980, 620)
        case "toolbar", "ai", "remote", "shortcuts", "diagnostics":
            return (860, 540)
        case "general", "editor":
            return (980, 640)
        default:
            return (900, 600)
        }
    }

#endif

#if os(macOS)
    private var macTabBarStripHeight: CGFloat { 36 }
#endif

    var useIOSUnifiedTopHost: Bool {
#if os(iOS)
        true
#else
        false
#endif
    }

    var usesAppOwnedIOSSplitChromeLayout: Bool {
        IOSSplitChromePolicy.usesAppOwnedChrome(
            usesUnifiedTopHost: useIOSUnifiedTopHost,
            usesSplitView: shouldUseSplitView
        )
    }

    var usesRegularIOSLayout: Bool {
#if os(iOS) || os(visionOS)
        IOSAdaptiveLayoutPolicy.usesRegularLayout(
            horizontalSizeClass: horizontalSizeClass,
            containerWidth: liveContainerWidth
        )
#else
        true
#endif
    }

    var usesCompactIOSLayout: Bool {
        !usesRegularIOSLayout
    }

    var tabBarLeadingPadding: CGFloat {
#if os(iOS) || os(visionOS)
        if UIDevice.current.userInterfaceIdiom == .pad {
            // Keep tabs clear of iPad window controls in narrow/multitasking layouts.
            return horizontalSizeClass == .compact ? 112 : 10
        }
#endif
        return 10
    }


#if os(macOS)
    private func matchesCurrentWindow(_ notif: Notification) -> Bool {
        guard let target = notif.userInfo?[EditorCommandUserInfo.windowNumber] as? Int else {
            return true
        }
        guard let windowNumber = commandRoutingObservationSnapshot.windowNumber else { return false }
        return target == windowNumber
    }

    private func updateWindowRegistration(_ window: NSWindow?) {
        // A rendering surface leaving a native document is not that document
        // closing. Keep its registry and close delegate with the physical owner.
        guard let window,
              !MacDocumentWindowTabs.shared.isForeignDocumentWindow(window, for: viewModel) else { return }
        let number = window.windowNumber
        // WindowAccessor updates whenever its SwiftUI parent updates. Registration
        // and initial window styling belong to attachment, not document selection.
        guard hostWindowNumber != number else { return }
        if hostWindowNumber != number, let old = hostWindowNumber {
            WindowViewModelRegistry.shared.unregister(windowNumber: old)
        }
        hostWindowNumber = number
        MacDocumentWindowTabs.shared.register(viewModel, window: window, synchronizeProjectFolder: { folderURL in
            if let folderURL {
                setProjectFolder(folderURL, synchronizeNativeTabs: false)
            } else {
                closeProjectFolder(synchronizeNativeTabs: false)
            }
        }, persistDrafts: {
            lastPersistedDraftSignature = ""
            persistUnsavedDraftSnapshotIfNeeded()
            lastPersistedSessionSignature = ""
            persistSessionIfReady()
        }) { id in
            MacDocumentWindowTabs.shared.presentPendingWindow(for: id) {
                let owner = MacDocumentWindowTabs.shared.takePendingModel(for: id)
                    ?? MacDocumentTabPolicy.makeWindowModel()
                return NativeEditorSurfaceView(configuration: NativeEditorSurfaceConfiguration(
                    model: owner, startupBehavior: .nativeDocument, safeModeMessage: nil,
                    frameAutosaveName: MacEditorWindowSessionStore.shared.frameAutosaveName(for: id),
                    initialLayout: MacEditorWindowSessionStore.shared.consumeInitialEditorLayoutPreset(for: id),
                    support: supportPurchaseManager, updates: appUpdateManager,
                    showGrokError: showGrokError, grokErrorMessage: grokErrorMessage,
                    actions: NativeEditorWindowActions(openWindow: openWindow, openSettings: openSettingsAction)))
            }
        }
        configureWindowFrameAutosave(window)
        installWindowCloseConfirmationDelegate(window)
        updateWindowChrome(window)
        DispatchQueue.main.asyncAfter(deadline: .now() + 0.05) {
            self.updateWindowChrome(window)
            self.applyWindowTranslucency(self.enableTranslucentWindow)
        }
        WindowViewModelRegistry.shared.register(viewModel, for: number)
        // The initial startup pass can run before WindowAccessor has
        // registered this window. Reapply now that the window is eligible.
        applyWindowTranslucency(enableTranslucentWindow)
        applyStartupBehaviorIfNeeded()
        presentPendingExternalConflictIfNeeded()
    }

    // AppKit owns the autosave name, while this explicit frame key avoids a first
    // launch-sized frame becoming visible before restoration. Keep the key scoped to
    // one editor window and reject detached-display frames in `savedWindowFrame`.
    private func configureWindowFrameAutosave(_ window: NSWindow?) {
        guard !didConfigureWindowFrameAutosave,
              let window,
              let windowFrameAutosaveName else { return }
        window.setFrameAutosaveName(windowFrameAutosaveName)
        didConfigureWindowFrameAutosave = true
        guard let savedFrame = savedWindowFrame(named: windowFrameAutosaveName) else {
            _ = window.setFrameUsingName(windowFrameAutosaveName)
            return
        }

        let originalAlphaValue = window.alphaValue
        window.alphaValue = 0
        DispatchQueue.main.async {
            // Session restoration may already have selected another tab.
            MacDocumentTabPolicy.restoreFrame(savedFrame, of: window)
            window.alphaValue = originalAlphaValue
        }
    }

    private func savedWindowFrame(named name: String) -> NSRect? {
        guard let value = UserDefaults.standard.string(forKey: windowFrameDefaultsKey(name)) else { return nil }
        let frame = NSRectFromString(value)
        guard frame.width > 0,
              frame.height > 0,
              NSScreen.screens.contains(where: { $0.visibleFrame.intersects(frame) }) else {
            return nil
        }
        return frame
    }

    // Move and resize notifications are the authoritative source for the next launch;
    // SwiftUI scene timing alone is not stable enough for independent editor windows.
    private func persistWindowFrame(_ window: NSWindow) {
        guard let windowFrameAutosaveName else { return }
        UserDefaults.standard.set(
            NSStringFromRect(window.frame),
            forKey: windowFrameDefaultsKey(windowFrameAutosaveName)
        )
    }

    private func persistWindowFrame(for notification: Notification) {
        guard let window = notification.object as? NSWindow,
              let hostWindowNumber,
              let host = NSApp.window(withWindowNumber: hostWindowNumber),
              MacDocumentTabPolicy.sharesFrame(window, with: host) else { return }
        // A resize while another tab is selected changes only that tab's
        // frame. Saving it here keeps the next launch at the size the user set.
        persistWindowFrame(window)
    }

    private func windowFrameDefaultsKey(_ name: String) -> String {
        "SavedWindowFrame.\(name)"
    }

    private func updateWindowChrome(_ window: NSWindow? = nil) {
        guard let targetWindow = window ?? hostWindowNumber.flatMap({ NSApp.window(withWindowNumber: $0) }) else { return }
        MacEditorSurfacePolicy.configureWindowDragBehavior(targetWindow)
        updateWindowSubtitle(targetWindow)
        if #available(macOS 11.0, *) {
            if targetWindow.titlebarSeparatorStyle != .none {
                targetWindow.titlebarSeparatorStyle = .none
            }
        }
        MacDocumentTabPolicy.configureWindowChrome(targetWindow)
    }

    private func updateWindowSubtitle(_ window: NSWindow? = nil) {
        guard let targetWindow = window ?? hostWindowNumber.flatMap({ NSApp.window(withWindowNumber: $0) }) else { return }
        if MacDocumentWindowTabs.shared.isForeignDocumentWindow(targetWindow, for: viewModel) { return }
        MacDocumentTabPolicy.applyDocumentMetadata(
            title: viewModel.selectedTab?.displayName ?? "Neon Vision Editor",
            url: viewModel.selectedTab?.fileURL,
            edited: viewModel.tabs.contains(where: \.isDirty), to: targetWindow)
        MacDocumentWindowTabs.shared.updateTabAppearance(for: viewModel)
        let subtitle = windowSubtitleText
        if targetWindow.subtitle != subtitle {
            targetWindow.subtitle = subtitle
        }
    }

    private func saveAllDirtyTabsForWindowClose() -> Bool {
        let dirtyTabIDs = viewModel.tabs.filter(\.isDirty).map(\.id)
        guard !dirtyTabIDs.isEmpty else { return true }
        for tabID in dirtyTabIDs {
            guard viewModel.tabs.contains(where: { $0.id == tabID }) else { continue }
            viewModel.saveFile(tabID: tabID)
            guard let updated = viewModel.tabs.first(where: { $0.id == tabID }), !updated.isDirty else {
                return false
            }
        }
        return true
    }

    private func windowCloseDialogMessage() -> String {
        let dirtyCount = viewModel.tabs.filter(\.isDirty).count
        if dirtyCount <= 1 {
            return NSLocalizedString("You have unsaved changes in one tab.", comment: "Window close confirmation")
        }
        return String(format: NSLocalizedString("You have unsaved changes in %d tabs.", comment: "Window close confirmation"), dirtyCount)
    }

    private func installWindowCloseConfirmationDelegate(_ window: NSWindow?) {
        guard let window else {
            windowCloseConfirmationDelegate = nil
            return
        }

        let delegate: WindowCloseConfirmationDelegate
        if let existing = windowCloseConfirmationDelegate {
            delegate = existing
        } else {
            delegate = WindowCloseConfirmationDelegate()
            windowCloseConfirmationDelegate = delegate
        }

        if window.delegate !== delegate {
            if let current = window.delegate, current !== delegate {
                delegate.forwardedDelegate = current
            }
            window.delegate = delegate
        }

        delegate.shouldConfirm = { confirmCloseDirtyTab }
        delegate.hasDirtyTabs = { viewModel.tabs.contains(where: \.isDirty) }
        delegate.saveAllDirtyTabs = { saveAllDirtyTabsForWindowClose() }
        delegate.saveAllDirtyTabsAsync = {
            await viewModel.saveDirtyDocumentsBeforeWindowClose()
        }
        delegate.dialogTitle = { "Save changes before closing?" }
        delegate.dialogMessage = { windowCloseDialogMessage() }
        delegate.onWindowWillClose = {
            handleWindowDisappear(nativeWindowDidClose: true)
        }
    }

    private func notifyWindowClosedIfNeeded() {
        guard !didNotifyWindowClosed else { return }
        didNotifyWindowClosed = true
        MacDocumentWindowTabs.shared.unregister(viewModel)
        persistUnsavedDraftSnapshotIfNeeded()
        if !MacDocumentWindowTabs.shared.isTerminating, !MacDocumentWindowTabs.shared.hasSessionOwner {
            // No remaining editor will persist the session (the last window
            // closed), so drop this document now or it reopens on launch (#1085).
            lastPersistedSessionSignature = ""
            persistSessionIfReady()
        }
        // The closed document must not reopen; let AppKit select the next tab first.
        DispatchQueue.main.async { MacDocumentWindowTabs.shared.persistSessionFromSelectedOwner() }
        onWindowClosed?()
    }

    private func requestBracketHelperInsert(_ token: String) {
        let targetWindow = hostWindowNumber ?? NSApp.keyWindow?.windowNumber ?? NSApp.mainWindow?.windowNumber
        var userInfo: [String: Any] = [EditorCommandUserInfo.bracketToken: token]
        if let targetWindow {
            userInfo[EditorCommandUserInfo.windowNumber] = targetWindow
        }
        NotificationCenter.default.post(
            name: .insertBracketHelperTokenRequested,
            object: nil,
            userInfo: userInfo
        )
    }
#else
    private func matchesCurrentWindow(_ notif: Notification) -> Bool { true }
#endif

#if os(macOS)
    private var bracketHelperBar: some View {
        ScrollView(.horizontal, showsIndicators: false) {
            HStack(spacing: 8) {
                ForEach(bracketHelperTokens, id: \.self) { token in
                    Button(action: {
                        requestBracketHelperInsert(token)
                    }) {
                        Text(token)
                            .font(.system(size: 13, weight: .semibold, design: .monospaced))
                            .padding(.horizontal, 10)
                            .padding(.vertical, 5)
                            .contentShape(Rectangle())
                            .background(
                                RoundedRectangle(cornerRadius: 8, style: .continuous)
                                    .fill(Color.accentColor.opacity(0.14))
                            )
                    }
                    .buttonStyle(.plain)
                    .accessibilityLabel(Text("Insert \(token)"))
                }
            }
            .padding(.horizontal, 10)
            .padding(.vertical, 6)
        }
        .background(editorSurfaceBackgroundStyle)
    }
#endif

    private func withBaseEditorEvents<Content: View>(_ view: Content) -> some View {
        let viewWithClipboardEvents = view
            .onReceive(NotificationCenter.default.publisher(for: .caretPositionDidChange)) { notif in
                guard EditorCommandSemantics.acceptsDocumentEvent(
                    documentID: notif.userInfo?[EditorCommandUserInfo.documentID] as? String,
                    openDocumentIDs: viewModel.tabs.map(\.id)
                ) else { return }
                let tab = (notif.userInfo?[EditorCommandUserInfo.documentID] as? String)
                    .flatMap(UUID.init(uuidString:))
                    .flatMap { id in viewModel.tabs.first(where: { $0.id == id }) }
                    ?? viewModel.selectedTab
                let isSelectedTab = tab?.id == viewModel.selectedTab?.id
                if let location = notif.userInfo?["location"] as? Int, location >= 0 {
                    if let tab {
                        caretLocationByTabID[tab.id] = location
                    }
                    if let selectedURL = tab?.fileURL?.standardizedFileURL {
                        sessionCaretByFileURL[selectedURL.absoluteString] = location
                        // Persist after typing pauses so reopening a document resumes at its last edit.
                        scheduleSessionPersistence()
                    }
                    if isSelectedTab {
                        lastCaretLocation = location
                    }
                }
                if isSelectedTab,
                   let line = notif.userInfo?["line"] as? Int,
                   let col = notif.userInfo?["column"] as? Int {
                    caretLine = max(1, line)
                    caretColumn = max(1, col)
                    if line <= 0 {
                        caretStatus = "Pos \(col)"
                    } else {
                        caretStatus = "Ln \(line), Col \(col)"
                    }
                }
                // Caret notifications can arrive for every typed character. Keep this path
                // layout-only; content metrics refresh from the document-change pipeline.
            }
            .onReceive(NotificationCenter.default.publisher(for: .editorViewportDidChange)) { notif in
                guard markdownPreviewSynchronousScroll,
                      showMarkdownPreviewPane,
                      let fraction = notif.userInfo?[EditorCommandUserInfo.viewportTopFraction] as? Double,
                      let documentID = (notif.userInfo?[EditorCommandUserInfo.documentID] as? String).flatMap(UUID.init(uuidString:)),
                      documentID == viewModel.selectedTab?.id else { return }
                pendingMarkdownPreviewEditorScrollWorkItem?.cancel()
                let workItem = DispatchWorkItem {
                    markdownPreviewEditorScrollFraction = CGFloat(min(max(fraction, 0), 1))
                    pendingMarkdownPreviewEditorScrollWorkItem = nil
                }
                pendingMarkdownPreviewEditorScrollWorkItem = workItem
                DispatchQueue.main.asyncAfter(deadline: .now() + 0.033, execute: workItem)
            }
            .onReceive(NotificationCenter.default.publisher(for: .markdownPreviewViewportDidChange)) { notif in
                guard markdownPreviewSynchronousScroll,
                      showMarkdownPreviewPane,
                      let fraction = notif.userInfo?[EditorCommandUserInfo.viewportTopFraction] as? Double,
                      let documentID = (notif.userInfo?[EditorCommandUserInfo.documentID] as? String).flatMap(UUID.init(uuidString:)),
                      documentID == viewModel.selectedTab?.id else { return }
                markdownPreviewEditorScrollFraction = CGFloat(min(max(fraction, 0), 1))
                NotificationCenter.default.post(
                    name: .scrollEditorViewportToFraction,
                    object: nil,
                    userInfo: [
                        EditorCommandUserInfo.documentID: documentID.uuidString,
                        EditorCommandUserInfo.viewportTopFraction: fraction
                    ]
                )
            }
            .onReceive(NotificationCenter.default.publisher(for: .editorSelectionDidChange)) { notif in
                guard EditorCommandSemantics.acceptsDocumentEvent(
                    documentID: notif.userInfo?[EditorCommandUserInfo.documentID] as? String,
                    openDocumentIDs: viewModel.tabs.map(\.id)
                ) else { return }
                let selection = (notif.object as? String) ?? ""
                currentSelectionSnapshotText = selection
                currentSelectionSnapshotRange = (notif.userInfo?["range"] as? NSValue)?.rangeValue
                currentSelectionSnapshotTabID = (notif.userInfo?[EditorCommandUserInfo.documentID] as? String)
                    .flatMap(UUID.init(uuidString:))
            }
            .onReceive(NotificationCenter.default.publisher(for: .markdownFormattingRequested)) { notif in
                handleMarkdownFormattingRequestNotification(notif)
            }
            .onReceive(NotificationCenter.default.publisher(for: .editorRequestCodeSnapshotFromSelection)) { _ in
                presentCodeSnapshotComposer()
            }
            .onReceive(NotificationCenter.default.publisher(for: .pastedText)) { notif in
                guard matchesClipboardWindow(notif) else { return }
                handlePastedTextNotification(notif)
            }
            .onReceive(NotificationCenter.default.publisher(for: .pastedFileURL)) { notif in
                guard matchesClipboardWindow(notif) else { return }
                handlePastedFileNotification(notif)
            }
            .onReceive(NotificationCenter.default.publisher(for: .zoomEditorFontRequested)) { notif in
                let delta: Double = {
                    if let d = notif.object as? Double { return d }
                    if let n = notif.object as? NSNumber { return n.doubleValue }
                    return 1
                }()
                adjustEditorFontSize(delta)
            }
            .onReceive(NotificationCenter.default.publisher(for: .droppedFileURL)) { notif in
                handleDroppedFileNotification(notif)
            }

        let viewWithDroppedFileLoadEvents = AnyView(
            viewWithClipboardEvents
            .onReceive(NotificationCenter.default.publisher(for: .markdownPreviewToggleTaskRequested)) { notif in
                handleMarkdownPreviewToggleTaskNotification(notif)
            }
            .onReceive(NotificationCenter.default.publisher(for: .markdownPreviewOpenLocalDocument)) { notif in
                handleMarkdownPreviewOpenLocalDocumentNotification(notif)
            }
            .onReceive(NotificationCenter.default.publisher(for: .pastedMarkdownImageData)) { notif in
                handlePastedMarkdownImageNotification(notif)
            }
            .onReceive(NotificationCenter.default.publisher(for: .droppedFileLoadStarted)) { notif in
                droppedFileLoadInProgress = true
                droppedFileProgressDeterminate = (notif.userInfo?["isDeterminate"] as? Bool) ?? true
                droppedFileLoadProgress = 0
                droppedFileLoadLabel = "Reading file"
                largeFileModeEnabled = (notif.userInfo?["largeFileMode"] as? Bool) ?? false
            }
            .onReceive(NotificationCenter.default.publisher(for: .droppedFileLoadProgress)) { notif in
                // Recover even if "started" was missed.
                droppedFileLoadInProgress = true
                if let determinate = notif.userInfo?["isDeterminate"] as? Bool {
                    droppedFileProgressDeterminate = determinate
                }
                let fraction: Double = {
                    if let v = notif.userInfo?["fraction"] as? Double { return v }
                    if let v = notif.userInfo?["fraction"] as? NSNumber { return v.doubleValue }
                    if let v = notif.userInfo?["fraction"] as? Float { return Double(v) }
                    if let v = notif.userInfo?["fraction"] as? CGFloat { return Double(v) }
                    return droppedFileLoadProgress
                }()
                droppedFileLoadProgress = min(max(fraction, 0), 1)
                if (notif.userInfo?["largeFileMode"] as? Bool) == true {
                    largeFileModeEnabled = true
                }
                if let name = notif.userInfo?["fileName"] as? String, !name.isEmpty {
                    droppedFileLoadLabel = name
                }
            }
            .onReceive(NotificationCenter.default.publisher(for: .droppedFileLoadFinished)) { notif in
                let success = (notif.userInfo?["success"] as? Bool) ?? true
                droppedFileLoadProgress = success ? 1 : 0
                droppedFileProgressDeterminate = true
                if (notif.userInfo?["largeFileMode"] as? Bool) == true {
                    largeFileModeEnabled = true
                }
                if !success, let message = notif.userInfo?["message"] as? String, !message.isEmpty {
                    findStatusMessage = "Drop failed: \(message)"
                    droppedFileLoadLabel = "Import failed"
                }
                DispatchQueue.main.asyncAfter(deadline: .now() + (success ? 0.35 : 2.5)) {
                    droppedFileLoadInProgress = false
                }
            }
        )

        let viewWithSelectionObservers = AnyView(
            viewWithDroppedFileLoadEvents
            .onChange(of: viewModel.selectedTab?.id) { _, _ in
                editorExternalMutationRevision &+= 1
                // Do not scan the selected document synchronously while the
                // editor representable is being swapped. The bounded delayed
                // reevaluation below preserves large-file detection without
                // blocking the tab's first draw.
                scheduleLargeFileModeReevaluation(after: 0.9)
                scheduleSessionPersistence()
            }
            .onChange(of: viewModel.selectedTab?.isLoadingContent ?? false) { _, isLoading in
                if isLoading {
                    let shouldPreEnableLargeMode =
                        droppedFileLoadInProgress ||
                        viewModel.selectedTab?.isLargeFileCandidate == true
                    if shouldPreEnableLargeMode, !largeFileModeEnabled {
                        largeFileModeEnabled = true
                    }
                } else {
                    scheduleLargeFileModeReevaluation(after: 0.8)
                }
                scheduleHighlightRefresh()
            }
            .onChange(of: currentLanguage) { _, language in
                EditorPreferenceWriter.shared.set(.string(language), forKey: "SettingsTemplateLanguage")
            }
            .onChange(of: viewModel.pendingExternalFileConflict?.tabID, initial: true) { _, _ in
                presentPendingExternalConflictIfNeeded()
            }
            .onChange(of: viewModel.pendingRemoteSaveIssue?.tabID) { _, issueTabID in
                if issueTabID != nil {
                    showRemoteSaveIssueDialog = true
                }
            }
        )

        return viewWithSelectionObservers
            .onChange(of: showRemoteSaveIssueDialog) { _, isPresented in
                if !isPresented, viewModel.pendingRemoteSaveIssue != nil {
                    viewModel.dismissRemoteSaveIssue()
                }
            }
    }

    private func matchesClipboardWindow(_ notification: Notification) -> Bool {
#if os(macOS)
        guard let windowNumber = hostWindowNumber else { return false }
        return notification.userInfo?[EditorCommandUserInfo.windowNumber] as? Int == windowNumber
#else
        return false
#endif
    }

    private func handlePastedTextNotification(_ notif: Notification) {
        guard let pasted = notif.object as? String else {
            DispatchQueue.main.async {
                updateLargeFileModeForCurrentContext()
                scheduleHighlightRefresh()
            }
            return
        }
        let result = LanguageDetector.shared.detect(text: pasted, name: nil, fileURL: nil)
        if let documentID = notif.userInfo?[EditorCommandUserInfo.documentID] as? String,
           let id = UUID(uuidString: documentID),
           let tab = viewModel.tabs.first(where: { $0.id == id }),
           !tab.languageLocked,
           result.lang != "plain",
           (result.lang != "markdown" || LanguageDetector.shared.isStrongMarkdown(text: pasted)),
           (tab.language == "plain" || result.lang == "markdown") {
            viewModel.setTabLanguage(tabID: tab.id, language: result.lang, lock: false)
        }
        DispatchQueue.main.async {
            updateLargeFileModeForCurrentContext()
            scheduleHighlightRefresh()
        }
    }

    private func handlePastedFileNotification(_ notif: Notification) {
        var urls: [URL] = []
        if let url = notif.object as? URL {
            urls = [url]
        } else if let list = notif.object as? [URL] {
            urls = list
        }
        guard !urls.isEmpty else { return }
        if currentLanguage == "markdown",
           viewModel.selectedTab?.fileURL != nil,
           urls.allSatisfy(MarkdownEditing.isImageFile) {
            // Images pasted or dropped into a saved Markdown document become assets.
            insertMarkdownImageFiles(urls)
            return
        }
        for url in urls {
            viewModel.openFile(url: url)
        }
        DispatchQueue.main.async {
            updateLargeFileModeForCurrentContext()
            scheduleHighlightRefresh()
        }
    }

    private func handleMarkdownFormattingRequestNotification(_ notif: Notification) {
        // Every window receives the request; only the editor's own window applies it.
        guard currentLanguage == "markdown", matchesCurrentWindow(notif) else { return }
        if let target = notif.userInfo?[EditorCommandUserInfo.documentID] as? String {
            guard target == viewModel.selectedTab?.id.uuidString else { return }
        }
        guard let command = notif.object as? String,
              let action = MarkdownFormattingAction(commandIdentifier: command) else { return }
        applyMarkdownFormatting(action)
    }

    private func handleMarkdownPreviewToggleTaskNotification(_ notif: Notification) {
        guard let line = notif.userInfo?[EditorCommandUserInfo.lineNumber] as? Int,
              let documentID = (notif.userInfo?[EditorCommandUserInfo.documentID] as? String).flatMap(UUID.init(uuidString:)),
              documentID == viewModel.selectedTab?.id else { return }
        toggleMarkdownTaskFromPreview(line: line)
    }

    private func handleMarkdownPreviewOpenLocalDocumentNotification(_ notif: Notification) {
        guard let url = notif.userInfo?[EditorCommandUserInfo.fileURL] as? URL,
              let documentID = (notif.userInfo?[EditorCommandUserInfo.documentID] as? String).flatMap(UUID.init(uuidString:)),
              documentID == viewModel.selectedTab?.id else { return }
        var components = URLComponents(url: url, resolvingAgainstBaseURL: true)
        let fragment = components?.fragment.map { $0.removingPercentEncoding ?? $0 }
        components?.fragment = nil
        components?.query = nil
        let fileURL = components?.url ?? url
        guard Self.markdownPreviewLinkOpensInEditor(fileURL) else {
            // Archives, media and other binary files belong to their own apps.
#if os(macOS)
            NSWorkspace.shared.activateFileViewerSelecting([fileURL])
#endif
            return
        }
        if let fragment, !fragment.isEmpty {
            // Scroll the linked document's preview to `#heading` once it has loaded.
            MarkdownPreviewPendingFragment.set(fragment, for: fileURL)
        }
        _ = viewModel.openFile(url: fileURL)
    }

    nonisolated static func markdownPreviewLinkOpensInEditor(_ url: URL) -> Bool {
        let ext = url.pathExtension.lowercased()
        if ext.isEmpty || EditorLoadHelper.supportedTextExtensions.contains(ext)
            || EditorLoadHelper.supportedTextFilenames.contains(url.lastPathComponent.lowercased())
            || EditorViewModel.isPreviewOnlyFileURL(url) {
            return true
        }
        guard let type = UTType(filenameExtension: ext) else { return false }
        return type.conforms(to: .text) || type.conforms(to: .sourceCode)
    }

    private func handlePastedMarkdownImageNotification(_ notif: Notification) {
#if os(macOS)
        guard matchesClipboardWindow(notif) else { return }
#else
        // Every window receives the notification; only the pasting editor's tab handles it.
        if let target = notif.userInfo?[EditorCommandUserInfo.documentID] as? String {
            guard target == viewModel.selectedTab?.id.uuidString else { return }
        }
#endif
        guard currentLanguage == "markdown", let data = notif.object as? Data else { return }
        insertMarkdownImages([
            MarkdownImagePayload(data: data, fileExtension: MarkdownEditing.imageFileExtension(for: data), name: nil)
        ])
    }

    private func handleDroppedFileNotification(_ notif: Notification) {
        guard let fileURL = notif.object as? URL else { return }
        if let preferred = LanguageDetector.shared.preferredLanguage(for: fileURL) {
            if let tab = viewModel.selectedTab,
               !tab.languageLocked,
               tab.language == "plain" {
                viewModel.setTabLanguage(tabID: tab.id, language: preferred, lock: false)
            } else if singleLanguage == "plain" {
                singleLanguage = preferred
            }
        }
        DispatchQueue.main.async {
            updateLargeFileModeForCurrentContext()
            scheduleHighlightRefresh()
        }
    }

    func updateLargeFileMode(for text: String) {
        if droppedFileLoadInProgress {
            if !largeFileModeEnabled {
                largeFileModeEnabled = true
                scheduleHighlightRefresh()
            }
            return
        }
        if viewModel.selectedTab?.isLoadingContent == true {
            if viewModel.selectedTab?.isLargeFileCandidate == true,
               !largeFileModeEnabled {
                largeFileModeEnabled = true
                scheduleHighlightRefresh()
            }
            return
        }
        if viewModel.selectedTab?.isLargeFileCandidate == true {
            if !largeFileModeEnabled {
                largeFileModeEnabled = true
                scheduleHighlightRefresh()
            }
            return
        }
        let lowerLanguage = currentLanguage.lowercased()
        let isHTMLLike = ["html", "htm", "xml", "svg", "xhtml"].contains(lowerLanguage)
        let isCSVLike = ["csv", "tsv"].contains(lowerLanguage)
        let thresholds = largeFilePerformanceThresholds(
            useAggressiveThresholds: isHTMLLike || isCSVLike
        )
        let estimate = largeFileEstimate(
            for: text,
            language: lowerLanguage,
            byteThreshold: thresholds.bytes,
            lineThreshold: thresholds.lines,
            isCSVLike: isCSVLike
        )
        let exceedsByteThreshold = estimate.exceedsByteThreshold
        let exceedsLineThreshold = estimate.exceedsLineThreshold
#if os(iOS) || os(visionOS)
        let isLarge = forceLargeFileMode
            || exceedsByteThreshold
            || exceedsLineThreshold
#else
        let isLarge = exceedsByteThreshold
            || exceedsLineThreshold
#endif
        if largeFileModeEnabled != isLarge {
            largeFileModeEnabled = isLarge
            scheduleHighlightRefresh()
        }
    }

    private func largeFilePerformanceThresholds(
        useAggressiveThresholds: Bool
    ) -> (bytes: Int, lines: Int) {
#if os(iOS) || os(visionOS)
        var byteThreshold = useAggressiveThresholds
            ? EditorPerformanceThresholds.largeFileBytesHTMLCSVMobile
            : EditorPerformanceThresholds.largeFileBytesMobile
        var lineThreshold = useAggressiveThresholds
            ? EditorPerformanceThresholds.largeFileLineBreaksHTMLCSVMobile
            : EditorPerformanceThresholds.largeFileLineBreaksMobile
#else
        var byteThreshold = useAggressiveThresholds
            ? EditorPerformanceThresholds.largeFileBytesHTMLCSV
            : EditorPerformanceThresholds.largeFileBytes
        var lineThreshold = useAggressiveThresholds
            ? EditorPerformanceThresholds.largeFileLineBreaksHTMLCSV
            : EditorPerformanceThresholds.largeFileLineBreaks
#endif
        switch performancePreset {
        case .balanced:
            break
        case .largeFiles:
            byteThreshold = max(1_000_000, Int(Double(byteThreshold) * 0.75))
            lineThreshold = max(5_000, Int(Double(lineThreshold) * 0.75))
        case .battery:
            byteThreshold = max(750_000, Int(Double(byteThreshold) * 0.55))
            lineThreshold = max(3_000, Int(Double(lineThreshold) * 0.55))
        }
        return (byteThreshold, lineThreshold)
    }

    private func largeFileEstimate(
        for text: String,
        language: String,
        byteThreshold: Int,
        lineThreshold: Int,
        isCSVLike: Bool
    ) -> (exceedsByteThreshold: Bool, exceedsLineThreshold: Bool) {
        let selectedTab = viewModel.selectedTab
        let tabID = selectedTab?.id
        let revision = selectedTab?.contentRevision
        if let revision,
           let cached = largeFileEstimateCache,
           cached.tabID == tabID,
           cached.contentRevision == revision,
           cached.language == language,
           cached.byteThreshold == byteThreshold,
           cached.lineThreshold == lineThreshold {
            return (cached.exceedsByteThreshold, cached.exceedsLineThreshold)
        }

        let byteCount = text.utf8.count
        let exceedsByteThreshold = byteCount >= byteThreshold
        let exceedsLineThreshold = byteCount >= EditorPerformanceThresholds.minimumBytesForLargeFileLineThreshold &&
            largeFileLineEstimate(
                text,
                lineThreshold: lineThreshold,
                isCSVLike: isCSVLike,
                shortCircuit: exceedsByteThreshold
            )
        if let revision {
            largeFileEstimateCache = LargeFileEstimateCacheEntry(
                tabID: tabID,
                contentRevision: revision,
                language: language,
                byteThreshold: byteThreshold,
                lineThreshold: lineThreshold,
                exceedsByteThreshold: exceedsByteThreshold,
                exceedsLineThreshold: exceedsLineThreshold
            )
        }
        return (exceedsByteThreshold, exceedsLineThreshold)
    }

    private func largeFileLineEstimate(
        _ text: String,
        lineThreshold: Int,
        isCSVLike: Bool,
        shortCircuit: Bool
    ) -> Bool {
        if shortCircuit { return true }
        var lineBreaks = 0
        var currentLineLength = 0
        let csvLongLineThreshold = 16_000
        for codeUnit in text.utf16 {
            if codeUnit == 10 {
                lineBreaks += 1
                currentLineLength = 0
                if lineBreaks >= lineThreshold {
                    return true
                }
                continue
            }
            if isCSVLike {
                currentLineLength += 1
                if currentLineLength >= csvLongLineThreshold {
                    return true
                }
            }
        }
        return false
    }

    func updateLargeFileModeForCurrentContext() {
        if droppedFileLoadInProgress {
            if !largeFileModeEnabled {
                largeFileModeEnabled = true
                scheduleHighlightRefresh()
            }
            return
        }
        if viewModel.selectedTab?.isLoadingContent == true {
            if viewModel.selectedTab?.isLargeFileCandidate == true,
               !largeFileModeEnabled {
                largeFileModeEnabled = true
                scheduleHighlightRefresh()
            }
            return
        }
        if viewModel.selectedTab?.isLargeFileCandidate == true {
            if !largeFileModeEnabled {
                largeFileModeEnabled = true
                scheduleHighlightRefresh()
            }
            return
        }
        if let tab = viewModel.selectedTab {
            let lowerLanguage = tab.language.lowercased()
            let isHTMLLike = ["html", "htm", "xml", "svg", "xhtml"].contains(lowerLanguage)
            let isCSVLike = ["csv", "tsv"].contains(lowerLanguage)
            let thresholds = largeFilePerformanceThresholds(
                useAggressiveThresholds: isHTMLLike || isCSVLike
            )
            let estimatedByteCount = max(tab.fileByteCount, tab.document.utf16Length)
            let shouldUseResponsiveOptimizations = EditorPerformanceThresholds.shouldUseLargeDocumentOptimizations(
                byteCount: estimatedByteCount,
                lineCount: tab.document.lineCount,
                byteThreshold: thresholds.bytes,
                lineThreshold: thresholds.lines
            )
#if os(iOS) || os(visionOS)
            let isLarge = forceLargeFileMode || shouldUseResponsiveOptimizations
#else
            let isLarge = shouldUseResponsiveOptimizations
#endif
            if largeFileModeEnabled != isLarge {
                largeFileModeEnabled = isLarge
                scheduleHighlightRefresh()
            }
            return
        }
        guard let snapshot = currentContentSnapshot(maxUTF16Length: EditorPerformanceThresholds.largeFileBytesHTMLCSV) else { return }
        updateLargeFileMode(for: snapshot)
    }

    private func currentContentSnapshot(maxUTF16Length: Int) -> String? {
        guard viewModel.selectedTab?.usesFileBackedStorage != true else {
            return nil
        }
        guard currentDocumentUTF16Length <= maxUTF16Length else { return nil }
        let snapshot = currentContentBinding.wrappedValue
        guard (snapshot as NSString).length <= maxUTF16Length else { return nil }
        return snapshot
    }

    private func refreshSecondaryContentViewsIfNeeded() {
        guard let snapshot = currentContentSnapshot(maxUTF16Length: 280_000) else {
            scheduleWordCountRefreshForLargeContent()
            if shouldShowDelimitedTable {
                scheduleDelimitedTableRebuild()
            } else {
                delimitedParseTask?.cancel()
                isBuildingDelimitedTable = false
                delimitedTableSnapshot = nil
                activeDelimitedCell = nil
            }
            if shouldShowPlistStructure {
                plistParseTask?.cancel()
                isBuildingPlistStructure = false
                plistStructureNodes = []
            }
            if shouldShowCrashReportStructure {
                crashReportParseTask?.cancel()
                isBuildingCrashReportStructure = false
                crashReportSections = []
            }
            if shouldShowLogSummary {
                structuredLogParseTask?.cancel()
                isBuildingStructuredLog = false
                structuredLogSnapshot = nil
                structuredLogStatus = "Log summary is available for files up to 280,000 UTF-16 units."
            }
            return
        }
        scheduleWordCountRefresh(for: snapshot)
        if shouldShowDelimitedTable {
            scheduleDelimitedTableRebuild()
        }
        if shouldShowPlistStructure {
            schedulePlistStructureRebuild(for: snapshot)
        }
        if shouldShowCrashReportStructure {
            scheduleCrashReportStructureRebuild(for: snapshot)
        }
        if shouldShowLogSummary {
            scheduleStructuredLogRebuild(for: snapshot)
        }
    }

    private func clearSecondaryContentViews() {
        delimitedParseTask?.cancel()
        isBuildingDelimitedTable = false
        delimitedTableSnapshot = nil
        activeDelimitedCell = nil
        delimitedTableStatus = ""
        plistParseTask?.cancel()
        isBuildingPlistStructure = false
        plistStructureNodes = []
        plistStructureStatus = ""
        crashReportParseTask?.cancel()
        isBuildingCrashReportStructure = false
        crashReportSections = []
        crashReportStatus = ""
        structuredLogParseTask?.cancel()
        isBuildingStructuredLog = false
        structuredLogSnapshot = nil
        structuredLogStatus = ""
    }

    private func cancelSecondaryContentTasks() {
        wordCountTask?.cancel()
        delimitedParseTask?.cancel()
        plistParseTask?.cancel()
        crashReportParseTask?.cancel()
        structuredLogParseTask?.cancel()
    }

    private func scheduleWordCountRefreshForLargeContent() {
        wordCountTask?.cancel()
        if statusWordCount != 0 {
            statusWordCount = 0
        }
        let expectedTabID = viewModel.selectedTabID
        let expectedContentRevision = viewModel.selectedTab?.contentRevision
        if let tab = viewModel.selectedTab {
            // Every document already maintains its line index. Reusing it also
            // avoids rescanning in-memory/remote text on the main actor.
            statusLineCount = tab.document.lineCount
            return
        }
        let snapshot = currentContentBinding.wrappedValue
        wordCountTask = Task(priority: .utility) {
            let lineCount = await Task.detached(priority: .utility) { Self.lineCount(for: snapshot) }.value
            guard !Task.isCancelled else { return }
            await MainActor.run {
                guard viewModel.selectedTabID == expectedTabID else { return }
                if let expectedContentRevision,
                   viewModel.selectedTab?.contentRevision != expectedContentRevision {
                    return
                }
                statusLineCount = lineCount
            }
        }
    }

    nonisolated static func lineCount(for text: String) -> Int {
        guard !text.isEmpty else { return 1 }
        var lineCount = 1
        for codeUnit in text.utf16 where codeUnit == 10 {
            lineCount += 1
        }
        return lineCount
    }

    private func scheduleLargeFileModeReevaluation(after delay: TimeInterval) {
        pendingLargeFileModeReevaluation?.cancel()
        let work = DispatchWorkItem {
            updateLargeFileModeForCurrentContext()
        }
        pendingLargeFileModeReevaluation = work
        DispatchQueue.main.asyncAfter(deadline: .now() + delay, execute: work)
    }

    func recordDiagnostic(_ message: String) {
#if DEBUG
        print("[NVE] \(message)")
#endif
    }

    func adjustEditorFontSize(_ delta: Double) {
        setEditorFontSize(editorFontSize + delta)
    }

    func setEditorFontSize(_ requestedFontSize: Double) {
        let clamped = min(28, max(10, requestedFontSize))
        if clamped != editorFontSize {
            editorFontSize = clamped
            scheduleHighlightRefresh()
        }
    }

    private func pastedFileURL(from text: String) -> URL? {
        let trimmed = text.trimmingCharacters(in: .whitespacesAndNewlines)
        if trimmed.hasPrefix("file://"), let url = URL(string: trimmed), FileManager.default.fileExists(atPath: url.path) {
            return url
        }
        if trimmed.hasPrefix("/") && FileManager.default.fileExists(atPath: trimmed) {
            return URL(fileURLWithPath: trimmed)
        }
        return nil
    }

    private func withCommandEvents<Content: View>(_ view: Content) -> some View {
        let viewWithEditorActions = view
            .onReceive(NotificationCenter.default.publisher(for: .clearEditorRequested)) { notif in
                guard matchesCurrentWindow(notif) else { return }
                requestClearEditorContent()
            }
            .onReceive(NotificationCenter.default.publisher(for: .copyEditorReferenceRequested)) { notif in
                guard matchesCurrentWindow(notif) else { return }
                copyCurrentEditorReference()
            }
            .onReceive(NotificationCenter.default.publisher(for: .showInAppChangelogRequested)) { notif in
                guard matchesCurrentWindow(notif) else { return }
                showInAppChangelog = true
            }
            .onReceive(NotificationCenter.default.publisher(for: .openPreviewInSeparateWindowRequested)) { notif in
                guard matchesCurrentWindow(notif) else { return }
                openPreviewInSeparateWindow()
            }
            .onReceive(NotificationCenter.default.publisher(for: .togglePreviewRequested)) { notif in
                guard matchesCurrentWindow(notif) else { return }
                guard isPreviewSupportedDocument else { return }
                togglePreviewFromToolbar()
            }
            .onReceive(NotificationCenter.default.publisher(for: .applyEditorLayoutPresetRequested)) { notif in
                guard matchesCurrentWindow(notif), let rawValue = notif.object as? String,
                      let preset = EditorLayoutPreset(rawValue: rawValue) else { return }
                applyEditorLayoutPreset(preset)
            }
            .onChange(of: isAutoCompletionEnabled) { _, enabled in
                if enabled && viewModel.isBrainDumpMode {
                    viewModel.isBrainDumpMode = false
                    UserDefaults.standard.set(false, forKey: "BrainDumpModeEnabled")
                }
                syncAppleCompletionAvailability()
                if enabled && currentLanguage == "plain" && !showLanguageSetupPrompt {
                    showLanguageSetupPrompt = true
                }
            }
            .onReceive(NotificationCenter.default.publisher(for: .toggleVimModeRequested)) { notif in
                guard matchesCurrentWindow(notif) else { return }
                vimModeEnabled.toggle()
                UserDefaults.standard.set(vimModeEnabled, forKey: "EditorVimModeEnabled")
                UserDefaults.standard.set(vimModeEnabled, forKey: "EditorVimInterceptionEnabled")
                vimInsertMode = !vimModeEnabled
                NotificationCenter.default.post(
                    name: .vimModeStateDidChange,
                    object: nil,
                    userInfo: ["insertMode": vimInsertMode]
                )
            }
            .onReceive(NotificationCenter.default.publisher(for: .toggleSidebarRequested)) { notif in
                guard matchesCurrentWindow(notif) else { return }
                toggleSidebarFromToolbar()
            }
            .onReceive(NotificationCenter.default.publisher(for: .toggleFocusModeRequested)) { notif in
                guard matchesCurrentWindow(notif) else { return }
                focusModeEnabled.toggle()
            }
            .onReceive(NotificationCenter.default.publisher(for: .toggleBrainDumpModeRequested)) { notif in
                guard matchesCurrentWindow(notif) else { return }
                viewModel.isBrainDumpMode.toggle()
                UserDefaults.standard.set(viewModel.isBrainDumpMode, forKey: "BrainDumpModeEnabled")
            }
            .onReceive(NotificationCenter.default.publisher(for: .toggleTranslucencyRequested)) { notif in
                guard matchesCurrentWindow(notif) else { return }
                if let enabled = notif.object as? Bool {
                    enableTranslucentWindow = enabled
                    UserDefaults.standard.set(enabled, forKey: "EnableTranslucentWindow")
                    // Keep toolbar/menu changes from being replaced by an older iCloud value on next launch.
                    _ = AppearanceThemeCloudSync.recordLocalChangeAndPush()
                }
            }
            .onReceive(NotificationCenter.default.publisher(for: .vimModeStateDidChange)) { notif in
                if let isInsert = notif.userInfo?["insertMode"] as? Bool {
                    vimInsertMode = isInsert
                }
            }

        let viewWithPanelTriggers = viewWithEditorActions
            .modifier(NearbyDocumentTransferPresentation(viewModel: viewModel))
            .onReceive(NotificationCenter.default.publisher(for: .showFindReplaceRequested)) { notif in
                guard matchesCurrentWindow(notif) else { return }
                showFindReplace = true
            }
            .onReceive(NotificationCenter.default.publisher(for: .findNextRequested)) { notif in
                guard matchesCurrentWindow(notif) else { return }
                findNext()
            }
            .onReceive(NotificationCenter.default.publisher(for: .showQuickSwitcherRequested)) { notif in
                guard matchesCurrentWindow(notif) else { return }
                quickSwitcherQuery = ""
                quickSwitcherRecentFilesCache.invalidate()
                showQuickSwitcher = true
            }
            .onReceive(NotificationCenter.default.publisher(for: .showGoToLineRequested)) { notif in
                guard matchesCurrentWindow(notif) else { return }
                goToLineInput = currentCaretLineNumber.map(String.init) ?? ""
                showGoToLine = true
            }
            .onReceive(NotificationCenter.default.publisher(for: .showGoToSymbolRequested)) { notif in
                guard matchesCurrentWindow(notif) else { return }
                goToSymbolQuery = ""
                goToSymbolItems = documentSymbols
                showGoToSymbol = true
            }
            .onReceive(NotificationCenter.default.publisher(for: .compareCurrentTabAgainstDiskRequested)) { notif in
                guard matchesCurrentWindow(notif) else { return }
                compareCurrentTabAgainstDisk()
            }
            .onReceive(NotificationCenter.default.publisher(for: .compareOpenTabsRequested)) { notif in
                guard matchesCurrentWindow(notif) else { return }
                presentCompareTabsPicker()
            }
            .onReceive(NotificationCenter.default.publisher(for: .openRecentFileRequested)) { notif in
                guard matchesCurrentWindow(notif) else { return }
                guard let url = notif.object as? URL else { return }
                _ = viewModel.openFile(url: url)
            }
            .onReceive(NotificationCenter.default.publisher(for: .recentFilesDidChange)) { _ in
                recentFilesRefreshToken = UUID()
            }
            .onReceive(NotificationCenter.default.publisher(for: .sharedImportsDidChange)) { _ in
                sharedImportsRefreshToken = UUID()
            }
            .onReceive(NotificationCenter.default.publisher(for: .addNextMatchRequested)) { notif in
                guard matchesCurrentWindow(notif) else { return }
                addNextMatchSelection()
            }
            .onReceive(Self.editorProductivityCommandPublisher) { notif in
                guard matchesCurrentWindow(notif) else { return }
                handleEditorProductivityCommand(notif.name)
            }
            .onReceive(NotificationCenter.default.publisher(for: .showFindInFilesRequested)) { notif in
                guard matchesCurrentWindow(notif) else { return }
                if findInFilesQuery.isEmpty {
                    findInFilesQuery = findQuery
                }
                requestFindInFilesFromToolbar()
            }
            .onReceive(NotificationCenter.default.publisher(for: .showWelcomeTourRequested)) { notif in
                guard matchesCurrentWindow(notif) else { return }
                guard canPresentStartupPrompt else { return }
                showWelcomeTour = true
            }
            .onReceive(NotificationCenter.default.publisher(for: .showEditorHelpRequested)) { notif in
                guard matchesCurrentWindow(notif) else { return }
                presentEditorHelp(focusSectionKey: notif.object as? String)
            }
            .onReceive(NotificationCenter.default.publisher(for: .showSupportPromptRequested)) { notif in
                guard matchesCurrentWindow(notif) else { return }
                showWelcomeTour = false
                showEditorHelp = false
                showUpdateDialog = false
                showSupportPromptSheet = true
            }

#if os(macOS)
        let viewWithFileHistory = AnyView(viewWithPanelTriggers
            .onReceive(NotificationCenter.default.publisher(for: .showFileHistoryRequested)) { notif in
                guard matchesCurrentWindow(notif), viewModel.selectedTab?.fileURL != nil else { return }
                showFileHistory = true
            }
            .sheet(isPresented: $showFileHistory) { fileHistorySheet })
#else
        let viewWithFileHistory = viewWithPanelTriggers
#endif
        let viewWithSharedImportRequests = viewWithFileHistory
            .onReceive(NotificationCenter.default.publisher(for: .sharedImportURLRequested)) { notif in
                guard let url = notif.object as? URL else { return }
                handleSharedImportURL(url)
            }

        let viewWithJSONTools = viewWithSharedImportRequests
            .onReceive(NotificationCenter.default.publisher(for: .joinLinesRequested)) { notif in
                guard matchesCurrentWindow(notif) else { return }
                joinSelectedLines()
            }
            .onReceive(NotificationCenter.default.publisher(for: .formatJSONDocumentRequested)) { notif in
                guard matchesCurrentWindow(notif) else { return }
                formatJSONDocument()
            }
            .onReceive(NotificationCenter.default.publisher(for: .combineJSONLinesRequested)) { notif in
                guard matchesCurrentWindow(notif) else { return }
                combineJSONLines()
            }
            .onReceive(NotificationCenter.default.publisher(for: .convertTextToMarkdownRequested)) { notif in
                guard matchesCurrentWindow(notif) else { return }
                convertTextToMarkdown()
            }
            .onReceive(NotificationCenter.default.publisher(for: .structureTextAsJSONRequested)) { notif in
                guard matchesCurrentWindow(notif) else { return }
                prepareTextToJSONStructuring()
            }

        let viewWithPanels = viewWithJSONTools
            .onReceive(NotificationCenter.default.publisher(for: .toggleProjectStructureSidebarRequested)) { notif in
                guard matchesCurrentWindow(notif) else { return }
                toggleProjectSidebarFromToolbar()
            }
            .onReceive(NotificationCenter.default.publisher(for: .revealCurrentProjectFileRequested)) { notif in
                guard matchesCurrentWindow(notif) else { return }
                revealCurrentProjectFile()
            }
            .onReceive(NotificationCenter.default.publisher(for: .showAIChatRequested)) { notif in
                guard matchesCurrentWindow(notif) else { return }
                showAIChat()
            }
            .onReceive(NotificationCenter.default.publisher(for: .toggleCodeMinimapRequested)) { notif in
                guard matchesCurrentWindow(notif) else { return }
                guard !isSafeModeActive else { return }
                showCodeMinimap.toggle()
            }
#if os(macOS)
            .onReceive(NotificationCenter.default.publisher(for: .showIntegratedTerminalRequested)) { notif in
                guard matchesCurrentWindow(notif) else { return }
                showTerminalInProjectSidebar()
            }
#endif
            .onReceive(NotificationCenter.default.publisher(for: .openProjectFolderRequested)) { notif in
                guard matchesCurrentWindow(notif) else { return }
                openProjectFolder()
            }
#if os(macOS)
            .onReceive(NotificationCenter.default.publisher(for: .openProjectFolderURLRequested)) { notif in
                guard matchesCurrentWindow(notif),
                      let folderURL = notif.object as? URL,
                      AppDelegate.isProjectFolderURL(folderURL) else { return }
                setProjectFolder(folderURL)
            }
#endif
            .onReceive(NotificationCenter.default.publisher(for: .showAPISettingsRequested)) { notif in
                guard matchesCurrentWindow(notif) else { return }
                openAPISettings()
            }
            .onReceive(NotificationCenter.default.publisher(for: .showSettingsRequested)) { notif in
                guard matchesCurrentWindow(notif) else { return }
                if let tab = notif.object as? String, !tab.isEmpty {
                    openSettings(tab: tab)
                } else {
                    openSettings()
                }
            }
            .onReceive(NotificationCenter.default.publisher(for: .closeSelectedTabRequested)) { notif in
                guard matchesCurrentWindow(notif) else { return }
                guard let tab = viewModel.selectedTab else { return }
                requestCloseTab(tab)
            }
            .onReceive(NotificationCenter.default.publisher(for: .editorLastTabClosed)) { notif in
                #if os(macOS)
                guard let model = notif.object as? EditorViewModel, model === viewModel,
                      let number = hostWindowNumber else { return }
                NSApp.window(withWindowNumber: number)?.performClose(nil)
                #endif
            }
            .onReceive(NotificationCenter.default.publisher(for: .showUpdaterRequested)) { notif in
                guard matchesCurrentWindow(notif) else { return }
                let shouldCheckNow = (notif.object as? Bool) ?? true
                showUpdaterDialog(checkNow: shouldCheckNow)
            }
            .onReceive(NotificationCenter.default.publisher(for: .selectAIModelRequested)) { notif in
                guard matchesCurrentWindow(notif) else { return }
                guard let modelRawValue = notif.object as? String,
                      let model = AIModel(rawValue: modelRawValue) else { return }
                selectedModelRaw = model.rawValue
            }

#if os(macOS)
        return withMeierScriptCommands(viewWithPanels)
#else
        return viewWithPanels
#endif
    }

    private func presentEditorHelp(focusSectionKey: String?) {
        dismissTransientSheetsForCommand()
        editorHelpFocusSectionKey = focusSectionKey
        showEditorHelp = true
    }

#if os(macOS)
    /// Kept out of the main command chain so it stays cheap to type-check.
    private func withMeierScriptCommands<Content: View>(_ view: Content) -> some View {
        view
            .onReceive(NotificationCenter.default.publisher(for: .runMeierScriptRequested)) { notif in
                guard matchesCurrentWindow(notif) else { return }
                performMeierScriptCommand(runs: true)
            }
            .onReceive(NotificationCenter.default.publisher(for: .checkMeierScriptSyntaxRequested)) { notif in
                guard matchesCurrentWindow(notif) else { return }
                performMeierScriptCommand(runs: false)
            }
            .onReceive(NotificationCenter.default.publisher(for: .toggleMeierScriptConsoleRequested)) { notif in
                guard matchesCurrentWindow(notif) else { return }
                toggleScriptConsoleVisibility()
            }
    }
#endif

    private func withTypingEvents<Content: View>(_ view: Content) -> some View {
#if os(macOS)
        view
            .onReceive(NotificationCenter.default.publisher(for: .virtualEditorTextDidChange)) { notification in
                let usesVocabulary = isVocabularyCompletionEnabled && CompletionHeuristics.usesLocalVocabularyCompletion(for: currentLanguage)
                guard isAutoCompletionEnabled || isSystemWordCompletionEnabled || usesVocabulary,
                      !viewModel.isBrainDumpMode,
                      !isApplyingCompletion,
                      let rawID = notification.userInfo?[EditorCommandUserInfo.documentID] as? String,
                      let tabID = UUID(uuidString: rawID),
                      tabID == viewModel.selectedTab?.id,
                      let caret = notification.userInfo?[EditorCommandUserInfo.completionCaretOffset] as? Int,
                      let context = notification.userInfo?[EditorCommandUserInfo.completionContext] as? String else { return }
                let nextCharacter = notification.userInfo?[EditorCommandUserInfo.completionNextCharacter] as? String ?? ""
                let signature = "\(tabID.uuidString)|\(caret)|\(context.suffix(32))"
                guard signature != lastCompletionTriggerSignature else { return }
                lastCompletionTriggerSignature = signature
                completionDebounceTask?.cancel()
                completionTask?.cancel()
                let debounce: TimeInterval = context.utf16.count >= 80_000 ? 0.9 : (context.utf16.count >= 25_000 ? 0.7 : 0.45)
                completionDebounceTask = Task { @MainActor in
                    if usesVocabulary {
                        try? await Task.sleep(nanoseconds: SystemWordCompletion.debounceNanoseconds)
                        guard !Task.isCancelled else { return }
                        if performVocabularyCompletion(tabID: tabID, caretLocation: caret, context: context,
                                                       nextCharacter: nextCharacter) {
                            lastCompletionTriggerSignature = ""
                            return
                        }
                        guard isAutoCompletionEnabled else { return }
                    } else if isSystemWordCompletionEnabled {
                        // The local dictionary lookup is cheap, so it answers
                        // well before the model debounce elapses.
                        try? await Task.sleep(nanoseconds: SystemWordCompletion.debounceNanoseconds)
                        guard !Task.isCancelled else { return }
                        if performSystemWordCompletion(tabID: tabID, caretLocation: caret, context: context,
                                                       nextCharacter: nextCharacter) {
                            lastCompletionTriggerSignature = ""
                            return
                        }
                        guard isAutoCompletionEnabled else { return }
                    }
                    let delay = UInt64((debounce * 1_000_000_000).rounded())
                    try? await Task.sleep(nanoseconds: delay)
                    guard !Task.isCancelled else { return }
                    lastCompletionTriggerSignature = ""
                    performVirtualInlineCompletion(tabID: tabID, caretLocation: caret, context: context)
                }
            }
#else
        view
#endif
    }

    @ViewBuilder
    private var platformLayout: some View {
#if os(macOS)
        macOSTOCSplitLayout
            .frame(minWidth: 600, minHeight: 400)
#else
        NavigationStack {
            Group {
                if shouldUseSplitView {
                    VStack(spacing: 0) {
                        if usesAppOwnedIOSSplitChromeLayout {
                            if showsIOSTopToolbarRow {
                                iOSUnifiedToolbarHost
                            }
                            iOSUnifiedDocumentChromeHost
                        }
                        NavigationSplitView {
#if os(iOS)
                            sidebarView
                                .toolbar(
                                    removing: usesAppOwnedIOSSplitChromeLayout
                                        ? .sidebarToggle
                                        : nil
                                )
#else
                            sidebarView
#endif
                        } detail: {
                            editorView
                        }
                        .navigationSplitViewColumnWidth(min: 200, ideal: 250, max: 600)
                        .toolbar(.hidden, for: .navigationBar)
                        .background(editorSurfaceBackgroundStyle)
                    }
                    .background(editorSurfaceBackgroundStyle)
                } else {
                    editorView
                }
            }
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .topLeading)
#endif
    }

    // Layout: NavigationSplitView with optional sidebar and the primary code editor.
    var body: some View {
        fileDropConfiguredRootView
        // VisionOS reading surfaces own the editor appearance. Keep the
        // system-glass and light presets from inheriting a dark window scheme,
        // while Dark/Ink continue to render as a coherent dark surface.
        .environment(\.colorScheme, effectiveEditorColorScheme)
        .onChange(of: showFindReplace) { _, isPresented in
            if isPresented {
#if os(iOS) || os(visionOS)
                isPhoneToolbarExpanded = false
#endif
                refreshFindPreview()
            } else {
                findRefreshTask?.cancel()
                findSession = EditorFindSessionState(presentationRevision: findSession.presentationRevision &+ 1)
                findMatchCount = 0
                postEditorFindHighlights()
            }
        }
        .onChange(of: viewModel.selectedTabID) { _, _ in
#if os(iOS) || os(visionOS)
            isPhoneBottomToolbarMinimized = false
#endif
            if showFindReplace { refreshFindPreview() }
        }
        .onChange(of: viewModel.selectedTab?.contentRevision) { _, _ in
            if showFindReplace { refreshFindPreview() }
        }
#if os(macOS)
        .background {
            ZStack {
                MacWindowBackdropView(
                    enabled: macNativeTranslucencyEnabled,
                    modeRaw: macEffectiveTranslucencyModeRaw,
                    isDarkMode: effectiveEditorColorScheme == .dark
                )
                .allowsHitTesting(false)
                .ignoresSafeArea()

                WindowAccessor { window in
                    updateWindowRegistration(window)
                }
                .frame(width: 0, height: 0)
            }
        }
        .onDisappear {
            handleWindowDisappear()
        }
        .onReceive(NotificationCenter.default.publisher(for: NSWindow.didMoveNotification)) { notification in
            persistWindowFrame(for: notification)
        }
        .onReceive(NotificationCenter.default.publisher(for: NSWindow.didResizeNotification)) { notification in
            persistWindowFrame(for: notification)
        }
        .onReceive(NotificationCenter.default.publisher(for: NSWindow.didBecomeKeyNotification)) { notification in
            guard (notification.object as? NSWindow)?.windowNumber == hostWindowNumber else { return }
            MacDocumentWindowTabs.shared.noteBecameKey(viewModel)
            catchUpProjectWorkspaceIfNeeded()
            if nativeTabGroupRevisionIsStale {
                nativeTabGroupRevisionIsStale = false
                nativeTabGroupRevision &+= 1
            }
            presentPendingExternalConflictIfNeeded()
            persistSelectedSessionFileURLImmediately()
            scheduleSessionPersistence(delay: 0)
        }
        .onReceive(NotificationCenter.default.publisher(for: .toggleSplitEditorRequested)) { notif in
            guard matchesCurrentWindow(notif) else { return }
            toggleSplitEditorFromToolbar()
        }
        .onReceive(NotificationCenter.default.publisher(for: .nativeDocumentTabGroupDidChange)) { _ in
            // Every tab receives this when a tab opens or closes. Hidden tabs
            // redraw their open-tab markers once they are selected again, so
            // opening a file no longer re-renders every background tab.
            if isHostWindowSelectedTab {
                nativeTabGroupRevision &+= 1
            } else {
                nativeTabGroupRevisionIsStale = true
            }
            // The Side by Side document closed or left this tab group.
            if splitSecondaryTabID != nil, activeSplitSecondaryTabID == nil {
                splitSecondaryTabID = nil
            }
        }
        .onChange(of: tabChromeObservationSnapshot) { _, _ in
            if activeSplitSecondaryTabID == nil {
                splitSecondaryTabID = nil
            }
            updateWindowSubtitle()
        }
        .onChange(of: largeFileOpenModeRaw) { _, _ in
            updateWindowSubtitle()
        }
        .onChange(of: remoteSessionsEnabled) { _, _ in
            updateWindowSubtitle()
        }
        .onChange(of: remotePreparedTarget) { _, _ in
            updateWindowSubtitle()
        }
#endif
    }

    @ViewBuilder
    private var fileDropConfiguredRootView: some View {
#if os(macOS)
        if #available(macOS 26.0, *) {
            lifecycleConfiguredRootView
                .dropDestination(for: URL.self, isEnabled: true) { urls, _ in
                    _ = openDroppedFiles(urls)
                }
        } else {
            lifecycleConfiguredRootView
                .onDrop(of: [.fileURL], isTargeted: nil) { providers in
                    acceptDroppedFileProviders(providers)
                }
        }
#else
        lifecycleConfiguredRootView
#endif
    }

    private var basePlatformRootView: some View {
        AnyView(platformLayout)
            .alert("AI Error", isPresented: showGrokError) {
                Button("OK") { }
            } message: {
                Text(grokErrorMessage.wrappedValue)
            }
            .alert(
                "Document Error",
                isPresented: Binding(
                    get: { viewModel.fileEncodingErrorMessage != nil },
                    set: { if !$0 { viewModel.fileEncodingErrorMessage = nil } }
                )
            ) {
                Button("OK", role: .cancel) { viewModel.fileEncodingErrorMessage = nil }
            } message: {
                Text(viewModel.fileEncodingErrorMessage ?? "")
            }
            .alert("Couldn’t Save Document", isPresented: Binding(
                get: { viewModel.pendingLocalSaveFailure != nil },
                set: { [presentedID = viewModel.pendingLocalSaveFailure?.id] isPresented in
                    if !isPresented, let presentedID { viewModel.dismissLocalSaveFailure(id: presentedID) }
                }
            ), presenting: viewModel.pendingLocalSaveFailure) { failure in
                Button("Retry") { failure.retry() }
#if os(macOS)
                Button("Save a Copy…") { viewModel.saveFileCopy(tabID: failure.tabID) }
#elseif canImport(UIKit)
                if viewModel.tabs.first(where: { $0.id == failure.tabID })?.usesFileBackedStorage == false {
                    Button("Save a Copy…") { exportMobileRecoveryCopy(tabID: failure.tabID) }
                }
#endif
                if let recovery = failure.recoveryURL {
                    Button("Show Recovery Copy") { viewModel.openFile(url: recovery) }
                }
                Button("Cancel", role: .cancel) {}
            } message: { failure in
                Text(failure.message)
            }
            .alert(
                "Markdown Conversion Unavailable",
                isPresented: Binding(
                    get: { markdownConversionErrorMessage != nil },
                    set: { if !$0 { markdownConversionErrorMessage = nil } }
                )
            ) {
                Button("OK", role: .cancel) { markdownConversionErrorMessage = nil }
            } message: {
                Text(markdownConversionErrorMessage ?? "")
            }
            .sheet(item: $markdownConversionProposal) { _ in
                markdownConversionReviewSheet
            }
            .sheet(isPresented: $showJSONStructuringOptions) {
                jsonStructuringOptionsSheet
            }
            .sheet(item: $jsonStructuringProposal) { _ in
                jsonStructuringReviewSheet
            }
            .alert(
                "JSON Structuring Unavailable",
                isPresented: Binding(
                    get: { jsonStructuringErrorMessage != nil },
                    set: { if !$0 { jsonStructuringErrorMessage = nil } }
                )
            ) {
                Button("OK", role: .cancel) { jsonStructuringErrorMessage = nil }
            } message: {
                Text(jsonStructuringErrorMessage ?? "")
            }
            .alert(
                "Whitespace Scalars",
                isPresented: Binding(
                    get: { whitespaceInspectorMessage != nil },
                    set: { if !$0 { whitespaceInspectorMessage = nil } }
                )
            ) {
                Button("OK", role: .cancel) { }
            } message: {
                Text(whitespaceInspectorMessage ?? "")
            }
            .alert(
                LocalizedStringKey(markdownExportErrorTitle),
                isPresented: Binding(
                    get: { markdownPDFExportErrorMessage != nil },
                    set: { if !$0 { markdownPDFExportErrorMessage = nil } }
                )
            ) {
                Button("OK", role: .cancel) { }
            } message: {
                Text(markdownPDFExportErrorMessage ?? "")
            }
            .alert(
                NSLocalizedString("Rename Tab", comment: "Rename unsaved tab alert title"),
                isPresented: Binding(
                    get: { viewModel.showingRename },
                    set: { viewModel.showingRename = $0 }
                )
            ) {
                TextField(
                    NSLocalizedString("Name", comment: "Rename unsaved tab name field placeholder"),
                    text: Binding(
                        get: { viewModel.renameText },
                        set: { viewModel.renameText = $0 }
                    )
                )
                Button(NSLocalizedString("Rename", comment: "Rename unsaved tab confirm button")) {
                    viewModel.commitRenamingSelectedTab()
                }
                Button("Cancel", role: .cancel) { viewModel.showingRename = false }
            } message: {
                Text(NSLocalizedString("The name is kept with the unsaved document. No file is created.", comment: "Rename unsaved tab alert message"))
            }
            .alert("Allow Shared Imports?", isPresented: $showSharedImportAccessExplanation) {
                Button("Not Now", role: .cancel) {
                    cancelSharedImportAccess()
                }
                Button("Continue") {
                    confirmSharedImportAccess()
                }
            } message: {
                Text("Neon Vision Editor uses a shared app container only to receive files sent from the system Share menu. iOS may ask for permission because this storage is shared between the main app and the Share Extension.")
            }
            .confirmationDialog(
                "Open Shared Import",
                isPresented: $showSharedImportDestinationDialog,
                titleVisibility: .visible
            ) {
                Button(sharedImportOpenNewTabsTitle) {
                    openPendingSharedImportsInNewTabs()
                }
                if canReplaceCurrentTabWithPendingSharedImport {
                    Button("Replace Current Tab", role: viewModel.selectedTab?.isDirty == true ? .destructive : nil) {
                        replaceCurrentTabWithPendingSharedImport()
                    }
                }
                Button("Cancel", role: .cancel) {
                    cancelPendingSharedImportDestination()
                }
            } message: {
                Text(sharedImportDestinationMessage)
            }
#if !os(macOS)
            // macOS document windows receive their title from MacDocumentWindowTabs.
            .navigationTitle("Neon Vision Editor")
#endif
#if os(iOS) || os(visionOS)
            .navigationBarTitleDisplayMode(.inline)
#endif
#if os(iOS) || os(visionOS)
            .background(
                IPadKeyboardShortcutBridge(
                    onCloseTab: { performConfiguredAppShortcut(.closeTab) },
                    onNewTab: { performConfiguredAppShortcut(.newTab) },
                    onOpenFile: { performConfiguredAppShortcut(.openFile) },
                    onSave: { performConfiguredAppShortcut(.save) },
                    onSaveAs: { performConfiguredAppShortcut(.saveAs) },
                    onToggleLineWrap: { performConfiguredAppShortcut(.toggleLineWrap) },
                    onLanguageSearch: { performConfiguredAppShortcut(.languageSearch) },
                    onUndo: { undoFromToolbar() },
                    onFind: { performConfiguredAppShortcut(.find) },
                    onFindInFiles: { performConfiguredAppShortcut(.findInFiles) },
                    onGoToLine: { performConfiguredAppShortcut(.goToLine) },
                    onGoToSymbol: { performConfiguredAppShortcut(.goToSymbol) },
                    onQuickOpen: { performConfiguredAppShortcut(.quickOpen) },
                    onToggleSidebar: { performConfiguredAppShortcut(.toggleSidebar) },
                    onToggleProjectSidebar: { performConfiguredAppShortcut(.toggleProjectSidebar) },
                    onJoinLines: { performConfiguredAppShortcut(.joinLines) },
                    onFormatJSON: { performConfiguredAppShortcut(.formatJSON) }
                )
                .frame(width: 0, height: 0)
            )
#endif
    }

    private var rootViewWithStateObservers: some View {
        applyingShortcutActionObservers(
            to: applyPresentationStateObservers(
                to: applySessionStateObservers(
                    to: applyEditorSettingObservers(
                        to: applyUpdateVisibilityObservers(to: basePlatformRootView)
                    )
                )
            )
        )
    }

    private func applyingShortcutActionObservers<Content: View>(to content: Content) -> some View {
        content
            .onReceive(NotificationCenter.default.publisher(for: .showLanguageSearchRequested)) { notif in
                guard matchesCurrentWindow(notif) else { return }
                presentLanguageSearchSheet()
            }
            .onReceive(NotificationCenter.default.publisher(for: .toggleLineWrapRequested)) { notif in
                guard matchesCurrentWindow(notif), viewModel.selectedTab != nil else { return }
                viewModel.isLineWrapEnabled.toggle()
            }
    }

    private func applyEditorSettingObservers<Content: View>(to view: Content) -> some View {
        view
            .onAppear {
                // macOS document windows run this from their owner's activation task.
#if !os(macOS)
                handleSettingsAndEditorDefaultsOnAppear()
#endif
#if os(iOS)
                applyIPadTopToolbarDefaultsOnce()
#endif
            }
            .onChange(of: settingsLineWrapEnabled) { _, enabled in
                let target = projectOverrideLineWrapEnabled ?? enabled
                if viewModel.isLineWrapEnabled != target {
                    viewModel.isLineWrapEnabled = target
                }
            }
            .onChange(of: viewModel.isLineWrapEnabled) { _, enabled in
                guard projectOverrideLineWrapEnabled == nil else { return }
                if settingsLineWrapEnabled != enabled {
                    settingsLineWrapEnabled = enabled
                }
            }
#if os(iOS)
            .task {
                let defaults = UserDefaults.standard
                guard !defaults.bool(forKey: SettingsPreferenceKey.useSystemFont),
                      let fontName = defaults.string(forKey: SettingsPreferenceKey.editorFontName) else { return }
                if await SystemEditorFontPicker.requestInstalledFont(fontName) {
                    scheduleHighlightRefresh()
                }
            }
#endif
            .onChange(of: settingsThemeName) { _, _ in
                scheduleHighlightRefresh()
            }
            .onChange(of: settingsThemeColorIntensity) { _, _ in
                scheduleHighlightRefresh()
            }
            .onChange(of: settingsThemeBoldKeywords) { _, _ in
                scheduleHighlightRefresh()
            }
            .onChange(of: settingsThemeItalicComments) { _, _ in
                scheduleHighlightRefresh()
            }
            .onChange(of: settingsThemeUnderlineLinks) { _, _ in
                scheduleHighlightRefresh()
            }
            .onChange(of: settingsThemeBoldMarkdownHeadings) { _, _ in
                scheduleHighlightRefresh()
            }
#if !os(macOS)
            .onChange(of: highlightMatchingBrackets) { _, _ in
                scheduleHighlightRefresh()
            }
            .onChange(of: showScopeGuides) { _, _ in
                scheduleHighlightRefresh()
            }
            .onChange(of: highlightScopeBackground) { _, _ in
                scheduleHighlightRefresh()
            }
            .onChange(of: viewModel.isLineWrapEnabled) { _, _ in
                scheduleHighlightRefresh()
            }
#endif
    }

    private func applySessionStateObservers<Content: View>(to view: Content) -> some View {
        view
            .onChange(of: windowSessionObservationSnapshot) { _, _ in
                scheduleWindowSessionObservationHandling()
            }
            .onChange(of: EditorDocumentSelectionContext(owner: ObjectIdentifier(viewModel), tabID: viewModel.selectedTabID)) { previous, selected in
                guard previous != selected else { return }
#if os(macOS)
                let shouldApplyPresentation = previous.owner == selected.owner
#else
                let shouldApplyPresentation = true
#endif
                if shouldApplyPresentation {
                if activeSplitSecondaryTabID == nil {
                    splitSecondaryTabID = nil
                }
                synchronizePDFNoteContext()
#if os(macOS)
                if let automaticPreviewMode = automaticPreviewModeForCurrentDocument {
                    previewMode = automaticPreviewMode
                } else {
                    applyDefaultMarkdownPreviewOpenMode()
                }
#else
                if let automaticPreviewMode = automaticPreviewModeForCurrentDocument {
                    previewMode = automaticPreviewMode
                }
#endif
                }
                // Keep the selection immediately available in memory; the serial
                // writer delivers preference notifications off the main thread.
                persistSelectedSessionFileURLImmediately()
                scheduleSessionPersistence()
#if os(macOS)
                updateWindowSubtitle()
                if showDetachedPreviewWindow, isMarkdownPreviewDocument {
                    // Keep preview/WebKit work behind the editor's first frame
                    // during tab activation. The renderer has its own debounce
                    // and cache, so it will still refresh without blocking the
                    // newly selected document.
                    scheduleMarkdownPreviewRender()
                }
#endif
            }
            .onChange(of: viewModel.showSidebar) { _, _ in
                persistSessionIfReady()
            }
    }

    private func applyPresentationStateObservers<Content: View>(to view: Content) -> some View {
        view
            .onChange(of: showProjectStructureSidebar) { _, isPresented in
                persistSessionIfReady()
                if !isPresented {
                    projectSidebarFindInFilesRequestToken = 0
                }
            }
#if os(iOS)
            .onChange(of: viewModel.showSidebar) { _, isPresented in
                if isPresented { keepOnlyPhoneSidePane(.contents) }
            }
            .onChange(of: showProjectStructureSidebar) { _, isPresented in
                if isPresented { keepOnlyPhoneSidePane(.project) }
            }
            .onChange(of: isMarkdownProjectPreviewPresented) { _, isPresented in
                if isPresented { keepOnlyPhoneSidePane(.projectPreviews) }
            }
            .onChange(of: usesRegularIOSLayout) { _, _ in
                keepOnlyPhoneSidePane(nil)
            }
            .onAppear { keepOnlyPhoneSidePane(nil) }
#endif
            .onChange(of: showSupportedProjectFilesOnly) { _, _ in
                refreshProjectBrowserStateForGroup()
            }
            .onChange(of: showHiddenProjectFiles) { _, _ in
                refreshProjectBrowserStateForGroup()
            }
            .onChange(of: projectIgnoredFolderNamesRaw) { _, _ in
                refreshProjectBrowserStateForGroup()
            }
            .onChange(of: previewMode) { _, _ in
                persistSessionIfReady()
            }
            .onChange(of: focusModeEnabled) { _, enabled in
                if enabled {
                    cancelMarkdownProjectPreviewRefresh()
                } else {
                    refreshMarkdownProjectPreview()
                }
            }
            .onReceive(
                NotificationCenter.default.publisher(for: .NSProcessInfoPowerStateDidChange)
                    .receive(on: DispatchQueue.main)
            ) { _ in
                lowPowerModeEnabled = ProcessInfo.processInfo.isLowPowerModeEnabled
            }
            .onChange(of: performancePreset) { _, _ in
                updateLargeFileModeForCurrentContext()
            }
    }

    private func applyUpdateVisibilityObservers<Content: View>(to view: Content) -> some View {
        view
            .onReceive(NotificationCenter.default.publisher(for: .whitespaceScalarInspectionResult)) { notif in
                guard matchesCurrentWindow(notif) else { return }
                if let msg = notif.userInfo?[EditorCommandUserInfo.inspectionMessage] as? String {
                    whitespaceInspectorMessage = msg
                }
            }
            .onChange(of: appUpdateManager.automaticPromptToken) { _, _ in
                if appUpdateManager.consumeAutomaticPromptIfNeeded() {
                    showUpdaterDialog(checkNow: false)
                }
            }
    }

    private var rootViewWithPlatformLifecycleObservers: some View {
        rootViewWithStateObservers
#if os(iOS) || os(visionOS)
            .onReceive(NotificationCenter.default.publisher(for: UIApplication.didBecomeActiveNotification)) { _ in
                handleAppDidBecomeActive()
            }
#elseif os(macOS)
            .onReceive(NotificationCenter.default.publisher(for: NSApplication.didBecomeActiveNotification)) { _ in
                handleAppDidBecomeActive()
            }
            .onReceive(NotificationCenter.default.publisher(for: NSApplication.willResignActiveNotification)) { _ in
                handleAppWillResignActive()
            }
            .onReceive(NotificationCenter.default.publisher(for: NSApplication.willTerminateNotification)) { _ in
                handleAppWillResignActive()
                // Flush after this window has enqueued its final session state;
                // the app delegate's termination observer may run before ours.
                EditorPreferenceWriter.shared.flushBeforeTermination()
            }
#endif
    }

    private var lifecycleConfiguredRootView: some View {
        rootViewWithPlatformLifecycleObservers
            .onAppear {
#if !os(macOS)
                startSharedImportNotificationObserverIfNeeded()
                consumePendingSharedImportsIfNeeded()
#endif
            }
            .onDisappear {
                sharedImportNotificationObserver?.stop()
                sharedImportNotificationObserver = nil
            }
            .onOpenURL { url in
                if ShareImportHandoff.isShareImportURL(url) {
                    handleSharedImportURL(url)
                } else {
                    viewModel.openFileFromExternalRequest(url: url)
                }
            }
            .onChange(of: viewModel.hasReceivedExternalFileOpenRequest) { _, receivedRequest in
                if receivedRequest {
                    showWelcomeTour = false
                }
            }
#if os(iOS) || os(visionOS)
            .onReceive(NotificationCenter.default.publisher(for: UIApplication.willResignActiveNotification)) { _ in
                viewModel.setNetworkVolumePollingSuspended(true)
                persistSessionIfReady()
                persistUnsavedDraftSnapshotIfNeeded()
                EditorPreferenceWriter.shared.flushBeforeTermination()
            }
#endif
            .modifier(ModalPresentationModifier(contentView: self))
            .modifier(NeonPulseInboxNotificationModifier(viewModel: viewModel))
            .onAppear {
#if !os(macOS)
                handleStartupOnAppear()
#endif
            }
#if os(macOS)
            .task(id: ObjectIdentifier(viewModel)) {
                guard !Task.isCancelled else { return }
                MacDocumentWindowTabs.shared.registerSurfaceDeactivation(for: viewModel) {
                    cancelSecondaryContentTasks()
                    cancelMarkdownProjectPreviewRefresh(windowDisappeared: true)
                    sharedImportNotificationObserver?.stop()
                    sharedImportNotificationObserver = nil
                }
                handleSettingsAndEditorDefaultsOnAppear()
                handleStartupOnAppear()
                startSharedImportNotificationObserverIfNeeded()
                consumePendingSharedImportsIfNeeded()
            }
#endif
    }

    private func handleSettingsAndEditorDefaultsOnAppear() {
        let defaults = UserDefaults.standard
        if let saved = defaults.stringArray(forKey: quickSwitcherRecentsDefaultsKey) {
            quickSwitcherRecentItemIDs = saved
        }
        if UserDefaults.standard.object(forKey: "SettingsAutoIndent") == nil {
            autoIndentEnabled = true
        }
#if os(iOS) || os(visionOS)
        if defaults.object(forKey: "SettingsShowKeyboardAccessoryBarIOS") == nil {
            showKeyboardAccessoryBarIOS = true
        }
#endif
#if os(macOS)
        if defaults.object(forKey: "ShowBracketHelperBarMac") == nil {
            showBracketHelperBarMac = false
        }
#endif
        let completionResetMigrationKey = "SettingsMigrationCompletionResetV1"
        if !defaults.bool(forKey: completionResetMigrationKey) {
            defaults.set(false, forKey: "SettingsCompletionEnabled")
            defaults.set(true, forKey: completionResetMigrationKey)
            isAutoCompletionEnabled = false
        } else {
            isAutoCompletionEnabled = defaults.bool(forKey: "SettingsCompletionEnabled")
        }
        viewModel.isLineWrapEnabled = effectiveLineWrapEnabled
        syncAppleCompletionAvailability()
    }

    private func handleStartupOnAppear() {
        EditorPerformanceMonitor.shared.markFirstPaint()

        if !didRunInitialWindowLayoutSetup {
            // Start with sidebars collapsed only once; otherwise toggles can get reset on layout transitions.
            // On macOS the window attachment can apply the startup restore
            // before this task runs; collapsing then would discard it.
            if !didApplyStartupBehavior {
                viewModel.showSidebar = false
#if !os(macOS)
                // macOS document tabs share the project sidebar's visibility.
                showProjectStructureSidebar = false
#endif
            }
#if os(macOS)
            isToolbarCollapsed = startsWithToolbarCollapsed
#endif
#if os(iOS) || os(visionOS)
            if usesRegularIOSLayout && projectSidebarWidth < Double(minimumProjectSidebarWidth) {
                projectSidebarWidth = Double(minimumProjectSidebarWidth)
            }
#endif
            didRunInitialWindowLayoutSetup = true
        }

        applyStartupBehaviorIfNeeded()

        if !didApplyInitialEditorLayoutPreset,
           let initialEditorLayoutPresetRawValue,
           let initialPreset = EditorLayoutPreset(rawValue: initialEditorLayoutPresetRawValue) {
            didApplyInitialEditorLayoutPreset = true
            applyEditorLayoutPresetLocally(initialPreset, persistsSelection: false)
        }
        openAutomaticPreviewIfNeeded()

        if UserDefaults.standard.object(forKey: "BrainDumpModeEnabled") != nil {
            viewModel.isBrainDumpMode = UserDefaults.standard.bool(forKey: "BrainDumpModeEnabled")
        }

        applyWindowTranslucency(enableTranslucentWindow)
        if WelcomeTourPresentationPolicy.shouldPresentAutomatically(
            isEnabled: showWelcomeTourAutomatically,
            isNormalLaunch: startupBehavior == .standard && !viewModel.hasReceivedExternalFileOpenRequest,
            hasSeenTour: hasSeenWelcomeTourV1,
            seenRelease: welcomeTourSeenRelease,
            currentRelease: WelcomeTourView.releaseID
        ) {
            DispatchQueue.main.asyncAfter(deadline: .now() + 0.2) {
                guard canPresentStartupPrompt,
                      WelcomeTourPresentationPolicy.shouldPresentAutomatically(
                          isEnabled: showWelcomeTourAutomatically,
                          isNormalLaunch: startupBehavior == .standard && !viewModel.hasReceivedExternalFileOpenRequest,
                          hasSeenTour: hasSeenWelcomeTourV1,
                          seenRelease: welcomeTourSeenRelease,
                          currentRelease: WelcomeTourView.releaseID
                      ) else { return }
                showWelcomeTour = true
            }
        }
        if appLaunchCount >= 5 && !hasShownSupportPromptV1 {
            DispatchQueue.main.asyncAfter(deadline: .now() + 0.8) {
                guard canPresentStartupPrompt, !hasShownSupportPromptV1 else { return }
                hasShownSupportPromptV1 = true
                showSupportPromptSheet = true
            }
        }
    }

#if os(macOS)
    private func handleWindowDisappear(nativeWindowDidClose: Bool = false) {
        // A native tab becoming hidden is not a document/window close event.
        if !nativeWindowDidClose { return }
        notifyWindowClosedIfNeeded()
        completionDebounceTask?.cancel()
        completionTask?.cancel()
        lastCompletionTriggerSignature = ""
        pendingLargeFileModeReevaluation?.cancel()
        completionCache.removeAll(keepingCapacity: false)
        if let number = hostWindowNumber,
           let window = NSApp.window(withWindowNumber: number),
           let delegate = windowCloseConfirmationDelegate,
           window.delegate === delegate {
            window.delegate = delegate.forwardedDelegate
        }
        windowCloseConfirmationDelegate = nil
        if let number = hostWindowNumber {
            WindowViewModelRegistry.shared.unregister(windowNumber: number)
        }
    }
#endif

    func scheduleHighlightRefresh() {
        // Invalidate the editor bridge synchronously. Deferring this token update
        // allowed an AppStorage formatting change to race an updateUIView pass,
        // leaving the previous font emphasis visible until a later click.
        highlightRefreshToken &+= 1
    }

#if !os(macOS)
    private func shouldThrottleHeavyEditorFeatures(in nsText: NSString? = nil) -> Bool {
        if effectiveLargeFileModeEnabled { return true }
        let length = nsText?.length ?? currentDocumentUTF16Length
        return length >= EditorPerformanceThresholds.heavyFeatureUTF16Length
    }
#endif

    private struct ModalPresentationModifier: ViewModifier {
        let contentView: ContentView

#if os(iOS) || os(visionOS)
        private var findReplaceSheetMaxWidth: CGFloat? {
            contentView.usesCompactIOSLayout ? nil : 480
        }

        private var findReplaceSheetDetents: Set<PresentationDetent> {
            contentView.usesCompactIOSLayout ? [.large] : [.fraction(0.72), .large]
        }

        private var findInFilesSheetDetents: Set<PresentationDetent> {
            contentView.usesCompactIOSLayout ? [.large] : [.fraction(0.82), .large]
        }

        @ViewBuilder
        private var findReplaceSheetContent: some View {
            FindReplacePanel(
                findQuery: contentView.$findQuery,
                replaceQuery: contentView.$replaceQuery,
                useRegex: contentView.$findUsesRegex,
                caseSensitive: contentView.$findCaseSensitive,
                wholeWord: contentView.$findWholeWord,
                matchCount: contentView.$findMatchCount,
                selectedMatchIndex: contentView.findSession.selectedIndex,
                statusMessage: contentView.$findStatusMessage,
                scope: contentView.$findScope,
                onPreviewChanged: { contentView.refreshFindPreview() },
                onFindNext: {
                    contentView.findNext()
                    contentView.refreshFindMatchCount()
                },
                onJumpToMatch: { contentView.jumpToCurrentFindMatch() },
                onReplace: {
                    contentView.replaceSelection()
                    contentView.refreshFindPreview()
                },
                onReplaceAll: {
                    contentView.replaceAll()
                    contentView.refreshFindPreview()
                },
                onScopeChange: { newScope in
                    if newScope == .project {
                        contentView.showFindReplace = false
                        contentView.requestFindInFilesFromToolbar()
                    }
                },
                onClose: { contentView.showFindReplace = false }
            )
            .frame(width: findReplaceSheetMaxWidth)
            .presentationDetents(findReplaceSheetDetents)
            .presentationDragIndicator(.visible)
            .presentationContentInteraction(.resizes)
        }

        @ViewBuilder
        private var findInFilesSheetContent: some View {
            FindInFilesPanel(
                query: contentView.$findInFilesQuery,
                options: contentView.$findInFilesOptions,
                replaceQuery: contentView.$findInFilesReplaceQuery,
                selectedMatchIDs: contentView.$findInFilesSelectedMatchIDs,
                results: contentView.findInFilesResults,
                statusMessage: contentView.findInFilesStatusMessage,
                sourceMessage: contentView.findInFilesSourceMessage,
                isApplyingReplace: contentView.isApplyingFindInFilesReplace,
                onSearch: { contentView.startFindInFiles() },
                onClear: { contentView.clearFindInFiles() },
                onToggleSelection: { contentView.toggleFindInFilesMatchSelection($0) },
                onSelectAll: { contentView.selectAllFindInFilesMatches() },
                onSelectNone: { contentView.clearFindInFilesSelection() },
                onApplyReplace: { contentView.applyProjectWideReplaceFromFindInFiles() },
                onCancelReplace: { contentView.cancelProjectWideReplaceFromFindInFiles() },
                onSelect: { contentView.selectFindInFilesMatch($0) },
                onClose: { contentView.showFindInFiles = false }
            )
            .presentationDetents(findInFilesSheetDetents)
            .presentationDragIndicator(.visible)
            .presentationContentInteraction(.scrolls)
        }
#endif

#if !os(macOS)
        private func applyingFindReplaceSheet(to view: AnyView) -> AnyView {
#if os(iOS) || os(visionOS)
            AnyView(view)
#else
            AnyView(view.sheet(isPresented: contentView.$showFindReplace) {
#if canImport(UIKit)
                findReplaceSheetContent
#else
                FindReplacePanel(
                    findQuery: contentView.$findQuery,
                    replaceQuery: contentView.$replaceQuery,
                    useRegex: contentView.$findUsesRegex,
                    caseSensitive: contentView.$findCaseSensitive,
                    wholeWord: contentView.$findWholeWord,
                    matchCount: contentView.$findMatchCount,
                    selectedMatchIndex: contentView.findSession.selectedIndex,
                    statusMessage: contentView.$findStatusMessage,
                    scope: contentView.$findScope,
                    onPreviewChanged: { contentView.refreshFindPreview() },
                    onFindNext: {
                        contentView.findNext()
                        contentView.refreshFindMatchCount()
                    },
                    onJumpToMatch: { contentView.jumpToCurrentFindMatch() },
                    onReplace: {
                        contentView.replaceSelection()
                        contentView.refreshFindPreview()
                    },
                    onReplaceAll: {
                        contentView.replaceAll()
                        contentView.refreshFindPreview()
                    },
                    onScopeChange: { _ in },
                    onClose: { contentView.showFindReplace = false }
                )
                .frame(width: 420)
#endif
            })
#endif
        }
#endif

#if canImport(UIKit)
        private func applyingSettingsSheet(to view: AnyView) -> AnyView {
            AnyView(view.sheet(isPresented: contentView.$showSettingsSheet) {
                ConfiguredSettingsView(
                    supportsTranslucency: false,
                    editorViewModel: contentView.viewModel,
                    supportPurchaseManager: contentView.supportPurchaseManager,
                    appUpdateManager: contentView.appUpdateManager
                )
#if os(iOS) || os(visionOS)
                #if os(visionOS)
                .frame(
                    minWidth: contentView.visionSettingsSheetSize.width,
                    idealWidth: contentView.visionSettingsSheetSize.width,
                    minHeight: contentView.visionSettingsSheetSize.height,
                    idealHeight: contentView.visionSettingsSheetSize.height
                )
                #endif
                .presentationDetents(contentView.settingsSheetDetents, selection: contentView.$settingsSheetDetent)
                .presentationDragIndicator(.visible)
                #if os(visionOS)
                .presentationContentInteraction(.resizes)
                #else
                .presentationContentInteraction(contentView.usesRegularIOSLayout ? .resizes : .scrolls)
                #endif
#endif
            })
        }

        private func applyingProjectFolderPickerSheet(to view: AnyView) -> AnyView {
            AnyView(view.sheet(isPresented: contentView.$showProjectFolderPicker) {
                ProjectFolderPicker(
                    onPick: { url in
                        contentView.setProjectFolder(url)
                        contentView.$showProjectFolderPicker.wrappedValue = false
                    },
                    onCancel: { contentView.$showProjectFolderPicker.wrappedValue = false }
                )
            })
        }
#endif

        private func applyingQuickSwitcherSheet(to view: AnyView) -> AnyView {
            AnyView(view.sheet(isPresented: contentView.$showQuickSwitcher) {
                QuickFileSwitcherPanel(
                    query: contentView.$quickSwitcherQuery,
                    items: contentView.quickSwitcherItems,
                    statusMessage: contentView.quickSwitcherStatusMessage,
                    onSelect: { contentView.selectQuickSwitcherItem($0) },
                    onTogglePin: { contentView.toggleQuickSwitcherPin($0) }
                )
            })
        }

        private func applyingGoToLineSheet(to view: AnyView) -> AnyView {
            AnyView(view.sheet(isPresented: contentView.$showGoToLine) {
                GoToLinePanel(
                    lineInput: contentView.$goToLineInput,
                    currentLineCount: contentView.currentDocumentLineCount,
                    onGoToLine: { contentView.submitGoToLine($0.line, column: $0.column) },
                    onClose: { contentView.showGoToLine = false }
                )
            })
        }

        private func applyingGoToSymbolSheet(to view: AnyView) -> AnyView {
            AnyView(view.sheet(isPresented: contentView.$showGoToSymbol) {
                GoToSymbolPanel(
                    query: contentView.$goToSymbolQuery,
                    items: contentView.filteredDocumentSymbols,
                    onSelect: { contentView.selectDocumentSymbol($0) },
                    onClose: { contentView.showGoToSymbol = false }
                )
            })
        }

        private func applyingCodeSnapshotSheet(to view: AnyView) -> AnyView {
            AnyView(view.sheet(item: contentView.$codeSnapshotPayload) { payload in
                CodeSnapshotComposerView(payload: payload)
            })
        }

        private func applyingFindInFilesSheet(to view: AnyView) -> AnyView {
#if os(macOS)
            AnyView(view.onChange(of: contentView.showFindInFiles) { _, isPresented in
                guard isPresented else { return }
                contentView.showProjectStructureSidebar = true
                contentView.projectSidebarFindInFilesRequestToken &+= 1
                contentView.showFindInFiles = false
            })
#elseif os(iOS) || os(visionOS)
            AnyView(view.onChange(of: contentView.showFindInFiles) { _, isPresented in
                guard isPresented else { return }
                if contentView.usesCompactIOSLayout {
                    contentView.showCompactProjectSidebarSheet = true
                } else {
                    contentView.showProjectStructureSidebar = true
                }
                contentView.projectSidebarFindInFilesRequestToken &+= 1
                contentView.showFindInFiles = false
            })
#else
            AnyView(view.sheet(isPresented: contentView.$showFindInFiles) {
                findInFilesSheetContent
            })
#endif
        }

        private func applyingCompareSheets(to view: AnyView) -> AnyView {
            AnyView(
                view
                .sheet(isPresented: contentView.$showCompareTabsPicker) {
                    CompareTabsPickerView(
                        tabs: contentView.comparableOpenTabs,
                        backgroundStyle: contentView.compareSheetBackgroundStyle,
                        onSelect: { tabID in
                            contentView.compareSelectedTab(with: tabID)
                        },
                        onCancel: {
                            contentView.showCompareTabsPicker = false
                        }
                    )
#if os(macOS)
                    .presentationBackground(contentView.compareSheetBackgroundStyle)
#endif
                    .presentationCornerRadius(28)
                }
                .sheet(isPresented: contentView.$showSplitTabPicker) {
                    CompareTabsPickerView(
                        tabs: contentView.comparableOpenTabs,
                        backgroundStyle: contentView.compareSheetBackgroundStyle,
                        onSelect: { tabID in
                            contentView.openSplitEditor(with: tabID)
                        },
                        onCancel: {
                            contentView.showSplitTabPicker = false
                        },
                        opensSideBySide: true
                    )
#if os(macOS)
                    .presentationBackground(contentView.compareSheetBackgroundStyle)
#endif
                    .presentationCornerRadius(28)
                }
                .sheet(isPresented: contentView.$showFolderCompare) {
                    FolderCompareView(
                        onOpenFile: { contentView.openProjectFile(url: $0) },
                        onShowDiff: { presentation in
                            contentView.editorDiffPresentation = presentation
                        }
                    )
                }
            )
        }

        private func applyingLanguageSheets(to view: AnyView) -> AnyView {
            AnyView(
                view
                .sheet(isPresented: contentView.$showLanguageSetupPrompt) {
                    contentView.languageSetupSheet
                }
                .sheet(isPresented: contentView.$showLanguageSearchSheet) {
                    contentView.languageSearchSheet
                }
            )
        }

#if os(iOS) || os(visionOS)
        private func applyingCompactIOSSheets(to view: AnyView) -> AnyView {
            AnyView(
                view
                .sheet(isPresented: contentView.$showCompactSidebarSheet) {
                    NavigationStack {
                        SidebarView(
                            content: contentView.sidebarTOCContent,
                            language: contentView.currentLanguage,
                            contentUTF16Length: contentView.currentDocumentUTF16Length,
                            documentID: contentView.viewModel.selectedTabID,
                            translucentBackgroundEnabled: contentView.effectiveMobileTranslucencyEnabled,
                            onItemSelected: {
                                contentView.showCompactSidebarSheet = false
                            },
                            onJumpToLine: { line in
#if os(iOS)
                                contentView.moveEditorFromMinimap(
                                    to: line,
                                    tabID: contentView.viewModel.selectedTabID,
                                    focusEditor: false
                                )
#else
                                contentView.moveEditorFromMinimap(to: line, tabID: contentView.viewModel.selectedTabID)
#endif
                            }
                        )
                            .navigationTitle(Text(NSLocalizedString("Sidebar", comment: "")))
                            .navigationBarTitleDisplayMode(.inline)
                            .toolbarBackground(.hidden, for: .navigationBar)
                            .toolbar {
                                ToolbarItem(placement: .topBarTrailing) {
                                    Button(NSLocalizedString("Done", comment: "")) {
                                        contentView.$showCompactSidebarSheet.wrappedValue = false
                                    }
                                }
                        }
                    }
                    .presentationDetents([.medium, .large])
                    .presentationBackground(
                        contentView.enableTranslucentWindow
                            ? AnyShapeStyle(.ultraThinMaterial)
                            : AnyShapeStyle(contentView.iOSNonTranslucentSurfaceColor)
                    )
                }
                .sheet(isPresented: contentView.$showCompactProjectSidebarSheet, onDismiss: {
                    contentView.projectSidebarFindInFilesRequestToken = 0
                }) {
                    NavigationStack {
                        VStack(spacing: 0) {
                            Group {
                            if contentView.utilitySidebarMode == .assistant {
                                contentView.aiChatSidebarPanelContent
                            } else {
                                ProjectStructureSidebarView(
                                    rootFolderURL: contentView.projectRootFolderURL,
                                    nodes: contentView.projectTreeNodes,
                                    selectedFileURL: contentView.viewModel.selectedTab?.fileURL,
                                    showSupportedFilesOnly: contentView.showSupportedProjectFilesOnly,
                                    showHiddenFiles: contentView.showHiddenProjectFiles,
                                    ignoredFolderNamesRaw: contentView.$projectIgnoredFolderNamesRaw,
                                    translucentBackgroundEnabled: contentView.effectiveMobileTranslucencyEnabled,
                                    boundaryEdge: nil,
                                    onOpenFile: { contentView.openFileFromCompactProjectSidebar() },
                                    onOpenFolder: { contentView.openProjectFolderFromCompactProjectSidebar() },
                                    onCloseProjectFolder: { contentView.closeProjectFolder() },
                                    onCloseProjectFolderAndTabs: { contentView.requestCloseProjectFolderAndTabs() },
                                    onOpenProjectFolder: { contentView.setProjectFolder($0) },
                                    onToggleSupportedFilesOnly: { contentView.showSupportedProjectFilesOnly = $0 },
                                    onToggleHiddenFiles: { contentView.showHiddenProjectFiles = $0 },
                                    onOpenProjectFile: { url in
                                        contentView.showCompactProjectSidebarSheet = false
                                        DispatchQueue.main.asyncAfter(deadline: .now() + 0.18) {
                                            contentView.openProjectFile(url: url)
                                        }
                                    },
                                    onRefreshTree: { contentView.refreshProjectBrowserState(showsStatusFeedback: true) },
                                    onRevealInFinder: { contentView.revealProjectItemInFileBrowser($0) },
                                    onCopyPath: { contentView.copyProjectItemPath($0) },
                                    onCreateProjectFile: { contentView.startProjectItemCreationFromCompactProjectSidebar(kind: .file, in: $0) },
                                    onCreateProjectFolder: { contentView.startProjectItemCreationFromCompactProjectSidebar(kind: .folder, in: $0) },
                                    onCreatePythonProject: { contentView.startPythonProjectTemplate() },
                                    onRenameProjectItem: { contentView.startProjectItemRename($0) },
                                    onDuplicateProjectItem: { contentView.duplicateProjectItem($0) },
                                    onDeleteProjectItem: { contentView.requestDeleteProjectItem($0) },
                                    findInFilesQuery: contentView.$findInFilesQuery,
                                    findInFilesOptions: contentView.$findInFilesOptions,
                                    findInFilesReplaceQuery: contentView.$findInFilesReplaceQuery,
                                    findInFilesSelectedMatchIDs: contentView.$findInFilesSelectedMatchIDs,
                                    findInFilesResults: contentView.findInFilesResults,
                                    findInFilesStatusMessage: contentView.findInFilesStatusMessage,
                                    findInFilesSourceMessage: contentView.findInFilesSourceMessage,
                                    isApplyingFindInFilesReplace: contentView.isApplyingFindInFilesReplace,
                                    onFindInFilesSearch: { contentView.startFindInFiles() },
                                    onFindInFilesClear: { contentView.clearFindInFiles() },
                                    onToggleFindInFilesSelection: { contentView.toggleFindInFilesMatchSelection($0) },
                                    onSelectAllFindInFilesMatches: { contentView.selectAllFindInFilesMatches() },
                                    onSelectNoFindInFilesMatches: { contentView.clearFindInFilesSelection() },
                                    onApplyFindInFilesReplace: { contentView.applyProjectWideReplaceFromFindInFiles() },
                                    onCancelFindInFilesReplace: { contentView.cancelProjectWideReplaceFromFindInFiles() },
                                    onSelectFindInFilesMatch: { match in
                                        contentView.showCompactProjectSidebarSheet = false
                                        DispatchQueue.main.asyncAfter(deadline: .now() + 0.25) {
                                            contentView.selectFindInFilesMatch(match)
                                        }
                                    },
                                    keepsFindInFilesOpenOnSelect: false,
                                    activateFindInFilesToken: contentView.projectSidebarFindInFilesRequestToken,
                                    activateTerminalToken: contentView.projectSidebarTerminalRequestToken,
                                    compareDiffPresentation: contentView.sidebarCompareDiffPresentation,
                                    onCloseCompareDiff: { contentView.sidebarCompareDiffPresentation = nil },
                                    revealURL: contentView.projectTreeRevealURL,
                                    gitFileStatusMap: contentView.gitViewModel.fileStatusMap,
                                    embeddedHeader: AnyView(contentView.utilitySidebarHeader(integratedIntoProjectCard: true)),
                                    onLoadDirectory: { directory, completion in
                                         contentView.refreshProjectTreeSubtree(at: directory, completion: completion)
                                     }
                                )
                            }
                            }
                        }
                        .navigationTitle(Text(contentView.utilitySidebarMode == .assistant ? "AI Assistant" : NSLocalizedString("Project Structure", comment: "")))
                        .navigationBarTitleDisplayMode(.inline)
                        .toolbarBackground(.hidden, for: .navigationBar)
                        .toolbar {
                            ToolbarItem(placement: .topBarTrailing) {
                                Button(NSLocalizedString("Done", comment: "")) {
                                    contentView.$showCompactProjectSidebarSheet.wrappedValue = false
                                }
                            }
                        }
                    }
                    .presentationDetents([.large])
                    .presentationBackground(
                        contentView.enableTranslucentWindow
                            ? AnyShapeStyle(.ultraThinMaterial)
                            : AnyShapeStyle(contentView.iOSNonTranslucentSurfaceColor)
                    )
                }
                .sheet(isPresented: contentView.previewSheetPresentationBinding) {
                    NavigationStack {
                        Group {
                            if contentView.isJSONPreviewDocument {
                                contentView.jsonPreviewPane
                            } else if contentView.isYAMLPreviewDocument {
                                contentView.yamlPreviewPane
                            } else if contentView.isSVGDocument || contentView.isHTMLPreviewDocument {
                                contentView.webPreviewPane
                            } else if contentView.isPNGPreviewDocument {
                                contentView.imagePreviewPane
                            } else if contentView.isPDFPreviewDocument {
                                contentView.pdfPreviewPane
                            } else {
                                contentView.markdownPreviewPane
                            }
                        }
                            .navigationTitle(Text(contentView.previewDocumentTitle))
                            .navigationBarTitleDisplayMode(.inline)
                            .toolbar {
#if os(iOS) || os(visionOS)
                                if contentView.usesCompactIOSLayout && contentView.isMarkdownPreviewDocument {
                                    ToolbarItem(placement: .topBarLeading) {
                                        contentView.markdownPreviewPhoneSettingsMenu
                                    }
                                }
#endif
                                ToolbarItem(placement: .topBarTrailing) {
                                    Button(NSLocalizedString("Done", comment: "")) {
                                        contentView.closeCurrentPreview()
                                    }
                                }
                            }
                    }
                    .presentationDetents([.fraction(0.35), .medium, .large], selection: contentView.$markdownPreviewSheetDetent)
                    .presentationDragIndicator(.visible)
                    .presentationContentInteraction(.scrolls)
                }
            )
        }
#endif

        func body(content: Content) -> some View {
            let baseContent = AnyView(content)
#if !os(macOS)
            let withFindReplace = applyingFindReplaceSheet(to: baseContent)
#else
            let withFindReplace = baseContent
#endif
#if canImport(UIKit)
            let withSettings = applyingSettingsSheet(to: withFindReplace)
#else
            let withSettings = withFindReplace
#endif
#if os(iOS) || os(visionOS)
            let withCompactSheets = applyingCompactIOSSheets(to: withSettings)
#else
            let withCompactSheets = withSettings
#endif
#if canImport(UIKit)
            let withProjectPicker = applyingProjectFolderPickerSheet(to: withCompactSheets)
#else
            let withProjectPicker = AnyView(withCompactSheets)
#endif
            let withQuickSwitcher = applyingQuickSwitcherSheet(to: withProjectPicker)
            let withGoToLine = applyingGoToLineSheet(to: withQuickSwitcher)
            let withGoToSymbol = applyingGoToSymbolSheet(to: withGoToLine)
            let withCodeSnapshot = applyingCodeSnapshotSheet(to: withGoToSymbol)
            let withFindInFiles = applyingFindInFilesSheet(to: withCodeSnapshot)
            let withCompare = applyingCompareSheets(to: withFindInFiles)
            let withLanguage = applyingLanguageSheets(to: withCompare)
            let modalRoot = withLanguage
            modalRoot
#if os(macOS)
                .background(
                    WelcomeTourWindowPresenter(
                        isPresented: contentView.$showWelcomeTour,
                        makeContent: {
                            WelcomeTourView(showsThemeChooser: !contentView.hasSeenWelcomeTourV1) {
                                contentView.$hasSeenWelcomeTourV1.wrappedValue = true
                                contentView.$welcomeTourSeenRelease.wrappedValue = WelcomeTourView.releaseID
                                contentView.$showWelcomeTour.wrappedValue = false
                            }
                        }
                    )
                    .frame(width: 0, height: 0)
                )
#else
                .sheet(isPresented: contentView.$showWelcomeTour) {
                    WelcomeTourView(showsThemeChooser: !contentView.hasSeenWelcomeTourV1) {
                        contentView.$hasSeenWelcomeTourV1.wrappedValue = true
                        contentView.$welcomeTourSeenRelease.wrappedValue = WelcomeTourView.releaseID
                        contentView.$showWelcomeTour.wrappedValue = false
                    }
                }
#endif
                .sheet(isPresented: contentView.$showEditorHelp,
                       onDismiss: { contentView.$editorHelpFocusSectionKey.wrappedValue = nil }) {
                    EditorHelpView(focusSectionKey: contentView.editorHelpFocusSectionKey) {
                        contentView.$showEditorHelp.wrappedValue = false
                    }
                }
                .sheet(isPresented: contentView.$showInAppChangelog) {
                    InAppChangelogView {
                        contentView.$showInAppChangelog.wrappedValue = false
                    }
                }
#if os(macOS)
                .background(
                    DetachedPreviewWindowPresenter(
                        isPresented: contentView.$showDetachedPreviewWindow,
                        title: contentView.previewDocumentTitle,
                        metadata: contentView.previewFileSizeText(for: contentView.viewModel.selectedTab?.fileURL),
                        html: contentView.detachedPreviewHTML,
                        baseURL: contentView.detachedPreviewBaseURL
                    )
                    .frame(width: 0, height: 0)
                )
#endif
                .sheet(isPresented: contentView.$showSupportPromptSheet) {
                    SupportPromptSheetView {
                        contentView.$showSupportPromptSheet.wrappedValue = false
                    }
                    .environmentObject(contentView.supportPurchaseManager)
                }
                .sheet(isPresented: contentView.$showUpdateDialog) {
                    AppUpdaterDialog(isPresented: contentView.$showUpdateDialog)
                        .environmentObject(contentView.appUpdateManager)
                }
                .confirmationDialog("Save changes before closing?", isPresented: contentView.$showUnsavedCloseDialog, titleVisibility: .visible) {
                    Button("Save") { contentView.saveAndClosePendingTab() }
                    Button("Don't Save", role: .destructive) { contentView.discardAndClosePendingTab() }
                    Button("Cancel", role: .cancel) {
                        contentView.$pendingCloseTabID.wrappedValue = nil
                    }
                } message: {
                    if let pendingCloseTabID = contentView.pendingCloseTabID,
                       let tab = contentView.viewModel.tabs.first(where: { $0.id == pendingCloseTabID }) {
                        Text("\"\(tab.name)\" has unsaved changes.")
                    } else {
                        Text("This file has unsaved changes.")
                    }
                }
                .confirmationDialog("Are you sure you want to close all tabs?", isPresented: contentView.$showCloseAllTabsDialog, titleVisibility: .visible) {
                    Button("Close All Tabs", role: .destructive) {
                        contentView.closeAllTabsFromToolbar()
                    }
                    Button("Cancel", role: .cancel) { }
                }
                .confirmationDialog(
                    "Close Folder and Project Tabs?",
                    isPresented: contentView.$showCloseProjectFolderAndTabsDialog,
                    titleVisibility: .visible
                ) {
                    Button("Save and Close", role: .destructive) {
                        contentView.closeProjectFolderAndTabsAfterSaving()
                    }
                    Button("Cancel", role: .cancel) { }
                } message: {
                    if let folderURL = contentView.projectRootFolderURL {
                        Text("Save unsaved files, close open files from \"\(folderURL.lastPathComponent)\", and remove this project folder from the sidebar.")
                    } else {
                        Text("Save unsaved project files and close the project folder.")
                    }
                }
                .externalFileConflictPrompt(
                    contentView.viewModel.pendingEncodingReopen == nil
                        ? "File changed on disk"
                        : "Save changes before reopening?",
                    isPresented: contentView.$showExternalConflictDialog
                ) {
                    if let conflict = contentView.viewModel.pendingExternalFileConflict {
                        Button(
                            contentView.viewModel.pendingEncodingReopen == nil
                                ? "Reload from Disk"
                                : "Reopen Without Saving",
                            role: .destructive
                        ) {
                            contentView.viewModel.resolveExternalConflictByReloadingDisk(tabID: conflict.tabID)
                        }
                        Button("Keep Local and Save") {
                            contentView.viewModel.resolveExternalConflictByKeepingLocal(tabID: conflict.tabID)
                        }
                        Button("Compare") {
                            Task {
                                if let snapshot = await contentView.viewModel.externalConflictComparisonSnapshot(tabID: conflict.tabID) {
                                    let diff = await Task.detached(priority: .userInitiated) {
                                        DocumentDiffBuilder.build(
                                            leftContent: snapshot.localContent,
                                            rightContent: snapshot.diskContent
                                        )
                                    }.value
                                    await MainActor.run {
                                        contentView.externalConflictCompareSnapshot = snapshot
                                        contentView.externalConflictDiff = diff
                                        contentView.showExternalConflictCompareSheet = true
                                    }
                                } else {
                                    contentView.viewModel.fileEncodingErrorMessage = "Comparison is unavailable for large file-backed documents. Use reload or keep the local version."
                                }
                            }
                        }
                    }
                    Button("Cancel", role: .cancel) {
                        contentView.viewModel.dismissExternalFileConflict()
                    }
                } message: {
                    if let conflict = contentView.viewModel.pendingExternalFileConflict {
                        if contentView.viewModel.pendingEncodingReopen != nil {
                            Text("\"\(conflict.fileURL.lastPathComponent)\" has unsaved edits. Save them, compare with disk, or reopen and discard them.")
                        } else if let modified = conflict.diskModifiedAt {
                            let fileName = conflict.fileURL.lastPathComponent
                            let formattedDate = modified.formatted(date: .abbreviated, time: .shortened)
                            Text("\"\(fileName)\" changed on disk at \(formattedDate).")
                        } else {
                            Text("\"\(conflict.fileURL.lastPathComponent)\" changed on disk.")
                        }
                    } else {
                        Text("The file changed on disk while you had unsaved edits.")
                    }
                }
                .confirmationDialog(
                    contentView.viewModel.pendingRemoteSaveIssue?.isConflict == true
                        ? "Remote file changed"
                        : (contentView.viewModel.pendingRemoteSaveIssue?.requiresReconnect == true
                            ? "Remote session unavailable"
                            : "Remote save failed"),
                    isPresented: contentView.$showRemoteSaveIssueDialog,
                    titleVisibility: .visible
                ) {
                    if let issue = contentView.viewModel.pendingRemoteSaveIssue {
                        if issue.isConflict {
                            Button("Compare") {
                                Task {
                                    if let snapshot = await contentView.viewModel.remoteConflictComparisonSnapshot(tabID: issue.tabID) {
                                        let diff = await Task.detached(priority: .userInitiated) {
                                            DocumentDiffBuilder.build(
                                                leftContent: snapshot.localContent,
                                                rightContent: snapshot.remoteContent
                                            )
                                        }.value
                                        await MainActor.run {
                                            contentView.remoteConflictCompareSnapshot = snapshot
                                            contentView.remoteConflictDiff = diff
                                            contentView.showRemoteConflictCompareSheet = true
                                        }
                                    }
                                }
                            }
                            Button("Reload from Remote", role: .destructive) {
                                contentView.viewModel.reloadRemoteDocumentAfterConflict(tabID: issue.tabID)
                            }
                        } else if issue.requiresReconnect {
                            Button("Detach Broker", role: .destructive) {
                                contentView.viewModel.detachRemoteBrokerAfterSaveIssue()
                            }
                        } else {
                            Button("Try Save Again") {
                                contentView.viewModel.retryRemoteSave(tabID: issue.tabID)
                            }
                        }
                    }
                    Button("Dismiss", role: .cancel) {
                        contentView.viewModel.dismissRemoteSaveIssue()
                    }
                } message: {
                    if let issue = contentView.viewModel.pendingRemoteSaveIssue {
                        Text(contentView.remoteSaveIssueMessage(for: issue))
                    } else {
                        Text("The remote document could not be saved.")
                    }
                }
                .sheet(isPresented: contentView.$showExternalConflictCompareSheet, onDismiss: {
                    contentView.clearExternalConflictComparison()
                }) {
                    if let snapshot = contentView.externalConflictCompareSnapshot,
                       let diff = contentView.externalConflictDiff {
                        DiffComparisonView(
                            title: "External Change",
                            leftTitle: "Local: \(snapshot.fileName)",
                            rightTitle: "Disk: \(snapshot.fileName)",
                            diff: diff,
                            onClose: {
                                contentView.showExternalConflictCompareSheet = false
                            }
                        ) {
                            HStack {
                                Button("Use Disk", role: .destructive) {
                                    if let conflict = contentView.viewModel.pendingExternalFileConflict {
                                        contentView.viewModel.resolveExternalConflictByReloadingDisk(tabID: conflict.tabID)
                                    }
                                    contentView.showExternalConflictCompareSheet = false
                                }
                                Spacer()
                                Button("Keep Local and Save") {
                                    if let conflict = contentView.viewModel.pendingExternalFileConflict {
                                        contentView.viewModel.resolveExternalConflictByKeepingLocal(tabID: conflict.tabID)
                                    }
                                    contentView.showExternalConflictCompareSheet = false
                                }
                            }
                        }
                    }
                }
                .sheet(isPresented: contentView.$showRemoteConflictCompareSheet, onDismiss: {
                    contentView.clearRemoteConflictComparison()
                }) {
                    if let snapshot = contentView.remoteConflictCompareSnapshot,
                       let diff = contentView.remoteConflictDiff {
                        DiffComparisonView(
                            title: "Remote Conflict",
                            leftTitle: "Local: \(snapshot.fileName)",
                            rightTitle: "Remote: \(snapshot.fileName)",
                            diff: diff,
                            onClose: {
                                contentView.showRemoteConflictCompareSheet = false
                            }
                        ) {
                            HStack {
                                Button("Reload from Remote", role: .destructive) {
                                    contentView.viewModel.reloadRemoteDocumentAfterConflict(tabID: snapshot.tabID)
                                    contentView.showRemoteConflictCompareSheet = false
                                }
                                Spacer()
                            }
                        }
                    }
                }
                .confirmationDialog("Clear editor content?", isPresented: contentView.$showClearEditorConfirmDialog, titleVisibility: .visible) {
                    Button("Clear", role: .destructive) { contentView.clearEditorContent() }
                    Button("Cancel", role: .cancel) {}
                } message: {
                    Text(contentView.clearEditorPreviewDescription)
                }
                .confirmationDialog(
                    "Replace all matches?",
                    isPresented: Binding<Bool>(
                        get: { contentView.pendingReplaceAllPreview != nil },
                        set: { isPresented in
                            if !isPresented { contentView.pendingReplaceAllPreview = nil }
                        }
                    ),
                    titleVisibility: .visible
                ) {
                    if let preview = contentView.pendingReplaceAllPreview {
                        Button("Replace \(preview.matchCount) Matches", role: .destructive) {
                            contentView.applyReplaceAll(preview)
                            contentView.pendingReplaceAllPreview = nil
                        }
                    }
                    Button("Cancel", role: .cancel) {}
                } message: {
                    if let preview = contentView.pendingReplaceAllPreview {
                        Text(contentView.replaceAllConfirmationMessage(for: preview))
                    } else {
                        Text("No pending Replace All operation.")
                    }
                }
                .confirmationDialog(
                    "Apply AI replacement?",
                    isPresented: Binding<Bool>(
                        get: { contentView.pendingAIChatReplacement != nil },
                        set: { isPresented in
                            if !isPresented { contentView.pendingAIChatReplacement = nil }
                        }
                    ),
                    titleVisibility: .visible
                ) {
                    if let preview = contentView.pendingAIChatReplacement {
                        Button("Apply Replacement", role: .destructive) {
                            contentView.applyAIChatReplacement(preview)
                            contentView.pendingAIChatReplacement = nil
                        }
                    }
                    Button("Cancel", role: .cancel) {}
                } message: {
                    if let preview = contentView.pendingAIChatReplacement {
                        Text(contentView.aiReplacementConfirmationMessage(for: preview))
                    } else {
                        Text("No pending AI replacement.")
                    }
                }
                .confirmationDialog(
                    "Run agent verification?",
                    isPresented: Binding<Bool>(
                        get: { contentView.pendingEditorAgentVerificationPlan != nil },
                        set: { isPresented in
                            if !isPresented { contentView.pendingEditorAgentVerificationPlan = nil }
                        }
                    ),
                    titleVisibility: .visible
                ) {
                    if let plan = contentView.pendingEditorAgentVerificationPlan {
                        Button("Run \(plan.action.title)") {
                            contentView.runEditorAgentVerification(plan)
                            contentView.pendingEditorAgentVerificationPlan = nil
                        }
                    }
                    Button("Cancel", role: .cancel) {}
                } message: {
                    if let plan = contentView.pendingEditorAgentVerificationPlan {
                        Text("Run this command against files saved on disk:\n\(plan.displayCommand)\n\nWorking directory:\n\(plan.workingDirectoryURL.path)\n\nProject builds, tests, and scripts can modify files and access the network. Only run projects you trust. Stop terminates the launched process; independently detached subprocesses may continue.")
                    } else {
                        Text("No pending agent verification.")
                    }
                }
                .sheet(
                    isPresented: Binding<Bool>(
                        get: { contentView.editorAgentVerificationResult != nil },
                        set: { isPresented in
                            if !isPresented { contentView.editorAgentVerificationResult = nil }
                        }
                    )
                ) {
                    contentView.editorAgentVerificationResultSheet
                }
                .confirmationDialog(
                    "Replace selected project matches?",
                    isPresented: Binding<Bool>(
                        get: { contentView.pendingFindInFilesReplacement != nil },
                        set: { isPresented in
                            if !isPresented { contentView.pendingFindInFilesReplacement = nil }
                        }
                    ),
                    titleVisibility: .visible
                ) {
                    if let preview = contentView.pendingFindInFilesReplacement {
                        Button("Replace Matches", role: .destructive) {
                            contentView.applyProjectWideReplace(preview)
                            contentView.pendingFindInFilesReplacement = nil
                        }
                    }
                    Button("Cancel", role: .cancel) {}
                } message: {
                    if let preview = contentView.pendingFindInFilesReplacement {
                        Text(contentView.projectReplacementConfirmationMessage(for: preview))
                    } else {
                        Text("No pending project replacement.")
                    }
                }
                .alert("Can’t Open File", isPresented: contentView.$showUnsupportedFileAlert) {
                    Button("OK", role: .cancel) { }
                } message: {
                    Text(String(
                        format: NSLocalizedString(
                            "The file \"%@\" is not supported and can’t be opened.",
                            comment: "Unsupported file alert message"
                        ),
                        contentView.unsupportedFileName
                    ))
                }
                .alert(contentView.projectItemCreationKind.title, isPresented: contentView.$showProjectItemCreationPrompt) {
                    TextField(
                        contentView.projectItemCreationKind.namePlaceholder,
                        text: contentView.$projectItemCreationNameDraft
                    )
                    Button("Create") { contentView.confirmProjectItemCreation() }
                    Button("Cancel", role: .cancel) { contentView.cancelProjectItemCreation() }
                } message: {
                    Text(NSLocalizedString("Choose a name for the new item.", comment: "Project item creation prompt message"))
                }
#if os(macOS) && !APP_STORE_BUILD
                .sheet(isPresented: contentView.$showPythonProjectTemplateSheet) {
                    PythonProjectTemplateSheet(
                        initialDestinationURL: contentView.pythonProjectTemplateDestinationURL,
                        allowsDestinationSelection: true,
                        onCreate: { parentURL, projectName in
                            contentView.createPythonProject(at: parentURL, named: projectName)
                        },
                        onCancel: { contentView.showPythonProjectTemplateSheet = false }
                    )
                }
#endif
                .alert(NSLocalizedString("Rename Item", comment: "Project item rename alert title"), isPresented: contentView.$showProjectItemRenamePrompt) {
                    TextField(
                        NSLocalizedString("Name", comment: "Project item rename name field placeholder"),
                        text: contentView.$projectItemRenameNameDraft
                    )
                    Button("Rename") { contentView.confirmProjectItemRename() }
                    Button("Cancel", role: .cancel) { contentView.cancelProjectItemRename() }
                } message: {
                    Text(NSLocalizedString("Enter a new name.", comment: "Project item rename prompt message"))
                }
                .confirmationDialog(
                    NSLocalizedString("Delete Item?", comment: "Project item delete confirmation title"),
                    isPresented: contentView.$showProjectItemDeleteConfirmation,
                    titleVisibility: .visible
                ) {
                    Button("Delete", role: .destructive) { contentView.confirmDeleteProjectItem() }
                    Button("Cancel", role: .cancel) { contentView.cancelDeleteProjectItem() }
                } message: {
                    if !contentView.projectItemDeleteTargetName.isEmpty {
                        Text(
                            String(
                                format: NSLocalizedString(
                                    "This will permanently delete \"%@\".",
                                    comment: "Project item delete confirmation message"
                                ),
                                contentView.projectItemDeleteTargetName
                            )
                        )
                    }
                }
                .alert(NSLocalizedString("Can’t Complete Action", comment: "Project item operation error alert title"), isPresented: contentView.$showProjectItemOperationErrorAlert) {
                    Button("OK", role: .cancel) { }
                } message: {
                    Text(contentView.projectItemOperationErrorMessage)
                }
#if canImport(UIKit)
                .fileImporter(
                    isPresented: contentView.$showIOSFileImporter,
                    allowedContentTypes: [.item],
                    allowsMultipleSelection: true
                ) { result in
                    contentView.handleIOSImportResult(result)
                }
                .fileExporter(
                    isPresented: contentView.$showIOSFileExporter,
                    document: contentView.iosExportDocument,
                    contentType: contentView.iosExportContentType,
                    defaultFilename: contentView.iosExportFilename
                ) { result in
                    contentView.handleIOSExportResult(result)
                }
#endif
        }
    }

#if os(iOS)
    enum PhoneSidePane { case contents, project, projectPreviews }

    /// An iPhone in landscape has room for the editor and one side pane.
    /// With several open, the toolbar toggles scroll out of reach and the
    /// panes can't be closed or switched, so opening one closes the others.
    /// `nil` keeps the first open one, in the order contents, project, previews.
    func keepOnlyPhoneSidePane(_ keep: PhoneSidePane?) {
        guard UIDevice.current.userInterfaceIdiom == .phone, usesRegularIOSLayout else { return }
        let open: [PhoneSidePane] = [
            viewModel.showSidebar ? .contents : nil,
            showProjectStructureSidebar ? .project : nil,
            isMarkdownProjectPreviewPresented ? .projectPreviews : nil
        ].compactMap { $0 }
        guard open.count > 1, let kept = keep ?? open.first else { return }
        var transaction = Transaction()
        transaction.animation = nil
        withTransaction(transaction) {
            if kept != .contents, viewModel.showSidebar { viewModel.showSidebar = false }
            if kept != .project, showProjectStructureSidebar { showProjectStructureSidebar = false }
            if kept != .projectPreviews, isMarkdownProjectPreviewPresented {
                hasManuallyHiddenMarkdownProjectPreview = true
                isMarkdownProjectPreviewPresented = false
            }
        }
    }
#endif

    var shouldUseSplitView: Bool {
#if os(macOS)
        return viewModel.showSidebar && !brainDumpLayoutEnabled && !focusModeEnabled
#else
        return viewModel.showSidebar && !brainDumpLayoutEnabled && !focusModeEnabled && usesRegularIOSLayout
#endif
    }

    private var effectiveIndentWidth: Int {
        projectOverrideIndentWidth ?? indentWidth
    }

    private var effectiveLineWrapEnabled: Bool {
        projectOverrideLineWrapEnabled ?? settingsLineWrapEnabled
    }


    // Sidebar shows a lightweight table of contents (TOC) derived from the current document.
    @ViewBuilder
    var sidebarView: some View {
        if viewModel.showSidebar && !brainDumpLayoutEnabled && !focusModeEnabled {
            SidebarView(
                content: sidebarTOCContent,
                language: currentLanguage,
                contentUTF16Length: currentDocumentUTF16Length,
                documentID: viewModel.selectedTabID,
                translucentBackgroundEnabled: effectiveMobileTranslucencyEnabled,
                onItemSelected: {
#if os(iOS)
                    if usesCompactIOSLayout {
                        viewModel.showSidebar = false
                    }
#endif
                },
                onJumpToLine: { line in
                    moveEditorFromMinimap(
                        to: line,
                        tabID: viewModel.selectedTabID,
                        focusEditor: false
                    )
                }
            )
                .frame(minWidth: 200, idealWidth: 250, maxWidth: 600)
#if os(macOS)
                .background(Color.clear)
#else
                .background(editorSurfaceBackgroundStyle)
#endif
        } else {
            EmptyView()
        }
    }

    // Bindings that resolve to the active tab (if present) or fallback single-document state.
    var currentContentBinding: Binding<String> {
        if let selectedID = viewModel.selectedTabID,
           viewModel.selectedTab != nil {
            return Binding(
                get: {
                    EditorPerformanceMonitor.shared.markDocumentProjection(tabID: selectedID)
                    return viewModel.selectedTab?.document.string() ?? singleContent
                },
                set: { newValue in
                    guard viewModel.selectedTab?.isReadOnlyPreview != true else { return }
                    viewModel.updateTabContent(tabID: selectedID, content: newValue)
                }
            )
        } else {
            return $singleContent
        }
    }

    var currentLanguageBinding: Binding<String> {
        if let selectedID = viewModel.selectedTabID,
           viewModel.selectedTab != nil {
            return Binding(
                get: {
                    viewModel.selectedTab?.language ?? singleLanguage
                },
                set: { newValue in
                    viewModel.updateTabLanguage(tabID: selectedID, language: newValue)
                }
            )
        } else {
            return $singleLanguage
        }
    }

    var currentLanguagePickerBinding: Binding<String> {
        Binding(
            get: { currentLanguageBinding.wrappedValue },
            set: { newValue in
                if let tab = viewModel.selectedTab {
                    viewModel.updateTabLanguage(tabID: tab.id, language: newValue)
                } else {
                    singleLanguage = newValue
                }
            }
        )
    }

    var currentContent: String { currentContentBinding.wrappedValue }
    var currentLanguage: String { currentLanguageBinding.wrappedValue }

    var currentDocumentIsEmpty: Bool {
        if let tab = viewModel.selectedTab {
            return tab.document.utf16Length == 0
        }
        return singleContent.isEmpty
    }

    func currentDocumentPrefix(maxUTF16Length: Int) -> String {
        guard maxUTF16Length > 0 else { return "" }
        if let document = viewModel.selectedTab?.document {
            let length = min(document.utf16Length, maxUTF16Length)
            return (try? document.text(inUTF16Range: NSRange(location: 0, length: length))) ?? ""
        }
        return String(singleContent.prefix(maxUTF16Length))
    }

    var activeSplitSecondaryTabID: UUID? {
        guard let secondaryID = splitSecondaryTabID,
              secondaryID != viewModel.selectedTabID,
              tabForID(secondaryID) != nil else { return nil }
        return secondaryID
    }

    /// The model that owns `tabID`. On macOS each native tab's window owns one
    /// document, so the Side by Side pane edits a document of another window
    /// in the same tab group through that window's model.
    func editorOwner(for tabID: UUID?) -> EditorViewModel {
#if os(macOS)
        _ = nativeTabGroupRevision
        guard let tabID, !viewModel.tabs.contains(where: { $0.id == tabID }) else { return viewModel }
        return MacDocumentWindowTabs.shared.owner(ofDocument: tabID, inGroupOf: viewModel) ?? viewModel
#else
        return viewModel
#endif
    }

    func tabContentBinding(for tabID: UUID) -> Binding<String> {
        let owner = editorOwner(for: tabID)
        return Binding(
            get: {
                owner.tabs.first(where: { $0.id == tabID })?.document.string() ?? ""
            },
            set: { newValue in
                guard owner.tabs.first(where: { $0.id == tabID })?.isReadOnlyPreview != true else { return }
                owner.updateTabContent(tabID: tabID, content: newValue)
            }
        )
    }

    func tabForID(_ tabID: UUID?) -> TabData? {
        guard let tabID else { return nil }
        return editorOwner(for: tabID).tabs.first(where: { $0.id == tabID })
    }

    var currentDocumentUTF16Length: Int {
        if let tab = viewModel.selectedTab {
            return tab.document.utf16Length
        }
        return (singleContent as NSString).length
    }

    var effectiveLargeFileModeEnabled: Bool {
        if largeFileModeEnabled { return true }
        if droppedFileLoadInProgress { return true }
        return viewModel.selectedTab?.isLargeFileCandidate == true
    }

    var shouldPresentLargeFileSessionUI: Bool {
        EditorPerformanceThresholds.shouldPresentLargeFileSessionUI(
            isExcessiveFileCandidate: viewModel.selectedTab?.isLargeFileCandidate == true,
            responsiveOptimizationsEnabled: effectiveLargeFileModeEnabled
        )
    }

    private var isSelectedTabReadOnlyPreview: Bool {
        if isPDFNoteEditorActive { return false }
        return viewModel.selectedTab?.isReadOnlyPreview == true
    }

    private var shouldUseDeferredLargeFileOpenMode: Bool {
        largeFileOpenModeRaw == "deferred" || largeFileOpenModeRaw == "plainText"
    }

    var currentLargeFileOpenModeLabel: String {
        switch largeFileOpenModeRaw {
        case "standard":
#if os(iOS)
            if usesCompactIOSLayout {
                return NSLocalizedString("Std", comment: "Compact large-file mode")
            }
#endif
            return NSLocalizedString("Standard", comment: "Large-file mode")
        case "plainText":
            return NSLocalizedString("Plain Text", comment: "Large-file mode")
        default:
            return NSLocalizedString("Responsive", comment: "Large-file mode")
        }
    }

    var currentLargeFileOpenModeAccessibilityLabel: String {
        switch largeFileOpenModeRaw {
        case "standard": return NSLocalizedString("Standard", comment: "Large-file mode")
        case "plainText": return NSLocalizedString("Plain Text", comment: "Large-file mode")
        default: return NSLocalizedString("Responsive", comment: "Large-file mode")
        }
    }

    var currentDocumentFileSizeText: String {
        let byteCount = viewModel.selectedTab.map { $0.fileByteCount } ?? singleContent.utf8.count
        return ByteCountFormatter.string(fromByteCount: Int64(byteCount), countStyle: .file)
    }

    var largeFileModeFeatureSummary: String {
        if viewModel.selectedTab?.isPartialFilePreview == true {
            return NSLocalizedString("Only the first 4 MB are loaded. This partial preview is read-only.", comment: "Large-file mode explanation")
        }
        switch largeFileOpenModeRaw {
        case "plainText":
            return NSLocalizedString("Editing stays available without syntax coloring, previews, or a minimap.", comment: "Large-file mode explanation")
        case "standard":
            return NSLocalizedString("Editing stays available; expensive analysis can be reduced for responsiveness.", comment: "Large-file mode explanation")
        default:
            return NSLocalizedString("Editing stays available while loading, layout, and syntax work are deferred or limited.", comment: "Large-file mode explanation")
        }
    }

    var largeFileModeFeatureDetails: String {
        String(format: NSLocalizedString("%@ Full-document syntax analysis, minimap, preview, symbols, word count, and diff can be deferred or unavailable.", comment: "Large-file mode details"), largeFileModeFeatureSummary)
    }

    var largeFileStatusBadgeText: String {
        guard viewModel.selectedTab?.isLargeFileCandidate == true else { return "" }
        if viewModel.selectedTab?.isPartialFilePreview == true {
            return String(format: NSLocalizedString("Partial Open • %@ • Read-Only", comment: "Large-file status badge"), currentDocumentFileSizeText)
        }
        return String(format: NSLocalizedString("Large File • %@ • %@", comment: "Large-file status badge"), currentDocumentFileSizeText, currentLargeFileOpenModeLabel)
    }

    var remoteSessionStatusBadgeText: String {
        guard remoteSessionsEnabled else { return "" }
        if remoteSessionStore.runtimeState == .failed, remoteSessionStore.isBrokerClientAttached {
            return NSLocalizedString("Local Workspace • Remote Broker Lost", comment: "Remote status badge")
        }
        if remoteSessionStore.runtimeState == .failed, remoteSessionStore.hasBrokerSession {
            return NSLocalizedString("Local Workspace • Remote Broker Failed", comment: "Remote status badge")
        }
        if remoteSessionStore.runtimeState == .failed {
            return NSLocalizedString("Local Workspace • Remote Failed", comment: "Remote status badge")
        }
        if remoteSessionStore.isBrokerClientAttached {
            return NSLocalizedString("Local Workspace • Remote Broker Attached", comment: "Remote status badge")
        }
        if remoteSessionStore.hasBrokerSession {
            return NSLocalizedString("Local Workspace • Remote Broker Active", comment: "Remote status badge")
        }
        if remoteSessionStore.isRemotePreviewConnecting {
            return NSLocalizedString("Local Workspace • Remote Connecting", comment: "Remote status badge")
        }
        if remoteSessionStore.isRemotePreviewConnected {
            return NSLocalizedString("Local Workspace • Remote Session Active", comment: "Remote status badge")
        }
        if remoteSessionStore.isRemotePreviewReady {
            return NSLocalizedString("Local Workspace • Remote Selected", comment: "Remote status badge")
        }
        return remotePreparedTarget.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty
            ? NSLocalizedString("Local Workspace • Remote Enabled", comment: "Remote status badge")
            : NSLocalizedString("Local Workspace • Remote Ready", comment: "Remote status badge")
    }

    var remoteSessionBadgeForegroundColor: Color {
        remoteSessionStore.runtimeState == .failed ? .red : .secondary
    }

    var remoteSessionBadgeBackgroundColor: Color {
        remoteSessionStore.runtimeState == .failed
            ? Color.red.opacity(0.16)
            : Color.secondary.opacity(0.16)
    }

    var remoteSessionBadgeAccessibilityValue: String {
        if remoteSessionStore.runtimeState == .failed, remoteSessionStore.isBrokerClientAttached {
            return NSLocalizedString("Local workspace lost its attached remote broker session. Reattach from Settings using a fresh code.", comment: "Remote status accessibility")
        }
        if remoteSessionStore.runtimeState == .failed, remoteSessionStore.hasBrokerSession {
            return NSLocalizedString("Local workspace lost the active macOS remote broker session. Restart the Mac session before attaching again.", comment: "Remote status accessibility")
        }
        if remoteSessionStore.runtimeState == .failed {
            return NSLocalizedString("Local workspace remote session failed.", comment: "Remote status accessibility")
        }
        return remoteSessionStore.isBrokerClientAttached
            ? NSLocalizedString("Local workspace attached to a remote broker for read-only browsing", comment: "Remote status accessibility")
            : (
            remoteSessionStore.hasBrokerSession
            ? NSLocalizedString("Local workspace with an active remote broker session on macOS", comment: "Remote status accessibility")
            : (
            remoteSessionStore.isRemotePreviewConnecting
            ? NSLocalizedString("Local workspace with a remote session connection in progress", comment: "Remote status accessibility")
            : (
                remoteSessionStore.isRemotePreviewConnected
                ? NSLocalizedString("Local workspace with an active remote session connection", comment: "Remote status accessibility")
                : (
                    remoteSessionStore.isRemotePreviewReady
                    ? NSLocalizedString("Local workspace with a selected remote preview target", comment: "Remote status accessibility")
                    : (
                        remotePreparedTarget.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty
                        ? NSLocalizedString("Local workspace with remote preview enabled", comment: "Remote status accessibility")
                        : NSLocalizedString("Local workspace with a prepared remote target", comment: "Remote status accessibility")
                    )
                )
            )
            )
        )
    }

    private var windowSubtitleText: String {
        [largeFileStatusBadgeText, remoteSessionStatusBadgeText]
            .filter { !$0.isEmpty }
            .joined(separator: " • ")
    }

    var sidebarTOCContent: String {
        guard EditorPerformanceThresholds.shouldMaterializeTOC(
            isLargeFileModeEnabled: effectiveLargeFileModeEnabled,
            documentUTF16Length: currentDocumentUTF16Length,
            usesFileBackedStorage: viewModel.selectedTab?.usesFileBackedStorage == true,
            fileByteCount: viewModel.selectedTab?.fileByteCount ?? 0
        ) else {
            return ""
        }
        return currentContent
    }

    var brainDumpLayoutEnabled: Bool {
#if os(macOS) || os(iOS) || os(visionOS)
        return viewModel.isBrainDumpMode
#else
        return false
#endif
    }


    // MARK: - Main Editor Stack
#if os(iOS) || os(visionOS)
    var iOSSurfaceSeparatorFill: Color {
        if enableTranslucentWindow {
            return .clear
        }
        return iOSNonTranslucentSurfaceColor
    }

    var iOSSurfaceSeparatorLine: Color {
        if enableTranslucentWindow {
            return .clear
        }
        return colorScheme == .dark ? Color.white.opacity(0.14) : Color.black.opacity(0.10)
    }

    var iOSPaneDivider: some View {
        ZStack {
            Rectangle()
                .fill(iOSSurfaceSeparatorFill)
            // iPad hides the line between editor, preview and sidebar panes.
            if UIDevice.current.userInterfaceIdiom != .pad {
                Rectangle()
                    .fill(iOSSurfaceSeparatorLine)
                    .frame(width: 1)
            }
        }
        .frame(width: enableTranslucentWindow ? 6 : 10)
    }

    var iOSHorizontalSurfaceDivider: some View {
        ZStack {
            Rectangle()
                .fill(iOSSurfaceSeparatorFill)
            Rectangle()
                .fill(iOSSurfaceSeparatorLine)
                .frame(height: 1)
        }
        .frame(height: enableTranslucentWindow ? 4 : 10)
    }

    var iOSVerticalSurfaceDivider: some View {
        ZStack {
            Rectangle()
                .fill(iOSSurfaceSeparatorFill)
            Rectangle()
                .fill(iOSSurfaceSeparatorLine)
                .frame(width: 1)
        }
        .frame(width: 10, height: 18)
    }
#endif

    @ViewBuilder
    private func editorPane(
        tabID: UUID?,
        language: String,
        isLoading: Bool,
        isReadOnly: Bool,
        lineWrapEnabled: Binding<Bool>,
        effectiveHighlightCurrentLine: Bool,
        effectiveBracketHighlight: Bool,
        effectiveScopeGuides: Bool,
        effectiveScopeBackground: Bool
    ) -> some View {
        HStack(spacing: 0) {
                editorTextView(
                    tabID: tabID,
                    language: language,
                    isLoading: isLoading,
                    isReadOnly: isReadOnly,
                    lineWrapEnabled: lineWrapEnabled,
                    effectiveHighlightCurrentLine: effectiveHighlightCurrentLine,
                    effectiveBracketHighlight: effectiveBracketHighlight,
                    effectiveScopeGuides: effectiveScopeGuides,
                    effectiveScopeBackground: effectiveScopeBackground
                )

            // A file-backed document must stay bounded on the normal render path.
            // CodeMinimapView consumes the binding's complete String to build its
            // snapshot; allowing it for a virtual large document would promote
            // the entire source before the viewport can render.
            if effectiveShowCodeMinimap,
               supportsCodeMinimap(language: language),
               tabForID(tabID)?.usesFileBackedStorage != true {
#if os(macOS)
                let minimapText = tabForID(tabID)?.document.string() ?? ""
#else
                let minimapText = editorTextBinding(for: tabID).wrappedValue
#endif
                CodeMinimapView(
                    documentID: tabID,
                    snapshotCacheKey: minimapSnapshotCacheKey(tabID: tabID, language: language),
                    text: minimapText,
                language: language,
            colorScheme: effectiveEditorColorScheme,
                    isLargeFileMode: effectiveLargeFileModeEnabled || isLoading,
                    refreshDelay: performancePreset == .battery ? .seconds(1) : .milliseconds(200),
                    onSelectLine: { line in
                        moveEditorFromMinimap(to: line, tabID: tabID)
                    },
                    onMoveViewport: { topFraction in
                        moveEditorViewportFromMinimap(to: topFraction, tabID: tabID)
                    }
                )
                .id("code-minimap-\(tabID?.uuidString ?? "single")")
            }
        }
        .frame(minWidth: 0, maxWidth: .infinity, maxHeight: .infinity)
        .clipped()
    }

    private func minimapSnapshotCacheKey(tabID: UUID?, language: String) -> String {
        let tab = tabForID(tabID)
        let contentRevision = tab?.contentRevision ?? 0
        let externalContentRevision = tab?.externalContentRevision ?? 0
        return "\(tabID?.uuidString ?? "single")|\(contentRevision)|\(externalContentRevision)|\(language)|\(effectiveLargeFileModeEnabled)"
    }

    private func storedCaretLocation(for tabID: UUID?) -> Int? {
        guard let tabID else { return nil }
        if let fileURL = tabForID(tabID)?.fileURL?.standardizedFileURL {
            return sessionCaretByFileURL[fileURL.absoluteString]
        }
        return caretLocationByTabID[tabID]
    }

    private func documentResourceID(for tabID: UUID?) -> String {
        guard let tabID else { return "single" }
        if let fileURL = tabForID(tabID)?.fileURL?.standardizedFileURL {
            return fileURL.absoluteString
        }
        return "untitled-\(tabID.uuidString)"
    }

#if os(macOS)
    private func editorTextView(
        tabID: UUID?,
        language: String,
        isLoading: Bool,
        isReadOnly: Bool,
        lineWrapEnabled: Binding<Bool>,
        effectiveHighlightCurrentLine: Bool,
        effectiveBracketHighlight: Bool,
        effectiveScopeGuides: Bool,
        effectiveScopeBackground: Bool
    ) -> VirtualEditorView {
        let tab = tabForID(tabID)
        let owner = editorOwner(for: tabID)
        let firstDrawCallback: ((UUID, String) -> Void)? =
            nativeSecondaryContentReadyResourceID != documentResourceID(for: tabID) ? { id, resource in
                guard viewModel.selectedTabID == id,
                      viewModel.selectedTab?.isLoadingContent == false,
                      documentResourceID(for: id) == resource else { return }
                if nativeSecondaryContentReadyResourceID != resource { nativeSecondaryContentReadyResourceID = resource }
            } : nil
        return VirtualEditorView(
            document: tab?.document,
            documentID: tabID,
            documentResourceID: documentResourceID(for: tabID),
            documentDisplayName: tab?.name ?? "Untitled",
            contentRevision: tab?.contentRevision ?? 0,
            externalContentRevision: tab?.externalContentRevision ?? 0,
            storedCaretLocation: storedCaretLocation(for: tabID),
            language: language,
            colorScheme: effectiveEditorColorScheme,
            themeRefreshToken: highlightRefreshToken,
            fontSize: editorFontSize,
            fontName: editorFontName,
            lineHeightMultiplier: editorLineHeight,
            isReadOnly: isReadOnly,
            translucentBackgroundEnabled: editorTranslucentBackgroundEnabled,
            showsLineNumbers: showLineNumbers,
            highlightCurrentLine: effectiveHighlightCurrentLine,
            lineWrapEnabled: lineWrapEnabled.wrappedValue,
            showsInvisibleCharacters: showInvisibleCharacters,
            showsIndentationGuides: showIndentationGuides,
            showsScopeGuides: effectiveScopeGuides,
            highlightsScopeBackground: effectiveScopeBackground,
            highlightsMatchingBrackets: effectiveBracketHighlight,
            autoIndentEnabled: autoIndentEnabled,
            autoCloseBracketsEnabled: autoCloseBracketsEnabled,
            indentStyle: indentStyle,
            indentWidth: effectiveIndentWidth,
            columnGuide: editorColumnGuide,
            bookmarkedLines: tab?.bookmarkedLines ?? [],
            isSplitPaneResizeInProgress: previewPaneResizeStartWidth != nil,
            preferredLayoutWidth: brainDumpLayoutEnabled ? 920 : nil,
            // New native tabs and newly opened documents accept typing and
            // paste immediately, as the in-window tabs of 2.0 did.
            focusesEditorOnInitialWindowAttachment: startupBehavior == .forceBlankDocument
                || startupBehavior == .nativeDocument,
            onFontSizeChange: { setEditorFontSize(Double($0)) },
            onTextMutation: { mutation in
                if let viewport = mutation.viewport {
                    owner.applyTabContentEdit(
                        tabID: mutation.documentID,
                        viewport: viewport,
                        range: mutation.range,
                        replacement: mutation.replacement
                    )
                } else {
                    owner.applyTabContentEdit(
                        tabID: mutation.documentID,
                        range: mutation.range,
                        replacement: mutation.replacement
                    )
                }
            },
            onFirstDraw: firstDrawCallback
        )
    }
#else
    private func editorTextView(
        tabID: UUID?,
        language: String,
        isLoading: Bool,
        isReadOnly: Bool,
        lineWrapEnabled: Binding<Bool>,
        effectiveHighlightCurrentLine: Bool,
        effectiveBracketHighlight: Bool,
        effectiveScopeGuides: Bool,
        effectiveScopeBackground: Bool
    ) -> some View {
        let tab = tabID.flatMap { id in viewModel.tabs.first(where: { $0.id == id }) }
        let text = editorTextBinding(for: tabID)
        let editorTextBinding: Binding<String> = {
            guard Self.shouldUseInertMobileEditorBinding(
                isLargeFileModeEnabled: effectiveLargeFileModeEnabled,
                usesFileBackedStorage: tab?.usesFileBackedStorage == true
            ) else {
                return text
            }
            // URL-backed documents obtain text from bounded EditorDocument
            // windows. Supplying an inert binding prevents SwiftUI from
            // materializing the complete source during representable updates.
            // Prepared in-memory documents must keep their normal binding so the
            // iOS text editor can install and display their complete contents.
            return .constant("")
        }()
        let handleMobileMutation: (EditorTextMutation) -> Void = { mutation in
            if let viewport = mutation.viewport {
                viewModel.applyTabContentEdit(
                    tabID: mutation.documentID,
                    viewport: viewport,
                    range: mutation.range,
                    replacement: mutation.replacement
                )
            } else {
                viewModel.applyTabContentEdit(
                    tabID: mutation.documentID,
                    range: mutation.range,
                    replacement: mutation.replacement
                )
            }
        }
        let standardEditor = CustomTextEditor(
            text: editorTextBinding,
            document: tab?.document,

            documentID: tabID,
            documentResourceID: documentResourceID(for: tabID),
            storedCaretLocation: storedCaretLocation(for: tabID),
            externalEditRevision: editorExternalMutationRevision &+ (viewModel.selectedTab?.externalContentRevision ?? 0),
            language: language,
            colorScheme: effectiveEditorColorScheme,
            ignoreBackgroundOverrides: visionOSSystemGlassEnabled,
            fontSize: editorFontSize,
            isLineWrapEnabled: lineWrapEnabled,
            isLargeFileMode: effectiveLargeFileModeEnabled,
            showsCodeMinimap: effectiveShowCodeMinimap && supportsCodeMinimap(language: language),
            translucentBackgroundEnabled: editorTranslucentBackgroundEnabled,
            showKeyboardAccessoryBar: {
#if os(iOS) || os(visionOS)
                showKeyboardAccessoryBarIOS
#else
                true
#endif
            }(),
            softwareKeyboardVisible: isPhoneSoftwareKeyboardVisible,
            showLineNumbers: showLineNumbers,
            formattingPreferences: EditorFormattingPreferences(
                boldKeywords: settingsThemeBoldKeywords,
                italicComments: settingsThemeItalicComments,
                underlineLinks: settingsThemeUnderlineLinks,
                boldMarkdownHeadings: settingsThemeBoldMarkdownHeadings
            ),
            showInvisibleCharacters: showInvisibleCharacters,
            highlightCurrentLine: effectiveHighlightCurrentLine,
            highlightMatchingBrackets: effectiveBracketHighlight,
            showIndentationGuides: showIndentationGuides,
            showScopeGuides: effectiveScopeGuides,
            highlightScopeBackground: effectiveScopeBackground,
            indentStyle: indentStyle,
            indentWidth: effectiveIndentWidth,
            autoIndentEnabled: autoIndentEnabled,
            autoCloseBracketsEnabled: autoCloseBracketsEnabled,
            highlightRefreshToken: highlightRefreshToken,
            isTabLoadingContent: isLoading,
            isReadOnly: isReadOnly,
            onFontSizeChange: { fontSize in
                setEditorFontSize(Double(fontSize))
            },
            onTextMutation: handleMobileMutation,
            onShortcutAction: { performConfiguredAppShortcut($0) }
        )
#if os(iOS)
        return Group {
            if MobileDocumentScanCache.shouldUseMobileSafetyWrap(text: editorTextBinding.wrappedValue) {
                SegmentedLargeLineEditor(
                    text: editorTextBinding,
                    documentID: tabID,
                    documentResourceID: documentResourceID(for: tabID),
                    storedCaretLocation: storedCaretLocation(for: tabID),
                    colorScheme: effectiveEditorColorScheme,
                    formattingPreferences: EditorFormattingPreferences(
                        boldKeywords: settingsThemeBoldKeywords,
                        italicComments: settingsThemeItalicComments,
                        underlineLinks: settingsThemeUnderlineLinks,
                        boldMarkdownHeadings: settingsThemeBoldMarkdownHeadings
                    ),
                    ignoreBackgroundOverrides: visionOSSystemGlassEnabled,
                    fontSize: editorFontSize,
                    isReadOnly: isReadOnly,
                    showKeyboardAccessoryBar: showKeyboardAccessoryBarIOS,
                    softwareKeyboardVisible: isPhoneSoftwareKeyboardVisible,
                    onTextMutation: handleMobileMutation,
                    onShortcutAction: { performConfiguredAppShortcut($0) }
                )
            } else {
                standardEditor
            }
        }
        .frame(minWidth: 0, maxWidth: .infinity, maxHeight: .infinity)
        .clipped()
#else
        return standardEditor
            .frame(minWidth: 0, maxWidth: .infinity, maxHeight: .infinity)
            .clipped()
#endif
    }
#endif

    nonisolated static func shouldUseInertMobileEditorBinding(
        isLargeFileModeEnabled: Bool,
        usesFileBackedStorage: Bool
    ) -> Bool {
        isLargeFileModeEnabled && usesFileBackedStorage
    }

#if os(iOS) || os(visionOS)
    private var keyboardShortcutAccessoryBarIsVisible: Bool {
        keyboardShortcutAccessoryBarEnabledIOS
    }
#else
    private var keyboardShortcutAccessoryBarIsVisible: Bool { false }
#endif

#if os(iOS) || os(visionOS)
    private func performKeyboardAccessoryAction(_ action: KeyboardAccessoryAction) {
        guard keyboardShortcutAccessoryBarIsVisible else { return }
        switch action {
        case .save: saveCurrentTabFromToolbar()
        case .find: showFindReplace = true
        case .undo: undoFromToolbar()
        case .redo: redoFromToolbar()
        }
    }

    private func applyingKeyboardAccessoryHandlers<Content: View>(to content: Content) -> some View {
        content
            .onChange(of: showKeyboardAccessoryBarIOS) { _, isVisible in
                postKeyboardAccessoryVisibility(isVisible)
            }
            .onChange(of: keyboardShortcutAccessoryBarEnabledIOS) { _, _ in
                postKeyboardAccessoryVisibility(showKeyboardAccessoryBarIOS)
            }
            .onChange(of: keyboardShortcutAccessoryActionsIOS) { _, _ in
                postKeyboardAccessoryVisibility(showKeyboardAccessoryBarIOS)
            }
            .onReceive(NotificationCenter.default.publisher(for: .keyboardAccessoryActionRequested)) { notification in
                guard let rawValue = notification.object as? String,
                      let action = KeyboardAccessoryAction(rawValue: rawValue) else { return }
                performKeyboardAccessoryAction(action)
            }
    }

    private func postKeyboardAccessoryVisibility(_ isVisible: Bool) {
        NotificationCenter.default.post(
            name: .keyboardAccessoryBarVisibilityChanged,
            object: isVisible
        )
    }
#endif

    private func editorTextBinding(for tabID: UUID?) -> Binding<String> {
        guard let tabID, tabID != viewModel.selectedTabID else { return currentContentBinding }
        return tabContentBinding(for: tabID)
    }

    private func splitEditorPaneHeader(title: String, showsCloseButton: Bool = false) -> some View {
        HStack(spacing: 8) {
            Text(title)
                .font(.caption.weight(.semibold))
                .lineLimit(1)
                .truncationMode(.middle)
            Spacer()
            if showsCloseButton {
                Button {
                    splitSecondaryTabID = nil
                } label: {
                    Image(systemName: "xmark")
                }
                .buttonStyle(.plain)
                .accessibilityLabel("Close secondary editor")
            }
        }
        .padding(.horizontal, 10)
        .padding(.vertical, 6)
        .background(editorSurfaceBackgroundStyle)
        .accessibilityElement(children: .contain)
        .accessibilityLabel(showsCloseButton ? "Secondary editor \(title)" : "Primary editor \(title)")
    }

    func moveEditorFromMinimap(to line: Int, tabID: UUID?, focusEditor: Bool = true) {
        var userInfo: [String: Any] = [
            EditorCommandUserInfo.focusEditor: focusEditor
        ]
        if let tabID {
            userInfo[EditorCommandUserInfo.documentID] = tabID.uuidString
        }
#if os(macOS)
        // Side by Side can show a document that its own window also hosts.
        if let targetWindow = hostWindowNumber ?? NSApp.keyWindow?.windowNumber ?? NSApp.mainWindow?.windowNumber {
            userInfo[EditorCommandUserInfo.windowNumber] = targetWindow
        }
#endif
        NotificationCenter.default.post(name: .moveCursorToLine, object: line, userInfo: userInfo)
    }

    private func moveEditorViewportFromMinimap(to topFraction: Double, tabID: UUID?) {
        var userInfo: [String: Any] = [
            EditorCommandUserInfo.viewportTopFraction: min(max(0, topFraction), 1)
        ]
        if let tabID {
            userInfo[EditorCommandUserInfo.documentID] = tabID.uuidString
        }
#if os(macOS)
        if let targetWindow = hostWindowNumber ?? NSApp.keyWindow?.windowNumber ?? NSApp.mainWindow?.windowNumber {
            userInfo[EditorCommandUserInfo.windowNumber] = targetWindow
        }
#endif
        NotificationCenter.default.post(name: .scrollEditorViewportToFraction, object: nil, userInfo: userInfo)
    }

#if os(macOS)
    private var tocSidebarIsTrailing: Bool {
        tocSidebarPlacementRaw == ProjectNavigatorPlacement.trailing.rawValue
    }

    private var macOSTOCSplitLayout: some View {
        HStack(spacing: 0) {
            if shouldUseSplitView && !tocSidebarIsTrailing {
                tocSidebarColumn
                tocSidebarResizeHandle
            }
            editorView
                .layoutPriority(1)
            if shouldUseSplitView && tocSidebarIsTrailing {
                tocSidebarResizeHandle
                tocSidebarColumn
            }
        }
        .background(editorSurfaceBackgroundStyle)
    }

    private var tocSidebarColumn: some View {
        sidebarView
            .frame(width: clampedTOCSidebarWidth)
            .background(macSidebarColumnBackground)
    }

    private var tocSidebarResizeHandle: some View {
        let drag = DragGesture(minimumDistance: 0)
            .onChanged { value in
                let startWidth = tocSidebarResizeStartWidth ?? clampedTOCSidebarWidth
                if tocSidebarResizeStartWidth == nil {
                    tocSidebarResizeStartWidth = startWidth
                }
                // A trailing sidebar grows when the divider moves left.
                let translation = tocSidebarIsTrailing ? -value.translation.width : value.translation.width
                let proposed = startWidth + translation
                let clamped = min(max(proposed, minimumTOCSidebarWidth), maximumTOCSidebarWidth)
                tocSidebarWidth = Double(clamped)
            }
            .onEnded { _ in
                tocSidebarResizeStartWidth = nil
                isTOCSidebarResizeHandleHovered = false
                MacSidebarResizeCursor.reset(ownerID: "toc-sidebar")
            }

        return MacSidebarResizeDivider(
            visibleWidth: tocSidebarResizeHandleWidth,
            hitTargetWidth: tocSidebarResizeHitTargetWidth,
            cursorOwnerID: "toc-sidebar",
            accentWidth: isTOCSidebarResizeHandleHovered || tocSidebarResizeStartWidth != nil ? 2 : 0,
            accentColor: Color.accentColor.opacity(0.55),
            // Keep the resize boundary on the same material as the editor
            // window. A solid theme color creates a white strip in translucent
            // mode even though both adjacent panes use the window material.
            surfaceStyle: macInterPaneBackgroundStyle,
            topSurfaceStyle: macToolbarBackgroundStyle,
            isActive: isTOCSidebarResizeHandleHovered || tocSidebarResizeStartWidth != nil,
            isDragging: tocSidebarResizeStartWidth != nil,
            isHovered: $isTOCSidebarResizeHandleHovered,
            drag: drag,
            accessibilityLabel: "Resize Table of Contents",
            accessibilityHint: "Drag left or right to adjust the table of contents width",
            accessibilityAdjust: { direction in
                let delta: CGFloat = direction == .increment ? 24 : -24
                let adjusted = min(
                    max(CGFloat(tocSidebarWidth) + delta, minimumTOCSidebarWidth),
                    maximumTOCSidebarWidth
                )
                tocSidebarWidth = Double(adjusted)
            }
        )
    }
#endif

    private func handleAppDidBecomeActive() {
        viewModel.setNetworkVolumePollingSuspended(false)
        if let selectedID = viewModel.selectedTab?.id {
            viewModel.refreshExternalConflictForTab(tabID: selectedID)
        }
        if projectRootFolderURL != nil {
            refreshProjectBrowserStateForGroup()
        }
        consumePendingSharedImportsIfNeeded()
    }

    private func presentPendingExternalConflictIfNeeded() {
        guard viewModel.pendingExternalFileConflict != nil else { return }
#if os(macOS)
        guard let number = hostWindowNumber,
              NSApp.window(withWindowNumber: number)?.isKeyWindow == true else { return }
#endif
        showExternalConflictDialog = true
    }

    private func startSharedImportNotificationObserverIfNeeded() {
        guard sharedImportNotificationObserver == nil else { return }
        let observer = SharedImportNotificationObserver {
            consumePendingSharedImportsIfNeeded()
        }
        observer.start()
        sharedImportNotificationObserver = observer
    }

    private func handleAppWillResignActive() {
        viewModel.setNetworkVolumePollingSuspended(true)
        persistSessionIfReady()
        persistUnsavedDraftSnapshotIfNeeded()
    }

    private var inlineFindBar: some View {
        InlineFindBar(
            backgroundStyle: inlineFindBarBackgroundStyle,
            query: $findQuery,
            replacement: $replaceQuery,
            useRegex: $findUsesRegex,
            caseSensitive: $findCaseSensitive,
            wholeWord: $findWholeWord,
            matchCount: findSession.ranges.count,
            selectedIndex: findSession.selectedIndex,
            statusMessage: findStatusMessage,
            isSearching: findSession.isSearching,
            onPreviewChanged: { refreshFindPreview() },
            onPrevious: { findPrevious(focusEditor: false) },
            onNext: { findNext(focusEditor: false) },
            onReplace: { replaceSelection() },
            onReplaceAll: { replaceAll() },
            onFindInFiles: {
                closeFindReplace()
                requestFindInFilesFromToolbar()
            },
            onClose: { closeFindReplace() }
        )
    }

    private var inlineFindBarBackgroundStyle: AnyShapeStyle {
        editorSurfaceBackgroundStyle
    }

#if os(macOS)
    private func macHostedContent<Content: View>(_ content: Content) -> AnyView {
        AnyView(content.environment(viewModel)
            .environmentObject(supportPurchaseManager).environmentObject(appUpdateManager)
            .environment(\.colorScheme, colorScheme)
            .environment(\.showGrokError, showGrokError)
            .environment(\.grokErrorMessage, grokErrorMessage)
            .environment(\.nativeEditorWindowActions, nativeEditorWindowActions)
            .environment(\.locale, documentAccessoryLocale)
            .tint(.blue))
    }

    private func macDocumentLayout(primaryEditor: MacDocumentContentController.Configuration) -> some View {
        var layout = MacDocumentLayout(primary: .init(id: "document", content: { AnyView(EmptyView()) }), source: primaryEditor,
            availablePreviewWidthChanged: { previewPaneAvailableWidth = $0 })
        if showProjectStructureSidebar && !brainDumpLayoutEnabled && !focusModeEnabled {
            if projectNavigatorPlacement == .leading {
                layout.leadingSidebar = .init(id: "project", content: {
                    macHostedContent(HStack(spacing: 0) { projectStructureSidebarPanel; projectSidebarResizeHandle })
                })
            } else {
                layout.trailingSidebar = .init(id: "project", content: {
                    macHostedContent(HStack(spacing: 0) { projectSidebarResizeHandle; projectStructureSidebarPanel })
                })
            }
        }
        if let presentation = editorDiffPresentation {
            layout.source = nil
            layout.primary = .init(id: "diff", content: {
                macHostedContent(DiffEditorSurface(presentation: presentation, onClose: { editorDiffPresentation = nil }))
            })
        } else if showGitChangesEditor {
            layout.source = nil
            layout.primary = .init(id: "git", content: {
                macHostedContent(GitChangesEditorView(gitViewModel: gitViewModel,
                    translucentBackgroundEnabled: effectiveMobileTranslucencyEnabled, onClose: { showGitChangesEditor = false }))
            })
        } else {
            if isMarkdownProjectPreviewVisible {
                let placement = markdownProjectPreviewPlacement
                let cards = MacDocumentLayout.Region(id: "cards", content: {
                    macHostedContent(HStack(spacing: 0) {
                        if placement == .editorLeading {
                            markdownProjectPreviewPanel.frame(width: clampedMarkdownProjectPreviewWidthIfAvailable)
                            markdownProjectPreviewResizeHandle
                        } else {
                            markdownProjectPreviewResizeHandle
                            markdownProjectPreviewPanel.frame(width: clampedMarkdownProjectPreviewWidthIfAvailable)
                        }
                    })
                })
                switch placement {
                case .editorLeading: layout.editorLeadingPanel = cards
                case .leading: layout.leadingPreview = cards
                case .trailing: layout.trailingPreview = cards
                }
            }
            if isPDFPreviewDocument && !isPDFNoteEditorActive {
                layout.source = nil
                layout.primary = .init(id: "pdf", content: { macHostedContent(pdfPreviewSplitPane) })
            } else if isMarkdownPreviewSplitVisible {
                layout.preview = .init(id: "markdown", content: {
                    macHostedContent(HStack(spacing: 0) {
                        previewPaneResizeHandle
                        markdownPreviewSplitPane.frame(width: clampedPreviewPaneWidth)
                    })
                })
            } else if isJSONPreviewSplitVisible {
                layout.preview = .init(id: "json", content: {
                    macHostedContent(HStack(spacing: 0) { previewPaneResizeHandle; jsonPreviewSplitPane.frame(width: clampedPreviewPaneWidth) })
                })
            } else if isYAMLPreviewSplitVisible {
                layout.preview = .init(id: "yaml", content: {
                    macHostedContent(HStack(spacing: 0) { previewPaneResizeHandle; yamlPreviewSplitPane.frame(width: clampedPreviewPaneWidth) })
                })
            } else if isWebPreviewSplitVisible {
                layout.preview = .init(id: "web", content: {
                    macHostedContent(HStack(spacing: 0) { previewPaneResizeHandle; webPreviewSplitPane.frame(width: clampedPreviewPaneWidth) })
                })
            } else if isImagePreviewSplitVisible {
                layout.preview = .init(id: "image", content: {
                    macHostedContent(HStack(spacing: 0) { previewPaneResizeHandle; imagePreviewSplitPane.frame(width: clampedPreviewPaneWidth) })
                })
            } else if isPDFPreviewSplitVisible && isPDFNoteEditorActive {
                layout.preview = .init(id: "pdf-note", content: {
                    macHostedContent(HStack(spacing: 0) { previewPaneResizeHandle; pdfPreviewSplitPane.frame(width: clampedPreviewPaneWidth) })
                })
            }
        }
        return layout.background(editorSurfaceBackgroundStyle)
    }

    private func macEditorPaneConfiguration(
        tabID: UUID?, language: String, isLoading: Bool, isReadOnly: Bool,
        lineWrap: Binding<Bool>, highlightLine: Bool, bracket: Bool, scope: Bool, scopeBackground: Bool
    ) -> MacDocumentContentController.Pane {
        var pane = MacDocumentContentController.Pane(editor: editorTextView(
            tabID: tabID, language: language, isLoading: isLoading, isReadOnly: isReadOnly,
            lineWrapEnabled: lineWrap, effectiveHighlightCurrentLine: highlightLine,
            effectiveBracketHighlight: bracket, effectiveScopeGuides: scope,
            effectiveScopeBackground: scopeBackground))
        if effectiveShowCodeMinimap, supportsCodeMinimap(language: language),
           tabForID(tabID)?.usesFileBackedStorage != true {
            pane.minimap = {
                AnyView(CodeMinimapView(documentID: tabID,
                    snapshotCacheKey: minimapSnapshotCacheKey(tabID: tabID, language: language),
                    text: tabForID(tabID)?.document.string() ?? "",
                    language: language, colorScheme: effectiveEditorColorScheme,
                    isLargeFileMode: effectiveLargeFileModeEnabled || isLoading,
                    refreshDelay: performancePreset == .battery ? .seconds(1) : .milliseconds(200),
                    onSelectLine: { moveEditorFromMinimap(to: $0, tabID: tabID) },
                    onMoveViewport: { moveEditorViewportFromMinimap(to: $0, tabID: tabID) })
                    .id("code-minimap-\(tabID?.uuidString ?? "single")"))
            }
        }
        return pane
    }

    /// Run console language of the current document, if it can be run.
    private var scriptConsoleLanguage: ScriptConsoleLanguage? {
        ScriptConsoleLanguage(languageID: currentLanguage)
    }

    /// MeierScript keeps its own visibility (shown by default); interpreter
    /// languages share one that starts hidden.
    private func scriptConsoleIsShown(for language: ScriptConsoleLanguage) -> Bool {
        language.isMeierScript ? isMeierScriptConsoleVisible : isScriptConsoleVisible
    }

    private func setScriptConsoleVisible(_ visible: Bool, for language: ScriptConsoleLanguage) {
        if language.isMeierScript { isMeierScriptConsoleVisible = visible } else { isScriptConsoleVisible = visible }
    }

    private func toggleScriptConsoleVisibility() {
        guard let language = scriptConsoleLanguage else { return }
        setScriptConsoleVisible(!scriptConsoleIsShown(for: language), for: language)
    }

    /// The selected runnable tab while its console is shown in this window.
    private var meierScriptConsoleTab: (tab: TabData, language: ScriptConsoleLanguage)? {
        guard !brainDumpLayoutEnabled, let language = scriptConsoleLanguage,
              scriptConsoleIsShown(for: language),
              let tab = viewModel.selectedTab else { return nil }
        return (tab, language)
    }

    private var meierScriptConsoleAppearance: MeierScriptConsoleAppearance {
        let theme = currentEditorTheme(colorScheme: colorScheme)
        return MeierScriptConsoleAppearance(
            background: editorSurfaceBackgroundStyle,
            text: theme.text,
            error: Color(nsColor: .systemRed),
            fontName: editorFontName,
            fontSize: CGFloat(editorFontSize)
        )
    }

    private func performMeierScriptCommand(runs: Bool) {
        guard let language = scriptConsoleLanguage, runs || language.supportsSyntaxCheck,
              let tab = viewModel.selectedTab, !tab.isLoadingContent else { return }
        setScriptConsoleVisible(true, for: language)
        let source = tab.document.string()
        let workingDirectory = tab.fileURL?.deletingLastPathComponent()
        meierScriptConsole.attach(tabID: tab.id, language: language)
        if runs {
            meierScriptConsole.run(source: source, workingDirectory: workingDirectory)
        } else {
            meierScriptConsole.checkSyntax(source: source, workingDirectory: workingDirectory)
        }
    }

    private func macEditorColumn(
        lineWrap: Binding<Bool>, highlightLine: Bool, bracket: Bool, scope: Bool, scopeBackground: Bool
    ) -> MacDocumentContentController.Configuration {
        var configuration = MacDocumentContentController.Configuration()
        configuration.hostContent = { macHostedContent($0) }
        let structured = (isDelimitedFileLanguage || isPlistDocument || isAppleCrashReportDocument || isLogDocument)
            && !brainDumpLayoutEnabled
        // The floating bar is opt-in on the Mac; the window toolbar menu is always there.
        let formatting = MarkdownFormattingChromePolicy.shouldRenderInEditorStack(
            shouldShow: shouldShowMarkdownFormattingControls && showMarkdownFloatingFormattingBarMac,
            overlaysEditor: shouldOverlayMarkdownFormattingControls,
            reservesChromeRow: shouldPlaceMarkdownFormattingBelowTabs)
        let pathBar = showEditorPathBar && !brainDumpLayoutEnabled && viewModel.selectedTab != nil
        if pathBar || isConvertingTextToMarkdown || isStructuringTextAsJSON || showBracketHelperBarMac || formatting || structured {
            configuration.header = {
                AnyView(VStack(spacing: 0) {
                    if pathBar { editorPathBar }
                    if isConvertingTextToMarkdown { markdownConversionProgressBanner }
                    if isStructuringTextAsJSON { jsonStructuringProgressBanner }
                    if showBracketHelperBarMac { bracketHelperBar }
                    if formatting {
                        HStack(spacing: 0) { Spacer(minLength: 0); markdownFormattingControlBar }
                    }
                    if structured { structuredDataModeControl }
                })
            }
        }
        if isMarkdownPreviewReadingViewVisible {
            configuration.replacement = { AnyView(markdownPreviewPane) }
        } else if shouldShowDelimitedTable && !brainDumpLayoutEnabled {
            configuration.replacement = { AnyView(delimitedTableView) }
        } else if shouldShowPlistStructure && !brainDumpLayoutEnabled {
            configuration.replacement = { AnyView(plistStructureView) }
        } else if shouldShowCrashReportStructure && !brainDumpLayoutEnabled {
            configuration.replacement = { AnyView(crashReportStructureView) }
        } else if shouldShowLogSummary && !brainDumpLayoutEnabled {
            configuration.replacement = { AnyView(structuredLogSummaryView) }
        } else if shouldUseDeferredLargeFileOpenMode,
                  viewModel.selectedTab?.isLoadingContent == true,
                  viewModel.selectedTab?.isLargeFileCandidate == true || largeFileModeEnabled {
            configuration.replacement = { AnyView(largeFileLoadingPlaceholder) }
        } else {
            configuration.primary = macEditorPaneConfiguration(tabID: viewModel.selectedTabID,
                language: currentLanguage, isLoading: viewModel.selectedTab?.isLoadingContent ?? false,
                isReadOnly: isSelectedTabReadOnlyPreview, lineWrap: lineWrap,
                highlightLine: highlightLine, bracket: bracket, scope: scope, scopeBackground: scopeBackground)
            if let secondaryID = activeSplitSecondaryTabID, let secondaryTab = tabForID(secondaryID) {
                configuration.primary?.header = { AnyView(splitEditorPaneHeader(title: viewModel.selectedTab?.name ?? "Primary Editor")) }
                configuration.secondary = macEditorPaneConfiguration(tabID: secondaryID,
                    language: secondaryTab.language, isLoading: secondaryTab.isLoadingContent,
                    isReadOnly: secondaryTab.isReadOnlyPreview, lineWrap: lineWrap,
                    highlightLine: highlightLine, bracket: bracket, scope: scope, scopeBackground: scopeBackground)
                configuration.secondary?.header = { AnyView(splitEditorPaneHeader(title: secondaryTab.name, showsCloseButton: true)) }
            }
        }
        if configuration.replacement == nil, let console = meierScriptConsoleTab {
            let consoleTab = console.tab
            let consoleLanguage = console.language
            configuration.console = {
                AnyView(MeierScriptConsoleView(
                    tab: consoleTab,
                    language: consoleLanguage,
                    model: meierScriptConsole,
                    onSelectLine: { moveEditorFromMinimap(to: $0, tabID: consoleTab.id) },
                    onHide: { setScriptConsoleVisible(false, for: consoleLanguage) },
                    onShowHelp: {
                        editorHelpFocusSectionKey = consoleLanguage.helpSectionKey
                        showEditorHelp = true
                    },
                    appearance: meierScriptConsoleAppearance
                ))
            }
        }
        if !brainDumpLayoutEnabled { configuration.status = { AnyView(wordCountView) } }
        if showFindReplace { configuration.find = { AnyView(inlineFindBar.frame(maxWidth: .infinity)) } }
        configuration.contentInsets = brainDumpLayoutEnabled ? NSEdgeInsets(top: 40, left: 24, bottom: 40, right: 24) : .init()
        configuration.maximumEditorWidth = brainDumpLayoutEnabled ? 920 : nil
        if shouldShowStartupOverlay, configuration.replacement == nil, configuration.secondary == nil {
            configuration.startupOverlay = { AnyView(startupOverlay) }
        }
        if shouldOverlayMarkdownFormattingControls && !shouldPlaceMarkdownFormattingBelowTabs {
            configuration.formattingOverlay = {
                AnyView(markdownFormattingControlBar.padding(.top, markdownFormattingOverlayTopInset).padding(.trailing, 12))
            }
        }
        return configuration
    }
#endif

    var editorView: some View {
        @Bindable var bindableViewModel = viewModel
        let shouldThrottleFeatures = shouldThrottleHeavyEditorFeatures()
        let effectiveHighlightCurrentLine = highlightCurrentLine && !shouldThrottleFeatures
        let effectiveBracketHighlight = highlightMatchingBrackets && !shouldThrottleFeatures
        let effectiveScopeGuides = showScopeGuides && !shouldThrottleFeatures
        let effectiveScopeBackground = highlightScopeBackground && !shouldThrottleFeatures
#if os(macOS)
        let primaryEditorColumn = macEditorColumn(lineWrap: $bindableViewModel.isLineWrapEnabled,
            highlightLine: effectiveHighlightCurrentLine, bracket: effectiveBracketHighlight,
            scope: effectiveScopeGuides, scopeBackground: effectiveScopeBackground)
#else
        // Type-erased so the main window's view type stays shallow. SwiftUI resolves it
        // recursively, and an iPad's main thread has only 1 MB of stack at launch.
        let primaryEditorColumn = AnyView(VStack(spacing: 0) {
                if !useIOSUnifiedTopHost && !brainDumpLayoutEnabled {
                    tabBarView
                }
                if isConvertingTextToMarkdown {
                    markdownConversionProgressBanner
                }
                if isStructuringTextAsJSON {
                    jsonStructuringProgressBanner
                }
#if os(macOS)
                if showBracketHelperBarMac {
                    bracketHelperBar
                }
#endif

                    if MarkdownFormattingChromePolicy.shouldRenderInEditorStack(
                        shouldShow: shouldShowMarkdownFormattingControls && !markdownFormattingLivesInTabRow,
                        overlaysEditor: shouldOverlayMarkdownFormattingControls,
                        reservesChromeRow: shouldPlaceMarkdownFormattingBelowTabs
                    ) {
                        HStack(spacing: 0) {
                            Spacer(minLength: 0)
                            markdownFormattingControlBar
                        }
                        .frame(maxWidth: .infinity, alignment: .trailing)
                    }

                if (isDelimitedFileLanguage || isPlistDocument || isAppleCrashReportDocument || isLogDocument) && !brainDumpLayoutEnabled {
                    structuredDataModeControl
                }

                Group {
                    if isMarkdownPreviewReadingViewVisible {
                        markdownPreviewPane
                    } else if shouldShowDelimitedTable && !brainDumpLayoutEnabled {
                        delimitedTableView
                    } else if shouldShowPlistStructure && !brainDumpLayoutEnabled {
                        plistStructureView
                    } else if shouldShowCrashReportStructure && !brainDumpLayoutEnabled {
                        crashReportStructureView
                    } else if shouldShowLogSummary && !brainDumpLayoutEnabled {
                        structuredLogSummaryView
                    } else if shouldUseDeferredLargeFileOpenMode,
                              viewModel.selectedTab?.isLoadingContent == true,
                              (viewModel.selectedTab?.isLargeFileCandidate == true ||
                               largeFileModeEnabled) {
                        largeFileLoadingPlaceholder
                    } else {
                        if let secondaryID = activeSplitSecondaryTabID,
                           let secondaryTab = tabForID(secondaryID) {
                            HStack(spacing: 0) {
                                VStack(spacing: 0) {
                                    splitEditorPaneHeader(title: viewModel.selectedTab?.name ?? "Primary Editor")
                                    editorPane(
                                        tabID: viewModel.selectedTabID,
                                        language: currentLanguage,
                                        isLoading: viewModel.selectedTab?.isLoadingContent ?? false,
                                        isReadOnly: isSelectedTabReadOnlyPreview,
                                        lineWrapEnabled: $bindableViewModel.isLineWrapEnabled,
                                        effectiveHighlightCurrentLine: effectiveHighlightCurrentLine,
                                        effectiveBracketHighlight: effectiveBracketHighlight,
                                        effectiveScopeGuides: effectiveScopeGuides,
                                        effectiveScopeBackground: effectiveScopeBackground
                                    )
                                }
                                Divider()
                                VStack(spacing: 0) {
                                    splitEditorPaneHeader(title: secondaryTab.name, showsCloseButton: true)
                                    editorPane(
                                        tabID: secondaryID,
                                        language: secondaryTab.language,
                                        isLoading: secondaryTab.isLoadingContent,
                                        isReadOnly: secondaryTab.isReadOnlyPreview,
                                        lineWrapEnabled: $bindableViewModel.isLineWrapEnabled,
                                        effectiveHighlightCurrentLine: effectiveHighlightCurrentLine,
                                        effectiveBracketHighlight: effectiveBracketHighlight,
                                        effectiveScopeGuides: effectiveScopeGuides,
                                        effectiveScopeBackground: effectiveScopeBackground
                                    )
                                }
                            }
                            .accessibilityElement(children: .contain)
                            .accessibilityLabel("Split editor")
                        } else {
                            editorPane(
                                tabID: viewModel.selectedTabID,
                                language: currentLanguage,
                                isLoading: viewModel.selectedTab?.isLoadingContent ?? false,
                                isReadOnly: isSelectedTabReadOnlyPreview,
                                lineWrapEnabled: $bindableViewModel.isLineWrapEnabled,
                                effectiveHighlightCurrentLine: effectiveHighlightCurrentLine,
                                effectiveBracketHighlight: effectiveBracketHighlight,
                                effectiveScopeGuides: effectiveScopeGuides,
                                effectiveScopeBackground: effectiveScopeBackground
                            )
                            .overlay {
                                if shouldShowStartupOverlay {
                                    startupOverlay
                                }
                            }
                        }
                    }
                }
                .frame(maxWidth: brainDumpLayoutEnabled ? 920 : .infinity)
                .frame(maxHeight: .infinity)
                .padding(.horizontal, brainDumpLayoutEnabled ? 24 : 0)
                .padding(.vertical, brainDumpLayoutEnabled ? 40 : 0)
                .background(
                    Group {
                        if enableTranslucentWindow {
                            Color.clear.background(editorSurfaceBackgroundStyle)
                        } else {
                            #if os(iOS) || os(visionOS)
                            iOSNonTranslucentSurfaceColor
                            #else
                            Color.clear
                            #endif
                        }
                    }
                )
#if !os(macOS)
                .overlay(alignment: .topTrailing) {
                    if shouldPresentLargeFileSessionUI && !brainDumpLayoutEnabled {
                        largeFileSessionBadge
                            .padding(.top, 10)
                            .padding(.trailing, 12)
                        .zIndex(5)
                    }
                }
#endif
                if !brainDumpLayoutEnabled {
#if os(macOS)
                    wordCountView
#endif
                }
            }
            .frame(
                minWidth: 0,
                maxWidth: .infinity,
                maxHeight: .infinity,
                alignment: brainDumpLayoutEnabled ? .top : .topLeading
            )
            .overlay(alignment: markdownFormattingOverlayAlignment) {
                if shouldOverlayMarkdownFormattingControls && !shouldPlaceMarkdownFormattingBelowTabs {
                    markdownFormattingControlBar
                        .padding(.top, markdownFormattingOverlayTopInset)
#if os(macOS) || os(iOS)
                        .padding(.trailing, 12)
#endif
                }
            }
            .safeAreaInset(edge: .bottom, spacing: 0) {
                if showFindReplace {
                    inlineFindBar
                        .frame(maxWidth: .infinity)
                        .transition(.move(edge: .bottom).combined(with: .opacity))
                }
            })
#endif

#if os(macOS)
        let editorAndPreview = macDocumentLayout(primaryEditor: primaryEditorColumn)
#else
        // Keep these top-level alternatives separate. A single Group containing
        // the diff, Git, and preview HStacks creates a very deep conditional
        // SwiftUI type and crashes on iPad during view-graph metadata creation.
        let editorAndPreview: AnyView
        if let editorDiffPresentation {
            editorAndPreview = AnyView(
                DiffEditorSurface(
                    presentation: editorDiffPresentation,
                    onClose: { self.editorDiffPresentation = nil }
                )
            )
        } else if showGitChangesEditor {
            editorAndPreview = AnyView(
                GitChangesEditorView(
                    gitViewModel: gitViewModel,
                    translucentBackgroundEnabled: effectiveMobileTranslucencyEnabled,
                    onClose: { showGitChangesEditor = false }
                )
                .frame(maxWidth: .infinity, maxHeight: .infinity)
            )
        } else {
            editorAndPreview = AnyView(
                HStack(spacing: 0) {
                    if isMarkdownProjectPreviewVisible && markdownProjectPreviewPlacement == .editorLeading && usesRegularIOSLayout {
                        markdownProjectPreviewPanel
                            .frame(
                                minWidth: 240,
                                idealWidth: IOSAdaptiveLayoutPolicy.secondaryPaneIdealWidth(containerWidth: liveContainerWidth),
                                maxWidth: 520
                            )
                        iOSPaneDivider
                    }

                    primaryEditorColumn

                    if isMarkdownProjectPreviewVisible && markdownProjectPreviewPlacement == .leading && usesRegularIOSLayout {
                        iOSPaneDivider
                        markdownProjectPreviewPanel
                            .frame(
                                minWidth: 240,
                                idealWidth: IOSAdaptiveLayoutPolicy.secondaryPaneIdealWidth(containerWidth: liveContainerWidth),
                                maxWidth: 520
                            )
                    }

                    if isMarkdownPreviewSplitVisible {
                        iOSPaneDivider
                        markdownPreviewSplitPane
                    } else if isJSONPreviewSplitVisible {
                        iOSPaneDivider
                        jsonPreviewSplitPane
                    } else if isYAMLPreviewSplitVisible {
                        iOSPaneDivider
                        yamlPreviewSplitPane
                    } else if isWebPreviewSplitVisible {
                        iOSPaneDivider
                        webPreviewSplitPane
                    } else if isImagePreviewSplitVisible {
                        iOSPaneDivider
                        imagePreviewSplitPane
                    } else if isPDFPreviewSplitVisible {
                        iOSPaneDivider
                        pdfPreviewSplitPane
                    }

                    if isMarkdownProjectPreviewVisible && markdownProjectPreviewPlacement == .trailing && usesRegularIOSLayout {
                        iOSPaneDivider
                        markdownProjectPreviewPanel
                            .frame(
                                minWidth: 240,
                                idealWidth: IOSAdaptiveLayoutPolicy.secondaryPaneIdealWidth(containerWidth: liveContainerWidth),
                                maxWidth: 520
                            )
                    }
                }
                .modifier(IOSHingeSplitReaderModifier(
                    paneWidth: $hingeSplitPreviewPaneWidth,
                    trailingInset: previewSplitPaneTrailingInset
                ))
            )
        }
#endif

        let content = HStack(spacing: 0) {
#if !os(macOS)
            if showProjectStructureSidebar && projectNavigatorPlacement == .leading && !brainDumpLayoutEnabled && !focusModeEnabled && usesRegularIOSLayout {
                projectStructureSidebarPanel
                projectSidebarResizeHandle
            }
#endif

            editorAndPreview

#if !os(macOS)
            if showProjectStructureSidebar && projectNavigatorPlacement == .trailing && !brainDumpLayoutEnabled && !focusModeEnabled && usesRegularIOSLayout {
                projectSidebarResizeHandle
                projectStructureSidebarPanel
            }
#endif
        }
#if os(iOS)
        .onGeometryChange(for: CGFloat.self) { $0.size.width } action: { width in
            if abs(phoneLandscapeLayoutWidth - width) > 0.5 {
                phoneLandscapeLayoutWidth = width
            }
        }
#endif
        .background(
            Group {
                if brainDumpLayoutEnabled && enableTranslucentWindow {
                    Color.clear.background(editorSurfaceBackgroundStyle)
                } else {
#if os(macOS)
                    if enableTranslucentWindow {
                        Color.clear.background(macInterPaneBackgroundStyle)
                    } else {
                        Color.clear
                    }
#elseif os(iOS) || os(visionOS)
                    Color.clear.background(editorSurfaceBackgroundStyle)
#else
                    Color.clear
#endif
                }
            }
        )
        .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .topLeading)

#if os(iOS) || os(visionOS)
        // iPad runs edge to edge at the bottom whether its toolbar is on top or bottom.
        let bottomUnderlayContent = (usesIOSBottomToolbar || usesIPadTopToolbar)
            ? (isIPadKeyboardShortcutBarOnly
                ? AnyView(content.ignoresSafeArea([.container, .keyboard], edges: .bottom))
                : AnyView(content.ignoresSafeArea(.container, edges: .bottom)))
            : AnyView(content)
        let contentWithTopChrome = useIOSUnifiedTopHost && !usesAppOwnedIOSSplitChromeLayout
            ? AnyView(
                bottomUnderlayContent.safeAreaInset(edge: .top, spacing: 0) {
                    if usesAppOwnedIOSSplitChromeLayout {
                        iOSUnifiedDocumentChromeHost
                    } else {
                        iOSUnifiedTopChromeHost
                    }
                }
                .modifier(IPhoneFullWidthModifier())
            )
            : bottomUnderlayContent
#else
        let contentWithTopChrome = AnyView(content)
#endif

        let withEvents = withTypingEvents(
            withCommandEvents(
                withBaseEditorEvents(contentWithTopChrome)
            )
        )

        let eventAwareContentBase = AnyView(
            withEvents
        .background(
            GeometryReader { proxy in
                Color.clear.preference(key: ContentViewWidthPreferenceKey.self, value: proxy.size.width)
            }
        )
        .onPreferenceChange(ContentViewWidthPreferenceKey.self) { newValue in
            liveContainerWidth = newValue
        }
        .task {
            // Model publication belongs to the view's task, not its synchronous
            // installation callback (which can be inside a hosting-view update).
            guard !Task.isCancelled else { return }
            refreshMarkdownProjectPreview()
            if shouldAutomaticallyPresentMarkdownProjectPreview {
                presentMarkdownProjectPreviewIfAvailable()
            }
        }
        .task(id: secondaryContentRequest) {
            let request = secondaryContentRequest
            if secondaryContentContext != request.context {
                secondaryContentContext = request.context
                activeDelimitedCell = nil
                syncSecondaryViewModesForCurrentTab()
                // Normalizing the mode changes the request. Its replacement task
                // owns the refresh, so no parser starts with the previous tab's mode.
                guard secondaryContentRequest == request else { return }
            }
            guard !Task.isCancelled else { return }
            clearSecondaryContentViews()
            refreshSecondaryContentViewsIfNeeded()
            if let tabID = viewModel.selectedTabID {
                EditorPerformanceMonitor.shared.markTOCUpdated(tabID: tabID)
            }
        }
        .onChange(of: EditorDocumentFileContext(owner: ObjectIdentifier(viewModel), fileURL: viewModel.selectedTab?.fileURL)) { previous, selected in
            guard previous.owner == selected.owner else { return }
            openAutomaticPreviewIfNeeded()
#if os(macOS)
            applyDefaultMarkdownPreviewOpenMode()
#endif
        }
        .onChange(of: projectNavigationObservationSnapshot) { _, snapshot in
            refreshMarkdownProjectPreview()
            if snapshot.indexReady, shouldAutomaticallyPresentMarkdownProjectPreview {
                presentMarkdownProjectPreviewIfAvailable()
            }
        }
        .onChange(of: previewObservationSnapshot) { _, snapshot in
            if !snapshot.projectEnabled {
                isMarkdownProjectPreviewPresented = false
            }
            refreshMarkdownProjectPreview()
        }
        .onDisappear {
            cancelSecondaryContentTasks()
            cancelMarkdownProjectPreviewRefresh(windowDisappeared: true)
        }
        .onChange(of: enableTranslucentWindow) { _, newValue in
            applyWindowTranslucency(newValue)
            // Force immediate recolor when translucency changes so syntax highlighting stays visible.
#if !os(macOS)
            highlightRefreshToken &+= 1
#endif
        }
#if !os(macOS)
        .onChange(of: settingsThemeHexOverridesData) { _, _ in
            applyWindowTranslucency(enableTranslucentWindow)
            highlightRefreshToken &+= 1
        }
#endif
        )
#if os(iOS) || os(visionOS)
        let eventAwareContent = AnyView(
            applyingKeyboardAccessoryHandlers(to: eventAwareContentBase)
        .onChange(of: showSettingsSheet) { _, isPresented in
            if isPresented {
#if os(iOS) || os(visionOS)
                if usesRegularIOSLayout {
                    settingsSheetDetent = .large
                }
#endif
                if previousKeyboardAccessoryVisibility == nil {
                    previousKeyboardAccessoryVisibility = showKeyboardAccessoryBarIOS
                }
                showKeyboardAccessoryBarIOS = false
            } else if let previousKeyboardAccessoryVisibility {
                showKeyboardAccessoryBarIOS = previousKeyboardAccessoryVisibility
                self.previousKeyboardAccessoryVisibility = nil
            }
        }
        .onReceive(NotificationCenter.default.publisher(for: .editorFocusDidChange)) { notif in
            let isFocused = (notif.object as? Bool) ?? false
            isPhoneEditorFocused = isFocused
            if isFocused {
                isPhoneToolbarExpanded = false
                cancelPhoneStatusAutoCollapse()
                isPhoneStatusBarExpanded = false
            } else {
                cancelPhoneStatusAutoCollapse()
            }
        }
        .onReceive(NotificationCenter.default.publisher(for: .editorUserDidScroll)) { notif in
            guard usesIOSBottomToolbar || usesIPadTopToolbar,
                  let documentID = (notif.userInfo?[EditorCommandUserInfo.documentID] as? String).flatMap(UUID.init(uuidString:)),
                  documentID == viewModel.selectedTab?.id,
                  let scrollingDown = notif.userInfo?[EditorCommandUserInfo.scrollingDown] as? Bool else { return }
            if usesIPadChrome {
                if isIPadTabBarCollapsed != scrollingDown {
                    withAnimation(.snappy(duration: 0.22)) {
                        isIPadTabBarCollapsed = scrollingDown
                    }
                }
                if usesIPadTopToolbar, scrollingDown, !isIPadTopToolbarCollapsed {
                    withAnimation(.snappy(duration: 0.22)) {
                        isIPadTopToolbarCollapsed = true
                    }
                }
                if !usesIPadBottomToolbar { return }
            }
            isPhoneBottomToolbarMinimized = scrollingDown
            if scrollingDown {
                cancelPhoneStatusAutoCollapse()
                isPhoneStatusBarExpanded = false
            }
        }
        .onReceive(NotificationCenter.default.publisher(for: UIResponder.keyboardWillShowNotification)) { notif in
            isPhoneToolbarExpanded = false
            updateIPadKeyboardShortcutBarState(notif)
            handlePhoneKeyboardVisibilityChange(isVisible: true)
        }
        .onReceive(NotificationCenter.default.publisher(for: UIResponder.keyboardWillChangeFrameNotification)) { notif in
            updateIPadKeyboardShortcutBarState(notif)
        }
        .onReceive(NotificationCenter.default.publisher(for: UIResponder.keyboardWillHideNotification)) { _ in
            isIPadKeyboardShortcutBarOnly = false
            handlePhoneKeyboardVisibilityChange(isVisible: false)
        }
        .onChange(of: mobileEditingStatusPresetEnabled) { _, isEnabled in
            guard !isEnabled else { return }
            cancelPhoneStatusAutoCollapse()
            isPhoneStatusBarExpanded = false
        }
        )
#elseif os(macOS)
        let eventAwareContent = AnyView(
            eventAwareContentBase
        .onChange(of: macTranslucencyModeRaw) { _, _ in
            // Keep all chrome/background surfaces in lockstep when mode changes.
            applyWindowTranslucency(enableTranslucentWindow)
        }
        .onChange(of: opaqueEditorSurfaceMac) { _, _ in
            applyWindowTranslucency(enableTranslucentWindow)
        }
        .onChange(of: colorScheme) { _, _ in
            applyWindowTranslucency(enableTranslucentWindow)
        }
        )
#else
        let eventAwareContent = AnyView(eventAwareContentBase)
#endif

        return eventAwareContent
#if os(macOS)
        .modifier(MacDocumentToolbarModifier(contentView: self))
#else
        .toolbar {
            editorToolbarContent
        }
#endif
#if os(iOS)
        .toolbarBackground(.hidden, for: .bottomBar)
        .sheet(
            isPresented: Binding(
                get: {
                    usesCompactIOSLayout && isMarkdownProjectPreviewVisible
                },
                set: { isPresented in
                    if !isPresented {
                        isMarkdownProjectPreviewPresented = false
                    }
                }
            )
        ) {
            markdownProjectPreviewPanel
                .frame(maxWidth: .infinity, maxHeight: .infinity)
                .presentationDetents([.large])
                .presentationDragIndicator(.visible)
        }
#endif
        .modifier(
            DroppedFileProgressOverlayModifier(
                isLoading: droppedFileLoadInProgress,
                isDeterminate: droppedFileProgressDeterminate,
                progress: droppedFileLoadProgress,
                label: droppedFileLoadLabel,
                percentText: importProgressPercentText,
                topPadding: brainDumpLayoutEnabled ? 12 : 50
            )
        )
#if os(iOS) || os(visionOS)
        .modifier(
            MobileFloatingStatusOverlayModifier(
                showsStatus: IOSFloatingStatusPolicy.isVisible(
                    brainDumpLayoutEnabled: brainDumpLayoutEnabled,
                    shouldPinToTop: shouldPinFloatingStatusToTop,
                    findPresented: showFindReplace,
                    pinnedPresentation: false,
                    phoneToolbarMinimized: usesIOSBottomToolbar && isPhoneBottomToolbarMinimized
                ),
                centered: usesIOSBottomToolbar,
                bottomInset: {
#if os(iOS)
                    IOSFloatingStatusPolicy.bottomInset(
                        isPhone: UIDevice.current.userInterfaceIdiom == .phone,
                        keyboardVisible: isPhoneSoftwareKeyboardVisible,
                        // The phone overlay shows Hide Keyboard even with the snippet bar off.
                        accessoryBarShown: true,
                        accessoryBarHeight: EditorInputTextView.keyboardToolbarHeight
                    )
#else
                    0
#endif
                }(),
                status: AnyView(floatingStatusPill),
                bottomToolbar: { width in mobileBottomToolbarOverlay(availableWidth: width) },
                verticalToolbar: { length in mobileVerticalToolbarOverlay(availableLength: length) }
            )
        )
#endif
        .onChange(of: currentLanguage) { _, newLanguage in
            if !isPreviewSupportedDocument, isPreviewVisible {
                closeCurrentPreview()
            }
        }
#if os(macOS)
        .tint(NeonUIStyle.accentBlue)
#else
        .toolbarBackground(
            (enableTranslucentWindow || visionOSSystemGlassEnabled)
            ? AnyShapeStyle(.ultraThinMaterial)
            : AnyShapeStyle(Color.clear),
            for: ToolbarPlacement.navigationBar
        )
#endif
    }

    private var largeFileLoadingPlaceholder: some View {
        VStack(spacing: 14) {
            ProgressView()
                .controlSize(.large)
            Text("Preparing large file")
                .font(.headline)
            Text("Deferred open mode keeps first paint lightweight and installs the document in chunks.")
                .font(.subheadline)
                .foregroundStyle(.secondary)
                .multilineTextAlignment(.center)
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity)
        .padding(24)
        .accessibilityElement(children: .combine)
        .accessibilityLabel("Preparing large file")
        .accessibilityValue("Deferred open mode is loading the editor content")
    }

}

private extension View {
    @ViewBuilder
    func externalFileConflictPrompt<Actions: View, Message: View>(
        _ title: LocalizedStringKey, isPresented: Binding<Bool>,
        @ViewBuilder actions: () -> Actions,
        @ViewBuilder message: () -> Message
    ) -> some View {
#if os(macOS)
        // A confirmation popover disappears when startup changes the selected
        // window. A file-conflict decision belongs to a persistent window sheet.
        alert(title, isPresented: isPresented, actions: actions, message: message)
#else
        confirmationDialog(title, isPresented: isPresented, titleVisibility: .visible,
                           actions: actions, message: message)
#endif
    }
}
