import SwiftUI
import Foundation
import UniformTypeIdentifiers

/// Presentation is view-local: framework dismissal must never publish through
/// the purchase manager. A replacement waits until the visible alert closes.
struct SupportStatusAlertPresentation {
    var isPresented = false
    private(set) var message: String?
    private var pendingMessage: String?

    mutating func receive(_ value: String?) {
        guard let value else {
            message = nil
            pendingMessage = nil
            isPresented = false
            return
        }
        if isPresented {
            pendingMessage = value == message ? nil : value
        } else {
            message = value
            pendingMessage = nil
            isPresented = true
        }
    }

    mutating func didDismiss() {
        guard !isPresented else { return }
        message = nil
        if let pendingMessage {
            receive(pendingMessage)
        }
    }
}

// MARK: - Settings Preference Schema

/// Preference keys shared by Settings, the editor shell, and native editor bridges.
/// Keep stored values stable; migrate every consumer before renaming a key.
enum SettingsPreferenceKey {
    nonisolated static let activeTab = "SettingsActiveTab"
    static let editorFontName = "SettingsEditorFontName"
    static let useSystemFont = "SettingsUseSystemFont"
    static let editorFontSize = "SettingsEditorFontSize"
    static let lineHeight = "SettingsLineHeight"
    static let letterSpacing = "SettingsLetterSpacing"
    static let showWelcomeTourAutomatically = "SettingsShowWelcomeTourAutomatically"
    static let editorAgentAllowPrivateCloudCompute = "EditorAgentAllowPrivateCloudCompute"
    static let lineWrapEnabled = "SettingsLineWrapEnabled"
    nonisolated static let pythonInterpreterPath = "SettingsPythonInterpreterPath"
    static let showLineNumbers = "SettingsShowLineNumbers"
    static let showInvisibleCharacters = "SettingsShowInvisibleCharacters"
    static let indentStyle = "SettingsIndentStyle"
    static let indentWidth = "SettingsIndentWidth"
    static let autocorrectionEnabled = "SettingsAutocorrectionEnabled"
    static let autocapitalizationEnabled = "SettingsAutocapitalizationEnabled"
    static let spellCheckingEnabled = "SettingsSpellCheckingEnabled"
    static let writingAssistanceMode = "SettingsWritingAssistanceMode"
    static let themeName = "SettingsThemeName"
    static let themeHexOverrides = "SettingsThemeHexOverrides"
    static let savedCustomThemes = "SavedCustomThemesData"
    static let themeColorIntensity = "SettingsThemeColorIntensity"
    static let themeBoldKeywords = "SettingsThemeBoldKeywords"
    static let themeItalicComments = "SettingsThemeItalicComments"
    static let themeUnderlineLinks = "SettingsThemeUnderlineLinks"
    static let themeBoldMarkdownHeadings = "SettingsThemeBoldMarkdownHeadings"
    static let markdownProjectPreviewEnabled = "MarkdownProjectPreviewEnabledV1"
    static let markdownProjectPreviewMode = "MarkdownProjectPreviewModeV1"
    static let markdownProjectPreviewContentFilter = "MarkdownProjectPreviewContentFilterV1"
    static let markdownProjectPreviewPlacement = "MarkdownProjectPreviewPlacementV1"
    static let markdownProjectPreviewSortOrder = "MarkdownProjectPreviewSortOrderV1"
    static let markdownPreviewSynchronousScroll = "MarkdownPreviewSynchronousScrollV1"
    static let markdownPreviewDefaultMode = "MarkdownPreviewDefaultOpenModeV1"
    /// Mac only: the floating Markdown formatting bar over the editor. Off by
    /// default; the window toolbar's Markdown Formatting menu is always there.
    static let markdownFloatingFormattingBarMac = "MarkdownFloatingFormattingBarMacV1"
    /// What Up and Down Arrow do while Line Wrap is on.
    nonisolated static let wrappedLineArrowNavigation = "SettingsWrappedLineArrowNavigation"
}

/// Where Up and Down Arrow move the caret while Line Wrap is on. Without
/// wrapping every line is one row, so both choices behave the same.
enum WrappedLineArrowNavigation: String, CaseIterable, Identifiable {
    /// The next numbered line in the file, skipping the wrapped rows.
    case lineNumber
    /// The next row on screen, inside the same wrapped line where it continues.
    case visualRow

    nonisolated static let defaultValue: WrappedLineArrowNavigation = .lineNumber

    var id: String { rawValue }

    var title: String {
        switch self {
        case .lineNumber: return NSLocalizedString("Next Line Number", comment: "Arrow key movement in wrapped lines")
        case .visualRow: return NSLocalizedString("Next Visual Row", comment: "Arrow key movement in wrapped lines")
        }
    }

    nonisolated static func current(_ defaults: UserDefaults = .standard) -> WrappedLineArrowNavigation {
        defaults.string(forKey: SettingsPreferenceKey.wrappedLineArrowNavigation)
            .flatMap(WrappedLineArrowNavigation.init(rawValue:)) ?? defaultValue
    }
}

/// A goal column that survives a run of Up/Down presses, so a short line in
/// between does not pull the caret to the left for the rest of the run.
struct LogicalLineVerticalMove: Equatable {
    /// The caret this move produced; a later move from elsewhere starts fresh.
    var caret: Int
    var goalColumn: Int

    /// The column to aim for when moving from `caret` that sits at `column`.
    static func goalColumn(after previous: LogicalLineVerticalMove?, caret: Int, column: Int) -> Int {
        guard let previous, previous.caret == caret else { return column }
        return previous.goalColumn
    }

    /// The offset inside the target line: the goal column, or the line end
    /// before its line break when the line is shorter.
    static func targetOffset(lineStart: Int, lineText: String, goalColumn: Int) -> Int {
        let units = Array(lineText.utf16)
        var length = units.count
        while length > 0, units[length - 1] == 10 || units[length - 1] == 13 { length -= 1 }
        var column = min(max(0, goalColumn), length)
        // Never land between the halves of a surrogate pair.
        if column > 0, column < length, UTF16.isTrailSurrogate(units[column]) { column -= 1 }
        return lineStart + column
    }
}

#if os(macOS)
/// Routes Settings navigation without making every editor window observe tab changes.
enum MacSettingsTabRoute {
    static let didRequestTab = Notification.Name("NeonSettingsDidRequestTab")

    @discardableResult
    static func request(
        _ tab: String,
        defaults: UserDefaults = .standard,
        notificationCenter: NotificationCenter = .default
    ) -> String {
        notificationCenter.post(name: didRequestTab, object: tab)
        // Keep navigation on the current event cycle. A direct UserDefaults
        // write synchronously wakes every AppStorage observer before SwiftUI can
        // display the requested pane. The writer preserves immediate reads and
        // coalesces persistence away from the interaction path.
        EditorPreferenceWriter.shared.set(
            .string(tab),
            forKey: SettingsPreferenceKey.activeTab,
            defaults: defaults
        )
        return tab
    }
}
#endif

enum WelcomeTourPresentationPolicy {
    static func shouldPresentAutomatically(
        isEnabled: Bool,
        isNormalLaunch: Bool,
        hasSeenTour: Bool,
        seenRelease: String,
        currentRelease: String
    ) -> Bool {
        isEnabled && isNormalLaunch && (!hasSeenTour || seenRelease != currentRelease)
    }
}

enum EditorWritingAssistanceMode: String, CaseIterable, Identifiable {
    case automatic
    case custom

    var id: String { rawValue }
    var title: String { self == .automatic ? "Automatic" : "Custom" }
}

struct EditorWritingAssistanceProfile: Equatable {
    let autocorrection: Bool
    let autocapitalization: Bool
    let spellChecking: Bool

    static func resolved(language: String, defaults: UserDefaults = .standard) -> Self {
        let custom = Self(
            autocorrection: defaults.bool(forKey: SettingsPreferenceKey.autocorrectionEnabled),
            autocapitalization: defaults.bool(forKey: SettingsPreferenceKey.autocapitalizationEnabled),
            spellChecking: defaults.bool(forKey: SettingsPreferenceKey.spellCheckingEnabled)
        )
        guard defaults.string(forKey: SettingsPreferenceKey.writingAssistanceMode)
                != EditorWritingAssistanceMode.custom.rawValue else {
            return custom
        }

        let proseLanguages: Set<String> = [
            "plain text", "plaintext", "text", "markdown", "md", "rich text"
        ]
        let isProse = proseLanguages.contains(language.trimmingCharacters(in: .whitespacesAndNewlines).lowercased())
        return Self(
            autocorrection: isProse,
            autocapitalization: isProse,
            spellChecking: isProse
        )
    }
}

// MARK: - Theme JSON Caches

// Settings redraw frequently while sliders and pickers change; cache decoded theme blobs by data signature.
enum SettingsThemeJSONCache {
    private struct State: Sendable {
        var customThemesSignature: Int = 0
        var customThemes: [String: [String: String]] = [:]
        var sortedCustomThemeNames: [String] = []
        var hexOverridesSignature: Int = 0
        var hexOverrides: [String: [String: String]] = [:]
    }

    nonisolated private static let state = NVELock(State())

    nonisolated static func customThemes(from data: Data) -> [String: [String: String]] {
        let signature = data.count ^ data.hashValue
        return state.withLock { state in
            if signature == state.customThemesSignature { return state.customThemes }
            let decoded = (try? JSONDecoder().decode([String: [String: String]].self, from: data)) ?? [:]
            state.customThemesSignature = signature
            state.customThemes = decoded
            state.sortedCustomThemeNames = decoded.keys.sorted()
            return decoded
        }
    }

    nonisolated static func customThemeNames(from data: Data) -> [String] {
        _ = customThemes(from: data)
        return state.withLock { $0.sortedCustomThemeNames }
    }

    nonisolated static func hexOverrides(from data: Data) -> [String: [String: String]] {
        let signature = data.count ^ data.hashValue
        return state.withLock { state in
            if signature == state.hexOverridesSignature { return state.hexOverrides }
            let decoded = (try? JSONDecoder().decode([String: [String: String]].self, from: data)) ?? [:]
            state.hexOverridesSignature = signature
            state.hexOverrides = decoded
            return decoded
        }
    }
}

// MARK: - Custom Theme Import and Export

struct EditorThemeArchive: Codable, Equatable {
    let version: Int
    let themes: [String: [String: String]]
}

enum EditorThemeArchiveError: LocalizedError {
    case invalidFile
    case unsupportedVersion
    case invalidTheme

    var errorDescription: String? {
        switch self {
        case .invalidFile:
            return NSLocalizedString("The selected file is not a Neon Vision Editor theme archive.", comment: "Theme import error")
        case .unsupportedVersion:
            return NSLocalizedString("This theme archive uses an unsupported format version.", comment: "Theme import error")
        case .invalidTheme:
            return NSLocalizedString("The archive contains an invalid theme name or color value.", comment: "Theme import error")
        }
    }
}

enum EditorThemeArchiveCodec {
    private static let maximumArchiveBytes = 1_000_000
    private static let maximumThemeCount = 100
    private static let allowedColorKeys: Set<String> = [
        "text", "background", "backgroundLight", "backgroundDark", "cursor", "selection",
        "keyword", "string", "number", "comment", "type", "builtin", "property"
    ]

    static func encode(themes: [String: [String: String]]) throws -> Data {
        try JSONEncoder.prettyPrinted.encode(EditorThemeArchive(version: 1, themes: themes))
    }

    static func decode(_ data: Data, builtInThemeNames: Set<String>) throws -> [String: [String: String]] {
        guard !data.isEmpty, data.count <= maximumArchiveBytes,
              let archive = try? JSONDecoder().decode(EditorThemeArchive.self, from: data) else {
            throw EditorThemeArchiveError.invalidFile
        }
        guard archive.version == 1 else {
            throw EditorThemeArchiveError.unsupportedVersion
        }
        guard !archive.themes.isEmpty, archive.themes.count <= maximumThemeCount else {
            throw EditorThemeArchiveError.invalidTheme
        }

        for (name, colors) in archive.themes {
            let trimmedName = name.trimmingCharacters(in: .whitespacesAndNewlines)
            guard trimmedName == name,
                  !trimmedName.isEmpty,
                  trimmedName.count <= 80,
                  !builtInThemeNames.contains(where: {
                      $0.caseInsensitiveCompare(trimmedName) == .orderedSame
                  }),
                  !colors.isEmpty else {
                throw EditorThemeArchiveError.invalidTheme
            }
            for (key, value) in colors {
                guard allowedColorKeys.contains(key), isHexColor(value) else {
                    throw EditorThemeArchiveError.invalidTheme
                }
            }
        }
        return archive.themes
    }

    private static func isHexColor(_ value: String) -> Bool {
        guard value.first == "#", value.count == 7 || value.count == 9 else { return false }
        return value.dropFirst().allSatisfy(\.isHexDigit)
    }
}

struct EditorThemeArchiveDocument: FileDocument {
    static var readableContentTypes: [UTType] { [.json] }

    let data: Data

    init(data: Data) {
        self.data = data
    }

    init(configuration: ReadConfiguration) throws {
        guard let data = configuration.file.regularFileContents else {
            throw EditorThemeArchiveError.invalidFile
        }
        self.data = data
    }

    func fileWrapper(configuration: WriteConfiguration) throws -> FileWrapper {
        FileWrapper(regularFileWithContents: data)
    }
}

private extension JSONEncoder {
    static var prettyPrinted: JSONEncoder {
        let encoder = JSONEncoder()
        encoder.outputFormatting = [.prettyPrinted, .sortedKeys]
        return encoder
    }
}

// MARK: - Settings Layout

struct SettingsFlowLayout: Layout {
    var spacing: CGFloat
    var rowSpacing: CGFloat

    func sizeThatFits(proposal: ProposedViewSize, subviews: Subviews, cache: inout ()) -> CGSize {
        let rows = flowRows(proposal: proposal, subviews: subviews)
        let width = rows.map(\.width).max() ?? 0
        let height = rows.reduce(CGFloat.zero) { $0 + $1.height } + rowSpacing * CGFloat(max(0, rows.count - 1))
        return CGSize(width: width, height: height)
    }

    func placeSubviews(in bounds: CGRect, proposal: ProposedViewSize, subviews: Subviews, cache: inout ()) {
        let rows = flowRows(proposal: ProposedViewSize(width: bounds.width, height: proposal.height), subviews: subviews)
        var y = bounds.minY
        for row in rows {
            var x = bounds.minX
            for item in row.items {
                subviews[item.index].place(at: CGPoint(x: x, y: y + (row.height - item.size.height) / 2), proposal: ProposedViewSize(item.size))
                x += item.size.width + spacing
            }
            y += row.height + rowSpacing
        }
    }

    private func flowRows(proposal: ProposedViewSize, subviews: Subviews) -> [FlowRow] {
        let maxWidth = proposal.width ?? .greatestFiniteMagnitude
        var rows: [FlowRow] = []
        var current = FlowRow()
        for index in subviews.indices {
            let size = subviews[index].sizeThatFits(.unspecified)
            let proposedWidth = current.items.isEmpty ? size.width : current.width + spacing + size.width
            if proposedWidth > maxWidth, !current.items.isEmpty {
                rows.append(current)
                current = FlowRow()
            }
            current.append(index: index, size: size, spacing: spacing)
        }
        if !current.items.isEmpty { rows.append(current) }
        return rows
    }

    private struct FlowItem { let index: Int; let size: CGSize }
    private struct FlowRow {
        var items: [FlowItem] = []
        var width: CGFloat = 0
        var height: CGFloat = 0
        mutating func append(index: Int, size: CGSize, spacing: CGFloat) {
            width += items.isEmpty ? size.width : spacing + size.width
            height = max(height, size.height)
            items.append(FlowItem(index: index, size: size))
        }
    }
}
