import SwiftUI
import StoreKit
import UniformTypeIdentifiers
#if os(macOS)
import AppKit
#endif
#if canImport(CoreText)
import CoreText
#endif
#if canImport(UIKit)
import UIKit
#endif

struct NeonSettingsView: View {
    struct SettingsTabPage: View {
        let title: String
        let systemImage: String
        let tag: String
        let selectedTag: String
        let content: () -> AnyView

        var body: some View {
#if os(macOS)
            // A Settings scene derives its window geometry from every real tab
            // pane. Replacing inactive panes with zero-sized placeholders breaks
            // the native preference-window sizing contract.
            content()
                .tabItem { Label(title, systemImage: systemImage) }
                .tag(tag)
#else
            Group {
                if tag == selectedTag {
                    content()
                } else {
                    Color.clear
                }
            }
                .tabItem { Label(title, systemImage: systemImage) }
                .tag(tag)
#endif
        }
    }

    // MARK: - Stored Configuration

    // `@AppStorage` is the durable preference schema shared with ContentView and the
    // native editor bridges. Keep document/window state out of this list, preserve a
    // key's default when adding consumers, and migrate every reader before renaming.

    fileprivate static let defaultSettingsTab = "general"
    private static var cachedEditorFonts: [String] = []
    let supportsTranslucency: Bool
    @Environment(EditorViewModel.self) private var editorViewModel
    @Environment(\.purchase) private var purchase
    @EnvironmentObject private var supportPurchaseManager: SupportPurchaseManager
    @EnvironmentObject private var appUpdateManager: AppUpdateManager
    @Environment(\.horizontalSizeClass) private var horizontalSizeClass
    @Environment(\.colorScheme) private var systemColorScheme
    @Environment(\.accessibilityReduceTransparency) private var reduceTransparency
    @Environment(\.openURL) private var openURL
    @Environment(\.scenePhase) private var scenePhase
#if os(iOS) || os(visionOS)
    @Environment(\.dismiss) private var dismiss
#endif
    @AppStorage(SettingsPreferenceKey.editorFontName) private var editorFontName: String = ""
    @AppStorage(SettingsPreferenceKey.useSystemFont) private var useSystemFont: Bool = false
    @AppStorage(SettingsPreferenceKey.editorFontSize) private var editorFontSize: Double = 14
    @AppStorage(SettingsPreferenceKey.lineHeight) private var lineHeight: Double = 1.0
    @AppStorage(SettingsPreferenceKey.letterSpacing) private var letterSpacing: Double = 0
    @AppStorage("SettingsAppearance") private var appearance: String = "system"
    @AppStorage("SettingsAppLanguageCode") private var appLanguageCode: String = "system"
    @AppStorage("SettingsToolbarSymbolsColorMac") private var toolbarSymbolsColorMacRaw: String = "blue"
    @AppStorage("ToolbarCollapsed") private var isToolbarCollapsed: Bool = false
#if os(iOS) || os(visionOS)
    @AppStorage("EnableTranslucentWindow") private var translucentWindow: Bool = true
#else
    @AppStorage("EnableTranslucentWindow") private var translucentWindow: Bool = false
#endif
    @AppStorage("SettingsMacTranslucencyMode") private var macTranslucencyModeRaw: String = "balanced"
    @AppStorage("SettingsOpaqueEditorSurfaceMac") private var opaqueEditorSurfaceMac: Bool = true
    @AppStorage(AppearanceThemeCloudSync.enabledKey) private var iCloudAppearanceThemeSyncEnabled: Bool = false
    @AppStorage(AppearanceThemeCloudSync.statusKey) private var iCloudAppearanceThemeSyncStatus: String = AppearanceThemeCloudSync.currentStatus
    @AppStorage("SettingsReopenLastSession") private var reopenLastSession: Bool = true
    @AppStorage("SettingsOpenWithBlankDocument") private var openWithBlankDocument: Bool = true
    @AppStorage("SettingsShowRecentFilesOnEmptyDocuments") private var showRecentFilesOnEmptyDocuments: Bool = true
    @AppStorage(SettingsPreferenceKey.showWelcomeTourAutomatically) private var showWelcomeTourAutomatically: Bool = true
    @AppStorage(SettingsPreferenceKey.editorAgentAllowPrivateCloudCompute) private var editorAgentAllowPrivateCloudCompute: Bool = false
    @AppStorage("SettingsShareImportsAutoOpen") private var shareImportsAutoOpen: Bool = true
#if os(macOS)
    @AppStorage("SettingsShowMenuBarIconMac") private var showMenuBarIconMac: Bool = true
    @AppStorage("SettingsOpenFilesOnCurrentDesktop") private var openFilesOnCurrentDesktop = false
    @AppStorage("SettingsToolbarUseCustomMac") private var toolbarUseCustomMac: Bool = false
    @AppStorage("SettingsToolbarCustomIDsMac") private var toolbarCustomIDsMac: String = ""
    @AppStorage("SettingsToolbarPresetMac") private var toolbarPresetMacRaw: String = ToolbarPreset.standard.rawValue
#endif
    @AppStorage("SettingsDefaultNewFileLanguage") private var defaultNewFileLanguage: String = "plain"
    @AppStorage(SettingsPreferenceKey.pythonInterpreterPath) private var pythonInterpreterPath: String = ""
    @AppStorage("SettingsConfirmCloseDirtyTab") private var confirmCloseDirtyTab: Bool = true
    @AppStorage("SettingsConfirmClearEditor") private var confirmClearEditor: Bool = true
    @AppStorage("SettingsRecoverUnsavedDrafts") private var recoverUnsavedDrafts: Bool = true
    @AppStorage("SettingsRemoteSessionsEnabled") private var remoteSessionsEnabled: Bool = false
    @AppStorage("SettingsRemoteHost") private var remoteHost: String = ""
    @AppStorage("SettingsRemoteUsername") private var remoteUsername: String = ""
    @AppStorage("SettingsRemotePort") private var remotePort: Int = 22
    @AppStorage("SettingsRemotePreparedTarget") private var remotePreparedTarget: String = ""
    @AppStorage(AppUpdateManager.autoCheckEnabledKey) private var autoCheckForUpdates: Bool = true
    @AppStorage(AppUpdateManager.updateIntervalKey) private var updateCheckIntervalRaw: String = AppUpdateCheckInterval.daily.rawValue

    @AppStorage(SettingsPreferenceKey.showLineNumbers) private var showLineNumbers: Bool = true
    @AppStorage("SettingsHighlightCurrentLine") private var highlightCurrentLine: Bool = false
    @AppStorage("SettingsHighlightMatchingBrackets") private var highlightMatchingBrackets: Bool = false
    @AppStorage("SettingsShowIndentationGuides") private var showIndentationGuides: Bool = false
    @AppStorage("SettingsColumnGuide") private var columnGuide: Int = 0
    @AppStorage("SettingsShowScopeGuides") private var showScopeGuides: Bool = false
    @AppStorage("SettingsHighlightScopeBackground") private var highlightScopeBackground: Bool = false
    @AppStorage(SettingsPreferenceKey.lineWrapEnabled) private var lineWrapEnabled: Bool = true
    @AppStorage(SettingsPreferenceKey.showInvisibleCharacters) private var showInvisibleCharacters: Bool = false
#if os(macOS)
    @AppStorage("SettingsDelimitedTableViewEnabled") private var delimitedTableViewEnabled: Bool = true
#endif
    @AppStorage(SettingsPreferenceKey.indentStyle) private var indentStyle: String = "spaces"
    @AppStorage(SettingsPreferenceKey.indentWidth) private var indentWidth: Int = 4
    @AppStorage("SettingsStatusBarShowCursor") private var statusBarShowCursor: Bool = true
    @AppStorage("SettingsStatusBarShowLineCount") private var statusBarShowLineCount: Bool = true
    @AppStorage("SettingsStatusBarShowWordCount") private var statusBarShowWordCount: Bool = true
    @AppStorage("SettingsStatusBarShowEncoding") private var statusBarShowEncoding: Bool = true
    @AppStorage("SettingsStatusBarShowLineEndings") private var statusBarShowLineEndings: Bool = true
    @AppStorage("SettingsStatusBarShowIndentation") private var statusBarShowIndentation: Bool = true
    @AppStorage("SettingsStatusBarShowSelection") private var statusBarShowSelection: Bool = true
    @AppStorage("SettingsStatusBarShowFileSize") private var statusBarShowFileSize: Bool = false
    @AppStorage("SettingsStatusBarShowGit") private var statusBarShowGit: Bool = true
    @AppStorage("SettingsAutoIndent") private var autoIndent: Bool = true
    @AppStorage("SettingsAutoCloseBrackets") private var autoCloseBrackets: Bool = false
    @AppStorage(SettingsPreferenceKey.autocorrectionEnabled) private var autocorrectionEnabled: Bool = false
    @AppStorage(SettingsPreferenceKey.autocapitalizationEnabled) private var autocapitalizationEnabled: Bool = false
    @AppStorage(SettingsPreferenceKey.spellCheckingEnabled) private var spellCheckingEnabled: Bool = false
    @AppStorage(SettingsPreferenceKey.writingAssistanceMode) private var writingAssistanceModeRaw: String =
        EditorWritingAssistanceMode.automatic.rawValue
    @AppStorage("SettingsTrimTrailingWhitespace") private var trimTrailingWhitespace: Bool = false
    @AppStorage("SettingsTrimWhitespaceForSyntaxDetection") private var trimWhitespaceForSyntaxDetection: Bool = false
    @AppStorage("EditorVimModeEnabled") private var vimModeEnabled: Bool = false
    @AppStorage("EditorVimInterceptionEnabled") private var vimInterceptionEnabled: Bool = false
    @AppStorage("SettingsProjectNavigatorPlacement") private var projectNavigatorPlacementRaw: String = ContentView.ProjectNavigatorPlacement.trailing.rawValue
    @AppStorage("SettingsTOCSidebarPlacement") private var tocSidebarPlacementRaw: String = ContentView.ProjectNavigatorPlacement.leading.rawValue
    @AppStorage(SidebarView.fontSizePreferenceKey) private var tocSidebarFontSize: Double = SidebarView.defaultFontSize
    @AppStorage("SettingsProjectSidebarDisclosureSymbolStyle") private var projectSidebarDisclosureSymbolStyleRaw: String = "chevron"
    @AppStorage("SettingsPerformancePreset") private var performancePresetRaw: String = ContentView.PerformancePreset.balanced.rawValue
    @AppStorage("SettingsLargeFileSyntaxHighlighting") private var largeFileSyntaxHighlightingRaw: String = "minimal"
    @AppStorage("SettingsLargeFileOpenMode") private var largeFileOpenModeRaw: String = "deferred"
    @AppStorage("SettingsGeneratedFileSyntaxHighlighting") private var generatedFileSyntaxHighlightingRaw: String = "automatic"
#if os(iOS) || os(visionOS)
    @AppStorage("SettingsToolbarShowSearchIOS") private var toolbarShowSearchIOS: Bool = true
    @AppStorage("SettingsToolbarShowCompareIOS") private var toolbarShowCompareIOS: Bool = true
    @AppStorage("SettingsToolbarShowEditorUtilityIOS") private var toolbarShowEditorUtilityIOS: Bool = true
    @AppStorage("SettingsToolbarShowAppearanceIOS") private var toolbarShowAppearanceIOS: Bool = true
    @AppStorage("SettingsToolbarFavoriteCountIOS") private var toolbarFavoriteCountIOS: Int = 8
    @AppStorage("SettingsToolbarShowOpenFileIOS") private var toolbarShowOpenFileIOS: Bool = true
    @AppStorage("SettingsToolbarShowUndoIOS") private var toolbarShowUndoIOS: Bool = true
    @AppStorage("SettingsToolbarShowSettingsIOS") private var toolbarShowSettingsIOS: Bool = true
    @AppStorage("SettingsToolbarShowHelpIOS") private var toolbarShowHelpIOS: Bool = true
    @AppStorage("SettingsToolbarUseCustomFiveIOS") private var toolbarUseCustomFiveIOS: Bool = false
    @AppStorage("SettingsToolbarCustomFiveIDsIOS") private var toolbarCustomFiveIDsIOS: String = ""
    @AppStorage("SettingsToolbarPresetIOS") private var toolbarPresetIOSRaw: String = ToolbarPreset.standard.rawValue
    @AppStorage("SettingsToolbarIconsBlueIOS") private var toolbarIconsBlueIOS: Bool = false
    @AppStorage("SettingsUseLiquidGlassToolbarIOS") private var shouldUseLiquidGlass: Bool = true
    @AppStorage("SettingsToolbarButtonLabelsIOS") private var toolbarButtonLabelsIOS: Bool = true
    @AppStorage("SettingsToolbarLargeSymbolsIOS") private var toolbarLargeSymbolsIOS: Bool = false
    @AppStorage("SettingsMobileEditingStatusPresetEnabled") private var mobileEditingStatusPresetEnabled: Bool = false
#endif

    @AppStorage("SettingsCompletionEnabled") private var completionEnabled: Bool = false
    @AppStorage("SettingsCompletionFromDocument") private var completionFromDocument: Bool = false
    @AppStorage("SettingsCompletionFromSyntax") private var completionFromSyntax: Bool = false
#if os(macOS)
    @AppStorage(SystemWordCompletion.enabledDefaultsKey) private var systemWordCompletionEnabled: Bool = false
    @AppStorage(CompletionHeuristics.vocabularyCompletionDefaultsKey) private var vocabularyCompletionEnabled: Bool = true
    @AppStorage(CompletionHeuristics.returnAcceptsCompletionDefaultsKey) private var returnAcceptsCompletion: Bool = false
#endif
    @AppStorage("SelectedAIModel") private var selectedAIModelRaw: String = AIModel.appleIntelligence.rawValue
    @AppStorage("OpenCodeGoModelID") private var openCodeGoModelID: String = OpenCodeGoConfig.defaultModel
    @AppStorage("CheaperInferenceModelID") private var cheaperInferenceModelID: String = CheaperInferenceConfig.defaultModel
    @AppStorage(APIRouteConfig.modelDefaultsKey) private var apiRouteModelID: String = APIRouteConfig.defaultModel
#if os(macOS)
    @State private var settingsActiveTab: String
#else
    @AppStorage(SettingsPreferenceKey.activeTab) private var settingsActiveTab: String = defaultSettingsTab
#endif
    @AppStorage("SettingsTemplateLanguage") private var settingsTemplateLanguage: String = "swift"
    // Resolve the process-wide remote store only when the selected pane reads
    // it. Its first load may hydrate SSH bookmarks from Keychain and must not
    // block opening unrelated Settings panes.
    private var remoteSessionStore: RemoteSessionStore { RemoteSessionStore.shared }
    @State private var grokAPIToken: String = ""
    @State private var openAIAPIToken: String = ""
    @State private var geminiAPIToken: String = ""
    @State private var anthropicAPIToken: String = ""
    @State private var openCodeGoAPIToken: String = ""
    @State private var cheaperInferenceAPIToken: String = ""
    @State private var apiRouteAPIToken: String = ""
    @State private var customProviderAPIToken: String = ""
    @State private var typeSafeAPIToken: String = ""
    @AppStorage(JevContextRankingConfig.enabledDefaultsKey) private var jevContextRankingEnabled = false
    @AppStorage(CustomProviderConfig.baseURLDefaultsKey) private var customProviderBaseURL: String = ""
    @AppStorage(CustomProviderConfig.modelDefaultsKey) private var customProviderModel: String = ""
    @AppStorage(CustomProviderConfig.timeoutDefaultsKey) private var customProviderTimeoutSeconds: Double = CustomProviderConfig.defaultTimeout
    @State private var customProviderConnectionStatus: String = ""
    @State private var isTestingCustomProviderConnection = false
    @State private var showSupportPurchaseDialog: Bool = false
    @State private var showDataDisclosureDialog: Bool = false
    @State private var showJevContextRankingDialog = false
#if os(macOS)
    @State private var showDefaultFileAssociationDialog: Bool = false
    @State private var defaultFileAssociationStatus: String = ""
    @State private var isSettingDefaultFileAssociation: Bool = false
#endif
    @State private var showRemoteConnectSheet: Bool = false
    @State private var showRemoteAttachSheet: Bool = false
    @State private var availableEditorFonts: [String] = []
#if os(iOS)
    @State private var showsSystemFontPicker = false
#endif
    @State private var moreSectionTab: String = "support"
    @State private var editorSectionTab: String = "basics"
#if os(macOS)
    @State private var aiSectionTab: String = "providers"
#endif
    @State private var generalSectionTab: String = "window"
    @State private var toolbarSettingsSectionTab: String = "presets"
    @State private var themeSettingsSectionTab: String = "selection"
    @State private var diagnosticsCopyStatus: String = ""
    @State private var remotePreparationStatus: String = ""
    @State private var remoteConnectNickname: String = ""
    @State private var remotePortDraft: String = "22"
    @State private var remoteAttachCodeDraft: String = ""
    @State private var remoteBrowserPathDraft: String = "~"
    @State private var shortcutDrafts: [EditorShortcutAction: String] = [:]
#if os(iOS)
    @AppStorage("SettingsShowKeyboardAccessoryBarIOS") private var showKeyboardAccessoryBarIOS: Bool = true
    @AppStorage("SettingsKeyboardShortcutAccessoryBarIOS") private var keyboardShortcutAccessoryBarEnabledIOS: Bool = true
    @AppStorage(KeyboardAccessoryAction.storageKey) private var keyboardShortcutAccessoryActionsIOS: String = KeyboardAccessoryAction.storageValue(for: KeyboardAccessoryAction.defaultActions)
#endif
    @State private var showToolbarIconChooser: Bool = false
#if os(iOS) || os(visionOS)
    @State private var toolbarChooserEditMode: EditMode = .inactive
#endif
    @State private var generalSettingsCardHeight: CGFloat = 0
    @State private var isThemeSelectionHovering: Bool = false
    @State private var isThemeSelectionSelecting: Bool = false
    @State private var themeSelectionScrollbarHideTask: Task<Void, Never>?
    @State private var themeSearchText: String = ""
#if os(macOS)
    @State private var remoteSSHKeyBookmarkData: Data? = nil
    @State private var remoteSSHKeyDisplayName: String = ""
    @State private var commandLineHelperCopyStatus: String = ""
#endif
    @State private var supportRefreshTask: Task<Void, Never>?
    @State private var supportStatusAlert = SupportStatusAlertPresentation()
    @State private var isDiscoveringFonts: Bool = false
    private let privacyPolicyURL = URL(string: "https://github.com/h3pdesign/Neon-Vision-Editor/blob/main/PRIVACY.md")
    private let termsOfUseURL = URL(string: "https://www.apple.com/legal/internet-services/itunes/dev/stdeula/")
    private let githubProjectURL = URL(string: "https://github.com/h3pdesign/Neon-Vision-Editor")
    private let githubFeatureRequestURL = URL(string: "https://github.com/h3pdesign/Neon-Vision-Editor/issues/new/choose")

    private var appVersion: String {
        Bundle.main.object(forInfoDictionaryKey: "CFBundleShortVersionString") as? String ?? "—"
    }

    private var appBuild: String {
        Bundle.main.object(forInfoDictionaryKey: "CFBundleVersion") as? String ?? "—"
    }

    // MARK: - Theme Storage

    @AppStorage(SettingsPreferenceKey.themeName) private var selectedTheme: String = "Neon Glow"
    // These values are editing drafts. The selected theme and its encoded overrides
    // are the durable source of truth. Keeping every draft token in AppStorage made
    // one theme click publish ten process-wide preference changes.
    @State private var themeTextHex: String
    @State private var themeBackgroundHex: String
    @State private var themeCursorHex: String
    @State private var themeSelectionHex: String
    @State private var themeKeywordHex: String
    @State private var themeStringHex: String
    @State private var themeNumberHex: String
    @State private var themeCommentHex: String
    @State private var themeTypeHex: String
    @State private var themeBuiltinHex: String
    @AppStorage(SettingsPreferenceKey.savedCustomThemes) private var savedCustomThemesData: Data = Data()
    @AppStorage("SettingsFavoriteThemes") private var favoriteThemesRaw: String = ""
    @AppStorage(SettingsPreferenceKey.themeHexOverrides) private var themeHexOverridesData: Data = Data()
    @State private var showSaveThemeDialog: Bool = false
    @State private var newThemeName: String = ""
    @State private var themeSaveError: String? = nil
    @State private var showThemeImporter: Bool = false
    @State private var showThemeExporter: Bool = false
    @State private var themeArchiveDocument = EditorThemeArchiveDocument(data: Data())
    @State private var showThemeTransferAlert: Bool = false
    @State private var themeTransferMessage: String = ""
    @AppStorage(SettingsPreferenceKey.themeBoldKeywords) private var themeBoldKeywords: Bool = false
    @AppStorage(SettingsPreferenceKey.themeItalicComments) private var themeItalicComments: Bool = false
    @AppStorage(SettingsPreferenceKey.themeUnderlineLinks) private var themeUnderlineLinks: Bool = false
    @AppStorage(SettingsPreferenceKey.themeBoldMarkdownHeadings) private var themeBoldMarkdownHeadings: Bool = false
#if os(macOS)
    @AppStorage("MarkdownPreviewTemplateMac") private var markdownPreviewTemplateRaw: String = ContentView.defaultMarkdownPreviewTemplateID
#elseif os(visionOS)
    @AppStorage("MarkdownPreviewTemplateVision") private var markdownPreviewTemplateRaw: String = ContentView.defaultMarkdownPreviewTemplateID
#else
    @AppStorage("MarkdownPreviewTemplateIOS") private var markdownPreviewTemplateRaw: String = ContentView.defaultMarkdownPreviewTemplateID
#endif
#if os(visionOS)
    @AppStorage("MarkdownPreviewReaderStyleVision") private var markdownPreviewReaderStyleVisionRaw: String = "systemGlass"
#endif
    @AppStorage("MarkdownPreviewBackgroundStyle") private var markdownPreviewBackgroundStyleRaw: String = "automatic"
    @AppStorage("MarkdownPreviewDialect") private var markdownPreviewDialectRaw: String = ContentView.MarkdownPreviewDialect.gfm.rawValue
#if os(macOS)
    @AppStorage(SettingsPreferenceKey.markdownPreviewDefaultMode) private var markdownPreviewDefaultModeRaw: String = MarkdownPreviewOpenMode.defaultMode.rawValue
    @AppStorage("DetachedMarkdownPreviewUsesQuickLookTransparency") private var detachedMarkdownPreviewUsesQuickLookTransparency: Bool = false
#endif
    @AppStorage(SettingsPreferenceKey.markdownProjectPreviewEnabled) private var markdownProjectPreviewEnabled: Bool = true
    @AppStorage(SettingsPreferenceKey.markdownProjectPreviewMode) private var markdownProjectPreviewModeRaw: String = MarkdownProjectPreviewMode.grid.rawValue
    @AppStorage(SettingsPreferenceKey.markdownProjectPreviewContentFilter) private var markdownProjectPreviewContentFilterRaw: String = MarkdownProjectPreviewContentFilter.markdown.rawValue
    @AppStorage(SettingsPreferenceKey.markdownProjectPreviewPlacement) private var markdownProjectPreviewPlacementRaw: String = MarkdownProjectPreviewPlacement.defaultPlacement.rawValue
    @AppStorage(SettingsPreferenceKey.markdownPreviewSynchronousScroll) private var markdownPreviewSynchronousScroll: Bool = false
#if os(macOS)
    @AppStorage(SettingsPreferenceKey.markdownFloatingFormattingBarMac) private var showMarkdownFloatingFormattingBarMac: Bool = false
#endif

    // MARK: - Theme Persistence Helpers

    private var inputFieldBackground: Color {
#if os(macOS)
        Color(nsColor: .windowBackgroundColor)
#else
        Color(.secondarySystemBackground)
#endif
    }

    private func loadCustomThemes() -> [String: [String: String]] {
        SettingsThemeJSONCache.customThemes(from: savedCustomThemesData)
    }

    private func saveCustomThemes(_ themes: [String: [String: String]]) {
        savedCustomThemesData = (try? JSONEncoder().encode(themes)) ?? Data()
    }

    private func loadHexOverrides() -> [String: [String: String]] {
        SettingsThemeJSONCache.hexOverrides(from: themeHexOverridesData)
    }

    private func saveHexOverrides(_ overrides: [String: [String: String]]) {
        themeHexOverridesData = (try? JSONEncoder().encode(overrides)) ?? Data()
    }

    private func effectiveThemeColors(for themeName: String) -> [String: String] {
        mergedThemeColorValues(
            for: themeName,
            customThemes: loadCustomThemes(),
            overrides: loadHexOverrides()
        )
    }

    private func applyThemeColors(for themeName: String) {
        let colors = effectiveThemeColors(for: themeName)
        // “Custom” without a saved palette represents the current in-progress colors.
        guard themeName != "Custom" || !colors.isEmpty else { return }

        let nextValues = [
            colors["text"] ?? defaultHex(for: "text", themeName: themeName),
            backgroundHex(from: colors, themeName: themeName),
            colors["cursor"] ?? defaultHex(for: "cursor", themeName: themeName),
            colors["selection"] ?? defaultHex(for: "selection", themeName: themeName),
            colors["keyword"] ?? defaultHex(for: "keyword", themeName: themeName),
            colors["string"] ?? defaultHex(for: "string", themeName: themeName),
            colors["number"] ?? defaultHex(for: "number", themeName: themeName),
            colors["comment"] ?? defaultHex(for: "comment", themeName: themeName),
            colors["type"] ?? defaultHex(for: "type", themeName: themeName),
            colors["builtin"] ?? defaultHex(for: "builtin", themeName: themeName)
        ]
        if themeTextHex != nextValues[0] { themeTextHex = nextValues[0] }
        if themeBackgroundHex != nextValues[1] { themeBackgroundHex = nextValues[1] }
        if themeCursorHex != nextValues[2] { themeCursorHex = nextValues[2] }
        if themeSelectionHex != nextValues[3] { themeSelectionHex = nextValues[3] }
        if themeKeywordHex != nextValues[4] { themeKeywordHex = nextValues[4] }
        if themeStringHex != nextValues[5] { themeStringHex = nextValues[5] }
        if themeNumberHex != nextValues[6] { themeNumberHex = nextValues[6] }
        if themeCommentHex != nextValues[7] { themeCommentHex = nextValues[7] }
        if themeTypeHex != nextValues[8] { themeTypeHex = nextValues[8] }
        if themeBuiltinHex != nextValues[9] { themeBuiltinHex = nextValues[9] }
    }

    private var themeBackgroundOverrideKey: String {
        effectiveSettingsColorScheme == .dark ? "backgroundDark" : "backgroundLight"
    }

    private func backgroundHex(from colors: [String: String], themeName: String) -> String {
        colors[themeBackgroundOverrideKey] ?? colors["background"] ?? defaultHex(for: "background", themeName: themeName)
    }

    private func hasBackgroundOverride(_ colors: [String: String]) -> Bool {
        colors["backgroundLight"] != nil || colors["backgroundDark"] != nil || colors["background"] != nil
    }

    private func removeAccidentalDefaultBackgroundOverride(from colors: inout [String: String], themeName: String) {
        let defaultBackground = defaultHex(for: "background", themeName: themeName).lowercased()
        if colors[themeBackgroundOverrideKey]?.lowercased() == defaultBackground {
            colors.removeValue(forKey: themeBackgroundOverrideKey)
        }
        if colors["background"]?.lowercased() == defaultBackground {
            colors.removeValue(forKey: "background")
        }
    }

    private func removeAccidentalDefaultTextOverride(from colors: inout [String: String], themeName: String) {
        let defaultText = defaultHex(for: "text", themeName: themeName).lowercased()
        if colors["text"]?.lowercased() == defaultText && colors["textExplicit"] != "true" {
            colors.removeValue(forKey: "text")
        }
    }

    private func saveCurrentColorsToOverrides(
        for themeName: String? = nil,
        persistText: Bool = false,
        persistBackground: Bool = false
    ) {
        let name = themeName ?? selectedTheme
        var overrides = loadHexOverrides()
        var themeOverrides = overrides[name] ?? [:]
        if !persistText {
            removeAccidentalDefaultTextOverride(from: &themeOverrides, themeName: name)
        }
        if persistText || themeOverrides["text"] != nil {
            themeOverrides["text"] = themeTextHex
            if persistText {
                themeOverrides["textExplicit"] = "true"
            }
        }
        if !persistBackground {
            removeAccidentalDefaultBackgroundOverride(from: &themeOverrides, themeName: name)
        }
        if persistBackground || hasBackgroundOverride(themeOverrides) {
            themeOverrides[themeBackgroundOverrideKey] = themeBackgroundHex
        }
        let tokenValues = [
            "cursor": themeCursorHex,
            "selection": themeSelectionHex,
            "keyword": themeKeywordHex,
            "string": themeStringHex,
            "number": themeNumberHex,
            "comment": themeCommentHex,
            "type": themeTypeHex,
            "builtin": themeBuiltinHex
        ]
        let defaultPalette = themePaletteColors(for: name)
        let defaultTokenValues = [
            "cursor": colorToHex(defaultPalette.cursor),
            "selection": colorToHex(defaultPalette.selection),
            "keyword": colorToHex(defaultPalette.keyword),
            "string": colorToHex(defaultPalette.string),
            "number": colorToHex(defaultPalette.number),
            "comment": colorToHex(defaultPalette.comment),
            "type": colorToHex(defaultPalette.type),
            "builtin": colorToHex(defaultPalette.builtin)
        ]
        for (key, value) in tokenValues {
            if value.lowercased() == defaultTokenValues[key]?.lowercased() {
                themeOverrides.removeValue(forKey: key)
            } else {
                themeOverrides[key] = value
            }
        }
        if themeOverrides.isEmpty {
            overrides.removeValue(forKey: name)
        } else {
            overrides[name] = themeOverrides
        }
        guard overrides != loadHexOverrides() else { return }
        saveHexOverrides(overrides)
    }

    private func resetTextOverride() {
        var overrides = loadHexOverrides()
        var themeOverrides = overrides[selectedTheme] ?? [:]
        themeOverrides.removeValue(forKey: "text")
        themeOverrides.removeValue(forKey: "textExplicit")
        overrides[selectedTheme] = themeOverrides
        saveHexOverrides(overrides)
    }

    private func hexBinding(
        _ hex: Binding<String>,
        fallback: Color,
        persistText: Bool = false,
        persistBackground: Bool = false
    ) -> Binding<Color> {
        Binding<Color>(
            get: { colorFromHex(hex.wrappedValue, fallback: fallback) },
            set: { newColor in
                hex.wrappedValue = colorToHex(newColor)
                saveCurrentColorsToOverrides(persistText: persistText, persistBackground: persistBackground)
            }
        )
    }

    private var themes: [String] {
        editorThemeNames + SettingsThemeJSONCache.customThemeNames(from: savedCustomThemesData)
    }

    private var favoriteThemes: Set<String> {
        Set(favoriteThemesRaw.split(separator: "\n").map(String.init))
    }

    private var filteredThemes: [String] {
        guard !themeSearchText.isEmpty else { return themes }
        return themes.filter { $0.localizedCaseInsensitiveContains(themeSearchText) }
    }

    private var filteredBuiltInThemes: [String] {
        filteredThemes.filter { editorThemeNames.contains($0) }
    }

    private var filteredCustomThemes: [String] {
        let customNames = Set(SettingsThemeJSONCache.customThemeNames(from: savedCustomThemesData))
        return filteredThemes.filter(customNames.contains)
    }

    private func toggleFavoriteTheme(_ name: String) {
        var updated = favoriteThemes
        if !updated.insert(name).inserted {
            updated.remove(name)
        }
        favoriteThemesRaw = updated.sorted().joined(separator: "\n")
    }

    private func deleteCustomTheme(_ name: String) {
        var all = loadCustomThemes()
        all.removeValue(forKey: name)
        saveCustomThemes(all)
        var overrides = loadHexOverrides()
        overrides.removeValue(forKey: name)
        saveHexOverrides(overrides)
        if selectedTheme == name {
            selectedTheme = "Neon Glow"
        }
    }

    private func prepareThemeExport() {
        do {
            let customThemes = loadCustomThemes()
            guard !customThemes.isEmpty else {
                themeTransferMessage = "Create at least one custom theme before exporting."
                showThemeTransferAlert = true
                return
            }
            themeArchiveDocument = EditorThemeArchiveDocument(
                data: try EditorThemeArchiveCodec.encode(themes: customThemes)
            )
            showThemeExporter = true
        } catch {
            themeTransferMessage = error.localizedDescription
            showThemeTransferAlert = true
        }
    }

    private func importThemes(from result: Result<URL, any Error>) {
        do {
            let url = try result.get()
            let didStartScopedAccess = url.startAccessingSecurityScopedResource()
            defer {
                if didStartScopedAccess {
                    url.stopAccessingSecurityScopedResource()
                }
            }
            let imported = try EditorThemeArchiveCodec.decode(
                Data(contentsOf: url),
                builtInThemeNames: Set(editorThemeNames)
            )
            var merged = loadCustomThemes()
            let replacedCount = imported.keys.filter { merged[$0] != nil }.count
            for (name, colors) in imported {
                merged[name] = colors
            }
            saveCustomThemes(merged)
            if let firstImportedName = imported.keys.sorted().first {
                selectedTheme = firstImportedName
            }
            let importedSummary = imported.count == 1
                ? "Imported 1 custom theme."
                : "Imported \(imported.count) custom themes."
            themeTransferMessage = replacedCount == 0
                ? importedSummary
                : "\(importedSummary) Replaced \(replacedCount) existing \(replacedCount == 1 ? "theme" : "themes") with matching names."
            showThemeTransferAlert = true
        } catch {
            themeTransferMessage = error.localizedDescription
            showThemeTransferAlert = true
        }
    }

    private func showThemeSelectionScrollbarBriefly() {
        themeSelectionScrollbarHideTask?.cancel()
        isThemeSelectionSelecting = true
        themeSelectionScrollbarHideTask = Task { @MainActor in
            try? await Task.sleep(nanoseconds: 1_200_000_000)
            guard !Task.isCancelled else { return }
            isThemeSelectionSelecting = false
        }
    }

    private func saveCustomThemes(name: String) {
        let trimmed = name.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !trimmed.isEmpty else {
            themeSaveError = "Theme name cannot be empty."
            return
        }
        guard !editorThemeNames.contains(trimmed) else {
            themeSaveError = "A built-in theme with that name already exists."
            return
        }
        let colors: [String: String] = [
            "text": themeTextHex,
            themeBackgroundOverrideKey: themeBackgroundHex,
            "cursor": themeCursorHex,
            "selection": themeSelectionHex,
            "keyword": themeKeywordHex,
            "string": themeStringHex,
            "number": themeNumberHex,
            "comment": themeCommentHex,
            "type": themeTypeHex,
            "builtin": themeBuiltinHex
        ]
        var all = loadCustomThemes()
        all[trimmed] = colors
        saveCustomThemes(all)
        selectedTheme = trimmed
        showSaveThemeDialog = false
        themeSaveError = nil
    }

    // MARK: - Static Option Lists

    private let templateLanguages = CodeTemplateCatalog.supportedLanguages

    private let appLanguageOptions: [String] = [
        "system",
        "en",
        "de",
        "da",
        "fr",
        "es",
        "ja",
        "zh-Hans"
    ]
    
    // MARK: - Layout State

    private var isCompactSettingsLayout: Bool {
#if os(iOS) || os(visionOS)
        horizontalSizeClass != .regular
#else
        false
#endif
    }

    private var useTwoColumnSettingsLayout: Bool {
#if os(iOS) || os(visionOS)
        horizontalSizeClass == .regular
#elseif os(macOS)
        settingsActiveTab == "general"
#else
        false
#endif
    }

    private var isVisionSettingsLayout: Bool {
#if os(visionOS)
        true
#else
        false
#endif
    }

    private var isIPadRegularSettingsLayout: Bool {
#if os(iOS) || os(visionOS)
        useTwoColumnSettingsLayout
#else
        false
#endif
    }

    private var isIPadDevice: Bool {
#if os(iOS) || os(visionOS)
        useTwoColumnSettingsLayout
#else
        false
#endif
    }

    private var vimModeBinding: Binding<Bool> {
        Binding(
            get: { vimModeEnabled && vimInterceptionEnabled },
            set: { enabled in
                vimModeEnabled = enabled
                vimInterceptionEnabled = enabled
                NotificationCenter.default.post(
                    name: .vimModeStateDidChange,
                    object: nil,
                    userInfo: ["insertMode": !enabled]
                )
            }
        )
    }

    private var standardLabelWidth: CGFloat {
#if os(macOS)
        return 140
#else
        useTwoColumnSettingsLayout ? 180 : 140
#endif
    }

    private var startupLabelWidth: CGFloat {
#if os(macOS)
        return 165
#else
        useTwoColumnSettingsLayout ? 220 : 180
#endif
    }

#if os(macOS)
    private var selectedMacTranslucencyMode: MacTranslucencyModeOption {
        MacTranslucencyModeOption(rawValue: macTranslucencyModeRaw) ?? .balanced
    }

    private var macFrostedGlassSliderValue: Binding<Double> {
        Binding(
            get: { selectedMacTranslucencyMode.sliderValue },
            set: { macTranslucencyModeRaw = MacTranslucencyModeOption.resolving(sliderValue: $0).rawValue }
        )
    }

#endif

    private var macSettingsControlMaxWidth: CGFloat {
#if os(macOS)
        return 180
#else
        return 240
#endif
    }

    private enum UI {
        static let space6: CGFloat = 6
        static let space8: CGFloat = 8
        static let space10: CGFloat = 10
        static let space12: CGFloat = 12
        static let space16: CGFloat = 16
        static let space20: CGFloat = 20
        static let fieldCorner: CGFloat = 6
        static let groupPadding: CGFloat = 14
        static let sidePaddingCompact: CGFloat = 12
        static let sidePaddingRegular: CGFloat = 20
        static let sidePaddingIPadRegular: CGFloat = 28
        static let topPadding: CGFloat = 14
        static let bottomPadding: CGFloat = 16
        static let cardCorner: CGFloat = 12
        static let cardStrokeOpacity: Double = 0.15
        static let mobileHeaderTopPadding: CGFloat = 10
        static let cardAccentHeight: CGFloat = 4
#if os(macOS)
        static let macHeaderIconSize: CGFloat = 34
        static let macHeaderBadgeCorner: CGFloat = 10
#endif
    }

    private struct GeneralSettingsCardHeightKey: PreferenceKey {
        static var defaultValue: CGFloat = 0

        static func reduce(value: inout CGFloat, nextValue: () -> CGFloat) {
            value = max(value, nextValue())
        }
    }

    private enum Typography {
        static let sectionHeadline = Font.headline
        static let sectionSubheadline = Font.subheadline
        static let footnote = Font.footnote
        static let monoBody = Font.system(size: 13, weight: .regular, design: .monospaced)
        static let sectionTitle = Font.title3.weight(.semibold)
    }

#if os(iOS) || os(visionOS)
    private enum MobileCardEmphasis {
        case primary
        case secondary
    }
#endif

#if os(macOS)
    enum MacTranslucencyModeOption: String, CaseIterable, Identifiable {
        case frosted
        case subtle
        case balanced
        case light
        case vibrant

        var id: String { rawValue }

        var title: String {
            switch self {
            case .frosted: return NSLocalizedString("Strong Frosted", comment: "Window translucency option")
            case .subtle: return NSLocalizedString("Frosted", comment: "Window translucency option")
            case .balanced: return NSLocalizedString("Balanced", comment: "Window translucency option")
            case .light: return NSLocalizedString("Light Glass", comment: "Window translucency option")
            case .vibrant: return NSLocalizedString("Transparent", comment: "Window translucency option")
            }
        }

        var sliderValue: Double {
            Double(Self.allCases.firstIndex(of: self) ?? 1)
        }

        static func resolving(sliderValue: Double) -> Self {
            let upperBound = Double(allCases.count - 1)
            let boundedValue = min(max(sliderValue.rounded(), 0), upperBound)
            return allCases[Int(boundedValue)]
        }

    }
#endif

    private enum ProjectSidebarDisclosureSymbolStyleOption: String, CaseIterable, Identifiable {
        case chevron
        case triangle
        case caret
        case plusMinus

        var id: String { rawValue }

        var title: String {
            switch self {
            case .chevron: return NSLocalizedString("Chevron", comment: "Sidebar disclosure symbol")
            case .triangle: return NSLocalizedString("Triangle", comment: "Sidebar disclosure symbol")
            case .caret: return NSLocalizedString("Caret", comment: "Sidebar disclosure symbol")
            case .plusMinus: return NSLocalizedString("Plus/Minus", comment: "Sidebar disclosure symbol")
            }
        }
    }

    init(
        supportsTranslucency: Bool = true
    ) {
        self.supportsTranslucency = supportsTranslucency
        let defaults = UserDefaults.standard
#if os(macOS)
        _settingsActiveTab = State(
            initialValue: EditorPreferenceWriter.shared.object(
                forKey: SettingsPreferenceKey.activeTab,
                defaults: defaults
            ) as? String ?? Self.defaultSettingsTab
        )
#endif
        _themeTextHex = State(initialValue: defaults.string(forKey: "SettingsThemeTextColor") ?? "#EDEDED")
        _themeBackgroundHex = State(initialValue: defaults.string(forKey: "SettingsThemeBackgroundColor") ?? "#0E1116")
        _themeCursorHex = State(initialValue: defaults.string(forKey: "SettingsThemeCursorColor") ?? "#4EA4FF")
        _themeSelectionHex = State(initialValue: defaults.string(forKey: "SettingsThemeSelectionColor") ?? "#2A3340")
        _themeKeywordHex = State(initialValue: defaults.string(forKey: "SettingsThemeKeywordColor") ?? "#F5D90A")
        _themeStringHex = State(initialValue: defaults.string(forKey: "SettingsThemeStringColor") ?? "#4EA4FF")
        _themeNumberHex = State(initialValue: defaults.string(forKey: "SettingsThemeNumberColor") ?? "#FFB86C")
        _themeCommentHex = State(initialValue: defaults.string(forKey: "SettingsThemeCommentColor") ?? "#7F8C98")
        _themeTypeHex = State(initialValue: defaults.string(forKey: "SettingsThemeTypeColor") ?? "#32D269")
        _themeBuiltinHex = State(initialValue: defaults.string(forKey: "SettingsThemeBuiltinColor") ?? "#EC7887")
    }

#if os(visionOS)
    private static let visionSettingsTabTags = ["general", "editor", "appearance", "toolbar", "support", "ai", "remote", "shortcuts", "diagnostics"]
#endif

    // MARK: - Tab Routing

    private var validSettingsTabTags: Set<String> {
#if os(visionOS)
        return Set(Self.visionSettingsTabTags)
#else
        var tags: Set<String> = ["general", "editor", "toolbar", "templates", "themes"]
#if os(iOS)
        tags.formUnion(["support", "tools", "more"])
#else
        tags.formUnion(["support", "ai", "remote", "python"])
        if ReleaseRuntimePolicy.isUpdaterEnabledForCurrentDistribution {
            tags.insert("updates")
        }
#endif
        return tags
#endif
    }

    private func normalizeSettingsActiveTabIfNeeded() {
        let normalized = settingsActiveTab.trimmingCharacters(in: .whitespacesAndNewlines)
        if normalized.isEmpty || !validSettingsTabTags.contains(normalized) {
            settingsActiveTab = Self.defaultSettingsTab
        }
    }

    private var orderedSettingsTabTags: [String] {
#if os(visionOS)
        Self.visionSettingsTabTags
#elseif os(iOS)
        ["general", "editor", "themes", "support", "tools"]
#else
        var tags = ["general", "editor", "toolbar", "python", "templates", "themes", "support", "ai", "remote"]
        if ReleaseRuntimePolicy.isUpdaterEnabledForCurrentDistribution {
            tags.append("updates")
        }
        return tags
#endif
    }

    private func moveSettingsTabSelection(by delta: Int) {
        let availableTags = orderedSettingsTabTags.filter { validSettingsTabTags.contains($0) }
        guard !availableTags.isEmpty else { return }
        normalizeSettingsActiveTabIfNeeded()
        let currentIndex = availableTags.firstIndex(of: settingsActiveTab) ?? 0
        let nextIndex = min(max(currentIndex + delta, 0), availableTags.count - 1)
        settingsActiveTab = availableTags[nextIndex]
    }

    private func routeMobileSettingsTabIfNeeded() {
#if os(iOS)
        guard settingsActiveTab == "toolbar" || settingsActiveTab == "templates" || settingsActiveTab == "more" else { return }
        settingsActiveTab = "tools"
#endif
    }

    @ViewBuilder
    private var settingsTabs: some View {
#if os(visionOS)
        // Keep the platform-specific tab tree behind one erased boundary. This prevents
        // the compiler from re-inferring every visionOS branch when a settings row changes.
        AnyView(visionSettingsSplitLayout)
#elseif os(macOS)
        // Build the selected pane in the first layout pass. Presenting an empty
        // pane first makes AppKit size the Settings window twice and can place
        // the replacement content underneath the native preference toolbar.
        settingsTabView(selection: $settingsActiveTab, selectedTag: settingsActiveTab)
        .transaction { transaction in
            transaction.animation = nil
        }
#else
        settingsTabView(selection: $settingsActiveTab, selectedTag: settingsActiveTab)
#if os(iOS) || os(visionOS)
            .animation(.easeOut(duration: 0.22), value: settingsActiveTab)
#endif
#endif
    }

#if !os(visionOS)
    @ViewBuilder
    private func settingsTabView(selection: Binding<String>, selectedTag: String) -> some View {
        TabView(selection: selection) {
            SettingsTabPage(
                title: localized("General"),
                systemImage: "gearshape",
                tag: "general",
                selectedTag: selectedTag,
                content: { AnyView(generalTab) }
            )
            SettingsTabPage(
                title: localized("Editor"),
                systemImage: "slider.horizontal.3",
                tag: "editor",
                selectedTag: selectedTag,
                content: { AnyView(editorTab) }
            )
#if os(iOS)
            SettingsTabPage(
                title: localized("Tools"),
                systemImage: "wrench.and.screwdriver",
                tag: "tools",
                selectedTag: selectedTag,
                content: { AnyView(toolbarAndTemplatesTab) }
            )
            SettingsTabPage(
                title: localized("Themes"),
                systemImage: "paintpalette",
                tag: "themes",
                selectedTag: selectedTag,
                content: { AnyView(themeTab) }
            )
            SettingsTabPage(
                title: localized("Support"),
                systemImage: "heart",
                tag: "support",
                selectedTag: selectedTag,
                content: { AnyView(supportTab) }
            )
#else
            SettingsTabPage(
                title: localized("Toolbar"),
                systemImage: "rectangle.topthird.inset.filled",
                tag: "toolbar",
                selectedTag: selectedTag,
                content: { AnyView(toolbarTab) }
            )
#if os(macOS) && !APP_STORE_BUILD
            SettingsTabPage(
                title: localized("Python"),
                systemImage: "chevron.left.forwardslash.chevron.right",
                tag: "python",
                selectedTag: selectedTag,
                content: { AnyView(pythonTab) }
            )
#endif
            SettingsTabPage(
                title: localized("Templates"),
                systemImage: "doc.badge.plus",
                tag: "templates",
                selectedTag: selectedTag,
                content: { AnyView(templateTab) }
            )
            SettingsTabPage(
                title: localized("Themes"),
                systemImage: "paintpalette",
                tag: "themes",
                selectedTag: selectedTag,
                content: { AnyView(themeTab) }
            )
            SettingsTabPage(
                title: localized("Support"),
                systemImage: "heart",
                tag: "support",
                selectedTag: selectedTag,
                content: { AnyView(supportTab) }
            )
            SettingsTabPage(
                title: localized("AI"),
                systemImage: "brain.head.profile",
                tag: "ai",
                selectedTag: selectedTag,
                content: { AnyView(aiTab) }
            )
            SettingsTabPage(
                title: localized("Remote"),
                systemImage: "rectangle.connected.to.line.below",
                tag: "remote",
                selectedTag: selectedTag,
                content: { AnyView(remoteTab) }
            )
            SettingsTabPage(
                title: localized("Shortcuts"),
                systemImage: "command",
                tag: "shortcuts",
                selectedTag: selectedTag,
                content: { AnyView(shortcutsTab) }
            )
#endif
#if os(macOS)
            if ReleaseRuntimePolicy.isUpdaterEnabledForCurrentDistribution {
                SettingsTabPage(
                    title: localized("Updates"),
                    systemImage: "arrow.triangle.2.circlepath.circle",
                    tag: "updates",
                    selectedTag: selectedTag,
                    content: { AnyView(updatesTab) }
                )
            }
#endif
        }
    }
#endif

#if os(visionOS)
    private var visionSettingsSplitLayout: some View {
        HStack(spacing: 0) {
            visionSettingsCategoryRail
                .frame(width: 204)
            Divider().opacity(0.45)
            visionSettingsDetail
                .frame(minWidth: 520, idealWidth: 580, maxWidth: 640)
        }
        .frame(minWidth: 760, idealWidth: 820, maxWidth: 900, minHeight: 520, idealHeight: 620, maxHeight: 720)
        .background(visionSettingsUnifiedSurface)
        .background(settingsContainerBackground)
        .overlay(alignment: .topTrailing) {
            settingsCloseButton
                .padding(.top, UI.space12)
                .padding(.trailing, UI.space12)
        }
    }

    private var visionSettingsUnifiedSurface: some View {
        Color.clear
    }

    private var visionSettingsCategoryRail: some View {
        VStack(alignment: .leading, spacing: 8) {
            Text(localized("Settings"))
                .font(Typography.sectionHeadline)
                .padding(.horizontal, UI.space12)
                .padding(.bottom, UI.space6)

            visionCategoryButton(id: "general", title: localized("General"), systemImage: "gearshape")
            visionCategoryButton(id: "editor", title: localized("Editor"), systemImage: "slider.horizontal.3")
            visionCategoryButton(id: "appearance", title: localized("Appearance"), systemImage: "paintpalette")
            visionCategoryButton(id: "toolbar", title: localized("Toolbar"), systemImage: "rectangle.topthird.inset.filled")
            visionCategoryButton(id: "support", title: localized("Support"), systemImage: "heart")
            visionCategoryButton(id: "ai", title: localized("AI"), systemImage: "brain.head.profile")
            visionCategoryButton(id: "remote", title: localized("Remote"), systemImage: "rectangle.connected.to.line.below")
            visionCategoryButton(id: "shortcuts", title: localized("Shortcuts"), systemImage: "command")
            visionCategoryButton(id: "diagnostics", title: localized("Diagnostics"), systemImage: "stethoscope")

            Spacer(minLength: 0)
        }
        .padding(.top, UI.space20)
        .padding(.horizontal, UI.space12)
        .padding(.bottom, UI.space16)
        .frame(maxHeight: .infinity, alignment: .topLeading)
    }

    private func visionCategoryButton(id: String, title: String, systemImage: String) -> some View {
        Button {
            settingsActiveTab = id
        } label: {
            HStack(spacing: UI.space10) {
                Image(systemName: systemImage)
                    .font(.body.weight(.semibold))
                    .frame(width: 22, alignment: .center)
                    .accessibilityHidden(true)
                Text(title)
                    .lineLimit(1)
                Spacer(minLength: 0)
            }
            .font(.body.weight(settingsActiveTab == id ? .semibold : .regular))
            .foregroundStyle(settingsActiveTab == id ? Color.primary : Color.secondary)
            .padding(.horizontal, UI.space12)
            .padding(.vertical, UI.space8)
            .background(
                RoundedRectangle(cornerRadius: 10, style: .continuous)
                    .fill(settingsActiveTab == id ? Color.white.opacity(effectiveSettingsColorScheme == .dark ? 0.18 : 0.52) : Color.clear)
            )
        }
        .buttonStyle(.plain)
        .accessibilityLabel(title)
        .accessibilityAddTraits(settingsActiveTab == id ? [.isSelected] : [])
    }

    private var visionSettingsDetail: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: UI.space12) {
                visionSettingsDetailContent
            }
            .frame(maxWidth: 580, alignment: .topLeading)
            .padding(.top, UI.space20)
            .padding(.horizontal, UI.space20)
            .padding(.bottom, UI.space20)
        }
        .scrollIndicators(.automatic)
        .frame(maxHeight: .infinity, alignment: .topLeading)
    }

    private var visionSettingsDetailContent: AnyView {
        switch settingsActiveTab {
        case "editor":
            AnyView(
                VStack(alignment: .leading, spacing: UI.space12) {
                    visionDetailHeader(title: localized("Editor"), subtitle: localized("Display, indentation, editing behavior, and completion sources."), icon: "slider.horizontal.3")
                    editorFontSection
                    editorBasicsSettings
                    editorBehaviorSettings
                }
            )
        case "appearance":
            AnyView(visionAppearanceSettings)
        case "toolbar":
            AnyView(visionToolbarSettings)
        case "support":
            AnyView(supportTab)
        case "ai":
            AnyView(
                VStack(alignment: .leading, spacing: UI.space12) {
                    visionDetailHeader(title: localized("AI"), subtitle: localized("AI model, privacy disclosure, and provider credentials."), icon: "brain.head.profile")
                    aiSection
                }
            )
        case "remote":
            AnyView(
                VStack(alignment: .leading, spacing: UI.space12) {
                    visionDetailHeader(title: localized("Remote"), subtitle: localized("Optional, user-triggered remote browsing and editing."), icon: "rectangle.connected.to.line.below")
                    remoteSection
                }
            )
        case "shortcuts":
            AnyView(
                VStack(alignment: .leading, spacing: UI.space12) {
                    visionDetailHeader(title: localized("Shortcuts"), subtitle: localized("Hardware keyboard shortcuts."), icon: "command")
                    visionFormSection(title: localized("Keyboard Shortcuts")) {
                        shortcutSettingsContent
                    }
                }
            )
        case "diagnostics":
            AnyView(
                VStack(alignment: .leading, spacing: UI.space12) {
                    visionDetailHeader(title: localized("Diagnostics"), subtitle: localized("Local troubleshooting details."), icon: "stethoscope")
                    diagnosticsSection
                }
            )
        default:
            AnyView(visionGeneralSettingsForm)
        }
    }

    private func visionDetailHeader(title: String, subtitle: String, icon: String) -> some View {
        HStack(alignment: .top, spacing: UI.space10) {
            Image(systemName: icon)
                .font(.headline.weight(.semibold))
                .foregroundStyle(.secondary)
                .frame(width: 26, height: 26)
                .accessibilityHidden(true)
                    VStack(alignment: .leading, spacing: 4) {
                Text(title)
                    .font(Typography.sectionTitle)
                Text(subtitle)
                    .font(.footnote)
                    .foregroundStyle(.secondary)
            }
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .padding(.bottom, 4)
    }
#endif

    // MARK: - Localization and Store State

    private func localized(_ key: String) -> String {
        NSLocalizedString(key, comment: "")
    }

    private func localized(_ key: String, _ value: CVarArg) -> String {
        String(format: NSLocalizedString(key, comment: ""), value)
    }

    private func localized(_ key: String, _ values: CVarArg...) -> String {
        String(format: NSLocalizedString(key, comment: ""), arguments: values)
    }

    private func appLanguageLabel(for code: String) -> String {
        switch code {
        case "system":
            return localized("Follow System")
        case "de":
            return "Deutsch"
        case "da":
            return "Dansk"
        case "fr":
            return "Français"
        case "es":
            return "Español"
        case "ja":
            return "日本語"
        case "zh-Hans":
            return "简体中文"
        default:
            return "English"
        }
    }

    private func applyAppLanguagePreferenceIfNeeded() {
        let defaults = UserDefaults.standard
        if appLanguageCode == "system" {
            defaults.removeObject(forKey: "AppleLanguages")
            return
        }
        defaults.set([appLanguageCode], forKey: "AppleLanguages")
    }

    private var shouldShowSupportPurchaseControls: Bool {
#if os(iOS) || os(visionOS)
        true
#else
        supportPurchaseManager.canUseInAppPurchases
#endif
    }

    private var supportPriceDisplayLabel: String {
        if let price = supportPurchaseManager.availableSupportPriceLabel {
            return price
        }
        return supportPurchaseManager.isLoadingProducts
            ? localized("Loading...")
            : localized("Unavailable")
    }

    private var supportPriceStateLabel: String {
        if supportPurchaseManager.isLoadingProducts && supportPurchaseManager.supportProduct == nil {
            return localized("Loading...")
        }
        if supportPurchaseManager.supportProduct == nil {
            return localized("Unavailable")
        }
        return localized("Current")
    }

    private var appearanceThemeSyncFingerprint: String {
        [
            appearance,
            String(translucentWindow),
            macTranslucencyModeRaw,
            String(opaqueEditorSurfaceMac),
            selectedTheme,
            settingsDataFingerprint(savedCustomThemesData),
            settingsDataFingerprint(themeHexOverridesData),
            String(themeBoldKeywords),
            String(themeItalicComments),
            String(themeUnderlineLinks),
            String(themeBoldMarkdownHeadings),
            markdownPreviewBackgroundStyleRaw
        ].joined(separator: "|")
    }

    private func settingsDataFingerprint(_ data: Data) -> String {
        "\(data.count):\(data.hashValue)"
    }

    // MARK: - View Body and Lifecycle

    var body: some View {
        settingsPresentationModifiers(
            settingsChangeHandlers(
                settingsLifecycleModifiers(
                    settingsPlatformModifiers(settingsTabs)
                )
            )
        )
    }

    @ViewBuilder
    private func settingsPlatformModifiers<Content: View>(_ content: Content) -> some View {
        content
#if os(macOS)
        .background(settingsWindowBackground)
        .frame(width: Self.macSettingsContentWidth)
        .background(
            SettingsWindowConfigurator(
                themeBackgroundRaw: colorToHex(
                    currentEditorTheme(colorScheme: effectiveSettingsColorScheme).background
                ),
                opaqueEditorCanvasEnabled: opaqueEditorSurfaceMac,
                translucentEnabled: usesTranslucentSettingsSurface,
                translucencyModeRaw: macTranslucencyModeRaw,
                appearanceRaw: appearance,
                effectiveColorScheme: effectiveSettingsColorScheme
            )
        )
#endif
        .preferredColorScheme(preferredColorSchemeOverride)
#if os(iOS) || os(visionOS)
        .navigationTitle("")
        .navigationBarTitleDisplayMode(.inline)
#if os(iOS)
        // Swiping the sheet down is not the only way out: on iPhone Duo's
        // outer display the settings tabs move into a vertical bar and the
        // sheet offers no other visible way to close it.
        .overlay(alignment: .topTrailing) {
            settingsCloseButton
                .padding(.top, UI.space12)
                .padding(.trailing, UI.space12)
        }
        .background(
            SettingsKeyboardShortcutBridge(
                onMoveToPreviousTab: { moveSettingsTabSelection(by: -1) },
                onMoveToNextTab: { moveSettingsTabSelection(by: 1) }
            )
            .frame(width: 0, height: 0)
        )
#endif
#endif
    }

    private func settingsLifecycleModifiers<Content: View>(_ content: Content) -> some View {
        content
        .onAppear {
#if os(macOS)
            settingsActiveTab = EditorPreferenceWriter.shared.object(
                forKey: SettingsPreferenceKey.activeTab
            ) as? String ?? Self.defaultSettingsTab
#endif
            routeMobileSettingsTabIfNeeded()
            normalizeSettingsActiveTabIfNeeded()
            if moreSectionTab.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty {
                moreSectionTab = "support"
            }
            selectedTheme = canonicalThemeName(selectedTheme)
            migrateLegacyPinkSettingsIfNeeded()
            if settingsActiveTab == "editor" {
                loadAvailableEditorFontsIfNeeded()
            }
            if settingsActiveTab == "ai" || (settingsActiveTab == "more" && moreSectionTab == "ai") {
                loadAPITokensIfNeeded()
            }
            if settingsActiveTab == "support" || (settingsActiveTab == "more" && moreSectionTab == "support") {
                refreshSupportStoreStateIfNeeded()
            }
            if settingsActiveTab == "shortcuts" {
                loadShortcutDraftsIfNeeded()
            }
        }
#if os(macOS)
        .onReceive(NotificationCenter.default.publisher(for: MacSettingsTabRoute.didRequestTab)) { notification in
            guard let requestedTab = notification.object as? String else { return }
            settingsActiveTab = requestedTab
        }
#endif
        .modifier(
            AppearanceThemeSettingsSyncModifier(
                syncEnabled: $iCloudAppearanceThemeSyncEnabled,
                syncStatus: $iCloudAppearanceThemeSyncStatus,
                selectedTheme: $selectedTheme,
                syncFingerprint: appearanceThemeSyncFingerprint,
                canonicalThemeName: { canonicalThemeName($0) },
                applyAppearance: {
#if os(macOS)
                    applyAppearanceImmediately()
#endif
                }
            )
        )
    }

    private func settingsChangeHandlers<Content: View>(_ content: Content) -> some View {
        content
        .onChange(of: appearance) { _, _ in
#if os(macOS)
            applyAppearanceImmediately()
#endif
        }
        .onChange(of: appLanguageCode) { _, _ in
            applyAppLanguagePreferenceIfNeeded()
        }
        .onChange(of: showScopeGuides) { _, enabled in
            if enabled && lineWrapEnabled {
                lineWrapEnabled = false
            }
        }
        .onChange(of: highlightScopeBackground) { _, enabled in
            if enabled && lineWrapEnabled {
                lineWrapEnabled = false
            }
        }
        .onChange(of: lineWrapEnabled) { _, enabled in
            if enabled {
                showScopeGuides = false
                highlightScopeBackground = false
            }
        }
        .onChange(of: autoCheckForUpdates) { _, enabled in
            appUpdateManager.setAutoCheckEnabled(enabled)
        }
        .onChange(of: updateCheckIntervalRaw) { _, _ in
            appUpdateManager.setUpdateInterval(selectedUpdateInterval)
        }
        .onChange(of: settingsActiveTab) { _, newValue in
#if os(macOS)
            EditorPreferenceWriter.shared.set(
                .string(newValue),
                forKey: SettingsPreferenceKey.activeTab
            )
#endif
            if newValue == "editor" {
                loadAvailableEditorFontsIfNeeded()
            } else if newValue == "shortcuts" {
                loadShortcutDraftsIfNeeded()
            }
            #if os(visionOS)
            if newValue == "ai" {
                loadAPITokensIfNeeded()
            } else if newValue == "support" {
                refreshSupportStoreStateIfNeeded()
            }
#elseif os(iOS)
            if newValue == "toolbar" || newValue == "templates" || newValue == "more" {
                settingsActiveTab = "tools"
            } else if newValue == "support" {
                refreshSupportStoreStateIfNeeded()
            }
            #else
            if newValue == "ai" {
                loadAPITokensIfNeeded()
            } else if newValue == "support" {
                refreshSupportStoreStateIfNeeded()
            }
            #endif
        }
        .onChange(of: moreSectionTab) { _, newValue in
            if newValue == "ai" && settingsActiveTab == "more" {
                loadAPITokensIfNeeded()
            } else if newValue == "support" && settingsActiveTab == "more" {
                refreshSupportStoreStateIfNeeded()
            }
        }
        .onChange(of: scenePhase) { _, newValue in
            guard newValue == .active,
                  settingsActiveTab == "support"
                    || (settingsActiveTab == "more" && moreSectionTab == "support") else { return }
            refreshSupportStoreStateIfNeeded()
        }
        .onChange(of: selectedTheme) { _, newValue in
            let canonical = canonicalThemeName(newValue)
            if canonical != newValue {
                selectedTheme = canonical
            }
        }
    }

    private func settingsPresentationModifiers<Content: View>(_ content: Content) -> some View {
        content
        .confirmationDialog("Support Neon Vision Editor", isPresented: $showSupportPurchaseDialog, titleVisibility: .visible) {
            Button(supportPurchaseManager.supportTipDialogButtonTitle) {
                Task { await supportPurchaseManager.purchaseSupport { product in try await purchase(product) } }
            }
            Button("Cancel", role: .cancel) {}
        } message: {
            Text("Optional consumable support purchase. Can be purchased multiple times. No features are locked behind this purchase.")
        }
#if os(macOS)
        .confirmationDialog("Make Neon Vision Editor the Default App?", isPresented: $showDefaultFileAssociationDialog, titleVisibility: .visible) {
            Button("Make Default") {
                setDefaultFileAssociation()
            }
            Button("Cancel", role: .cancel) {}
        } message: {
            Text("Neon Vision Editor will ask macOS to open its supported text and source-code file types. macOS may request your confirmation.")
        }
#endif
        .onChange(of: supportPurchaseManager.statusMessage, initial: true) { _, message in
            supportStatusAlert.receive(message)
        }
        .onChange(of: supportStatusAlert.isPresented) { _, isPresented in
            if !isPresented { supportStatusAlert.didDismiss() }
        }
        .alert("App Store", isPresented: $supportStatusAlert.isPresented, presenting: supportStatusAlert.message) { message in
            Button("OK", role: .cancel) {
                // A user action acknowledges feedback. SwiftUI's presentation
                // binding only changes local state, never the observed manager.
                if supportPurchaseManager.statusMessage == message {
                    supportPurchaseManager.statusMessage = nil
                }
            }
        } message: { message in
            Text(message)
        }
        .sheet(isPresented: $showDataDisclosureDialog) {
            dataDisclosureDialog
        }
        .sheet(isPresented: $showJevContextRankingDialog) {
            jevContextRankingDialog
        }
        .sheet(isPresented: $showRemoteConnectSheet) {
            remoteConnectSheet
        }
        .sheet(isPresented: $showRemoteAttachSheet) {
            remoteAttachSheet
        }
        .onDisappear(perform: cancelSupportRefreshTask)
    }

    // MARK: - Lifecycle Helpers

    private func cancelSupportRefreshTask() {
        supportRefreshTask?.cancel()
        supportRefreshTask = nil
    }

    private func refreshSupportStoreStateIfNeeded() {
        guard supportRefreshTask == nil else { return }
        supportRefreshTask = Task {
            await supportPurchaseManager.refreshStoreStateIfStale()
            await MainActor.run {
                supportRefreshTask = nil
            }
        }
    }

    private func loadAPITokensIfNeeded() {
        if grokAPIToken.isEmpty { grokAPIToken = SecureTokenStore.token(for: .grok) }
        if openAIAPIToken.isEmpty { openAIAPIToken = SecureTokenStore.token(for: .openAI) }
        if geminiAPIToken.isEmpty { geminiAPIToken = SecureTokenStore.token(for: .gemini) }
        if anthropicAPIToken.isEmpty { anthropicAPIToken = SecureTokenStore.token(for: .anthropic) }
        if openCodeGoAPIToken.isEmpty { openCodeGoAPIToken = SecureTokenStore.token(for: .openCodeGo) }
        if cheaperInferenceAPIToken.isEmpty { cheaperInferenceAPIToken = SecureTokenStore.token(for: .cheaperInference) }
        if apiRouteAPIToken.isEmpty { apiRouteAPIToken = SecureTokenStore.token(for: .apiRoute) }
        if customProviderAPIToken.isEmpty { customProviderAPIToken = SecureTokenStore.token(for: .customProvider) }
        if typeSafeAPIToken.isEmpty { typeSafeAPIToken = SecureTokenStore.token(for: .typeSafe) }
    }

    private var preferredColorSchemeOverride: ColorScheme? {
        ReleaseRuntimePolicy.preferredColorScheme(for: appearance)
    }

#if os(macOS)
    private func applyAppearanceImmediately() {
        ReleaseRuntimePolicy.applyMacApplicationAppearance(appearance)
        for window in NSApp.windows {
            window.contentView?.needsDisplay = true
        }
    }
#endif

    // MARK: - General Settings

    private var toolbarTab: some View {
        settingsContainer(maxWidth: settingsGeneralContentMaxWidth, tabID: "toolbar") {
            settingsSectionHeader(
                icon: "rectangle.topthird.inset.filled",
                title: LocalizedStringKey(localized("Toolbar")),
                subtitle: LocalizedStringKey(localized("Choose the controls and preset shown in the editor toolbar."))
            )
            toolbarSection
        }
    }

#if os(iOS)
    private var toolbarAndTemplatesTab: some View {
        settingsContainer(maxWidth: 640, tabID: "tools") {
            settingsSectionHeader(
                icon: "wrench.and.screwdriver",
                title: "Toolbar & Templates",
                subtitle: "Configure the editor controls and starter templates in one place."
            )
            toolbarSection
            Divider()
                .padding(.vertical, UI.space6)
            templateSettingsSection
            Divider()
                .padding(.vertical, UI.space6)
            DisclosureGroup("AI Settings") {
                aiSection
                    .padding(.top, UI.space12)
                    .onAppear(perform: loadAPITokensIfNeeded)
            }
        }
    }
#endif

#if os(macOS) && !APP_STORE_BUILD
    private var pythonTab: some View {
        settingsContainer(maxWidth: settingsGeneralContentMaxWidth, tabID: "python") {
            settingsSectionHeader(
                icon: "chevron.left.forwardslash.chevron.right",
                title: LocalizedStringKey(localized("Python")),
                subtitle: LocalizedStringKey(localized("Configure the Python interpreter used by the integrated terminal."))
            )
            pythonRuntimeSection
        }
    }
#endif

    private var generalTab: some View {
        settingsContainer(maxWidth: settingsGeneralContentMaxWidth, tabID: "general") {
            settingsSectionHeader(
                icon: "gearshape",
                title: LocalizedStringKey(localized("General")),
                subtitle: LocalizedStringKey(localized("Window behavior, startup defaults, and confirmation preferences."))
            )

#if os(iOS) || os(visionOS)
            if useTwoColumnSettingsLayout && !isVisionSettingsLayout {
                iPadQuickSummaryCard
            }
#endif

#if os(macOS)
            VStack(alignment: .leading, spacing: UI.space8) {
                Text("Section")
                    .font(Typography.footnote)
                    .foregroundStyle(.secondary)
                Picker("Section", selection: $generalSectionTab) {
                    Text("Window").tag("window")
                    Text("Startup").tag("startup")
                    Text("File Handling").tag("fileHandling")
                }
                .pickerStyle(.segmented)
            }
            if generalSectionTab == "window" {
                windowSection
            } else if generalSectionTab == "startup" {
                startupSection
            } else {
                fileHandlingSection
            }
#else
            if useTwoColumnSettingsLayout {
#if os(visionOS)
                visionGeneralSettingsLayout
#else
                LazyVGrid(
                    columns: generalSettingsGridItems,
                    alignment: .leading,
                    spacing: settingsTwoColumnGridSpacing
                    ) {
                    windowSection
                        .frame(minWidth: 0, maxWidth: .infinity, alignment: .topLeading)
                        .background {
                            GeometryReader { proxy in
                                Color.clear.preference(
                                    key: GeneralSettingsCardHeightKey.self,
                                    value: proxy.size.height
                                )
                            }
                        }
                        .frame(
                            maxWidth: .infinity,
                            minHeight: generalSettingsCardHeight > 0 ? generalSettingsCardHeight : nil,
                            alignment: .topLeading
                        )
                    startupSection
                        .frame(minWidth: 0, maxWidth: .infinity, alignment: .topLeading)
                        .background {
                            GeometryReader { proxy in
                                Color.clear.preference(
                                    key: GeneralSettingsCardHeightKey.self,
                                    value: proxy.size.height
                                )
                            }
                        }
                        .frame(
                            maxWidth: .infinity,
                            minHeight: generalSettingsCardHeight > 0 ? generalSettingsCardHeight : nil,
                            alignment: .topLeading
                        )
#if os(macOS)
#endif
                }
#endif
            } else {
                windowSection
#if os(iOS) || os(visionOS)
                if isCompactSettingsLayout {
                    startupSection
                } else {
                    startupSection
                }
#else
                startupSection
#if os(macOS)
#endif
#endif
            }
#endif
        }
        .onPreferenceChange(GeneralSettingsCardHeightKey.self) { height in
            guard height > 0, abs(generalSettingsCardHeight - height) > 0.5 else { return }
            generalSettingsCardHeight = height
        }
    }

    private var settingsGeneralContentMaxWidth: CGFloat {
#if os(macOS)
        return 760
#else
        return 560
#endif
    }

#if os(macOS)
    private var fileHandlingSection: some View {
        GroupBox("File Associations") {
            VStack(alignment: .leading, spacing: UI.space10) {
                Text("Choose whether Neon Vision Editor should be the default app for the text and source-code file types it supports.")
                    .font(.caption)
                    .foregroundStyle(.secondary)

                Button {
                    showDefaultFileAssociationDialog = true
                } label: {
                    Label(
                        isSettingDefaultFileAssociation ? "Setting Default…" : "Make Neon Vision Editor Default",
                        systemImage: "checkmark.circle"
                    )
                }
                .buttonStyle(.borderedProminent)
                .disabled(isSettingDefaultFileAssociation || !DefaultFileAssociation.canSetDefault)
                .accessibilityHint("Asks macOS to make Neon Vision Editor the default app for supported text and source-code files.")

                Text(defaultFileAssociationStatus)
                    .font(.caption)
                    .foregroundStyle(.secondary)

                Divider()

                Label("Quick Look", systemImage: "eye")
                    .font(.headline)
                Text("Quick Look extensions register the file types they can preview, but macOS does not provide a per-app priority setting. For overlapping Markdown or source-code previews, disable competing Quick Look extensions in System Settings > General > Login Items & Extensions > Quick Look.")
                    .font(.caption)
                    .foregroundStyle(.secondary)
                Text("To verify NVE, ensure one enabled Neon Vision Editor entry appears there.")
                    .font(.caption)
                    .foregroundStyle(.secondary)
            }
            .padding(UI.groupPadding)
        }
        .onAppear {
            defaultFileAssociationStatus = DefaultFileAssociation.currentStatus()
        }
    }

    private func setDefaultFileAssociation() {
        guard !isSettingDefaultFileAssociation else { return }
        isSettingDefaultFileAssociation = true
        Task { @MainActor in
            defaultFileAssociationStatus = await DefaultFileAssociation.setAsDefault()
            isSettingDefaultFileAssociation = false
        }
    }

#if !APP_STORE_BUILD
    private var pythonRuntimeSection: some View {
        GroupBox {
            VStack(alignment: .leading, spacing: UI.space10) {
                Text("Python Interpreter")
                    .font(.headline)
                Text("Run selected .py files in the integrated PTY terminal. Leave the path empty to detect a standard Python 3 installation automatically.")
                    .font(.caption)
                    .foregroundStyle(.secondary)

                HStack(spacing: UI.space8) {
                    TextField("Automatic detection", text: $pythonInterpreterPath)
                        .textFieldStyle(.roundedBorder)
                        .font(Typography.monoBody)
                        .accessibilityLabel("Python interpreter path")
                    Button("Choose…") {
                        choosePythonInterpreter()
                    }
                    Button("Automatic") {
                        pythonInterpreterPath = ""
                    }
                }

                if let resolved = PythonRuntimeResolver.resolvedInterpreter(preferredPath: pythonInterpreterPath) {
                    Label("Detected: \(resolved)", systemImage: "checkmark.circle.fill")
                        .font(.caption)
                        .foregroundStyle(.green)
                } else {
                    Label("No executable Python interpreter detected", systemImage: "exclamationmark.triangle")
                        .font(.caption)
                        .foregroundStyle(.secondary)
                }
            }
            .frame(maxWidth: .infinity, alignment: .leading)
        }
    }

    private func choosePythonInterpreter() {
        let panel = NSOpenPanel()
        panel.title = NSLocalizedString("Choose Python Interpreter", comment: "Python interpreter picker title")
        panel.message = "Select an executable Python interpreter."
        panel.canChooseFiles = true
        panel.canChooseDirectories = false
        panel.allowsMultipleSelection = false
        guard panel.runModal() == .OK,
              let url = panel.url,
              FileManager.default.isExecutableFile(atPath: url.path) else { return }
        pythonInterpreterPath = url.path
    }
#endif
#endif

#if os(visionOS)
    private var visionGeneralSettingsLayout: some View { visionGeneralSettingsForm }

    private var visionGeneralSettingsForm: some View {
        VStack(alignment: .leading, spacing: UI.space12) {
            visionDetailHeader(
                title: localized("General"),
                subtitle: localized("Window behavior, startup defaults, and confirmation preferences."),
                icon: "gearshape"
            )

            visionFormSection(title: localized("Current Setup")) {
                visionReadOnlyRow(title: localized("Theme"), value: selectedTheme)
                visionReadOnlyRow(title: localized("Editor Font"), value: editorFontSummaryLabel)
                visionReadOnlyRow(title: localized("AI Model"), value: selectedAIModelDisplayName)
            }

            visionFormSection(title: localized("Window"), footnote: localized("Language changes apply after relaunch.")) {
                visionLabeledRow(title: localized("Appearance")) {
                    Picker("", selection: $appearance) {
                        Text(localized("System")).tag("system")
                        Text(localized("Light")).tag("light")
                        Text(localized("Dark")).tag("dark")
                    }
                    .pickerStyle(.segmented)
                }
                visionLabeledRow(title: localized("App Language")) {
                    visionSettingsMenu(
                        selection: $appLanguageCode,
                        options: appLanguageOptions,
                        label: appLanguageLabel(for:),
                        maxWidth: 220
                    )
                    .accessibilityLabel(localized("App Language"))
                }
                visionToggleRow(title: localized("iCloud Appearance & Theme Sync"), isOn: $iCloudAppearanceThemeSyncEnabled)
                if iCloudAppearanceThemeSyncEnabled {
                    HStack(spacing: UI.space8) {
                        Button(localized("Sync Now")) {
                            let result = AppearanceThemeCloudSync.syncNow()
                            iCloudAppearanceThemeSyncStatus = result.message
                            if result.didApplyRemoteSettings {
                                selectedTheme = canonicalThemeName(selectedTheme)
                            }
                        }
                        Button(localized("Pull from iCloud")) {
                            let result = AppearanceThemeCloudSync.pullRemoteSettings()
                            iCloudAppearanceThemeSyncStatus = result.message
                            if result.didApplyRemoteSettings {
                                selectedTheme = canonicalThemeName(selectedTheme)
                            }
                        }
                    }
                    .buttonStyle(.bordered)
                    Text(iCloudAppearanceThemeSyncStatus)
                        .font(Typography.footnote)
                        .foregroundStyle(.secondary)
                }
            }

            visionFormSection(title: localized("Startup"), footnote: localized("Enable only one startup mode to keep app launch behavior predictable.")) {
                Toggle(localized("Open with Blank Document"), isOn: $openWithBlankDocument)
                    .disabled(reopenLastSession)
                Toggle(localized("Reopen Last Session"), isOn: $reopenLastSession)
                Toggle(localized("Show Recent Files on Empty Documents"), isOn: $showRecentFilesOnEmptyDocuments)
                Toggle(localized("Show Welcome Tour Automatically"), isOn: $showWelcomeTourAutomatically)
                    .accessibilityHint(localized("When disabled, the Welcome Tour remains available from the Help menu and toolbar."))
                Toggle(localized("Automatically Open Shared Imports"), isOn: $shareImportsAutoOpen)
                    .accessibilityHint(localized("When disabled, shared files are saved to the import history without opening editor tabs immediately."))
                Toggle(localized("Confirm Before Closing Dirty Tab"), isOn: $confirmCloseDirtyTab)
                Toggle(localized("Confirm Before Clearing Editor"), isOn: $confirmClearEditor)
                visionLabeledRow(title: localized("Default New File Language")) {
                    visionSettingsMenu(
                        selection: $defaultNewFileLanguage,
                        options: templateLanguages,
                        label: languageLabel(for:),
                        maxWidth: 220
                    )
                    .accessibilityLabel(localized("Default New File Language"))
                }
                Text("Files sync through the storage provider you choose, such as iCloud Drive or a network folder. Neon Vision Editor does not use a separate sync account or database.")
                    .font(Typography.footnote)
                    .foregroundStyle(.secondary)
                Text("Open tabs, selected files, and cursor positions are saved locally on this device. If another device changes a file, Neon asks before you overwrite it.")
                    .font(Typography.footnote)
                    .foregroundStyle(.secondary)
            }

        }
        .onChange(of: openWithBlankDocument) { _, isEnabled in
            if isEnabled {
                reopenLastSession = false
            }
        }
        .onChange(of: reopenLastSession) { _, isEnabled in
            if isEnabled {
                openWithBlankDocument = false
            }
        }
    }

    private var visionToolbarSettings: some View {
        VStack(alignment: .leading, spacing: UI.space12) {
            visionDetailHeader(
                title: localized("Toolbar"),
                subtitle: localized("Choose which controls stay visible in the visionOS toolbar."),
                icon: "rectangle.topthird.inset.filled"
            )
            visionFormSection(title: localized("Visible Controls")) {
                visionSettingsMenu(
                    selection: toolbarPresetBinding,
                    options: ToolbarPreset.allCases.map(\.rawValue),
                    label: { ToolbarPreset(rawValue: $0)?.title ?? $0 },
                    maxWidth: .infinity
                )
                Text(localized("Each preset shows its own fixed set of toolbar symbols. Settings and preset help remain available in every preset."))
                    .font(Typography.footnote)
                    .foregroundStyle(.secondary)
                if toolbarUseCustomFiveIOS {
                    Button(action: { showToolbarIconChooser = true }) {
                        Label(localized("Choose Custom Toolbar Icons"), systemImage: "line.3.horizontal.decrease.circle")
                    }
                    .buttonStyle(.bordered)
                } else {
                    Button(action: chooseAndReorderToolbarIconsIOS) {
                        Label(localized("Choose and Reorder Icons"), systemImage: "line.3.horizontal.decrease.circle")
                    }
                    .buttonStyle(.bordered)
                }
            }
        }
        .sheet(isPresented: $showToolbarIconChooser) {
            toolbarIconChooserSheet
        }
    }

    private var visionAppearanceSettings: some View {
        let isCustom = selectedTheme == "Custom"
        let palette = themePaletteColors(for: selectedTheme)
        let previewTheme = currentEditorTheme(colorScheme: effectiveSettingsColorScheme)
        return VStack(alignment: .leading, spacing: UI.space12) {
            visionDetailHeader(
                title: localized("Appearance"),
                subtitle: localized("Theme and token colors."),
                icon: "paintpalette"
            )
            visionMarkdownPreviewReaderSettings
            themeSelectionPane(includesMarkdownPreviewSettings: false)
            themeCustomizationPane(isCustom: isCustom, palette: palette, previewTheme: previewTheme)
        }
    }

    private var visionMarkdownPreviewReaderSettings: some View {
        let selectedStyle = ContentView.VisionMarkdownPreviewReaderStyle(rawValue: markdownPreviewReaderStyleVisionRaw) ?? .systemGlass
        return visionFormSection(title: localized("Editor & Markdown Preview"), footnote: localized("Changes the editor and preview reading surface, not the window glass.")) {
            Picker(localized("Reading Surface"), selection: $markdownPreviewReaderStyleVisionRaw) {
                ForEach(ContentView.VisionMarkdownPreviewReaderStyle.allCases) { style in
                    Text(localized(style.title)).tag(style.rawValue)
                }
            }
            .pickerStyle(.menu)
            .accessibilityLabel(localized("Editor and Markdown Preview Reading Surface"))

            Text(localized(selectedStyle.title))
                .font(.caption)
                .foregroundStyle(.secondary)
        }
    }

    private func visionFormSection<Content: View>(
        title: String,
        footnote: String? = nil,
        @ViewBuilder content: () -> Content
    ) -> some View {
        VStack(alignment: .leading, spacing: UI.space8) {
            Text(title)
                .font(.subheadline.weight(.semibold))
                .foregroundStyle(.secondary)
            VStack(alignment: .leading, spacing: UI.space8) {
                content()
            }
            .padding(.horizontal, UI.space12)
            .padding(.vertical, UI.space10)
            .frame(maxWidth: .infinity, alignment: .leading)
            .background(
                RoundedRectangle(cornerRadius: 12, style: .continuous)
                    .fill(Color.white.opacity(effectiveSettingsColorScheme == .dark ? 0.06 : 0.14))
            )
            .overlay(
                RoundedRectangle(cornerRadius: 12, style: .continuous)
                    .stroke(Color.secondary.opacity(effectiveSettingsColorScheme == .dark ? 0.18 : 0.12), lineWidth: 1)
            )
            if let footnote {
                Text(footnote)
                    .font(Typography.footnote)
                    .foregroundStyle(.secondary)
                    .fixedSize(horizontal: false, vertical: true)
            }
        }
        .frame(maxWidth: .infinity, alignment: .leading)
    }

    private func visionReadOnlyRow(title: String, value: String) -> some View {
        HStack(alignment: .firstTextBaseline, spacing: UI.space12) {
            Text(title)
                .foregroundStyle(.secondary)
                .frame(width: 190, alignment: .leading)
            Text(value)
                .font(.body.weight(.semibold))
                .lineLimit(1)
                .truncationMode(.middle)
            Spacer(minLength: 0)
        }
        .accessibilityElement(children: .combine)
    }

    private func visionLabeledRow<Content: View>(title: String, @ViewBuilder content: () -> Content) -> some View {
        HStack(alignment: .center, spacing: UI.space12) {
            Text(title)
                .foregroundStyle(.primary)
                .frame(width: 190, alignment: .leading)
            content()
                .frame(maxWidth: .infinity, alignment: .leading)
        }
    }

    private func visionToggleRow(title: String, isOn: Binding<Bool>) -> some View {
        Toggle(title, isOn: isOn)
            .toggleStyle(.switch)
    }
#endif

    @ViewBuilder
    private var toolbarSection: some View {
#if os(visionOS)
        settingsCardSection(
            title: LocalizedStringKey(localized("Toolbar")),
            icon: "rectangle.topthird.inset.filled",
            emphasis: .secondary,
            showsAccentStripe: false,
            tip: LocalizedStringKey(localized("Visible groups expand into the available toolbar width and overflow only when the window is too narrow."))
        ) {
            iOSLabeledRow(LocalizedStringKey(localized("Toolbar Preset"))) {
                visionSettingsMenu(
                    selection: toolbarPresetBinding,
                    options: ToolbarPreset.allCases.map(\.rawValue),
                    label: { ToolbarPreset(rawValue: $0)?.title ?? $0 },
                    maxWidth: .infinity
                )
            }
            Text(localized("Each preset shows its own fixed set of toolbar symbols. Settings and preset help remain available in every preset."))
                .font(Typography.footnote)
                .foregroundStyle(.secondary)
            if toolbarUseCustomFiveIOS {
                iOSLabeledRow(LocalizedStringKey(localized("Selected Icons"))) {
                    Button(action: { showToolbarIconChooser = true }) {
                        Label(toolbarCustomSelectionSummary, systemImage: "line.3.horizontal.decrease.circle")
                    }
                    .buttonStyle(.bordered)
                }
            }
        }
#elseif os(iOS)
        settingsCardSection(
            title: LocalizedStringKey(localized("Toolbar")),
            icon: "rectangle.topthird.inset.filled",
            showsAccentStripe: false,
            tip: LocalizedStringKey(localized("Choose which toolbar groups stay visible on iPhone and iPad."))
        ) {
            if isCompactSettingsLayout {
                HStack(alignment: .center, spacing: UI.space12) {
                    Image(systemName: selectedIOSPreset.icon)
                        .frame(width: 24)
                        .accessibilityLabel(LocalizedStringKey(localized("Toolbar Preset")))
                    Spacer(minLength: 0)
                    toolbarPresetPicker(useCompactTitle: true)
                }
            } else {
                iOSLabeledRow(LocalizedStringKey(localized("Toolbar Preset"))) {
                    toolbarPresetPicker(useCompactTitle: false)
                }
            }
            Text(localized("Each preset shows its own fixed set of toolbar symbols. Settings and preset help remain available in every preset."))
                .font(Typography.footnote)
                .foregroundStyle(.secondary)
            if !toolbarUseCustomFiveIOS {
                iOSLabeledRow(LocalizedStringKey(localized("Toolbar Icons"))) {
                    Button(action: chooseAndReorderToolbarIconsIOS) {
                        Label(localized("Choose and Reorder Icons"), systemImage: "line.3.horizontal.decrease.circle")
                    }
                    .buttonStyle(.bordered)
                }
            }
            iOSToggleRow(
                LocalizedStringKey(localized("Show Mobile Button Labels")),
                isOn: $toolbarButtonLabelsIOS
            )
            iOSToggleRow(
                LocalizedStringKey(localized("Use Large Toolbar Symbols")),
                isOn: $toolbarLargeSymbolsIOS
            )
            iOSToggleRow(
                LocalizedStringKey(localized("Use System Liquid Glass")),
                isOn: $shouldUseLiquidGlass
            )
            Text(localized("Applies the system-adaptive Liquid Glass appearance to the editor toolbar, status pill, and keyboard bar, including Clear or Tinted Glass and accessibility settings."))
                .font(Typography.footnote)
                .foregroundStyle(.secondary)
            if toolbarUseCustomFiveIOS {
                    iOSLabeledRow(LocalizedStringKey(localized("Custom Actions Shown"))) {
                    Picker("", selection: $toolbarFavoriteCountIOS) {
                        Text("4").tag(4)
                        Text("5").tag(5)
                        Text("6").tag(6)
                        Text("7").tag(7)
                        Text("8").tag(8)
                        Text("10").tag(10)
                        Text(localized("All")).tag(99)
                    }
                    .pickerStyle(.segmented)
                }
                iOSLabeledRow(LocalizedStringKey(localized("Selected Icons"))) {
                    Button(action: { showToolbarIconChooser = true }) {
                        HStack(spacing: 8) {
                            Image(systemName: "line.3.horizontal.decrease.circle")
                            Text(toolbarCustomSelectionSummary)
                        }
                    }
                    .buttonStyle(.bordered)
                }
            }
        }
        .sheet(isPresented: $showToolbarIconChooser) {
            toolbarIconChooserSheet
        }
#elseif os(macOS)
        VStack(alignment: .leading, spacing: UI.space16) {
            Picker("Section", selection: $toolbarSettingsSectionTab) {
                Text("Presets").tag("presets")
                Text("Individual").tag("individual")
            }
            .pickerStyle(.segmented)

            if toolbarSettingsSectionTab == "presets" {
            GroupBox(localized("Presets")) {
                VStack(alignment: .leading, spacing: UI.space12) {
                    Text(localized("Presets group the most useful toolbar actions for a specific workflow. Select one to apply it immediately."))
                        .font(Typography.footnote)
                        .foregroundStyle(.secondary)

                    LazyVGrid(
                        columns: [GridItem(.flexible(), alignment: .top), GridItem(.flexible(), alignment: .top)],
                        alignment: .leading,
                        spacing: UI.space10
                    ) {
                        ForEach(ToolbarPreset.allCases) { preset in
                            macToolbarPresetCard(preset)
                        }
                    }
                }
                .padding(.vertical, UI.space6)
            }
            } else {

            GroupBox(localized("Individual toolbar settings")) {
                VStack(alignment: .leading, spacing: UI.space10) {
                    Text(localized("Choose Custom to control each workflow action independently. Settings and preset help always remain visible."))
                        .font(Typography.footnote)
                        .foregroundStyle(.secondary)

                    HStack(spacing: UI.space10) {
                        Picker(localized("Toolbar Preset"), selection: macToolbarPresetBinding) {
                            ForEach(ToolbarPreset.allCases) { preset in
                                ToolbarPresetLabel(preset: preset, title: preset.title)
                                    .tag(preset.rawValue)
                            }
                        }
                        .pickerStyle(.menu)

                        Spacer()

                        Button {
                            toolbarUseCustomMac = true
                            toolbarPresetMacRaw = ToolbarPreset.custom.rawValue
                            if toolbarCustomIDsMac.isEmpty {
                                toolbarCustomIDsMac = macToolbarSelectableIDs.joined(separator: ",")
                            }
                            showToolbarIconChooser = true
                        } label: {
                            Label(localized("Choose Individual Icons"), systemImage: "line.3.horizontal.decrease.circle")
                        }
                        .buttonStyle(.bordered)
                    }

                    Text(macToolbarSelectionSummaryText)
                        .font(Typography.footnote)
                        .foregroundStyle(.secondary)
                }
                .padding(.vertical, UI.space6)
            }
            }
        }
        .sheet(isPresented: $showToolbarIconChooser) {
            macToolbarIconChooserSheet
        }
#else
        EmptyView()
#endif
    }

    private var windowSection: some View {
#if os(iOS) || os(visionOS)
        settingsCardSection(
            title: LocalizedStringKey(localized("Window")),
            icon: "macwindow.badge.plus",
            showsAccentStripe: false,
            tip: LocalizedStringKey(localized("Choose how windows open and how appearance is applied."))
        ) {
            iOSLabeledRow(LocalizedStringKey(localized("Appearance"))) {
                Picker("", selection: $appearance) {
                    Text(localized("System")).tag("system")
                    Text(localized("Light")).tag("light")
                    Text(localized("Dark")).tag("dark")
                }
                .pickerStyle(.segmented)
            }

            iOSLabeledRow(LocalizedStringKey(localized("App Language"))) {
#if os(visionOS)
                visionSettingsMenu(
                    selection: $appLanguageCode,
                    options: appLanguageOptions,
                    label: appLanguageLabel(for:),
                    maxWidth: .infinity
                )
                .accessibilityLabel(localized("App Language"))
#else
                Picker("", selection: $appLanguageCode) {
                    ForEach(appLanguageOptions, id: \.self) { languageCode in
                        Text(appLanguageLabel(for: languageCode)).tag(languageCode)
                    }
                }
                .neonSettingsDropdown(maxWidth: .infinity)
                .accessibilityLabel(localized("App Language"))
#endif
            }

            Text(localized("Language changes apply after relaunch."))
                .font(Typography.footnote)
                .foregroundStyle(.secondary)

            if supportsTranslucency {
                iOSToggleRow(LocalizedStringKey(localized("Translucent Window")), isOn: $translucentWindow)
            }

            iCloudAppearanceThemeSyncControls
        }
#else
        GroupBox(localized("Window")) {
            VStack(alignment: .leading, spacing: UI.space12) {

                HStack(alignment: .center, spacing: UI.space12) {
                    Text(localized("Appearance"))
                        .frame(width: isCompactSettingsLayout ? nil : standardLabelWidth, alignment: .leading)
                    Picker("", selection: $appearance) {
                        Text(localized("System")).tag("system")
                        Text(localized("Light")).tag("light")
                        Text(localized("Dark")).tag("dark")
                    }
                        .pickerStyle(.segmented)
                }

                HStack(alignment: .center, spacing: UI.space12) {
                    Text(localized("App Language"))
                        .frame(width: isCompactSettingsLayout ? nil : standardLabelWidth, alignment: .leading)
                    Picker("", selection: $appLanguageCode) {
                        ForEach(appLanguageOptions, id: \.self) { languageCode in
                            Text(appLanguageLabel(for: languageCode)).tag(languageCode)
                        }
                    }
                    .neonSettingsDropdown(maxWidth: isCompactSettingsLayout ? .infinity : macSettingsControlMaxWidth)
                    .accessibilityLabel(localized("App Language"))
                }

                Text(localized("Language changes apply after relaunch."))
                    .font(Typography.footnote)
                    .foregroundStyle(.secondary)
                    .frame(maxWidth: .infinity, alignment: .leading)

                HStack(alignment: .center, spacing: UI.space12) {
                    Text(localized("Toolbar Symbols"))
                        .frame(width: isCompactSettingsLayout ? nil : standardLabelWidth, alignment: .leading)
                    Picker("", selection: $toolbarSymbolsColorMacRaw) {
                        Text(localized("Blue")).tag("blue")
                        Text(localized("Dark Gray")).tag("darkGray")
                        Text(localized("Black")).tag("black")
                    }
                    .pickerStyle(.segmented)
                }

                Toggle(localized("Simple Start Mode"), isOn: $isToolbarCollapsed)
                    .help(localized("Starts the editor with the macOS toolbar collapsed."))
                    .accessibilityHint(localized("Starts the editor with the macOS toolbar collapsed."))
                    .frame(maxWidth: .infinity, alignment: .leading)

                Toggle(localized("Open files on the current desktop"), isOn: $openFilesOnCurrentDesktop)
                    .help(localized("Reuse an editor on this desktop, or open a new window without switching desktops."))
                Toggle(localized("Show Menu Bar Icon"), isOn: $showMenuBarIconMac)
                    .help(localized("Shows the Welcome Tour shortcut in the macOS menu bar."))
                    .accessibilityHint(localized("Shows or hides the Welcome Tour shortcut in the macOS menu bar."))
                    .frame(maxWidth: .infinity, alignment: .leading)

                if supportsTranslucency {
                    Toggle(localized("Translucent Window"), isOn: $translucentWindow)
                        .frame(maxWidth: .infinity, alignment: .leading)

                    Toggle(localized("Opaque Editor Canvas"), isOn: $opaqueEditorSurfaceMac)
                        .help(localized("Uses the selected theme's solid background in the editor while keeping sidebars translucent."))
                        .accessibilityHint(localized("Keeps editor colors fully opaque without disabling sidebar translucency."))
                        .frame(maxWidth: .infinity, alignment: .leading)
                        .disabled(translucentWindow)

                    HStack(alignment: .center, spacing: UI.space8) {
                        Text(localized("Window Surface"))
                            .frame(width: isCompactSettingsLayout ? nil : standardLabelWidth, alignment: .leading)
                        Text(localized("Frosted Glass"))
                            .font(.caption)
                            .foregroundStyle(.secondary)
                        Slider(
                            value: macFrostedGlassSliderValue,
                            in: 0...4,
                            step: 1
                        )
                        .frame(maxWidth: macSettingsControlMaxWidth)
                        .disabled(!translucentWindow)
                        .help(localized("Adjusts the window surface from frosted glass to transparent."))
                        .accessibilityLabel(localized("Window Surface"))
                        .accessibilityValue(localized(selectedMacTranslucencyMode.title))
                        .accessibilityHint(localized("Adjusts the window surface from frosted glass to transparent."))
                        Text(localized("Transparent"))
                            .font(.caption)
                            .foregroundStyle(.secondary)
                    }
                }

                Divider()

                iCloudAppearanceThemeSyncControls
            }
            .padding(UI.groupPadding)
        }
#endif
    }

    private var iCloudAppearanceThemeSyncControls: some View {
        VStack(alignment: .leading, spacing: UI.space10) {
            Toggle(localized("iCloud Appearance & Theme Sync"), isOn: $iCloudAppearanceThemeSyncEnabled)
                .accessibilityHint("Syncs appearance and theme settings with iCloud Key-Value Store.")

            Text(localized("Syncs only appearance and theme preferences across your signed-in devices. Documents, API tokens, and remote connection details are not synced."))
                .font(Typography.footnote)
                .foregroundStyle(.secondary)
                .fixedSize(horizontal: false, vertical: true)

            HStack(spacing: UI.space8) {
                Button(localized("Sync Now")) {
                    let result = AppearanceThemeCloudSync.syncNow()
                    iCloudAppearanceThemeSyncStatus = result.message
                    if result.didApplyRemoteSettings {
                        selectedTheme = canonicalThemeName(selectedTheme)
#if os(macOS)
                        applyAppearanceImmediately()
#endif
                    }
                }
                .disabled(!iCloudAppearanceThemeSyncEnabled)

                Button(localized("Pull from iCloud")) {
                    let result = AppearanceThemeCloudSync.pullRemoteSettings()
                    iCloudAppearanceThemeSyncStatus = result.message
                    if result.didApplyRemoteSettings {
                        selectedTheme = canonicalThemeName(selectedTheme)
#if os(macOS)
                        applyAppearanceImmediately()
#endif
                    }
                }
                .disabled(!iCloudAppearanceThemeSyncEnabled)
            }

            Text(iCloudAppearanceThemeSyncStatus)
                .font(Typography.footnote)
                .foregroundStyle(.secondary)
                .fixedSize(horizontal: false, vertical: true)
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .accessibilityElement(children: .contain)
    }

    private var editorFontSection: some View {
#if os(iOS) || os(visionOS)
        settingsCardSection(
            title: LocalizedStringKey(localized("Editor Font")),
            icon: "textformat",
            emphasis: .secondary,
            showsAccentStripe: false
        ) {
            iOSToggleRow(LocalizedStringKey(localized("Use System Font")), isOn: $useSystemFont)

            iOSLabeledRow(LocalizedStringKey(localized("Font"))) {
                HStack(spacing: UI.space8) {
                    Picker("", selection: selectedFontBinding) {
                        Text(localized("System")).tag(systemFontSentinel)
                        ForEach(availableEditorFonts, id: \.self) { fontName in
                            Text(fontName).tag(fontName)
                        }
                    }
                    .neonSettingsDropdown(maxWidth: .infinity)
                    .accessibilityLabel(localized("Font"))
#if os(iOS)
                    // The system font picker groups fonts by family, previews
                    // them and has search, which the plain list of PostScript
                    // names cannot offer.
                    Button(localized("Choose…")) {
                        showsSystemFontPicker = true
                    }
                    .buttonStyle(.borderless)
                    .fixedSize()
                    .sheet(isPresented: $showsSystemFontPicker) {
                        SystemEditorFontPicker(
                            selectedPostScriptName: useSystemFont ? "" : editorFontName,
                            onPick: { postScriptName in
                                selectPickedEditorFont(postScriptName)
                                showsSystemFontPicker = false
                            },
                            onCancel: { showsSystemFontPicker = false }
                        )
                        .ignoresSafeArea()
                    }
#endif
                }
            }

            iOSLabeledRow(LocalizedStringKey(localized("Font Size"))) {
                HStack(spacing: UI.space12) {
                    Text(localized("%lld pt", Int64(Int(editorFontSize))))
                        .font(.body.monospacedDigit())
                        .frame(minWidth: 64, alignment: .trailing)
                    Stepper("", value: $editorFontSize, in: 10...28, step: 1)
                        .labelsHidden()
                }
            }

            VStack(alignment: .leading, spacing: UI.space8) {
                HStack(alignment: .firstTextBaseline, spacing: UI.space12) {
                    Text(localized("Line Height"))
                        .frame(width: iOSSettingsLabelWidth, alignment: .leading)
                    Spacer(minLength: 0)
                    Text(String(format: "%.2fx", lineHeight))
                        .font(.body.monospacedDigit())
                        .frame(width: 64, alignment: .trailing)
                }
                Slider(value: $lineHeight, in: 1.0...1.8, step: 0.05)
            }

            VStack(alignment: .leading, spacing: UI.space8) {
                HStack(alignment: .firstTextBaseline, spacing: UI.space12) {
                    Text(localized("Character Spacing"))
                        .frame(width: iOSSettingsLabelWidth, alignment: .leading)
                    Spacer(minLength: 0)
                    Text(String(format: "%.1f pt", letterSpacing))
                        .font(.body.monospacedDigit())
                        .frame(width: 64, alignment: .trailing)
                }
                Slider(value: $letterSpacing, in: -0.5...2.0, step: 0.1)
            }
        }
#else
        GroupBox(localized("Editor Font")) {
            VStack(alignment: .leading, spacing: UI.space12) {
                Toggle(localized("Use System Font"), isOn: $useSystemFont)
                    .frame(maxWidth: .infinity, alignment: .leading)

                HStack(alignment: .center, spacing: UI.space12) {
                    Text(localized("Font"))
                        .frame(width: isCompactSettingsLayout ? nil : standardLabelWidth, alignment: .leading)
                    VStack(alignment: .leading, spacing: UI.space8) {
                        HStack(spacing: UI.space8) {
                            Text(useSystemFont ? localized("System") : (editorFontName.isEmpty ? localized("System") : editorFontName))
                                .font(Typography.footnote)
                                .foregroundStyle(.secondary)
                                .lineLimit(1)
                                .truncationMode(.middle)
                                .help(useSystemFont || editorFontName.isEmpty ? localized("System") : editorFontName)
                            Button(showFontList ? localized("Hide Font List") : localized("Show Font List")) {
                                showFontList.toggle()
                            }
                            .buttonStyle(.borderless)
                        }
                        if showFontList {
                            Picker("", selection: selectedFontBinding) {
                                Text(localized("System")).tag(systemFontSentinel)
                                ForEach(availableEditorFonts, id: \.self) { fontName in
                                    Text(fontName).tag(fontName)
                                }
                            }
                            .neonSettingsDropdown(maxWidth: isCompactSettingsLayout ? .infinity : macSettingsControlMaxWidth)
                            .accessibilityLabel(localized("Font"))
                        }
                    }
                    .frame(maxWidth: isCompactSettingsLayout ? .infinity : macSettingsControlMaxWidth, alignment: .leading)
#if os(macOS)
                    Button(localized("Choose…")) {
                        useSystemFont = false
                        showFontList = true
                    }
                    .disabled(useSystemFont)
#endif
                }

                HStack(alignment: .center, spacing: UI.space12) {
                    Text(localized("Font Size"))
                        .frame(width: isCompactSettingsLayout ? nil : standardLabelWidth, alignment: .leading)
                    Stepper(value: $editorFontSize, in: 10...28, step: 1) {
                        Text(localized("%lld pt", Int64(Int(editorFontSize))))
                    }
                    .frame(maxWidth: isCompactSettingsLayout ? .infinity : 220, alignment: .leading)
                }

                HStack(alignment: .center, spacing: UI.space12) {
                    Text(localized("Line Height"))
                        .frame(width: isCompactSettingsLayout ? nil : standardLabelWidth, alignment: .leading)
                    Slider(value: $lineHeight, in: 1.0...1.8, step: 0.05)
                        .frame(maxWidth: isCompactSettingsLayout ? .infinity : macSettingsControlMaxWidth)
                    Text(String(format: "%.2fx", lineHeight))
                        .frame(width: 54, alignment: .trailing)
                }

                HStack(alignment: .center, spacing: UI.space12) {
                    Text(localized("Character Spacing"))
                        .frame(width: isCompactSettingsLayout ? nil : standardLabelWidth, alignment: .leading)
                    Slider(value: $letterSpacing, in: -0.5...2.0, step: 0.1)
                        .frame(maxWidth: isCompactSettingsLayout ? .infinity : macSettingsControlMaxWidth)
                    Text(String(format: "%.1f pt", letterSpacing))
                        .frame(width: 54, alignment: .trailing)
                }
            }
            .padding(UI.groupPadding)
        }
#endif
    }

    private var startupSection: some View {
        Group {
#if os(iOS) || os(visionOS)
            settingsCardSection(
                title: LocalizedStringKey(localized("Startup")),
                icon: "bolt.horizontal",
                emphasis: .secondary,
                showsAccentStripe: false
            ) {
                startupSectionContent
            }
#else
            GroupBox(localized("Startup")) {
                startupSectionContent
                    .padding(UI.groupPadding)
            }
#endif
        }
        .onChange(of: openWithBlankDocument) { _, isEnabled in
            if isEnabled {
                reopenLastSession = false
            }
        }
        .onChange(of: reopenLastSession) { _, isEnabled in
            if isEnabled {
                openWithBlankDocument = false
            }
        }
    }

    private var startupSectionContent: some View {
        VStack(alignment: .leading, spacing: UI.space12) {
            Toggle(localized("Open with Blank Document"), isOn: $openWithBlankDocument)
                .disabled(reopenLastSession)
            Toggle(localized("Reopen Last Session"), isOn: $reopenLastSession)
            Toggle(localized("Show Recent Files on Empty Documents"), isOn: $showRecentFilesOnEmptyDocuments)
            Toggle(localized("Show Welcome Tour Automatically"), isOn: $showWelcomeTourAutomatically)
                .accessibilityHint(localized("When disabled, the Welcome Tour remains available from the Help menu and toolbar."))
            Toggle(localized("Automatically Open Shared Imports"), isOn: $shareImportsAutoOpen)
                .accessibilityHint(localized("When disabled, shared files are saved to the import history without opening editor tabs immediately."))
            Toggle(localized("Confirm Before Closing Dirty Tab"), isOn: $confirmCloseDirtyTab)
            Toggle(localized("Confirm Before Clearing Editor"), isOn: $confirmClearEditor)
            HStack(alignment: .center, spacing: UI.space12) {
                Text(localized("Default New File Language"))
                    .frame(width: isCompactSettingsLayout ? nil : startupLabelWidth, alignment: .leading)
#if os(visionOS)
                visionSettingsMenu(
                    selection: $defaultNewFileLanguage,
                    options: templateLanguages,
                    label: languageLabel(for:),
                    maxWidth: isCompactSettingsLayout ? .infinity : macSettingsControlMaxWidth
                )
                .accessibilityLabel(localized("Default New File Language"))
#else
                Picker("", selection: $defaultNewFileLanguage) {
                    ForEach(templateLanguages, id: \.self) { lang in
                        Text(languageLabel(for: lang)).tag(lang)
                    }
                }
                .neonSettingsDropdown(maxWidth: isCompactSettingsLayout ? .infinity : macSettingsControlMaxWidth)
                .accessibilityLabel(localized("Default New File Language"))
#endif
            }
            Text(localized("Tip: Enable only one startup mode to keep app launch behavior predictable."))
                .font(Typography.footnote)
                .foregroundStyle(.secondary)
            Text("Files sync through the storage provider you choose, such as iCloud Drive or a network folder. Neon Vision Editor does not use a separate sync account or database.")
                .font(Typography.footnote)
                .foregroundStyle(.secondary)
            Text("Open tabs, selected files, and cursor positions are saved locally on this device. If another device changes a file, Neon asks before you overwrite it.")
                .font(Typography.footnote)
                .foregroundStyle(.secondary)
        }
    }

#if os(iOS) || os(visionOS)
    // MARK: - iOS Toolbar Customization

    private var toolbarPresetBinding: Binding<String> {
        Binding(
            get: { toolbarPresetIOSRaw },
            set: { rawValue in
                toolbarPresetIOSRaw = rawValue
                toolbarUseCustomFiveIOS = rawValue == ToolbarPreset.custom.rawValue
                if toolbarUseCustomFiveIOS && toolbarCustomFiveIDsIOS.isEmpty {
                    toolbarCustomFiveIDsIOS = ToolbarPreset.mobileSelectableIDs
                        .filter { !ToolbarActionSelection.universallyAvailableMobileActionIDs.contains($0) }
                        .prefix(toolbarFavoriteCountIOS)
                        .joined(separator: ",")
                }
            }
        )
    }

    private var toolbarCustomSelectedIDs: Set<String> {
        ToolbarActionSelection.limitedSelectedIDs(
            from: toolbarCustomFiveIDsIOS,
            orderedIDs: ToolbarPreset.mobileSelectableIDs,
            excluding: ToolbarActionSelection.universallyAvailableMobileActionIDs,
            limit: toolbarCustomIconLimit
        )
    }

    private var toolbarCustomSelectionSummary: String {
        "\(toolbarCustomSelectedIDs.count)/\(toolbarCustomIconLimit)"
    }

    private var toolbarCustomIconLimit: Int {
        ToolbarActionSelection.customSelectableActionLimit(
            requestedCount: toolbarFavoriteCountIOS,
            fallback: ToolbarPreset.mobileSelectableIDs.count
        )
    }

    private var toolbarIconChooserOptions: [ToolbarIconOption] {
        let available = ToolbarIconOption.allCases.filter {
            ToolbarPreset.mobileSelectableIDs.contains($0.rawValue)
                && $0.rawValue != "help"
        }
        let selected = ToolbarActionSelection.orderedIDs(from: toolbarCustomFiveIDsIOS, fallback: [])
            .filter { selectedID in available.contains { $0.rawValue == selectedID } }
        let selectedSet = Set(selected)
        let remaining = available.map(\.rawValue).filter { !selectedSet.contains($0) }
        let byID = Dictionary(uniqueKeysWithValues: available.map { ($0.rawValue, $0) })
        return (selected + remaining).compactMap { byID[$0] }
    }

    @ViewBuilder
    private var toolbarIconChooserSheet: some View {
        NavigationStack {
            List {
                Section("Choose up to \(toolbarCustomIconLimit) icons · tap Edit to reorder") {
                    ForEach(toolbarIconChooserOptions) { option in
                        Button(action: { toggleToolbarCustomIcon(option.rawValue) }) {
                            HStack {
                                Text(option.localizedTitle)
                                Spacer()
                                if toolbarCustomSelectedIDs.contains(option.rawValue) || option.rawValue == "settings" {
                                    Image(systemName: "checkmark.circle.fill")
                                        .foregroundStyle(.blue)
                                } else {
                                    Image(systemName: "circle")
                                        .foregroundStyle(.secondary)
                                }
                            }
                        }
                        .buttonStyle(.plain)
                        .accessibilityValue(toolbarCustomSelectedIDs.contains(option.rawValue) || option.rawValue == "settings" ? "Selected" : "Not selected")
                    }
                    .onMove(perform: moveToolbarCustomIcons)
                }
            }
            .navigationTitle("Toolbar Icons")
            .toolbar {
                ToolbarItem(placement: .topBarLeading) {
                    Button("Reset") {
                        toolbarCustomFiveIDsIOS = ""
                    }
                }
                ToolbarItem(placement: .principal) {
                    EditButton()
                }
                ToolbarItem(placement: .topBarTrailing) {
                    Button("Done") { showToolbarIconChooser = false }
                }
            }
            .environment(\.editMode, $toolbarChooserEditMode)
        }
    }

    /// Choosing or reordering individual icons is a Custom preset feature; switch to it
    /// (seeding the selection like the preset picker does) and open the chooser.
    private func chooseAndReorderToolbarIconsIOS() {
        // Start from the icons the current preset shows, so the toolbar does not
        // change just because the chooser was opened. An earlier custom set is kept.
        if toolbarCustomFiveIDsIOS.isEmpty {
            toolbarCustomFiveIDsIOS = (ToolbarPreset(rawValue: toolbarPresetIOSRaw) ?? .standard).mobileIDs
                .filter {
                    ToolbarPreset.mobileSelectableIDs.contains($0)
                        && !ToolbarActionSelection.universallyAvailableMobileActionIDs.contains($0)
                }
                .joined(separator: ",")
        }
        toolbarPresetBinding.wrappedValue = ToolbarPreset.custom.rawValue
        showToolbarIconChooser = true
    }

    private func moveToolbarCustomIcons(from source: IndexSet, to destination: Int) {
        var reorderedIDs = toolbarIconChooserOptions.map(\.rawValue)
        reorderedIDs.move(fromOffsets: source, toOffset: destination)
        let selectedIDs = toolbarCustomSelectedIDs
        toolbarCustomFiveIDsIOS = reorderedIDs
            .filter { selectedIDs.contains($0) || $0 == "settings" }
            .joined(separator: ",")
    }

    private func toggleToolbarCustomIcon(_ rawValue: String) {
        guard rawValue != "settings" else { return } // Always available, but reorderable.
        let previousOrder = toolbarCustomFiveIDsIOS
        let configurableIDs = ToolbarActionSelection.orderedIDs(
            from: toolbarCustomFiveIDsIOS,
            fallback: []
        )
        .filter { !ToolbarActionSelection.universallyAvailableMobileActionIDs.contains($0) }
        let updatedSelection = ToolbarActionSelection.toggledSelectionRawValue(
            toggledID: rawValue,
            currentRawValue: configurableIDs.joined(separator: ","),
            orderedIDs: ToolbarPreset.mobileSelectableIDs,
            limit: toolbarCustomIconLimit
        )
        toolbarCustomFiveIDsIOS = ToolbarActionSelection.orderedActions(
            ToolbarActionSelection.orderedIDs(from: updatedSelection, fallback: ["settings"]),
            customIDsRawValue: previousOrder,
            id: { $0 }
        ).joined(separator: ",")
    }

    private var iOSSettingsLabelWidth: CGFloat {
        #if os(visionOS)
        return useTwoColumnSettingsLayout ? 210 : 156
        #else
        useTwoColumnSettingsLayout ? 176 : 138
        #endif
    }

#if os(iOS)
    private var selectedIOSPreset: ToolbarPreset {
        ToolbarPreset(rawValue: toolbarPresetIOSRaw) ?? .standard
    }

    private func toolbarPresetPicker(useCompactTitle: Bool) -> some View {
        Picker("", selection: toolbarPresetBinding) {
            ForEach(ToolbarPreset.allCases) { preset in
                ToolbarPresetLabel(
                    preset: preset,
                    title: useCompactTitle ? preset.compactTitle : preset.title
                )
                    .tag(preset.rawValue)
            }
        }
        .pickerStyle(.menu)
        .accessibilityLabel(LocalizedStringKey(localized("Toolbar Preset")))
    }
#endif

    private func iOSLabeledRow<Content: View>(_ label: LocalizedStringKey, @ViewBuilder content: () -> Content) -> some View {
        HStack(alignment: .center, spacing: UI.space12) {
            Text(label)
                .lineLimit(2)
                .fixedSize(horizontal: false, vertical: true)
                .frame(width: iOSSettingsLabelWidth, alignment: .leading)
            content()
                .frame(maxWidth: .infinity, alignment: .leading)
        }
    }

    private func iOSToggleRow(_ label: LocalizedStringKey, isOn: Binding<Bool>) -> some View {
        HStack(alignment: .center, spacing: UI.space12) {
            Text(label)
                .lineLimit(2)
                .fixedSize(horizontal: false, vertical: true)
                .frame(width: iOSSettingsLabelWidth, alignment: .leading)
            Spacer(minLength: 0)
            Toggle("", isOn: isOn)
                .labelsHidden()
        }
    }

#if os(visionOS)
    private func visionSettingsMenu(
        selection: Binding<String>,
        options: [String],
        label: @escaping (String) -> String,
        maxWidth: CGFloat?
    ) -> some View {
        Menu {
            ForEach(options, id: \.self) { option in
                Button {
                    selection.wrappedValue = option
                } label: {
                    if option == selection.wrappedValue {
                        Label(label(option), systemImage: "checkmark")
                    } else {
                        Text(label(option))
                    }
                }
            }
        } label: {
            HStack(spacing: UI.space8) {
                Text(label(selection.wrappedValue))
                    .lineLimit(1)
                    .truncationMode(.tail)
                Image(systemName: "chevron.up.chevron.down")
                    .font(.caption2.weight(.bold))
                    .foregroundStyle(.secondary)
                    .accessibilityHidden(true)
            }
            .font(.body.weight(.semibold))
            .foregroundStyle(.primary)
            .padding(.leading, UI.space12)
            .padding(.trailing, UI.space10)
            .padding(.vertical, UI.space8)
            .frame(minHeight: 38, alignment: .leading)
            .background(
                RoundedRectangle(cornerRadius: 14, style: .continuous)
                    .fill(
                        effectiveSettingsColorScheme == .dark
                            ? Color.white.opacity(0.16)
                            : Color.white.opacity(0.66)
                    )
            )
            .overlay(
                RoundedRectangle(cornerRadius: 14, style: .continuous)
                    .stroke(Color.secondary.opacity(effectiveSettingsColorScheme == .dark ? 0.20 : 0.14), lineWidth: 1)
            )
        }
        .buttonStyle(.plain)
        .frame(maxWidth: maxWidth, alignment: .leading)
    }
#endif

    private var selectedAIModelDisplayName: String {
        (AIModel(rawValue: selectedAIModelRaw) ?? .appleIntelligence).displayName
    }

    private var editorFontSummaryLabel: String {
        let fontLabel = useSystemFont ? localized("System") : (editorFontName.isEmpty ? localized("System") : editorFontName)
        return "\(fontLabel) • \(Int(editorFontSize)) pt • \(String(format: "%.2fx", lineHeight))"
    }

    private var mobileSettingsAccentColor: Color {
        switch settingsActiveTab {
        case "general":
            return .teal
        case "editor":
            return .blue
        case "tools":
            return .mint
        case "templates":
            return .mint
        case "themes":
            return .orange
        case "ai":
            return .indigo
        case "remote":
            return .cyan
        case "support":
            return .pink
        case "more":
            switch moreSectionTab {
            case "ai":
                return .indigo
            case "remote":
                return .cyan
            default:
                return .pink
            }
        default:
            return .accentColor
        }
    }

    private var iPadQuickSummaryCard: some View {
        settingsCardSection(
            title: LocalizedStringKey(localized("Current Setup")),
            icon: "rectangle.stack.badge.person.crop",
            showsAccentStripe: false,
            tip: LocalizedStringKey(localized("Snapshot updates immediately as settings change."))
        ) {
            VStack(alignment: .leading, spacing: UI.space8) {
                HStack(spacing: UI.space8) {
                    Image(systemName: "paintpalette")
                        .foregroundStyle(.secondary)
                        .accessibilityHidden(true)
                    Text("Theme")
                        .foregroundStyle(.secondary)
                    Spacer(minLength: 8)
                    Text(selectedTheme)
                        .font(.body.weight(.semibold))
                }
                HStack(spacing: UI.space8) {
                    Image(systemName: "textformat")
                        .foregroundStyle(.secondary)
                        .accessibilityHidden(true)
                    Text("Editor Font")
                        .foregroundStyle(.secondary)
                    Spacer(minLength: 8)
                    Text(editorFontSummaryLabel)
                        .font(.body.weight(.semibold))
                        .multilineTextAlignment(.trailing)
                }
                HStack(spacing: UI.space8) {
                    Image(systemName: "brain.head.profile")
                        .foregroundStyle(.secondary)
                        .accessibilityHidden(true)
                    Text("AI Model")
                        .foregroundStyle(.secondary)
                    Spacer(minLength: 8)
                    Text(selectedAIModelDisplayName)
                        .font(.body.weight(.semibold))
                }
            }
        }
    }

    private func settingsCardSection<Content: View>(
        title: LocalizedStringKey,
        icon: String? = nil,
        emphasis: MobileCardEmphasis = .primary,
        showsAccentStripe: Bool = false,
        tip: LocalizedStringKey? = nil,
        @ViewBuilder content: () -> Content
    ) -> some View {
        let strokeOpacity = settingsMobileCardStrokeOpacity(emphasis: emphasis)
        let shadowOpacity = settingsMobileCardShadowOpacity(emphasis: emphasis)
        return VStack(alignment: .leading, spacing: UI.space12) {
            HStack(alignment: .firstTextBaseline, spacing: UI.space8) {
                if let icon {
                    Image(systemName: icon)
                        .font(.subheadline.weight(.semibold))
                        .foregroundStyle(mobileSettingsAccentColor)
                        .accessibilityHidden(true)
                }
                Text(title)
                    .font(Typography.sectionHeadline)
            }
            content()
            if let tip {
                Text(tip)
                    .font(Typography.footnote)
                    .foregroundStyle(.secondary)
            }
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .padding(UI.groupPadding)
        .background(
            RoundedRectangle(cornerRadius: UI.cardCorner, style: .continuous)
                .fill(settingsMobileCardFill(emphasis: emphasis))
                .overlay(
                    RoundedRectangle(cornerRadius: UI.cardCorner, style: .continuous)
                        .stroke(Color.secondary.opacity(strokeOpacity), lineWidth: 1)
                )
                .shadow(color: Color.black.opacity(shadowOpacity), radius: emphasis == .primary ? 10 : 6, x: 0, y: emphasis == .primary ? 4 : 2)
        )
        .overlay(alignment: .topLeading) {
            if showsAccentStripe {
                Capsule(style: .continuous)
                    .fill(mobileSettingsAccentColor.opacity(emphasis == .primary ? 0.95 : 0.70))
                    .frame(height: UI.cardAccentHeight)
                    .padding(.horizontal, UI.space12)
                    .padding(.top, UI.space8)
            }
        }
        .clipShape(RoundedRectangle(cornerRadius: UI.cardCorner, style: .continuous))
        .foregroundStyle(settingsMobileCardForeground)
        .transition(.move(edge: .bottom).combined(with: .opacity))
    }
#endif

#if os(macOS)
    private let macToolbarSelectableIDs = ToolbarActionSelection.customizableMacActionIDs

    private var orderedMacToolbarChooserIDs: [String] {
        ToolbarActionSelection.orderedIDs(from: toolbarCustomIDsMac, fallback: macToolbarSelectableIDs)
            .filter { macToolbarSelectableIDs.contains($0) }
    }

    private func macToolbarChooserTitle(_ id: String) -> String {
        switch id {
        case "toolbarPreset": return localized("Toolbar Preset")
        case "providerBadge": return localized("Code completion provider")
        case "newWindow": return localized("New Window")
        default: return ToolbarIconOption(rawValue: id)?.localizedTitle ?? id
        }
    }

    private var macToolbarSelectionSummaryText: String {
        let selected = ToolbarActionSelection.selectedIDs(from: toolbarCustomIDsMac)
        let count = selected.intersection(Set(macToolbarSelectableIDs)).count
        return String.localizedStringWithFormat(localized("%d of %d individual actions selected."), count, macToolbarSelectableIDs.count)
    }

    private func macToolbarPresetCard(_ preset: ToolbarPreset) -> some View {
        let isSelected = toolbarPresetMacRaw == preset.rawValue
            && (preset == .custom ? toolbarUseCustomMac : !toolbarUseCustomMac)
        let actions = preset.macOSIDs.compactMap { ToolbarIconOption(rawValue: $0)?.localizedTitle }
        let actionSummary = actions.isEmpty
            ? localized("Choose individual actions from the custom icon list.")
            : actions.joined(separator: " · ")

        return Button {
            toolbarPresetMacRaw = preset.rawValue
            toolbarUseCustomMac = preset == .custom
            if preset == .custom && toolbarCustomIDsMac.isEmpty {
                toolbarCustomIDsMac = macToolbarSelectableIDs.joined(separator: ",")
            }
        } label: {
            VStack(alignment: .leading, spacing: UI.space6) {
                ToolbarPresetLabel(preset: preset, title: preset.title)
                    .font(.headline)
                    .foregroundStyle(isSelected ? Color.accentColor : Color.primary)
                Text(macToolbarPresetDescription(preset))
                    .font(Typography.footnote)
                    .foregroundStyle(.secondary)
                    .fixedSize(horizontal: false, vertical: true)
                Text(actionSummary)
                    .font(.caption2)
                    .foregroundStyle(.secondary)
                    .lineLimit(3)
                    .fixedSize(horizontal: false, vertical: true)
            }
            .frame(maxWidth: .infinity, minHeight: 92, alignment: .topLeading)
            .padding(UI.space10)
            .background(
                RoundedRectangle(cornerRadius: UI.cardCorner, style: .continuous)
                    .fill(isSelected ? Color.accentColor.opacity(0.10) : Color.secondary.opacity(0.06))
                    .overlay(
                        RoundedRectangle(cornerRadius: UI.cardCorner, style: .continuous)
                            .stroke(isSelected ? Color.accentColor : Color.secondary.opacity(0.12), lineWidth: isSelected ? 1.5 : 1)
                    )
            )
        }
        .buttonStyle(.plain)
        .accessibilityLabel(LocalizedStringKey(localized("Toolbar preset (preset.title)")))
        .accessibilityValue(LocalizedStringKey(localized(isSelected ? "Selected" : "Not selected")))
    }

    private func macToolbarPresetDescription(_ preset: ToolbarPreset) -> String {
        switch preset {
        case .standard: return localized("Essential file, tab, save, search, preview, navigation, and window controls.")
        case .writing: return localized("Editing, search, layout, and preview controls.")
        case .developer: return localized("Code navigation, snapshots, comparisons, and Git.")
        case .review: return localized("Diff, comparison, Git, and review navigation.")
        case .focus: return localized("A minimal set for distraction-free editing.")
        case .all: return localized("Every supported primary toolbar action.")
        case .custom: return localized("Your own individually selected toolbar actions.")
        }
    }

    private var macToolbarSelectionSummary: String {
        let selected = ToolbarActionSelection.selectedIDs(from: toolbarCustomIDsMac)
        return "\(selected.intersection(Set(macToolbarSelectableIDs)).count)/\(macToolbarSelectableIDs.count)"
    }

    private var macToolbarPresetBinding: Binding<String> {
        Binding(
            get: { toolbarPresetMacRaw },
            set: { rawValue in
                toolbarPresetMacRaw = rawValue
                toolbarUseCustomMac = rawValue == ToolbarPreset.custom.rawValue
                if toolbarUseCustomMac && toolbarCustomIDsMac.isEmpty {
                    toolbarCustomIDsMac = macToolbarSelectableIDs.joined(separator: ",")
                }
            }
        )
    }

    private var macToolbarUseCustomBinding: Binding<Bool> {
        Binding(
            get: { toolbarUseCustomMac },
            set: { enabled in
                toolbarUseCustomMac = enabled
                toolbarPresetMacRaw = enabled ? ToolbarPreset.custom.rawValue : ToolbarPreset.standard.rawValue
                if enabled && toolbarCustomIDsMac.isEmpty {
                    toolbarCustomIDsMac = macToolbarSelectableIDs.joined(separator: ",")
                }
            }
        )
    }

    private var macToolbarIconChooserSheet: some View {
        NavigationStack {
            List {
                Section("Choose toolbar controls") {
                    ForEach(orderedMacToolbarChooserIDs, id: \.self) { rawValue in
                        let isSelected = ToolbarActionSelection.selectedIDs(from: toolbarCustomIDsMac).contains(rawValue)
                        Button {
                            toolbarCustomIDsMac = ToolbarActionSelection.toggledSelectionRawValue(
                                toggledID: rawValue,
                                currentRawValue: toolbarCustomIDsMac,
                                orderedIDs: macToolbarSelectableIDs,
                                limit: macToolbarSelectableIDs.count
                            )
                        } label: {
                            HStack {
                                Text(macToolbarChooserTitle(rawValue))
                                Spacer()
                                Image(systemName: isSelected ? "checkmark.circle.fill" : "circle")
                                    .foregroundStyle(isSelected ? .blue : .secondary)
                            }
                        }
                        .buttonStyle(.plain)
                        .accessibilityLabel(macToolbarChooserTitle(rawValue))
                        .accessibilityValue(isSelected ? "Selected" : "Not selected")
                    }
                    .onMove { offsets, destination in
                        var ordered = orderedMacToolbarChooserIDs
                        ordered.move(fromOffsets: offsets, toOffset: destination)
                        let selected = ToolbarActionSelection.selectedIDs(from: toolbarCustomIDsMac)
                        toolbarCustomIDsMac = ordered.filter(selected.contains).joined(separator: ",")
                    }
                }
            }
            .navigationTitle("Toolbar Icons")
            .toolbar {
                ToolbarItem(placement: .cancellationAction) {
                    Button("Reset") { toolbarCustomIDsMac = macToolbarSelectableIDs.joined(separator: ",") }
                }
                ToolbarItem(placement: .confirmationAction) {
                    Button("Done") { showToolbarIconChooser = false }
                }
            }
        }
        .frame(minWidth: 420, minHeight: 520)
    }
#endif

    // MARK: - Font Loading

    private let systemFontSentinel = "__system__"
    @State private var selectedFontValue: String = "__system__"
    @State private var showFontList: Bool = {
#if os(macOS)
        false
#else
        true
#endif
    }()

    private var selectedFontBinding: Binding<String> {
        Binding(
            get: {
                if useSystemFont { return systemFontSentinel }
                if editorFontName.isEmpty { return systemFontSentinel }
                if availableEditorFonts.isEmpty { return systemFontSentinel }
                if !availableEditorFonts.contains(editorFontName) { return systemFontSentinel }
                return editorFontName
            },
            set: { newValue in
                selectedFontValue = newValue
                if newValue == systemFontSentinel {
                    useSystemFont = true
                } else {
                    useSystemFont = false
                    editorFontName = newValue
                }
            }
        )
    }

    private func loadAvailableEditorFontsIfNeeded() {
        if !availableEditorFonts.isEmpty {
            syncSelectedFontValue()
            return
        }
        if !Self.cachedEditorFonts.isEmpty {
            availableEditorFonts = Self.cachedEditorFonts
            syncSelectedFontValue()
            return
        }
        guard !isDiscoveringFonts else { return }
        isDiscoveringFonts = true
        let selectedEditorFont = editorFontName
        // Defer and compute font list off the main thread to avoid settings-open hitches.
        DispatchQueue.global(qos: .userInitiated).async {
            let rawNames = CTFontManagerCopyAvailablePostScriptNames() as NSArray
            var names = Array(Set(rawNames.compactMap { $0 as? String })).sorted()
            if !selectedEditorFont.isEmpty && !names.contains(selectedEditorFont) {
                names.insert(selectedEditorFont, at: 0)
            }
            let discoveredNames = names
            DispatchQueue.main.async {
                var names = discoveredNames
                // A font chosen while the list was loading (for example in
                // the system font picker) stays in the list.
                if !useSystemFont, !editorFontName.isEmpty, !names.contains(editorFontName) {
                    names.insert(editorFontName, at: 0)
                }
                Self.cachedEditorFonts = names
                availableEditorFonts = names
                syncSelectedFontValue()
                isDiscoveringFonts = false
            }
        }
    }

    private var settingsTwoColumnGridSpacing: CGFloat {
#if os(visionOS)
        UI.space12
#else
        UI.space16
#endif
    }

    private var settingsTwoColumnGridItems: [GridItem] {
        [
            GridItem(.flexible(minimum: 0), spacing: settingsTwoColumnGridSpacing, alignment: .topLeading),
            GridItem(.flexible(minimum: 0), spacing: settingsTwoColumnGridSpacing, alignment: .topLeading)
        ]
    }

    private var generalSettingsGridItems: [GridItem] {
#if os(macOS)
        // Each macOS form needs roughly 430 points after compacting its labels.
        // Below that width, use one column instead of allowing either GroupBox
        // to exceed its grid cell and overlap the other card.
        [
            GridItem(
                .adaptive(minimum: 430, maximum: 520),
                spacing: settingsTwoColumnGridSpacing,
                alignment: .topLeading
            )
        ]
#else
        settingsTwoColumnGridItems
#endif
    }

#if os(iOS) || os(visionOS)
    private func settingsMobileCardFill(emphasis: MobileCardEmphasis) -> AnyShapeStyle {
#if os(visionOS)
        return AnyShapeStyle(
            effectiveSettingsColorScheme == .dark
                ? Color.white.opacity(emphasis == .primary ? 0.08 : 0.06)
                : Color.white.opacity(emphasis == .primary ? 0.18 : 0.14)
        )
#else
        return AnyShapeStyle(emphasis == .primary ? .regularMaterial : .thinMaterial)
#endif
    }

    private func settingsMobileCardStrokeOpacity(emphasis: MobileCardEmphasis) -> Double {
#if os(visionOS)
        effectiveSettingsColorScheme == .dark ? 0.18 : 0.12
#else
        emphasis == .primary ? 0.24 : 0.16
#endif
    }

    private func settingsMobileCardShadowOpacity(emphasis: MobileCardEmphasis) -> Double {
#if os(visionOS)
        effectiveSettingsColorScheme == .dark ? 0.04 : 0.02
#else
        emphasis == .primary ? 0.10 : 0.04
#endif
    }

    private var settingsMobileCardForeground: Color {
#if os(visionOS)
        Color.primary
#else
        Color.primary
#endif
    }
#endif

#if os(iOS)
    /// Uses a font chosen in the system font picker as the editor font and
    /// adds it to the font list when the list does not have it yet.
    private func selectPickedEditorFont(_ postScriptName: String) {
        guard !postScriptName.isEmpty else { return }
        if !availableEditorFonts.contains(postScriptName) {
            availableEditorFonts.insert(postScriptName, at: 0)
        }
        if !Self.cachedEditorFonts.isEmpty, !Self.cachedEditorFonts.contains(postScriptName) {
            Self.cachedEditorFonts.insert(postScriptName, at: 0)
        }
        // Store the name first, so the previous font name never becomes
        // active on its own when system-font mode turns off.
        editorFontName = postScriptName
        useSystemFont = false
        syncSelectedFontValue()
    }
#endif

    private func syncSelectedFontValue() {
        if useSystemFont || editorFontName.isEmpty {
            selectedFontValue = systemFontSentinel
            return
        }
        selectedFontValue = availableEditorFonts.contains(editorFontName) ? editorFontName : systemFontSentinel
    }

    private var selectedUpdateInterval: AppUpdateCheckInterval {
        AppUpdateCheckInterval(rawValue: updateCheckIntervalRaw) ?? .daily
    }

    // MARK: - Editor Settings

    private var editorTab: some View {
        settingsContainer(maxWidth: editorSettingsMaxWidth, tabID: "editor") {
            settingsSectionHeader(
                icon: "slider.horizontal.3",
                title: "Editor",
                subtitle: "Display, indentation, editing behavior, and completion sources."
            )

            if isIPadRegularSettingsLayout {
#if os(visionOS)
                HStack(alignment: .top, spacing: settingsTwoColumnGridSpacing) {
                    VStack(alignment: .leading, spacing: settingsTwoColumnGridSpacing) {
                        editorFontSection
                        editorBehaviorSettings
                    }
                    .frame(maxWidth: .infinity, alignment: .topLeading)

                    VStack(alignment: .leading, spacing: settingsTwoColumnGridSpacing) {
                        editorBasicsSettings
                    }
                    .frame(maxWidth: .infinity, alignment: .topLeading)
                }
#else
                LazyVGrid(
                    columns: [GridItem(.flexible(), spacing: UI.space16), GridItem(.flexible(), spacing: UI.space16)],
                    spacing: UI.space16
                ) {
                    editorFontSection
                    editorBasicsSettings
                    editorBehaviorSettings
                }
#endif
            } else {
                editorSectionPicker
                if editorSectionTab == "basics" {
                    editorFontSection
                    editorBasicsSettings
                } else if editorSectionTab == "behavior" {
                    editorBehaviorSettings
                } else {
#if os(macOS)
                    if editorSectionTab == "completion" {
                        editorCompletionSettings
                    } else if editorSectionTab == "markdownPreview" {
                        markdownProjectPreviewSettingsCard
                    } else {
                        editorStatusBarSettings
                    }
#else
                    editorStatusBarSettings
#endif
                }
        }
    }
    }

    private var editorSectionPicker: some View {
        VStack(alignment: .leading, spacing: UI.space8) {
            Text("Section")
                .font(Typography.footnote)
                .foregroundStyle(.secondary)
            Picker("Section", selection: $editorSectionTab) {
                Text("Basics").tag("basics")
                Text("Behavior").tag("behavior")
#if os(macOS)
                Text("Completion").tag("completion")
                Text("Layout & Status").tag("statusBar")
                Text("Markdown Preview").tag("markdownPreview")
#endif
            }
            .pickerStyle(.segmented)
        }
        .frame(maxWidth: .infinity, alignment: .leading)
    }

    private var editorBasicsSettings: some View {
#if os(iOS) || os(visionOS)
        VStack(spacing: UI.space16) {
            settingsCardSection(
                title: "Display",
                icon: "eye",
                tip: "Scope visuals are best used with line wrap disabled."
            ) {
                Toggle("Show Line Numbers", isOn: $showLineNumbers)
                Toggle("Highlight Current Line", isOn: $highlightCurrentLine)
                Toggle("Highlight Matching Brackets", isOn: $highlightMatchingBrackets)
                Toggle("Show Indentation Guides", isOn: $showIndentationGuides)
                Toggle("Show Scope Guides (Non-Swift)", isOn: $showScopeGuides)
                Toggle("Highlight Scoped Region", isOn: $highlightScopeBackground)
                Toggle("Line Wrap", isOn: $lineWrapEnabled)
                Toggle("Show Invisible Characters", isOn: $showInvisibleCharacters)
                Text("When Line Wrap is enabled, scope guides/scoped region are turned off to avoid layout conflicts.")
                    .font(Typography.footnote)
                    .foregroundStyle(.secondary)
                Text("Scope guides are intended for non-Swift languages. Swift favors matching-token highlight.")
                    .font(Typography.footnote)
                    .foregroundStyle(.secondary)
                Text("Invisible character markers may affect rendering performance on very large files.")
                    .font(Typography.footnote)
                    .foregroundStyle(.secondary)
            }

            settingsCardSection(
                title: "Indentation",
                icon: "increase.indent",
                emphasis: .secondary
            ) {
                Picker("Indent Style", selection: $indentStyle) {
                    Text("Spaces").tag("spaces")
                    Text("Tabs").tag("tabs")
                }
                .pickerStyle(.segmented)

                Stepper(value: $indentWidth, in: 2...8, step: 1) {
                    Text(localized("Indent Width: %lld", Int64(indentWidth)))
                }
            }

            settingsCardSection(
                title: "Markdown Project Preview",
                icon: "square.grid.2x2",
                emphasis: .secondary
            ) {
                Toggle("Show project Markdown cards", isOn: $markdownProjectPreviewEnabled)
                    .accessibilityLabel("Show project Markdown cards")
                Picker("Card files", selection: $markdownProjectPreviewContentFilterRaw) {
                    ForEach(MarkdownProjectPreviewContentFilter.allCases) { filter in
                        Text(filter.title).tag(filter.rawValue)
                    }
                }
                Picker("Card layout", selection: $markdownProjectPreviewModeRaw) {
                    ForEach(MarkdownProjectPreviewMode.allCases) { mode in
                        Text(mode.title).tag(mode.rawValue)
                    }
                }
                .pickerStyle(.segmented)
                Picker("Cards position", selection: $markdownProjectPreviewPlacementRaw) {
                    Text("Left of editor").tag(MarkdownProjectPreviewPlacement.editorLeading.rawValue)
                    Text("Left of preview").tag(MarkdownProjectPreviewPlacement.leading.rawValue)
                    Text("Right of preview").tag(MarkdownProjectPreviewPlacement.trailing.rawValue)
                }
                .pickerStyle(.segmented)
            }

            settingsCardSection(
                title: "Layout",
                icon: "sidebar.left",
                emphasis: .secondary
            ) {
                Picker("Project Navigator Position", selection: $projectNavigatorPlacementRaw) {
                    Text("Left").tag(ContentView.ProjectNavigatorPlacement.leading.rawValue)
                    Text("Right").tag(ContentView.ProjectNavigatorPlacement.trailing.rawValue)
                }
                .pickerStyle(.segmented)

                tocSidebarFontSizeStepper

                iOSLabeledRow(LocalizedStringKey(localized("Disclosure Icon"))) {
                    Picker("", selection: $projectSidebarDisclosureSymbolStyleRaw) {
                        ForEach(ProjectSidebarDisclosureSymbolStyleOption.allCases) { style in
                            Text(style.title).tag(style.rawValue)
                        }
                    }
                    .neonSettingsDropdown(maxWidth: .infinity)
                    .accessibilityLabel(localized("Disclosure Icon"))
                }
            }

            settingsCardSection(
                title: "Status Bar",
                icon: "info.circle",
                emphasis: .secondary,
                tip: "On iPhone and compact iPad layouts, the status pill shows only the first enabled items that fit."
            ) {
                statusBarSettingsContent
            }
        }
#else
        GroupBox("Editor Basics") {
            VStack(alignment: .leading, spacing: 16) {
                VStack(alignment: .leading, spacing: UI.space10) {
                    Text("Display")
                        .font(Typography.sectionHeadline)
                    Toggle("Show Line Numbers", isOn: $showLineNumbers)
                    Toggle("Highlight Current Line", isOn: $highlightCurrentLine)
                    Toggle("Highlight Matching Brackets", isOn: $highlightMatchingBrackets)
                    Toggle("Show Indentation Guides", isOn: $showIndentationGuides)
                    Picker("Column Guide", selection: $columnGuide) {
                        Text("Off").tag(0)
                        ForEach(VirtualEditorColumnGuide.choices, id: \.self) { column in
                            Text(String(format: NSLocalizedString("%d Characters", comment: "Column guide position"), column))
                                .tag(column)
                        }
                    }
                    .accessibilityHint("Draws a thin vertical line after this many characters.")
                    Toggle("Show Scope Guides (Non-Swift)", isOn: $showScopeGuides)
                    Toggle("Highlight Scoped Region", isOn: $highlightScopeBackground)
                    Toggle("Line Wrap", isOn: $lineWrapEnabled)
                    Toggle("Show Invisible Characters", isOn: $showInvisibleCharacters)
                    Toggle("Show CSV/TSV Table View", isOn: $delimitedTableViewEnabled)
                        .accessibilityHint("Turn off to edit CSV and TSV as text and stop automatic table detection in new notes. This does not change file contents.")
                    Text("Turn off to edit CSV and TSV as text and stop automatic table detection in new notes. This does not change file contents.")
                        .font(Typography.footnote)
                        .foregroundStyle(.secondary)
                    Text("When Line Wrap is enabled, scope guides/scoped region are turned off to avoid layout conflicts.")
                        .font(Typography.footnote)
                        .foregroundStyle(.secondary)
                    Text("Scope guides are intended for non-Swift languages. Swift favors matching-token highlight.")
                        .font(Typography.footnote)
                        .foregroundStyle(.secondary)
                    Text("Invisible character markers may affect rendering performance on very large files.")
                        .font(Typography.footnote)
                        .foregroundStyle(.secondary)
                }
                .frame(maxWidth: .infinity, alignment: .leading)

            }
            .frame(maxWidth: .infinity, alignment: .leading)
            .padding(UI.groupPadding)
        }
#endif
    }

    /// Text size of the table of contents sidebar, separate from the project navigator (#1086).
    private var tocSidebarFontSizeStepper: some View {
        Stepper(value: $tocSidebarFontSize, in: SidebarView.fontSizeRange, step: 1) {
            Text(localized("Table of Contents Text Size: %lld", Int64(tocSidebarFontSize.rounded())))
        }
    }

    private var statusBarSettingsContent: some View {
        VStack(alignment: .leading, spacing: UI.space8) {
            Toggle("Cursor Position", isOn: $statusBarShowCursor)
            Toggle("Line Count", isOn: $statusBarShowLineCount)
            Toggle("Word Count", isOn: $statusBarShowWordCount)
            Toggle("Encoding", isOn: $statusBarShowEncoding)
            Toggle("Line Endings", isOn: $statusBarShowLineEndings)
            Toggle("Indentation", isOn: $statusBarShowIndentation)
            Toggle("Selection Size", isOn: $statusBarShowSelection)
            Toggle("File Size", isOn: $statusBarShowFileSize)
            Toggle("Git Branch and Changes", isOn: $statusBarShowGit)
#if os(iOS) || os(visionOS)
            Divider()
            VStack(alignment: .leading, spacing: 6) {
                Toggle("Editing Mobile Status Preset", isOn: $mobileEditingStatusPresetEnabled)
                Text("On iPhone while typing, the floating status pill can switch to caret, selection, and large-file details only. Expanded details auto-collapse again after a few seconds.")
                    .font(Typography.footnote)
                    .foregroundStyle(.secondary)
            }
#endif
        }
        .frame(maxWidth: .infinity, alignment: .leading)
    }

    private var editorStatusBarSettings: some View {
#if os(iOS) || os(visionOS)
        settingsCardSection(
            title: "Status Bar",
            icon: "info.circle",
            emphasis: .secondary,
            tip: "On iPhone and compact iPad layouts, the status pill shows only the first enabled items that fit."
        ) {
            statusBarSettingsContent
        }
#else
        GroupBox("Layout & Status Bar") {
            VStack(alignment: .leading, spacing: 16) {
                Text("Adjust editor layout details and choose which compact document details appear in the status bar.")
                    .font(Typography.footnote)
                    .foregroundStyle(.secondary)

                VStack(alignment: .leading, spacing: UI.space10) {
                    Text("Indentation")
                        .font(Typography.sectionHeadline)
                    Picker("Indent Style", selection: $indentStyle) {
                        Text("Spaces").tag("spaces")
                        Text("Tabs").tag("tabs")
                    }
                    .pickerStyle(.segmented)

                    Stepper(value: $indentWidth, in: 2...8, step: 1) {
                        Text(localized("Indent Width: %lld", Int64(indentWidth)))
                    }
                }
                .frame(maxWidth: .infinity, alignment: .leading)

                Divider()

                VStack(alignment: .leading, spacing: UI.space10) {
                    Text("Layout")
                        .font(Typography.sectionHeadline)
                    Picker("Project Navigator Position", selection: $projectNavigatorPlacementRaw) {
                        Text("Left").tag(ContentView.ProjectNavigatorPlacement.leading.rawValue)
                        Text("Right").tag(ContentView.ProjectNavigatorPlacement.trailing.rawValue)
                    }
                    .pickerStyle(.segmented)

                    Picker("Table of Contents Position", selection: $tocSidebarPlacementRaw) {
                        Text("Left").tag(ContentView.ProjectNavigatorPlacement.leading.rawValue)
                        Text("Right").tag(ContentView.ProjectNavigatorPlacement.trailing.rawValue)
                    }
                    .pickerStyle(.segmented)

                    tocSidebarFontSizeStepper

                    HStack(alignment: .center, spacing: UI.space12) {
                        Text(localized("Disclosure Icon"))
                            .frame(width: standardLabelWidth, alignment: .leading)
                        Picker("", selection: $projectSidebarDisclosureSymbolStyleRaw) {
                            ForEach(ProjectSidebarDisclosureSymbolStyleOption.allCases) { style in
                                Text(style.title).tag(style.rawValue)
                            }
                        }
                        .neonSettingsDropdown(maxWidth: 220)
                        .accessibilityLabel(localized("Disclosure Icon"))
                    }
                }
                .frame(maxWidth: .infinity, alignment: .leading)

                Divider()

                VStack(alignment: .leading, spacing: UI.space10) {
                    Text("Status Bar")
                        .font(Typography.sectionHeadline)
                    statusBarSettingsContent
                }
                .frame(maxWidth: .infinity, alignment: .leading)
            }
            .frame(maxWidth: 520, alignment: .leading)
            .padding(UI.groupPadding)
        }
        .frame(maxWidth: 580, alignment: .leading)
#endif
    }

    private var editorBehaviorSettings: some View {
#if os(iOS) || os(visionOS)
        VStack(spacing: UI.space16) {
            settingsCardSection(
                title: "Performance",
                icon: "speedometer",
                emphasis: .secondary
            ) {
                Picker("Preset", selection: $performancePresetRaw) {
                    Text("Balanced").tag(ContentView.PerformancePreset.balanced.rawValue)
                    Text("Large Files").tag(ContentView.PerformancePreset.largeFiles.rawValue)
                    Text("Battery").tag(ContentView.PerformancePreset.battery.rawValue)
                }
                .pickerStyle(.segmented)
                Text("Balanced keeps default behavior. Large Files and Battery enter performance mode earlier.")
                    .font(Typography.footnote)
                    .foregroundStyle(.secondary)

                Picker("Large File Syntax", selection: $largeFileSyntaxHighlightingRaw) {
                    Text("Off").tag("off")
                    Text("Minimal").tag("minimal")
                }
                .pickerStyle(.segmented)
                Picker("Generated Files", selection: $generatedFileSyntaxHighlightingRaw) {
                    Text("Automatic").tag("automatic")
                    Text("Full").tag("full")
                    Text("Off").tag("off")
                }
                .pickerStyle(.segmented)
                Picker("Large File Open", selection: $largeFileOpenModeRaw) {
                    Text("Standard").tag("standard")
                    Text("Responsive").tag("deferred")
                    Text("Plain Text").tag("plainText")
                }
                .pickerStyle(.segmented)
                Text("Minimal colors only visible JSON lines plus a small buffer using a strict work budget.")
                    .font(Typography.footnote)
                    .foregroundStyle(.secondary)
                Text("Automatic avoids expensive full-document coloring for likely generated or minified files; Full is an explicit override.")
                    .font(Typography.footnote)
                    .foregroundStyle(.secondary)
                Text("Large File Mode remains editable. Responsive defers costly loading, layout, and syntax work; Plain Text also turns off syntax coloring, previews, and the minimap.")
                    .font(Typography.footnote)
                    .foregroundStyle(.secondary)
                Text("Files at 100 MB or more open as a read-only 4 MB partial preview so the complete file is never copied into memory.")
                    .font(Typography.footnote)
                    .foregroundStyle(.secondary)
            }

            settingsCardSection(
                title: "Editing",
                icon: "keyboard",
                emphasis: .secondary
            ) {
                Toggle("Auto Indent", isOn: $autoIndent)
                Toggle("Auto Close Brackets", isOn: $autoCloseBrackets)
                Picker("Writing Assistance", selection: $writingAssistanceModeRaw) {
                    ForEach(EditorWritingAssistanceMode.allCases) { mode in
                        Text(mode.title).tag(mode.rawValue)
                    }
                }
                .pickerStyle(.segmented)
                Toggle("Autocorrection", isOn: $autocorrectionEnabled)
                    .disabled(writingAssistanceModeRaw == EditorWritingAssistanceMode.automatic.rawValue)
#if os(iOS) || os(visionOS)
                Toggle("Autocapitalization", isOn: $autocapitalizationEnabled)
                    .disabled(writingAssistanceModeRaw == EditorWritingAssistanceMode.automatic.rawValue)
#endif
                Toggle("Spell Checking", isOn: $spellCheckingEnabled)
                    .disabled(writingAssistanceModeRaw == EditorWritingAssistanceMode.automatic.rawValue)
                Text(
                    writingAssistanceModeRaw == EditorWritingAssistanceMode.automatic.rawValue
                        ? "Automatic enables writing assistance for Markdown and plain text, and disables it for code."
                        : "Custom uses the choices below for every language."
                )
                .font(Typography.footnote)
                .foregroundStyle(.secondary)
                Toggle("Trim Trailing Whitespace", isOn: $trimTrailingWhitespace)
                Toggle("Trim Edges for Syntax Detection", isOn: $trimWhitespaceForSyntaxDetection)
                Divider()
                Toggle("Recover Unsaved Drafts After a Crash", isOn: $recoverUnsavedDrafts)
                Text("Draft text is stored locally for recovery. Turning this off immediately removes stored recovery drafts.")
                    .font(Typography.footnote)
                    .foregroundStyle(.secondary)
                if isIPadDevice {
                    Divider()
                    Toggle("Enable Vim Mode", isOn: vimModeBinding)
                    Text("Requires a hardware keyboard on iPad. Escape returns to Normal mode, and the status line shows INSERT or NORMAL while Vim mode is active.")
                        .font(Typography.footnote)
                        .foregroundStyle(.secondary)
                }
            }

            settingsCardSection(
                title: "Keyboard Shortcuts",
                icon: "command",
                emphasis: .secondary
            ) {
                shortcutSettingsContent
            }

            settingsCardSection(
                title: "Completion",
                icon: "sparkles",
                emphasis: .secondary
            ) {
                Toggle("Enable Completion", isOn: $completionEnabled)
                Toggle("Include Words in Document", isOn: $completionFromDocument)
                Toggle("Include Syntax Keywords", isOn: $completionFromSyntax)
                Text("For lower latency on large files, keep only one completion source enabled.")
                    .font(Typography.footnote)
                    .foregroundStyle(.secondary)
            }
        }
#else
        GroupBox("Editor Behavior") {
            VStack(alignment: .leading, spacing: 16) {
                VStack(alignment: .leading, spacing: UI.space10) {
                    Text("Performance")
                        .font(Typography.sectionHeadline)
                    Picker("Preset", selection: $performancePresetRaw) {
                        Text("Balanced").tag(ContentView.PerformancePreset.balanced.rawValue)
                        Text("Large Files").tag(ContentView.PerformancePreset.largeFiles.rawValue)
                        Text("Battery").tag(ContentView.PerformancePreset.battery.rawValue)
                    }
                    .pickerStyle(.segmented)
                    Text("Balanced keeps default behavior. Large Files and Battery enter performance mode earlier.")
                        .font(Typography.footnote)
                        .foregroundStyle(.secondary)
                        .fixedSize(horizontal: false, vertical: true)

                    Picker("Large File Syntax", selection: $largeFileSyntaxHighlightingRaw) {
                        Text("Off").tag("off")
                        Text("Minimal").tag("minimal")
                    }
                    .pickerStyle(.segmented)
                    Picker("Generated Files", selection: $generatedFileSyntaxHighlightingRaw) {
                        Text("Automatic").tag("automatic")
                        Text("Full").tag("full")
                        Text("Off").tag("off")
                    }
                    .pickerStyle(.segmented)
                    Picker("Large File Open", selection: $largeFileOpenModeRaw) {
                        Text("Standard").tag("standard")
                        Text("Responsive").tag("deferred")
                        Text("Plain Text").tag("plainText")
                    }
                    .pickerStyle(.segmented)
                    Text("Minimal colors only visible JSON lines plus a small buffer using a strict work budget.")
                        .font(Typography.footnote)
                        .foregroundStyle(.secondary)
                        .fixedSize(horizontal: false, vertical: true)
                    Text("Automatic avoids expensive full-document coloring for likely generated or minified files; Full is an explicit override.")
                        .font(Typography.footnote)
                        .foregroundStyle(.secondary)
                        .fixedSize(horizontal: false, vertical: true)
                    Text("Large File Mode remains editable. Responsive defers costly loading, layout, and syntax work; Plain Text also turns off syntax coloring, previews, and the minimap.")
                        .font(Typography.footnote)
                        .foregroundStyle(.secondary)
                        .fixedSize(horizontal: false, vertical: true)
                    Text("Files at 100 MB or more open as a read-only 4 MB partial preview so the complete file is never copied into memory.")
                        .font(Typography.footnote)
                        .foregroundStyle(.secondary)
                        .fixedSize(horizontal: false, vertical: true)
                }
                .frame(maxWidth: .infinity, alignment: .leading)

                Divider()

                VStack(alignment: .leading, spacing: UI.space10) {
                    Text("Editing")
                        .font(Typography.sectionHeadline)
                    Toggle("Auto Indent", isOn: $autoIndent)
                    Toggle("Auto Close Brackets", isOn: $autoCloseBrackets)
                    Picker("Writing Assistance", selection: $writingAssistanceModeRaw) {
                        ForEach(EditorWritingAssistanceMode.allCases) { mode in
                            Text(mode.title).tag(mode.rawValue)
                        }
                    }
                    .pickerStyle(.segmented)
                    Toggle("Autocorrection", isOn: $autocorrectionEnabled)
                        .disabled(writingAssistanceModeRaw == EditorWritingAssistanceMode.automatic.rawValue)
                    Toggle("Spell Checking", isOn: $spellCheckingEnabled)
                        .disabled(writingAssistanceModeRaw == EditorWritingAssistanceMode.automatic.rawValue)
                    Text(
                        writingAssistanceModeRaw == EditorWritingAssistanceMode.automatic.rawValue
                            ? "Automatic enables writing assistance for Markdown and plain text, and disables it for code."
                            : "Custom uses these choices for every language."
                    )
                    .font(Typography.footnote)
                    .foregroundStyle(.secondary)
                    .fixedSize(horizontal: false, vertical: true)
                    Toggle("Trim Trailing Whitespace", isOn: $trimTrailingWhitespace)
                    Toggle("Trim Edges for Syntax Detection", isOn: $trimWhitespaceForSyntaxDetection)
                }
                .frame(maxWidth: .infinity, alignment: .leading)
            }
            .frame(maxWidth: .infinity, alignment: .leading)
            .padding(UI.groupPadding)
        }
#endif
    }

#if os(macOS)
    // Completion has its own section so Behavior stays short enough for the
    // native Settings window on small displays (#898).
    private var editorCompletionSettings: some View {
        GroupBox("Completion") {
            VStack(alignment: .leading, spacing: UI.space10) {
                Toggle("Enable Completion", isOn: $completionEnabled)
                Toggle("Include Words in Document", isOn: $completionFromDocument)
                Toggle("Include Syntax Keywords", isOn: $completionFromSyntax)
                Text("For lower latency on large files, keep only one completion source enabled.")
                    .font(Typography.footnote)
                    .foregroundStyle(.secondary)
                    .fixedSize(horizontal: false, vertical: true)
                Toggle("Suggest MeierScript Keywords and Built-ins", isOn: $vocabularyCompletionEnabled)
                Text("Lists matching MeierScript keywords, built-in functions and names from the document while you type, without an AI provider.")
                    .font(Typography.footnote)
                    .foregroundStyle(.secondary)
                    .fixedSize(horizontal: false, vertical: true)
                Toggle("Suggest Words from System Dictionary", isOn: $systemWordCompletionEnabled)
                Text("In plain text and Markdown, suggests words from the macOS dictionary and your Text Replacements. Press Tab or Right Arrow to accept.")
                    .font(Typography.footnote)
                    .foregroundStyle(.secondary)
                    .fixedSize(horizontal: false, vertical: true)
                Toggle("Accept Suggestions with Return", isOn: $returnAcceptsCompletion)
                Text("Like Xcode, Return inserts the selected suggestion from the list. When off, Return accepts only a suggestion you chose with the arrow keys.")
                    .font(Typography.footnote)
                    .foregroundStyle(.secondary)
                    .fixedSize(horizontal: false, vertical: true)
            }
            .frame(maxWidth: .infinity, alignment: .leading)
            .padding(UI.groupPadding)
        }
    }
#endif

    // MARK: - Template Settings

    private var templateTab: some View {
        settingsContainer(maxWidth: 640, tabID: "templates") {
            templateSettingsContent
        }
    }

    @ViewBuilder
    private var templateSettingsContent: some View {
            settingsSectionHeader(
                icon: "doc.badge.plus",
                title: "Templates",
                subtitle: "Customize the practical starter content inserted for each language."
            )
#if os(iOS) || os(visionOS)
            settingsCardSection(
                title: "Starter Template",
                icon: "doc.text",
                tip: "Templates are inserted exactly as shown. Defaults provide a runnable or realistic starting point."
            ) {
                HStack(alignment: .center, spacing: UI.space12) {
                    Text("Language")
                        .frame(width: isCompactSettingsLayout ? nil : standardLabelWidth, alignment: .leading)
                    Picker("", selection: $settingsTemplateLanguage) {
                        ForEach(templateLanguages, id: \.self) { lang in
                            Text(languageLabel(for: lang)).tag(lang)
                        }
                    }
                    .neonSettingsDropdown(maxWidth: isCompactSettingsLayout ? .infinity : 220)
                    .accessibilityLabel(localized("Language"))
                }

                TextEditor(text: templateBinding(for: settingsTemplateLanguage))
                    .font(Typography.monoBody)
                    .frame(minHeight: 200, maxHeight: 320)
                    .scrollContentBackground(.hidden)
                    .background(Color.clear)
                    .overlay(
                        RoundedRectangle(cornerRadius: 8)
                            .stroke(Color.secondary.opacity(0.2), lineWidth: 1)
                    )

                HStack(spacing: UI.space12) {
                    Button("Reset to Default", role: .destructive) {
                        UserDefaults.standard.removeObject(forKey: templateOverrideKey(for: settingsTemplateLanguage))
                    }
                    Button("Use Default Template") {
                        if let fallback = defaultTemplate(for: settingsTemplateLanguage) {
                            UserDefaults.standard.set(fallback, forKey: templateOverrideKey(for: settingsTemplateLanguage))
                        }
                    }
                    .buttonStyle(.borderedProminent)
                }
                .frame(maxWidth: .infinity, alignment: .leading)
            }
#else
            GroupBox("Starter Template") {
                VStack(alignment: .leading, spacing: UI.space12) {
                    HStack(alignment: .center, spacing: UI.space12) {
                        Text("Language")
                            .frame(width: isCompactSettingsLayout ? nil : standardLabelWidth, alignment: .leading)
                        Picker("", selection: $settingsTemplateLanguage) {
                            ForEach(templateLanguages, id: \.self) { lang in
                                Text(languageLabel(for: lang)).tag(lang)
                            }
                        }
                        .neonSettingsDropdown(maxWidth: isCompactSettingsLayout ? .infinity : 220)
                        .accessibilityLabel(localized("Language"))
                    }

                    TextEditor(text: templateBinding(for: settingsTemplateLanguage))
                        .font(Typography.monoBody)
                        .frame(minHeight: 200, maxHeight: 320)
                        .scrollContentBackground(.hidden)
                        .background(Color.clear)
                        .overlay(
                            RoundedRectangle(cornerRadius: 8)
                                .stroke(Color.secondary.opacity(0.2), lineWidth: 1)
                        )

                    HStack(spacing: UI.space12) {
                        Button("Reset to Default", role: .destructive) {
                            UserDefaults.standard.removeObject(forKey: templateOverrideKey(for: settingsTemplateLanguage))
                        }
                        Button("Use Default Template") {
                            if let fallback = defaultTemplate(for: settingsTemplateLanguage) {
                                UserDefaults.standard.set(fallback, forKey: templateOverrideKey(for: settingsTemplateLanguage))
                            }
                        }
                        .buttonStyle(.borderedProminent)
                    }
                    .frame(maxWidth: .infinity, alignment: .leading)
                }
                .padding(UI.groupPadding)
            }
#endif
    }

#if os(iOS)
    private var templateSettingsSection: some View {
        templateSettingsContent
    }
#endif

    // MARK: - Theme Settings

    private var themeTab: some View {
        let isCustom = selectedTheme == "Custom"
        let palette = themePaletteColors(for: selectedTheme)
        let previewTheme = currentEditorTheme(colorScheme: effectiveSettingsColorScheme)
        return settingsContainer(maxWidth: themeSettingsMaxWidth, tabID: "themes") {
            settingsSectionHeader(
                icon: "paintpalette",
                title: "Themes",
                subtitle: "Pick a preset or customize token colors for your editing environment."
            )
#if os(macOS)
            Picker("Section", selection: $themeSettingsSectionTab) {
                Text("Selection").tag("selection")
                Text("Colors").tag("colors")
            }
            .pickerStyle(.segmented)

            if themeSettingsSectionTab == "selection" {
                GroupBox {
                    themeSelectionPane(
                        includesMarkdownPreviewSettings: false,
                        showsTitle: true,
                        macThemeListMaxHeight: 260,
                        previewTheme: previewTheme
                    )
                        .padding(UI.groupPadding)
                }
            } else {
                GroupBox {
                    VStack(alignment: .leading, spacing: UI.space16) {
                        themeCustomizationPane(
                            isCustom: isCustom,
                            palette: palette,
                            previewTheme: previewTheme,
                            showsPreview: false,
                            usesSideBySideColorSections: true
                        )
                        markdownPreviewThemeSettingsCard
                            .frame(maxWidth: .infinity, alignment: .topLeading)
                    }
                    .padding(UI.groupPadding)
                    .frame(maxHeight: .infinity, alignment: .topLeading)
                }
            }
#else
            Group {
                if isCompactSettingsLayout {
                    VStack(alignment: .leading, spacing: UI.space16) {
                        themeSelectionPane
                        themeCustomizationPane(isCustom: isCustom, palette: palette, previewTheme: previewTheme)
                    }
                } else {
                    HStack(alignment: .top, spacing: isVisionSettingsLayout ? settingsTwoColumnGridSpacing : UI.space16) {
                        themeSelectionPane
                        themeCustomizationPane(isCustom: isCustom, palette: palette, previewTheme: previewTheme)
                    }
                }
            }
#if os(iOS) || os(visionOS)
            .padding(.top, isVisionSettingsLayout ? 0 : 20)
#endif
#endif
        }
        .alert("Save Theme As", isPresented: $showSaveThemeDialog) {
            TextField("Theme Name", text: $newThemeName)
            Button("Save") { saveCustomThemes(name: newThemeName) }
            Button("Cancel", role: .cancel) {}
        } message: {
            if let error = themeSaveError {
                Text(error)
            } else {
                Text("Enter a name for your custom theme.")
            }
        }
        .fileImporter(
            isPresented: $showThemeImporter,
            allowedContentTypes: [.json],
            onCompletion: importThemes
        )
        .fileExporter(
            isPresented: $showThemeExporter,
            document: themeArchiveDocument,
            contentType: .json,
            defaultFilename: "Neon-Vision-Editor-Themes"
        ) { result in
            if case let .failure(error) = result {
                themeTransferMessage = error.localizedDescription
                showThemeTransferAlert = true
            }
        }
        .alert("Theme Transfer", isPresented: $showThemeTransferAlert) {
            Button("OK", role: .cancel) {}
        } message: {
            Text(themeTransferMessage)
        }
    }

    private var editorSettingsMaxWidth: CGFloat {
#if os(visionOS)
        760
#elseif os(macOS)
        editorSectionTab == "statusBar" ? 560 : 760
#else
        isIPadRegularSettingsLayout ? 1120 : 760
#endif
    }

    private var themeSettingsMaxWidth: CGFloat {
#if os(visionOS)
        940
#elseif os(macOS)
        880
#else
        760
#endif
    }

    private var themeSelectionPane: some View {
        themeSelectionPane(includesMarkdownPreviewSettings: true)
    }

    private var showsThemeSelectionScrollbar: Bool {
        isThemeSelectionHovering || isThemeSelectionSelecting
    }

    private func themeSelectionPane(
        includesMarkdownPreviewSettings: Bool,
        showsTitle: Bool = false,
        macThemeListMaxHeight: CGFloat = 360,
        previewTheme: EditorTheme? = nil
    ) -> some View {
        VStack(alignment: .leading, spacing: UI.space12) {
#if os(macOS)
            if showsTitle {
                HStack(alignment: .firstTextBaseline, spacing: UI.space12) {
                    Text("Theme Selection")
                        .font(Typography.sectionSubheadline)
                    if previewTheme != nil {
                        Text("Preview")
                            .font(.caption.weight(.semibold))
                    }
                }
                .foregroundStyle(.secondary)
            }

            if let previewTheme {
                themePreviewSnippet(previewTheme: previewTheme, showsTitle: false)
            }

            TextField("Search themes", text: $themeSearchText)
                .textFieldStyle(.roundedBorder)
                .accessibilityLabel("Search editor themes")

            ScrollView(.vertical, showsIndicators: showsThemeSelectionScrollbar) {
                LazyVStack(alignment: .leading, spacing: 4) {
                    if !favoriteThemes.isEmpty {
                        themeSelectionSection("Favorites", themes: filteredThemes.filter(favoriteThemes.contains))
                    }
                    themeSelectionSection(
                        "Built-in",
                        themes: filteredBuiltInThemes.filter { !favoriteThemes.contains($0) }
                    )
                    let nonFavoriteCustomThemes = filteredCustomThemes.filter { !favoriteThemes.contains($0) }
                    if !nonFavoriteCustomThemes.isEmpty {
                        themeSelectionSection("Custom", themes: nonFavoriteCustomThemes)
                    }
                    if filteredThemes.isEmpty {
                        ContentUnavailableView.search(text: themeSearchText)
                            .frame(maxWidth: .infinity)
                            .padding()
                    }
                }
                .padding(.vertical, UI.space6)
            }
            .frame(minWidth: 200, maxHeight: macThemeListMaxHeight)
            .background(settingsCardBackground(cornerRadius: UI.cardCorner))
            .onHover { hovering in
                isThemeSelectionHovering = hovering
            }
#else
            if isCompactSettingsLayout {
                VStack(alignment: .leading, spacing: UI.space10) {
                    Text("Theme")
                        .font(Typography.sectionSubheadline)
                        .foregroundStyle(.secondary)

                    Picker("Theme", selection: $selectedTheme) {
                        ForEach(themes, id: \.self) { theme in
                            Text(theme).tag(theme)
                        }
                    }
                    .neonSettingsDropdown(maxWidth: .infinity)
                    .accessibilityLabel("Theme")

                    Text(selectedTheme)
                        .font(Typography.footnote)
                        .foregroundStyle(.secondary)
                }
            } else {
                let listView = List {
                    Section("Built-in") {
                    ForEach(filteredBuiltInThemes, id: \.self) { theme in
                        HStack {
                            let isCustomTheme = loadCustomThemes().keys.contains(theme)
                            themePaletteSwatches(theme)
                            Text(theme)
                                .foregroundStyle(isCustomTheme ? Color.accentColor : .primary)
                            Spacer()
                            if theme == selectedTheme {
                                Image(systemName: "checkmark")
                                    .foregroundStyle(.secondary)
                            }
                            if isCustomTheme {
                                Button(role: .destructive) {
                                    deleteCustomTheme(theme)
                                } label: {
                                    Image(systemName: "xmark.circle.fill")
                                        .foregroundStyle(.secondary.opacity(0.6))
                                        .font(.caption)
                                }
                                .buttonStyle(.plain)
                                .accessibilityLabel("Delete custom theme \(theme)")
                            }
                        }
                        .contentShape(Rectangle())
                        .onTapGesture {
                            selectedTheme = theme
                        }
                        .listRowBackground(Color.clear)
                    }
                    }
                    if !filteredCustomThemes.isEmpty {
                        Section("Custom") {
                            ForEach(filteredCustomThemes, id: \.self) { theme in
                                HStack {
                                    themePaletteSwatches(theme)
                                    Text(theme).foregroundStyle(Color.accentColor)
                                    Spacer()
                                    if theme == selectedTheme {
                                        Image(systemName: "checkmark")
                                    }
                                    Button(role: .destructive) {
                                        deleteCustomTheme(theme)
                                    } label: {
                                        Image(systemName: "xmark.circle.fill")
                                            .foregroundStyle(.secondary.opacity(0.6))
                                            .font(.caption)
                                    }
                                    .buttonStyle(.plain)
                                    .accessibilityLabel("Delete custom theme \(theme)")
                                }
                                .contentShape(Rectangle())
                                .onTapGesture { selectedTheme = theme }
                                .listRowBackground(Color.clear)
                            }
                        }
                    }
                    Color.clear
                        .frame(height: 96)
                        .listRowSeparator(.hidden)
                        .listRowBackground(Color.clear)
                }
                .frame(minWidth: 200)
                .listStyle(.plain)
                .background(settingsCardBackground(cornerRadius: UI.cardCorner))
                .clipShape(RoundedRectangle(cornerRadius: UI.cardCorner, style: .continuous))
                .searchable(text: $themeSearchText, prompt: "Search themes")
                if #available(iOS 16.0, *) {
                    listView.scrollContentBackground(.hidden)
                } else {
                    listView
                }
            }
#endif
            VStack(alignment: .leading, spacing: UI.space10) {
                Text("Formatting")
                    .font(Typography.sectionSubheadline)
                    .foregroundStyle(.secondary)

                LazyVGrid(
                    columns: [
                        GridItem(.flexible(minimum: 140), spacing: UI.space12, alignment: .leading),
                        GridItem(.flexible(minimum: 140), spacing: UI.space12, alignment: .leading)
                    ],
                    alignment: .leading,
                    spacing: UI.space8
                ) {
                    Toggle("Bold keywords", isOn: $themeBoldKeywords)
                    Toggle("Italic comments", isOn: $themeItalicComments)
                    Toggle("Underline links", isOn: $themeUnderlineLinks)
                    Toggle("Bold Markdown headings", isOn: $themeBoldMarkdownHeadings)
                }
            }
            .padding(UI.space12)
            .background(settingsCardBackground(cornerRadius: UI.cardCorner))

            if includesMarkdownPreviewSettings {
                markdownPreviewThemeSettingsCard
            }
        }
        .padding(UI.space8)
        .frame(maxWidth: .infinity, alignment: .topLeading)
        .onChange(of: selectedTheme) { _, newTheme in
            // Apply the selected palette in the same state transaction. The
            // editor observes this AppStorage value immediately; deferring it
            // made the first click appear ineffective. Unchanged control values
            // are skipped and no longer churn the theme-resolution cache key.
            applyThemeColors(for: newTheme)
        }
        .onChange(of: effectiveSettingsColorScheme) { _, _ in
            let colors = effectiveThemeColors(for: selectedTheme)
            themeBackgroundHex = backgroundHex(from: colors, themeName: selectedTheme)
        }
    }

    private var markdownPreviewThemeSettingsCard: some View {
        VStack(alignment: .leading, spacing: UI.space10) {
            Text("Markdown Preview")
                .font(Typography.sectionSubheadline)
                .foregroundStyle(.secondary)

            Menu {
                Menu("Template") {
                    ForEach(ContentView.markdownPreviewTemplateOptions) { option in
                        Button(option.title) {
                            markdownPreviewTemplateRaw = option.id
                        }
                    }
                }

                Menu("Background") {
                    ForEach(ContentView.standardMarkdownPreviewBackgroundStyles) { style in
                        Button(style.title) {
                            markdownPreviewBackgroundStyleRaw = style.rawValue
                        }
                    }
                }

                Menu("Dialect") {
                    ForEach(ContentView.MarkdownPreviewDialect.allCases) { dialect in
                        Button(dialect.title) {
                            markdownPreviewDialectRaw = dialect.rawValue
                        }
                    }
                }
            } label: {
                Label("Preview Settings", systemImage: "slider.horizontal.3")
            }
            .buttonStyle(.bordered)
            .accessibilityLabel("Markdown Preview Settings")

            Text("\(markdownPreviewTemplateRaw) • \(markdownPreviewBackgroundStyleRaw) • \(markdownPreviewDialectRaw)")
                .font(.caption)
                .foregroundStyle(.secondary)
                .lineLimit(1)
                .truncationMode(.middle)

            Text("Choose how the Markdown preview surface and parser behave.")
                .font(.caption)
                .foregroundStyle(.secondary)

#if os(macOS)
            Picker("Open Markdown files in", selection: $markdownPreviewDefaultModeRaw) {
                ForEach(MarkdownPreviewOpenMode.allCases) { mode in
                    Text(mode.title).tag(mode.rawValue)
                }
            }
            .accessibilityLabel("Default Markdown opening mode")
            .accessibilityHint("Choose editor only, side-by-side preview, or full-window reading. The preview button and Command-Shift-P use the selected layout on Mac.")
#endif

            Toggle("Sync preview with editor scrolling", isOn: $markdownPreviewSynchronousScroll)
                .accessibilityLabel("Sync Markdown preview with editor scrolling")
                .accessibilityHint("Keeps the preview aligned with the opened Markdown file. Off by default.")

#if os(macOS)
            Toggle("Show floating Markdown formatting bar", isOn: $showMarkdownFloatingFormattingBarMac)
                .accessibilityHint("Shows the formatting bar over the editor. The Markdown Formatting menu in the window toolbar is always available. Off by default.")

            Toggle("Use Quick Look glass in separate preview window", isOn: $detachedMarkdownPreviewUsesQuickLookTransparency)
                .accessibilityHint("Uses an ultra-thin transparent glass background in detached Markdown preview windows. Off by default.")
#endif

        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .padding(UI.space12)
        .background(settingsCardBackground(cornerRadius: UI.cardCorner))
    }

    private var markdownProjectPreviewSettingsCard: some View {
        VStack(alignment: .leading, spacing: UI.space10) {
            Text("Markdown Project Preview")
                .font(Typography.sectionSubheadline)
                .foregroundStyle(.secondary)

            Toggle("Show project Markdown cards", isOn: $markdownProjectPreviewEnabled)
                .accessibilityLabel("Show project Markdown cards")

            Picker("Card files", selection: $markdownProjectPreviewContentFilterRaw) {
                ForEach(MarkdownProjectPreviewContentFilter.allCases) { filter in
                    Text(filter.title).tag(filter.rawValue)
                }
            }

            Picker("Card layout", selection: $markdownProjectPreviewModeRaw) {
                ForEach(MarkdownProjectPreviewMode.allCases) { mode in
                    Text(mode.title).tag(mode.rawValue)
                }
            }

            Picker("Cards position", selection: $markdownProjectPreviewPlacementRaw) {
                Text("Left of editor").tag(MarkdownProjectPreviewPlacement.editorLeading.rawValue)
                Text("Left of Markdown preview").tag(MarkdownProjectPreviewPlacement.leading.rawValue)
                Text("Right of Markdown preview").tag(MarkdownProjectPreviewPlacement.trailing.rawValue)
            }

            Text("Choose a grid or vertically stacked cards and place them left of the editor or on either side of the Markdown preview. Local images are shown as bounded thumbnails; remote images are not fetched automatically.")
                .font(.caption)
                .foregroundStyle(.secondary)
                .fixedSize(horizontal: false, vertical: true)
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .padding(UI.space12)
        .background(settingsCardBackground(cornerRadius: UI.cardCorner))
    }

    private func themeCustomizationPane(
        isCustom: Bool,
        palette: ThemePaletteColors,
        previewTheme: EditorTheme,
        showsPreview: Bool = true,
        usesSideBySideColorSections: Bool = false
    ) -> some View {
        VStack(alignment: .leading, spacing: UI.space12) {
            HStack(alignment: .firstTextBaseline, spacing: UI.space8) {
                Text("Theme Colors")
                    .font(Typography.sectionHeadline)
                Text(isCustom ? "Custom" : "Preset")
                    .font(.caption.weight(.semibold))
                    .padding(.horizontal, 8)
                    .padding(.vertical, 3)
                    .background(
                        Capsule()
                            .fill(isCustom ? Color.blue.opacity(0.18) : Color.secondary.opacity(0.16))
                    )
                    .foregroundStyle(isCustom ? .blue : .secondary)
            }

            HStack(spacing: UI.space8) {
                Circle().fill(palette.background).frame(width: 12, height: 12)
                Circle().fill(palette.text).frame(width: 12, height: 12)
                Circle().fill(palette.cursor).frame(width: 12, height: 12)
                Circle().fill(palette.selection).frame(width: 12, height: 12)
                Spacer()
                Text(selectedTheme)
                    .font(.caption)
                    .foregroundStyle(.secondary)
            }
            .padding(.horizontal, UI.space10)
            .padding(.vertical, UI.space8)
            .background(
                RoundedRectangle(cornerRadius: 10, style: .continuous)
                    .fill(.thinMaterial)
            )

            if showsPreview {
                themePreviewSnippet(previewTheme: previewTheme)
            }

            if usesSideBySideColorSections {
                HStack(alignment: .top, spacing: UI.space12) {
                    themeBaseColorControls(previewTheme: previewTheme, labelWidth: 86)
                    themeSyntaxColorControls(previewTheme: previewTheme, labelWidth: 72)
                }
            } else {
                themeBaseColorControls(previewTheme: previewTheme)
                themeSyntaxColorControls(previewTheme: previewTheme)
            }

            HStack(spacing: UI.space10) {
                Button("Save Theme As…") {
                    newThemeName = ""
                    themeSaveError = nil
                    showSaveThemeDialog = true
                }
                .buttonStyle(.borderedProminent)
                .controlSize(.small)
                .help("Save current colors as a new named theme")

                Menu {
                    Button("Import Themes…") {
                        showThemeImporter = true
                    }
                    Button("Export Custom Themes…") {
                        prepareThemeExport()
                    }
                    .disabled(loadCustomThemes().isEmpty)
                } label: {
                    Label("Theme File", systemImage: "square.and.arrow.up.on.square")
                }
                .buttonStyle(.bordered)
                .controlSize(.small)
                .accessibilityLabel("Import or export custom themes")

                Button("Reset to Defaults") {
                    let n = selectedTheme
                    themeTextHex = defaultHex(for: "text", themeName: n)
                    themeBackgroundHex = defaultHex(for: "background", themeName: n)
                    themeCursorHex = defaultHex(for: "cursor", themeName: n)
                    themeSelectionHex = defaultHex(for: "selection", themeName: n)
                    themeKeywordHex = defaultHex(for: "keyword", themeName: n)
                    themeStringHex = defaultHex(for: "string", themeName: n)
                    themeNumberHex = defaultHex(for: "number", themeName: n)
                    themeCommentHex = defaultHex(for: "comment", themeName: n)
                    themeTypeHex = defaultHex(for: "type", themeName: n)
                    themeBuiltinHex = defaultHex(for: "builtin", themeName: n)
                    var overrides = loadHexOverrides()
                    overrides.removeValue(forKey: n)
                    saveHexOverrides(overrides)
                }
                .buttonStyle(.bordered)
                .controlSize(.small)

                if loadCustomThemes().keys.contains(selectedTheme) {
                    Button(role: .destructive) {
                        deleteCustomTheme(selectedTheme)
                    } label: {
                        Text("Delete Theme")
                    }
                    .buttonStyle(.bordered)
                    .controlSize(.small)
                }
            }
            .padding(.top, UI.space6)

            Text("Colors are editable for all themes. The colored dot shows how the color appears in the current mode. Use Reset to Defaults to restore the theme's original palette. Use Save Theme As… to create a named copy.")
                .font(Typography.footnote)
                .foregroundStyle(.secondary)
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .padding(UI.space12)
        .background(settingsCardBackground(cornerRadius: 14))
    }

    private func themeBaseColorControls(
        previewTheme: EditorTheme,
        labelWidth: CGFloat? = nil
    ) -> some View {
        VStack(alignment: .leading, spacing: UI.space10) {
            Text("Base")
                .font(Typography.sectionSubheadline)
                .foregroundStyle(.secondary)

            colorRow(
                title: "Text",
                color: hexBinding($themeTextHex, fallback: .white, persistText: true),
                effectiveColor: previewTheme.text,
                labelWidth: labelWidth,
                onReset: {
                    themeTextHex = defaultHex(for: "text", themeName: selectedTheme)
                    resetTextOverride()
                }
            )
            colorRow(
                title: "Background",
                color: hexBinding($themeBackgroundHex, fallback: .black, persistBackground: true),
                effectiveColor: previewTheme.background,
                labelWidth: labelWidth,
                onReset: { themeBackgroundHex = defaultHex(for: "background", themeName: selectedTheme); saveCurrentColorsToOverrides(persistBackground: true) }
            )
            colorRow(
                title: "Cursor",
                color: hexBinding($themeCursorHex, fallback: .blue),
                effectiveColor: previewTheme.cursor,
                labelWidth: labelWidth,
                onReset: { themeCursorHex = defaultHex(for: "cursor", themeName: selectedTheme); saveCurrentColorsToOverrides() }
            )
            colorRow(
                title: "Selection",
                color: hexBinding($themeSelectionHex, fallback: .gray),
                effectiveColor: previewTheme.selection,
                labelWidth: labelWidth,
                onReset: { themeSelectionHex = defaultHex(for: "selection", themeName: selectedTheme); saveCurrentColorsToOverrides() }
            )
        }
        .frame(maxWidth: .infinity, alignment: .topLeading)
        .padding(UI.space12)
        .background(settingsCardBackground(cornerRadius: UI.cardCorner))
    }

    private func themeSyntaxColorControls(
        previewTheme: EditorTheme,
        labelWidth: CGFloat? = nil
    ) -> some View {
        VStack(alignment: .leading, spacing: UI.space10) {
            Text("Syntax")
                .font(Typography.sectionSubheadline)
                .foregroundStyle(.secondary)

            colorRow(
                title: "Keywords",
                color: hexBinding($themeKeywordHex, fallback: .yellow),
                effectiveColor: previewTheme.syntax.keyword,
                labelWidth: labelWidth,
                onReset: { themeKeywordHex = defaultHex(for: "keyword", themeName: selectedTheme); saveCurrentColorsToOverrides() }
            )
            colorRow(
                title: "Strings",
                color: hexBinding($themeStringHex, fallback: .blue),
                effectiveColor: previewTheme.syntax.string,
                labelWidth: labelWidth,
                onReset: { themeStringHex = defaultHex(for: "string", themeName: selectedTheme); saveCurrentColorsToOverrides() }
            )
            colorRow(
                title: "Numbers",
                color: hexBinding($themeNumberHex, fallback: .orange),
                effectiveColor: previewTheme.syntax.number,
                labelWidth: labelWidth,
                onReset: { themeNumberHex = defaultHex(for: "number", themeName: selectedTheme); saveCurrentColorsToOverrides() }
            )
            colorRow(
                title: "Comments",
                color: hexBinding($themeCommentHex, fallback: .gray),
                effectiveColor: previewTheme.syntax.comment,
                labelWidth: labelWidth,
                onReset: { themeCommentHex = defaultHex(for: "comment", themeName: selectedTheme); saveCurrentColorsToOverrides() }
            )
            colorRow(
                title: "Types",
                color: hexBinding($themeTypeHex, fallback: .green),
                effectiveColor: previewTheme.syntax.type,
                labelWidth: labelWidth,
                onReset: { themeTypeHex = defaultHex(for: "type", themeName: selectedTheme); saveCurrentColorsToOverrides() }
            )
            colorRow(
                title: "Builtins",
                color: hexBinding($themeBuiltinHex, fallback: .red),
                effectiveColor: previewTheme.syntax.builtin,
                labelWidth: labelWidth,
                onReset: { themeBuiltinHex = defaultHex(for: "builtin", themeName: selectedTheme); saveCurrentColorsToOverrides() }
            )
        }
        .frame(maxWidth: .infinity, alignment: .topLeading)
        .padding(UI.space12)
        .background(settingsCardBackground(cornerRadius: UI.cardCorner))
    }

    private func themePaletteSwatches(_ theme: String) -> some View {
        let palette = themePaletteColors(for: theme)
        return HStack(spacing: 2) {
            Circle().fill(palette.background)
            Circle().fill(palette.keyword)
            Circle().fill(palette.string)
        }
        .frame(width: 38, height: 12)
        .accessibilityHidden(true)
    }

#if os(macOS)
    @ViewBuilder
    private func themeSelectionSection(_ title: String, themes: [String]) -> some View {
        if !themes.isEmpty {
            Text(title)
                .font(.caption.weight(.semibold))
                .foregroundStyle(.secondary)
                .padding(.horizontal, UI.space10)
                .padding(.top, UI.space6)
            ForEach(themes, id: \.self) { theme in
                themeSelectionRow(theme)
            }
        }
    }

    private func themeSelectionRow(_ theme: String) -> some View {
        let isCustomTheme = loadCustomThemes().keys.contains(theme)
        let isSelected = theme == selectedTheme
        return HStack(spacing: UI.space8) {
            Button {
                toggleFavoriteTheme(theme)
            } label: {
                Image(systemName: favoriteThemes.contains(theme) ? "star.fill" : "star")
                    .foregroundStyle(favoriteThemes.contains(theme) ? Color.yellow : Color.secondary)
            }
            .buttonStyle(.plain)
            .help(favoriteThemes.contains(theme) ? "Remove from favorites" : "Add to favorites")
            .accessibilityLabel(
                favoriteThemes.contains(theme)
                    ? "Remove \(theme) from favorite themes"
                    : "Add \(theme) to favorite themes"
            )
            themePaletteSwatches(theme)
            Text(theme)
                .foregroundStyle(isCustomTheme ? Color.accentColor : .primary)
            Spacer(minLength: UI.space8)
            if isSelected {
                Image(systemName: "checkmark.circle.fill")
                    .foregroundStyle(.secondary)
                    .accessibilityHidden(true)
            }
            if isCustomTheme {
                Button(role: .destructive) {
                    deleteCustomTheme(theme)
                } label: {
                    Image(systemName: "xmark.circle.fill")
                        .foregroundStyle(.secondary.opacity(0.6))
                }
                .buttonStyle(.plain)
                .help("Delete custom theme")
                .accessibilityLabel("Delete custom theme \(theme)")
            }
        }
        .padding(.horizontal, UI.space10)
        .padding(.vertical, UI.space6)
        .frame(maxWidth: .infinity, alignment: .leading)
        .background(
            RoundedRectangle(cornerRadius: 6, style: .continuous)
                .fill(isSelected ? Color.secondary.opacity(0.22) : Color.clear)
        )
        .contentShape(Rectangle())
        .onTapGesture {
            showThemeSelectionScrollbarBriefly()
            selectedTheme = theme
        }
        .accessibilityElement(children: .combine)
        .accessibilityLabel(isSelected ? "\(theme), selected" : theme)
    }
#endif

    private var selectedAIModelBinding: Binding<AIModel> {
        Binding(
            get: { AIModel(rawValue: selectedAIModelRaw) ?? .appleIntelligence },
            set: { selectedAIModelRaw = $0.rawValue }
        )
    }

    // MARK: - AI, Support, and Remote Tabs

    private var moreTab: some View {
        settingsContainer(maxWidth: moreSettingsMaxWidth, tabID: "more") {
            VStack(alignment: .leading, spacing: UI.space12) {
                settingsSectionHeader(
                    icon: "ellipsis.circle",
                    title: "More",
                    subtitle: "AI setup, remote preview controls, provider credentials, and support options."
                )
                Picker("More Section", selection: $moreSectionTab) {
                    Text("Toolbar").tag("toolbar")
                    Text("Templates").tag("templates")
                    Text("Support").tag("support")
                    Text("AI").tag("ai")
                    Text("Remote").tag("remote")
#if os(visionOS)
                    Text("Shortcuts").tag("shortcuts")
#endif
                    Text("Diagnostics").tag("diagnostics")
                }
                .pickerStyle(.segmented)
            }
            .padding(UI.groupPadding)
            .background(settingsCardBackground(cornerRadius: 14))

            ZStack {
                if moreSectionTab == "toolbar" {
                    toolbarTab
                        .transition(.opacity)
                } else if moreSectionTab == "templates" {
                    templateTab
                        .transition(.opacity)
                } else if moreSectionTab == "shortcuts" {
#if os(visionOS)
                    shortcutsSection
                        .transition(.opacity)
#else
                    supportSection
                        .transition(.opacity)
#endif
                } else if moreSectionTab == "ai" {
                    aiSection
                        .transition(.opacity)
                } else if moreSectionTab == "remote" {
                    remoteSection
                        .transition(.opacity)
                } else if moreSectionTab == "diagnostics" {
                    diagnosticsSection
                        .transition(.opacity)
                } else {
                    supportSection
                        .transition(.opacity)
                }
            }
            .animation(.easeOut(duration: 0.15), value: moreSectionTab)
        }
    }

    private var moreSettingsMaxWidth: CGFloat {
#if os(visionOS)
        760
#else
        560
#endif
    }

    private var aiTab: some View {
        settingsContainer(maxWidth: 560, tabID: "ai") {
            settingsSectionHeader(
                icon: "brain.head.profile",
                title: "AI",
                subtitle: "AI model, privacy disclosure, and provider credentials."
            )
            aiSection
        }
    }

    private var supportTab: some View {
        settingsContainer(maxWidth: 560, tabID: "support") {
            settingsSectionHeader(
                icon: "heart",
                title: "Support",
                subtitle: "Optional consumable support tip and build-specific options."
            )
            supportSection
#if os(macOS)
            commandLineHelperSection
#endif
        }
    }

    private var remoteTab: some View {
        settingsContainer(maxWidth: 560, tabID: "remote") {
            settingsSectionHeader(
                icon: "rectangle.connected.to.line.below",
                title: "Remote",
                subtitle: "Optional, user-triggered remote browsing and editing with zero startup activity."
            )
            remoteSection
        }
    }

#if os(visionOS)
    private var shortcutsSection: some View {
        settingsCardSection(
            title: "Keyboard Shortcuts",
            icon: "command",
            emphasis: .secondary,
            tip: "Hardware keyboard shortcuts use the same preferences as macOS."
        ) {
            shortcutSettingsContent
        }
        .frame(maxWidth: .infinity, alignment: .leading)
    }
#endif

    // MARK: - Remote Session State and Actions

    private var trimmedRemoteHost: String {
        remoteHost.trimmingCharacters(in: .whitespacesAndNewlines)
    }

    private var trimmedRemoteUsername: String {
        remoteUsername.trimmingCharacters(in: .whitespacesAndNewlines)
    }

    private var trimmedRemoteConnectNickname: String {
        remoteConnectNickname.trimmingCharacters(in: .whitespacesAndNewlines)
    }

    private var sanitizedRemotePort: Int {
        let parsedPort = Int(remotePortDraft.trimmingCharacters(in: .whitespacesAndNewlines)) ?? remotePort
        return min(max(parsedPort, 1), 65535)
    }

    private var canSubmitRemoteConnectDraft: Bool {
        remoteSessionsEnabled && !trimmedRemoteHost.isEmpty
    }

    private var remoteStatusSummary: String {
        if !remoteSessionsEnabled {
            return NSLocalizedString("Local workspace only. Remote modules stay inactive until you enable this preview.", comment: "Remote session status")
        }
        if remoteSessionStore.runtimeState == .failed,
           let attachedBroker = remoteSessionStore.attachedBrokerDescriptor {
            return String(format: NSLocalizedString("The broker session from %@ is no longer reachable for %@. Detach this device, then attach again using a fresh code from the active Mac session.", comment: "Remote session status"), attachedBroker.hostDisplayName, attachedBroker.targetSummary)
        }
        if remoteSessionStore.runtimeState == .failed,
           let broker = remoteSessionStore.brokerSessionDescriptor {
            return String(format: NSLocalizedString("The Mac-hosted broker session for %@ is no longer active. Start Session again on the Mac before sharing a new attach code.", comment: "Remote session status"), broker.targetSummary)
        }
        if let attachedBroker = remoteSessionStore.attachedBrokerDescriptor {
            return String(format: NSLocalizedString("Attached to the Mac broker on %@ for %@. This device now browses, opens, edits, and explicitly saves supported remote text files through the Mac-hosted session.", comment: "Remote session status"), attachedBroker.hostDisplayName, attachedBroker.targetSummary)
        }
        if let broker = remoteSessionStore.brokerSessionDescriptor {
            return String(format: NSLocalizedString("Broker session active on %@ for %@. The Mac is the SSH owner for this session. Share the attach code with iPhone or iPad so they can browse, open, edit, and explicitly save supported remote text files through the Mac.", comment: "Remote session status"), broker.hostDisplayName, broker.targetSummary)
        }
        if remoteSessionStore.isRemotePreviewConnecting, let activeTarget = remoteSessionStore.activeTarget {
            return String(format: NSLocalizedString("Connecting to %@. This login is always user-triggered.", comment: "Remote session status"), activeTarget.connectionSummary)
        }
        if remoteSessionStore.isRemotePreviewConnected, let activeTarget = remoteSessionStore.activeTarget {
            return String(format: NSLocalizedString("Remote session active for %@. Browse, open, edit, and explicitly save supported remote text files.", comment: "Remote session status"), activeTarget.connectionSummary)
        }
        if let activeTarget = remoteSessionStore.activeTarget {
            return String(format: NSLocalizedString("Active target: %@. On macOS, Start Session performs the real SSH login from the Mac when a key is selected, or a TCP connection test otherwise. iPhone and iPad do not start SSH directly.", comment: "Remote session status"), activeTarget.connectionSummary)
        }
        if !remoteSessionStore.savedTargets.isEmpty {
            return NSLocalizedString("Remote preview is enabled. Choose a saved target or create a new local preview target when ready.", comment: "Remote session status")
        }
        if !remotePreparedTarget.isEmpty {
            return String(format: NSLocalizedString("Saved target: %@. Open Connect to convert it into a reusable local target.", comment: "Remote session status"), remotePreparedTarget)
        }
        return NSLocalizedString("Remote preview is enabled, but no target is selected yet.", comment: "Remote session status")
    }

    private func presentRemoteConnectSheet() {
        if remoteConnectNickname.isEmpty {
            if let activeTarget = remoteSessionStore.activeTarget {
                remoteConnectNickname = activeTarget.displayTitle
            } else if !trimmedRemoteHost.isEmpty {
                remoteConnectNickname = trimmedRemoteHost
            }
        }
        showRemoteConnectSheet = true
    }

    private func presentRemoteAttachSheet() {
        remoteAttachCodeDraft = ""
        showRemoteAttachSheet = true
    }

    private func connectRemotePreview() {
        guard canSubmitRemoteConnectDraft else { return }
        guard let target = remoteSessionStore.connectPreview(
            nickname: trimmedRemoteConnectNickname,
            host: trimmedRemoteHost,
            username: trimmedRemoteUsername,
            port: sanitizedRemotePort,
            sshKeyBookmarkData: {
#if os(macOS)
                remoteSSHKeyBookmarkData
#else
                nil
#endif
            }(),
            sshKeyDisplayName: {
#if os(macOS)
                remoteSSHKeyDisplayName
#else
                ""
#endif
            }()
        ) else {
            return
        }
        remoteSessionsEnabled = true
        remotePreparedTarget = target.connectionSummary
        remoteConnectNickname = target.nickname
        remotePort = target.port
        remotePortDraft = String(target.port)
        remotePreparationStatus = target.sshKeyBookmarkData == nil
            ? "Local preview target selected. No network connection has been opened."
            : "SSH target selected. The login remains inactive until you start a session."
        showRemoteConnectSheet = false
    }

    private func activateRemoteTarget(_ target: RemoteSessionStore.SavedTarget) {
        remoteSessionsEnabled = true
        remoteSessionStore.activateSavedTarget(id: target.id)
        remotePreparedTarget = target.connectionSummary
        remotePreparationStatus = "Switched to \(target.displayTitle). The workspace remains local."
    }

    private func startRemoteSession() {
        guard remoteSessionsEnabled, remoteSessionStore.isRemotePreviewReady, !remoteSessionStore.isRemotePreviewConnecting else { return }
        remotePreparationStatus = "Connecting to the selected target…"
        Task {
            let didConnect = await remoteSessionStore.startSession()
            await MainActor.run {
                remotePreparationStatus = didConnect
                    ? remoteSessionStore.sessionStatusDetail
                    : (remoteSessionStore.sessionStatusDetail.isEmpty ? "Connection failed." : remoteSessionStore.sessionStatusDetail)
            }
        }
    }

    private func stopRemoteSession() {
        remoteSessionStore.stopSession()
        remotePreparationStatus = remoteSessionStore.sessionStatusDetail.isEmpty
            ? (remoteSessionStore.isRemotePreviewReady ? "Remote session stopped. Target stays selected for later." : "Remote session stopped.")
            : remoteSessionStore.sessionStatusDetail
    }

    private func disconnectRemotePreview() {
        remoteSessionStore.disconnectPreview()
        remotePreparedTarget = ""
        remotePreparationStatus = remoteSessionsEnabled ? "Remote preview target cleared. Workspace remains local." : ""
    }

    private func attachToRemoteBroker() {
        guard remoteSessionsEnabled else { return }
        remotePreparationStatus = "Attaching to the broker…"
        Task {
            let didAttach = await remoteSessionStore.attachToBroker(code: remoteAttachCodeDraft)
            await MainActor.run {
                remotePreparationStatus = didAttach
                    ? remoteSessionStore.sessionStatusDetail
                    : (remoteSessionStore.sessionStatusDetail.isEmpty ? "Broker attach failed." : remoteSessionStore.sessionStatusDetail)
                if didAttach {
                    showRemoteAttachSheet = false
                    remoteBrowserPathDraft = remoteSessionStore.remoteBrowserPath
                }
            }
        }
    }

    private func detachRemoteBroker() {
        remoteSessionStore.detachBrokerClient()
        remotePreparationStatus = remoteSessionStore.sessionStatusDetail.isEmpty
            ? "Detached from the broker."
            : remoteSessionStore.sessionStatusDetail
    }

    private func recoverRemoteBrokerAttachment() {
        remoteSessionStore.detachBrokerClient()
        remotePreparationStatus = "Paste a fresh attach code from the active Mac session to reattach."
        presentRemoteAttachSheet()
    }

    private func removeRemoteTarget(_ target: RemoteSessionStore.SavedTarget) {
        let wasActive = remoteSessionStore.activeTargetID == target.id
        remoteSessionStore.removeSavedTarget(id: target.id)
        if wasActive {
            remotePreparedTarget = ""
            remotePreparationStatus = remoteSessionsEnabled ? "Removed the active remote preview target. Workspace remains local." : ""
        } else {
            remotePreparationStatus = "Removed \(target.displayTitle) from saved local targets."
        }
    }

    private var remoteTargetActiveBadge: some View {
        Text("Active")
            .font(.caption.weight(.semibold))
            .foregroundStyle(.secondary)
            .padding(.horizontal, 8)
            .padding(.vertical, 4)
            .background(
                Capsule(style: .continuous)
                    .fill(Color.secondary.opacity(0.12))
            )
    }

    private var remoteRuntimeBadgeTitle: String {
        switch remoteSessionStore.runtimeState {
        case .connecting:
            return NSLocalizedString("Connecting", comment: "Remote session badge")
        case .active:
            return NSLocalizedString("Session Active", comment: "Remote session badge")
        case .failed:
            return NSLocalizedString("Failed", comment: "Remote session badge")
        default:
            return NSLocalizedString("Ready", comment: "Remote session badge")
        }
    }

    private var remoteSessionRuntimeBadge: some View {
        Text(remoteRuntimeBadgeTitle)
            .font(.caption.weight(.semibold))
            .foregroundStyle(.secondary)
            .padding(.horizontal, 8)
            .padding(.vertical, 4)
            .background(
                Capsule(style: .continuous)
                    .fill(Color.secondary.opacity(0.12))
            )
    }

    private var remoteBrokerBadge: some View {
        Text("Broker")
            .font(.caption.weight(.semibold))
            .foregroundStyle(.secondary)
            .padding(.horizontal, 8)
            .padding(.vertical, 4)
            .background(
                Capsule(style: .continuous)
                    .fill(Color.secondary.opacity(0.12))
            )
    }

    private var remoteBrokerDescriptorCard: some View {
        VStack(alignment: .leading, spacing: UI.space8) {
            HStack(alignment: .firstTextBaseline, spacing: UI.space8) {
                Text("Broker Session")
                    .font(.headline)
                remoteBrokerBadge
            }

            if let broker = remoteSessionStore.brokerSessionDescriptor {
                Text("\(broker.hostDisplayName) • \(broker.ownerPlatform)")
                    .font(.footnote.weight(.semibold))
                    .foregroundStyle(.primary)

                Text(broker.targetSummary)
                    .font(.footnote.monospaced())
                    .foregroundStyle(.secondary)

                Text("Capabilities: \(broker.capabilities.map(\.displayTitle).joined(separator: ", "))")
                    .font(.footnote)
                    .foregroundStyle(.secondary)

                if remoteSessionStore.canAttachExternalClients, !remoteSessionStore.brokerAttachCode.isEmpty {
                    Text("Attach Code")
                        .font(.footnote.weight(.semibold))
                        .foregroundStyle(.primary)

                    Text(remoteSessionStore.brokerAttachCode)
                        .font(.caption.monospaced())
                        .textSelection(.enabled)
                        .foregroundStyle(.secondary)

                    Button("Copy Attach Code") {
                        copyRemoteBrokerAttachCode()
                    }
                    .buttonStyle(.bordered)
                }

                Text("Use this attach code on iPhone or iPad only after the Mac session is already active. The Mac keeps the SSH key and the SSH connection; attached devices work through that Mac-hosted broker session.")
                    .font(Typography.footnote)
                    .foregroundStyle(.secondary)
            }
        }
        .padding(UI.space12)
        .frame(maxWidth: .infinity, alignment: .leading)
        .background(
            RoundedRectangle(cornerRadius: 16, style: .continuous)
                .fill(inputFieldBackground.opacity(0.85))
        )
    }

    private func copyRemoteBrokerAttachCode() {
        let code = remoteSessionStore.brokerAttachCode
        guard !code.isEmpty else { return }
#if os(macOS)
        NSPasteboard.general.clearContents()
        NSPasteboard.general.setString(code, forType: .string)
#elseif canImport(UIKit)
        UIPasteboard.general.string = code
#endif
        remotePreparationStatus = localized("Copied the broker attach code.")
    }

    private var remoteHelpSection: some View {
        VStack(alignment: .leading, spacing: UI.space10) {
            Label(localized("How To Connect"), systemImage: "questionmark.circle")
                .font(.headline)

            Text(localized("On the Mac: enable Remote, open Connect, enter the SSH target server host, user, and port, optionally choose an SSH key, then press Connect Locally and Start Session. The SSH target server must be a real machine or service running an SSH server, not an iPhone or iPad simulator."))
                .font(Typography.footnote)
                .foregroundStyle(.secondary)

            Text(localized("If you use your local Mac as the SSH target with 127.0.0.1:22 and see 'connection refused', your Mac is not running an SSH server yet. Open System Settings > General > Sharing and enable Remote Login, then try Start Session again."))
                .font(Typography.footnote)
                .foregroundStyle(.secondary)

            Text(localized("On iPhone or iPad: do not enter an SSH key. Copy the Attach Code from the active Mac broker, open Attach to Broker, paste the code, and attach."))
                .font(Typography.footnote)
                .foregroundStyle(.secondary)

            Text(localized("After attaching: use Remote Browser to open a supported text file, edit it in the editor, and use Save to write it back to the same remote path through the Mac-hosted session. Save As stays local-only."))
                .font(Typography.footnote)
                .foregroundStyle(.secondary)

            Text(localized("If the Mac-hosted broker session disappears while editing, Save will stop and the app will ask you to detach and reattach. Restart the session on the Mac first if needed, then use a fresh attach code."))
                .font(Typography.footnote)
                .foregroundStyle(.secondary)
        }
    }

    private func remoteTargetCard(_ target: RemoteSessionStore.SavedTarget) -> some View {
        VStack(alignment: .leading, spacing: UI.space8) {
            HStack(alignment: .firstTextBaseline, spacing: UI.space8) {
                Text(target.displayTitle)
                    .font(.headline)
                if remoteSessionStore.activeTargetID == target.id {
                    remoteTargetActiveBadge
                    remoteSessionRuntimeBadge
                }
            }

            Text(target.connectionSummary)
                .font(.footnote.monospaced())
                .foregroundStyle(.secondary)

            HStack(spacing: UI.space8) {
                Button(remoteSessionStore.activeTargetID == target.id ? localized("Selected") : localized("Use Saved Target")) {
                    activateRemoteTarget(target)
                }
                .buttonStyle(.borderedProminent)
                .disabled(!remoteSessionsEnabled || remoteSessionStore.activeTargetID == target.id)

                Button(localized("Remove")) {
                    removeRemoteTarget(target)
                }
                .buttonStyle(.bordered)
            }
        }
        .padding(UI.space12)
        .frame(maxWidth: .infinity, alignment: .leading)
        .background(
            RoundedRectangle(cornerRadius: 16, style: .continuous)
                .fill(inputFieldBackground.opacity(0.85))
        )
    }

    private var remoteSessionActionButtons: some View {
        ViewThatFits {
            HStack(spacing: UI.space12) {
                Button(localized("Connect…")) {
                    presentRemoteConnectSheet()
                }
                .buttonStyle(.borderedProminent)
                .disabled(!remoteSessionsEnabled)

                Button(localized("Attach…")) {
                    presentRemoteAttachSheet()
                }
                .buttonStyle(.bordered)
                .disabled(!remoteSessionsEnabled || remoteSessionStore.isBrokerClientAttached)

                Button(localized("Start Session")) {
                    startRemoteSession()
                }
                .buttonStyle(.bordered)
                .disabled(!remoteSessionsEnabled || !remoteSessionStore.isRemotePreviewReady || remoteSessionStore.isRemotePreviewConnected || remoteSessionStore.isRemotePreviewConnecting)

                Button(localized("Stop Session")) {
                    stopRemoteSession()
                }
                .buttonStyle(.bordered)
                .disabled(!remoteSessionStore.isRemotePreviewConnected && !remoteSessionStore.isRemotePreviewConnecting)

                Button(localized("Disconnect")) {
                    disconnectRemotePreview()
                }
                .buttonStyle(.bordered)
                .disabled(!remoteSessionStore.isRemotePreviewReady && remotePreparedTarget.isEmpty)

                Button(localized("Detach Broker")) {
                    detachRemoteBroker()
                }
                .buttonStyle(.bordered)
                .disabled(!remoteSessionStore.isBrokerClientAttached)
            }

            VStack(alignment: .leading, spacing: UI.space8) {
                Button(localized("Connect…")) {
                    presentRemoteConnectSheet()
                }
                .buttonStyle(.borderedProminent)
                .disabled(!remoteSessionsEnabled)

                Button(localized("Attach…")) {
                    presentRemoteAttachSheet()
                }
                .buttonStyle(.bordered)
                .disabled(!remoteSessionsEnabled || remoteSessionStore.isBrokerClientAttached)

                Button(localized("Start Session")) {
                    startRemoteSession()
                }
                .buttonStyle(.bordered)
                .disabled(!remoteSessionsEnabled || !remoteSessionStore.isRemotePreviewReady || remoteSessionStore.isRemotePreviewConnected || remoteSessionStore.isRemotePreviewConnecting)

                Button(localized("Stop Session")) {
                    stopRemoteSession()
                }
                .buttonStyle(.bordered)
                .disabled(!remoteSessionStore.isRemotePreviewConnected && !remoteSessionStore.isRemotePreviewConnecting)

                Button(localized("Disconnect")) {
                    disconnectRemotePreview()
                }
                .buttonStyle(.bordered)
                .disabled(!remoteSessionStore.isRemotePreviewReady && remotePreparedTarget.isEmpty)

                Button(localized("Detach Broker")) {
                    detachRemoteBroker()
                }
                .buttonStyle(.bordered)
                .disabled(!remoteSessionStore.isBrokerClientAttached)
            }
        }
    }

    private var remoteSavedTargetsList: some View {
        VStack(alignment: .leading, spacing: UI.space12) {
            ForEach(Array(remoteSessionStore.savedTargets), id: \.id) { target in
                remoteTargetCard(target)
            }
        }
    }

    private func syncRemotePortDraftFromStoredValue() {
        remotePortDraft = String(remotePort)
    }

    private func applyRemotePortDraft() {
        let sanitizedPort = sanitizedRemotePort
        remotePort = sanitizedPort
        remotePortDraft = String(sanitizedPort)
    }

    private func syncRemoteBrowserPathDraft() {
        remoteBrowserPathDraft = remoteSessionStore.remoteBrowserPath
    }

    private func loadRemoteBrowserPath(_ path: String? = nil) {
        Task {
            let didLoad: Bool
            if remoteSessionStore.isBrokerClientAttached {
                didLoad = await remoteSessionStore.loadAttachedBrokerDirectory(path: path)
            } else {
#if os(macOS)
                didLoad = await remoteSessionStore.loadRemoteDirectory(path: path)
#else
                didLoad = false
#endif
            }
            await MainActor.run {
                syncRemoteBrowserPathDraft()
                if didLoad {
                    remotePreparationStatus = remoteSessionStore.remoteBrowserStatusDetail
                }
            }
        }
    }

    private func browseRemoteParentDirectory() {
        let currentPath = remoteSessionStore.remoteBrowserPath
        guard currentPath != "/" && currentPath != "~" else { return }
        let nsPath = currentPath as NSString
        let parentPath = nsPath.deletingLastPathComponent
        loadRemoteBrowserPath(parentPath.isEmpty ? "/" : parentPath)
    }

    private func browseRemoteHomeDirectory() {
        loadRemoteBrowserPath("~")
    }

    private func applyRemoteBrowserPathDraft() {
        loadRemoteBrowserPath(remoteBrowserPathDraft)
    }

    private func retryRemoteBrowserLoad() {
        let requestedPath = remoteBrowserPathDraft.trimmingCharacters(in: .whitespacesAndNewlines)
        loadRemoteBrowserPath(requestedPath.isEmpty ? remoteSessionStore.remoteBrowserPath : requestedPath)
    }

    private func openRemoteFile(_ entry: RemoteSessionStore.RemoteFileEntry) {
        Task {
            guard let document = await remoteSessionStore.openRemoteDocument(path: entry.path) else {
                await MainActor.run {
                    remotePreparationStatus = remoteSessionStore.remoteBrowserStatusDetail
                }
                return
            }
            await MainActor.run {
#if os(macOS)
                let activeEditorViewModel = WindowViewModelRegistry.shared.activeViewModel() ?? editorViewModel
#else
                let activeEditorViewModel = editorViewModel
#endif
                activeEditorViewModel.openRemoteDocument(
                    name: document.name,
                    remotePath: document.path,
                    content: document.content,
                    isReadOnly: document.isReadOnly,
                    revisionToken: document.revisionToken
                )
                remotePreparationStatus = document.isReadOnly
                    ? "Opened \(document.name) as a read-only remote file."
                    : "Opened \(document.name) for remote editing."
            }
        }
    }

#if os(macOS)
    private func syncRemoteSSHKeyDraftFromActiveTarget() {
        remoteSSHKeyBookmarkData = remoteSessionStore.activeTarget?.sshKeyBookmarkData
        remoteSSHKeyDisplayName = remoteSessionStore.activeTarget?.sshKeyDisplayName ?? ""
    }

    private func chooseRemoteSSHKey() {
        let panel = NSOpenPanel()
        panel.allowedContentTypes = []
        panel.allowsOtherFileTypes = true
        panel.canChooseDirectories = false
        panel.canChooseFiles = true
        panel.allowsMultipleSelection = false
        panel.showsHiddenFiles = true
        panel.title = NSLocalizedString("Select SSH Private Key", comment: "SSH key picker title")
        panel.prompt = "Use Key"

        guard panel.runModal() == .OK, let keyURL = panel.url else { return }

        let didAccess = keyURL.startAccessingSecurityScopedResource()
        defer {
            if didAccess {
                keyURL.stopAccessingSecurityScopedResource()
            }
        }

        guard let bookmarkData = try? keyURL.bookmarkData(
            options: [.withSecurityScope],
            includingResourceValuesForKeys: nil,
            relativeTo: nil
        ) else {
            remotePreparationStatus = "The selected SSH key could not be stored securely."
            return
        }

        remoteSSHKeyBookmarkData = bookmarkData
        remoteSSHKeyDisplayName = keyURL.lastPathComponent
    }

    private func clearRemoteSSHKeySelection() {
        remoteSSHKeyBookmarkData = nil
        remoteSSHKeyDisplayName = ""
    }
#endif

    private var canShowRemoteBrowser: Bool {
        remoteSessionStore.isBrokerClientAttached ||
        (remoteSessionStore.isRemotePreviewConnected && remoteSessionStore.activeTarget?.sshKeyBookmarkData != nil)
    }

    private var showsRemoteBrowserRecoveryActions: Bool {
        remoteSessionStore.isBrokerClientAttached && remoteSessionStore.runtimeState == .failed
    }

    private var showsRemoteBrowserRetryAction: Bool {
        !remoteSessionStore.isRemoteBrowserLoading &&
        remoteSessionStore.remoteBrowserEntries.isEmpty &&
        !remoteSessionStore.remoteBrowserStatusDetail.isEmpty
    }

    private var remoteBrowserSection: some View {
        VStack(alignment: .leading, spacing: UI.space12) {
            HStack(spacing: UI.space12) {
                TextField(localized("Remote Path"), text: $remoteBrowserPathDraft)
                    .textFieldStyle(.roundedBorder)
                    .onSubmit {
                        applyRemoteBrowserPathDraft()
                    }

                Button(localized("Refresh")) {
                    loadRemoteBrowserPath(remoteBrowserPathDraft)
                }
                .buttonStyle(.bordered)
                .disabled(remoteSessionStore.isRemoteBrowserLoading)

                Button(localized("Up")) {
                    browseRemoteParentDirectory()
                }
                .buttonStyle(.bordered)
                .disabled(remoteSessionStore.isRemoteBrowserLoading || remoteSessionStore.remoteBrowserPath == "/" || remoteSessionStore.remoteBrowserPath == "~")

                Button(localized("Home")) {
                    browseRemoteHomeDirectory()
                }
                .buttonStyle(.bordered)
                .disabled(remoteSessionStore.isRemoteBrowserLoading || remoteSessionStore.remoteBrowserPath == "~")
            }

            Text("\(localized("Current Path:")) \(remoteSessionStore.remoteBrowserPath)")
                .font(.caption.monospaced())
                .foregroundStyle(.secondary)

            Text(remoteSessionStore.remoteBrowserStatusDetail.isEmpty ? localized("Browse the active remote session on demand. Supported text files open into the editor and save explicitly back to the remote path.") : remoteSessionStore.remoteBrowserStatusDetail)
                .font(Typography.footnote)
                .foregroundStyle(.secondary)

            if showsRemoteBrowserRecoveryActions {
                HStack(spacing: UI.space10) {
                    Button(localized("Retry Load")) {
                        retryRemoteBrowserLoad()
                    }
                    .buttonStyle(.bordered)

                    Button(localized("Detach Broker")) {
                        detachRemoteBroker()
                    }
                    .buttonStyle(.bordered)

                    Button(localized("Reattach…")) {
                        recoverRemoteBrokerAttachment()
                    }
                    .buttonStyle(.borderedProminent)
                }

                Text(localized("Restart the remote session on the Mac first if it is no longer active, then attach again with a fresh code."))
                    .font(Typography.footnote)
                    .foregroundStyle(.secondary)
            } else if showsRemoteBrowserRetryAction {
                Button(localized("Retry Load")) {
                    retryRemoteBrowserLoad()
                }
                .buttonStyle(.bordered)
            }

            if remoteSessionStore.isRemoteBrowserLoading {
                ProgressView()
                    .controlSize(.small)
            }

            if remoteSessionStore.remoteBrowserEntries.isEmpty, !remoteSessionStore.remoteBrowserStatusDetail.isEmpty, !remoteSessionStore.isRemoteBrowserLoading {
                Text(localized("No remote entries loaded yet."))
                    .font(Typography.footnote)
                    .foregroundStyle(.secondary)
            } else {
                LazyVStack(alignment: .leading, spacing: UI.space8) {
                    ForEach(remoteSessionStore.remoteBrowserEntries) { entry in
                        Button {
                            if entry.isDirectory {
                                loadRemoteBrowserPath(entry.path)
                            } else if entry.isSupportedTextFile {
                                openRemoteFile(entry)
                            } else {
                                remotePreparationStatus = String(format: localized("%@ is not a supported text file for remote editing."), entry.name)
                            }
                        } label: {
                            HStack(spacing: UI.space8) {
                                Image(systemName: entry.isDirectory ? "folder" : "doc.text")
                                    .foregroundStyle(.secondary)
                                VStack(alignment: .leading, spacing: 2) {
                                    Text(entry.name)
                                        .foregroundStyle(.primary)
                                    Text(entry.path)
                                        .font(.caption.monospaced())
                                        .foregroundStyle(.secondary)
                                }
                                Spacer()
                                if entry.isDirectory {
                                    Image(systemName: "chevron.right")
                                        .font(.caption.weight(.semibold))
                                        .foregroundStyle(.secondary)
                                } else if !entry.isSupportedTextFile {
                                    Text(localized("Unsupported"))
                                        .font(.caption.weight(.semibold))
                                        .foregroundStyle(.secondary)
                                        .padding(.horizontal, 8)
                                        .padding(.vertical, 4)
                                        .background(
                                            Capsule(style: .continuous)
                                                .fill(Color.secondary.opacity(0.12))
                                        )
                                } else {
                                    Text(localized("Open Remote"))
                                        .font(.caption.weight(.semibold))
                                        .foregroundStyle(.secondary)
                                }
                            }
                            .frame(maxWidth: .infinity, alignment: .leading)
                            .padding(UI.space10)
                            .background(
                                RoundedRectangle(cornerRadius: 12, style: .continuous)
                                    .fill(inputFieldBackground.opacity(0.85))
                            )
                        }
                        .buttonStyle(.plain)
                        .disabled(remoteSessionStore.isRemoteBrowserLoading || (!entry.isDirectory && !entry.isSupportedTextFile))
                        .accessibilityLabel(
                            entry.isDirectory
                                ? String(format: localized("Open remote folder %@"), entry.name)
                                : (entry.isSupportedTextFile ? String(format: localized("Remote file %@"), entry.name) : String(format: localized("Unsupported remote file %@"), entry.name))
                        )
                        .accessibilityHint(
                            entry.isDirectory
                                ? localized("Loads the selected remote folder")
                                : (entry.isSupportedTextFile
                                    ? localized("Opens the selected remote file in the editor for explicit remote save")
                                    : localized("This remote file type is not supported for remote editing"))
                        )
                    }
                }
            }
        }
        .onAppear {
            syncRemoteBrowserPathDraft()
        }
    }

    private var remoteConnectSheet: some View {
        VStack(alignment: .leading, spacing: UI.space16) {
            Text(localized("Remote Connect"))
                .font(.title3.weight(.semibold))

            Text(localized("Connect stores and selects a remote target. On macOS, the Mac is the SSH owner: selecting an SSH key enables the Mac to perform the explicit SSH login only when you start a session. The target must be a real SSH server. Once connected, the Mac can publish an attach code so iPhone and iPad can browse, open, edit, and explicitly save supported text files through that brokered session."))
                .font(Typography.footnote)
                .foregroundStyle(.secondary)

            VStack(alignment: .leading, spacing: UI.space12) {
                TextField(localized("Nickname"), text: $remoteConnectNickname)
                    .textFieldStyle(.roundedBorder)
                TextField(localized("Host"), text: $remoteHost)
                    .textFieldStyle(.roundedBorder)
#if os(iOS) || os(visionOS)
                    .textInputAutocapitalization(.never)
                    .autocorrectionDisabled()
#endif
                TextField(localized("User"), text: $remoteUsername)
                    .textFieldStyle(.roundedBorder)
#if os(iOS) || os(visionOS)
                    .textInputAutocapitalization(.never)
                    .autocorrectionDisabled()
#endif
                TextField(localized("Port"), text: $remotePortDraft)
                    .textFieldStyle(.roundedBorder)
#if os(iOS) || os(visionOS)
                    .keyboardType(.numberPad)
#endif
                    .onSubmit {
                        applyRemotePortDraft()
                    }

                Text(localized("Port range: 1-65535. Port 22 is the standard SSH port."))
                    .font(Typography.footnote)
                    .foregroundStyle(.secondary)

#if os(macOS)
                VStack(alignment: .leading, spacing: UI.space8) {
                    HStack(spacing: UI.space12) {
                        Button(remoteSSHKeyBookmarkData == nil ? localized("Choose SSH Key…") : localized("Change SSH Key…")) {
                            chooseRemoteSSHKey()
                        }
                        .buttonStyle(.bordered)

                        if remoteSSHKeyBookmarkData != nil {
                            Button(localized("Clear Key")) {
                                clearRemoteSSHKeySelection()
                            }
                            .buttonStyle(.bordered)
                        }
                    }

                    Text(remoteSSHKeyDisplayName.isEmpty ? localized("No SSH key selected. Without a key, Start Session falls back to a TCP connection test from the Mac to the target host.") : "\(localized("Selected key:")) \(remoteSSHKeyDisplayName)")
                        .font(Typography.footnote)
                        .foregroundStyle(.secondary)
                }
#else
                Text(localized("SSH-key login is currently available on macOS only. iPhone and iPad attach to the active Mac broker instead of handling SSH keys or direct SSH connections."))
                    .font(Typography.footnote)
                    .foregroundStyle(.secondary)
#endif
            }

            HStack(spacing: UI.space12) {
                Spacer()

                Button(localized("Cancel")) {
                    showRemoteConnectSheet = false
                }
                .buttonStyle(.bordered)

                Button(localized("Connect Locally")) {
                    connectRemotePreview()
                }
                .buttonStyle(.borderedProminent)
                .disabled(!canSubmitRemoteConnectDraft)
            }
        }
        .padding(UI.space20)
        .frame(minWidth: 320, idealWidth: 420)
        .onAppear {
            syncRemotePortDraftFromStoredValue()
#if os(macOS)
            syncRemoteSSHKeyDraftFromActiveTarget()
#endif
        }
    }

    private var remoteAttachSheet: some View {
        VStack(alignment: .leading, spacing: UI.space16) {
            Text(localized("Attach to Broker"))
                .font(.title3.weight(.semibold))

            Text(localized("Paste the attach code from the active macOS broker session. This device does not use its own SSH key. After attaching, it browses, opens, edits, and explicitly saves supported text files through the Mac-hosted broker."))
                .font(Typography.footnote)
                .foregroundStyle(.secondary)

            TextField(localized("Attach Code"), text: $remoteAttachCodeDraft, axis: .vertical)
                .textFieldStyle(.roundedBorder)
#if os(iOS) || os(visionOS)
                .textInputAutocapitalization(.never)
                .autocorrectionDisabled()
#endif
                .lineLimit(4...8)

            HStack(spacing: UI.space12) {
                Spacer()

                Button(localized("Cancel")) {
                    showRemoteAttachSheet = false
                }
                .buttonStyle(.bordered)

                Button(localized("Attach")) {
                    attachToRemoteBroker()
                }
                .buttonStyle(.borderedProminent)
                .disabled(!remoteSessionsEnabled || remoteAttachCodeDraft.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty)
            }
        }
        .padding(UI.space20)
        .frame(minWidth: 320, idealWidth: 420)
    }

    // MARK: - Remote Settings UI

    private var remoteSection: some View {
        VStack(spacing: UI.space20) {
#if os(iOS) || os(visionOS)
            settingsCardSection(
                title: "Remote Sessions",
                icon: "rectangle.connected.to.line.below"
            ) {
                iOSToggleRow("Enable Preview", isOn: $remoteSessionsEnabled)

                Text("Remote support is opt-in. When disabled, Neon Vision Editor performs no remote handshake, no background polling, and no startup initialization for remote workflows.")
                    .font(Typography.footnote)
                    .foregroundStyle(.secondary)

                remoteSessionActionButtons

                Text(remoteStatusSummary)
                    .font(Typography.footnote)
                    .foregroundStyle(.secondary)

                remoteHelpSection

                if canShowRemoteBrowser {
                    VStack(alignment: .leading, spacing: UI.space12) {
                        Label("Remote Browser", systemImage: "folder")
                            .font(.headline)
                        remoteBrowserSection
                    }
                    .padding(UI.space12)
                    .background(settingsCardBackground(cornerRadius: 14))
                }

                if remoteSessionStore.brokerSessionDescriptor != nil {
                    remoteBrokerDescriptorCard
                }

                if !remoteSessionStore.savedTargets.isEmpty {
                    remoteSavedTargetsList
                }

                if !remotePreparationStatus.isEmpty {
                    Text(remotePreparationStatus)
                        .font(Typography.footnote)
                        .foregroundStyle(.secondary)
                }
            }

#else
            GroupBox("Remote Sessions") {
                VStack(alignment: .leading, spacing: UI.space12) {
                    Toggle("Enable Remote Preview", isOn: $remoteSessionsEnabled)

                    Text("Remote support is opt-in. When disabled, Neon Vision Editor performs no remote handshake, no background polling, and no startup initialization for remote workflows.")
                        .font(Typography.footnote)
                        .foregroundStyle(.secondary)

                    remoteSessionActionButtons

                Text(remoteStatusSummary)
                    .font(Typography.footnote)
                    .foregroundStyle(.secondary)

                    remoteHelpSection

                    if canShowRemoteBrowser {
                        GroupBox("Remote Browser") {
                            remoteBrowserSection
                                .padding(UI.groupPadding)
                        }
                    }

                    if remoteSessionStore.brokerSessionDescriptor != nil {
                        remoteBrokerDescriptorCard
                    }

                    if !remoteSessionStore.savedTargets.isEmpty {
                        remoteSavedTargetsList
                    }

                    if !remotePreparationStatus.isEmpty {
                        Text(remotePreparationStatus)
                            .font(Typography.footnote)
                            .foregroundStyle(.secondary)
                    }
                }
                .padding(UI.groupPadding)
            }
#endif
        }
        .onChange(of: remoteSessionsEnabled) { _, isEnabled in
            if !isEnabled {
                remoteSessionStore.disconnectPreview()
                remotePreparationStatus = ""
            }
        }
        .onChange(of: remotePort) { _, newValue in
            remotePortDraft = String(newValue)
        }
        .onChange(of: remoteSessionStore.remoteBrowserPath) { _, newValue in
            remoteBrowserPathDraft = newValue
        }
    }

    // MARK: - AI and Support UI

    private var aiSection: some View {
        VStack(spacing: UI.space20) {
#if os(macOS)
            VStack(alignment: .leading, spacing: UI.space8) {
                Text("Section")
                    .font(Typography.footnote)
                    .foregroundStyle(.secondary)
                Picker("Section", selection: $aiSectionTab) {
                    Text("AI Provider API Keys").tag("providers")
                    Text("Custom Provider").tag("customProvider")
                }
                .pickerStyle(.segmented)
            }
            .frame(maxWidth: .infinity, alignment: .leading)
#endif
#if os(iOS) || os(visionOS)
            settingsCardSection(
                title: "AI Model",
                icon: "brain.head.profile"
            ) {
                Picker("Model", selection: selectedAIModelBinding) {
                    Text("Apple Intelligence").tag(AIModel.appleIntelligence)
                    Text("Grok").tag(AIModel.grok)
                    Text("OpenAI").tag(AIModel.openAI)
                    Text("Gemini").tag(AIModel.gemini)
                    Text("Anthropic").tag(AIModel.anthropic)
                    Text("OpenCode Go").tag(AIModel.openCodeGo)
                    Text("Cheaper Inference").tag(AIModel.cheaperInference)
                    Text("API Route").tag(AIModel.apiRoute)
                    Text("Custom (OpenAI-compatible)").tag(AIModel.customProvider)
                }
                .neonSettingsDropdown(maxWidth: .infinity)
                .accessibilityLabel("Model")

                Text("The selected AI model is used for AI-assisted code completion.")
                    .font(Typography.footnote)
                    .foregroundStyle(.secondary)

                HStack {
                    Button("Data Disclosure") { showDataDisclosureDialog = true }
                    Button("Jev Context Ranking…") { showJevContextRankingDialog = true }
                }
                .buttonStyle(.bordered)
            }
            .frame(maxWidth: .infinity, alignment: .leading)

            settingsCardSection(
                title: "AI Provider API Keys",
                icon: "key.fill",
                emphasis: .secondary,
                tip: "Keys are stored in the system Keychain."
            ) {
                VStack(alignment: .center, spacing: UI.space12) {
                    aiKeyRow(title: "Grok", placeholder: "sk-…", value: $grokAPIToken, provider: .grok)
                    aiKeyRow(title: "OpenAI", placeholder: "sk-…", value: $openAIAPIToken, provider: .openAI)
                    aiKeyRow(title: "Gemini", placeholder: "AIza…", value: $geminiAPIToken, provider: .gemini)
                    aiKeyRow(title: "Anthropic", placeholder: "sk-ant-…", value: $anthropicAPIToken, provider: .anthropic)
                    aiKeyRow(title: "OpenCode Go", placeholder: "sk-…", value: $openCodeGoAPIToken, provider: .openCodeGo)
                    aiTextRow(title: "OpenCode Model", placeholder: OpenCodeGoConfig.defaultModel, value: $openCodeGoModelID)
                    aiKeyRow(title: "Cheaper Inference", placeholder: "ci_live_…", value: $cheaperInferenceAPIToken, provider: .cheaperInference)
                    aiTextRow(title: "Cheaper Inference Model", placeholder: CheaperInferenceConfig.defaultModel, value: $cheaperInferenceModelID)
                    aiKeyRow(title: "API Route", placeholder: "API key", value: $apiRouteAPIToken, provider: .apiRoute)
                    aiTextRow(title: "API Route Model", placeholder: APIRouteConfig.defaultModel, value: $apiRouteModelID)
                }
                .frame(maxWidth: .infinity, alignment: .center)
            }
            .frame(maxWidth: .infinity, alignment: .leading)

            settingsCardSection(
                title: "Custom Provider",
                icon: "network",
                emphasis: .secondary,
                tip: "Any OpenAI-compatible endpoint (v1 chat completions). The key is optional and stored in the system Keychain."
            ) {
                VStack(alignment: .center, spacing: UI.space12) {
                    aiTextRow(title: "Base URL", placeholder: "https://host/v1", value: $customProviderBaseURL)
                    aiTextRow(title: "Model", placeholder: "model-id", value: $customProviderModel)
                    aiKeyRow(title: "API Key", placeholder: "optional", value: $customProviderAPIToken, provider: .customProvider)
                    customProviderTimeoutControls
                }
                .frame(maxWidth: .infinity, alignment: .center)
            }
            .frame(maxWidth: .infinity, alignment: .leading)
#else
            if aiSectionTab == "providers" {
                GroupBox("AI Model") {
                    VStack(alignment: .leading, spacing: UI.space12) {
                        Picker("Model", selection: selectedAIModelBinding) {
                            Text("Apple Intelligence").tag(AIModel.appleIntelligence)
                            Text("Grok").tag(AIModel.grok)
                            Text("OpenAI").tag(AIModel.openAI)
                            Text("Gemini").tag(AIModel.gemini)
                            Text("Anthropic").tag(AIModel.anthropic)
                            Text("OpenCode Go").tag(AIModel.openCodeGo)
                            Text("Cheaper Inference").tag(AIModel.cheaperInference)
                            Text("API Route").tag(AIModel.apiRoute)
                            Text("Custom (OpenAI-compatible)").tag(AIModel.customProvider)
                        }
                        .neonSettingsDropdown(maxWidth: 260)
                        .accessibilityLabel("Model")

                        Text("The selected AI model is used for AI-assisted code completion.")
                            .font(Typography.footnote)
                            .foregroundStyle(.secondary)

                        if #available(macOS 27.0, *) {
                            Toggle("Allow Private Cloud Compute for Agent Mode", isOn: $editorAgentAllowPrivateCloudCompute)
                                .disabled(selectedAIModelBinding.wrappedValue != .appleIntelligence)
                                .accessibilityHint("Allows complex Edit and Verify requests to use Apple's Private Cloud Compute when available.")
                            Text("Agent Mode remains on-device by default. When enabled, complex Edit and Verify requests may send the captured project context to Apple Private Cloud Compute when available; otherwise they fall back to the on-device model.")
                                .font(Typography.footnote)
                                .foregroundStyle(.secondary)
                        }

                        HStack {
                            Button("Data Disclosure") { showDataDisclosureDialog = true }
                            Button("Jev Context Ranking…") { showJevContextRankingDialog = true }
                        }
                        .buttonStyle(.bordered)
                    }
                    .padding(UI.groupPadding)
                }
                .frame(maxWidth: .infinity, alignment: .leading)

                GroupBox("AI Provider API Keys") {
                    VStack(alignment: .center, spacing: UI.space12) {
                        aiKeyRow(title: "Grok", placeholder: "sk-…", value: $grokAPIToken, provider: .grok)
                        aiKeyRow(title: "OpenAI", placeholder: "sk-…", value: $openAIAPIToken, provider: .openAI)
                        aiKeyRow(title: "Gemini", placeholder: "AIza…", value: $geminiAPIToken, provider: .gemini)
                        aiKeyRow(title: "Anthropic", placeholder: "sk-ant-…", value: $anthropicAPIToken, provider: .anthropic)
                        aiKeyRow(title: "OpenCode Go", placeholder: "sk-…", value: $openCodeGoAPIToken, provider: .openCodeGo)
                        aiTextRow(title: "OpenCode Model", placeholder: OpenCodeGoConfig.defaultModel, value: $openCodeGoModelID)
                        aiKeyRow(title: "Cheaper Inference", placeholder: "ci_live_…", value: $cheaperInferenceAPIToken, provider: .cheaperInference)
                        aiTextRow(title: "Cheaper Inference Model", placeholder: CheaperInferenceConfig.defaultModel, value: $cheaperInferenceModelID)
                        aiKeyRow(title: "API Route", placeholder: "API key", value: $apiRouteAPIToken, provider: .apiRoute)
                        aiTextRow(title: "API Route Model", placeholder: APIRouteConfig.defaultModel, value: $apiRouteModelID)
                    }
                    .frame(maxWidth: .infinity, alignment: .center)
                    .padding(UI.groupPadding)
                }
                .frame(maxWidth: .infinity, alignment: .leading)

            } else {
                GroupBox("Custom Provider") {
                    VStack(alignment: .center, spacing: UI.space12) {
                        Text("Any OpenAI-compatible endpoint (v1 chat completions). The key is optional and stored in the system Keychain.")
                            .font(Typography.footnote)
                            .foregroundStyle(.secondary)
                            .frame(maxWidth: .infinity, alignment: .leading)
                        aiTextRow(title: "Base URL", placeholder: "https://host/v1", value: $customProviderBaseURL)
                        aiTextRow(title: "Model", placeholder: "model-id", value: $customProviderModel)
                        aiKeyRow(title: "API Key", placeholder: "optional", value: $customProviderAPIToken, provider: .customProvider)
                        customProviderTimeoutControls
                    }
                    .frame(maxWidth: .infinity, alignment: .center)
                    .padding(UI.groupPadding)
                }
                .frame(maxWidth: .infinity, alignment: .leading)
            }
#endif

        }
    }

    private var jevContextRankingDialog: some View {
        NavigationStack {
            ScrollView {
                VStack(alignment: .leading, spacing: UI.space12) {
                    Text("Jev Context Ranking (Experimental)")
                        .font(Typography.sectionTitle)
                    Toggle("Rank optional AI chat context with Jev", isOn: $jevContextRankingEnabled)
                        .accessibilityHint("Requires a TypeSafe key and confirmation before sending context. Only used for external AI chat providers.")
                    Text("Sends your prompt and bounded Current File and Project Structure excerpts to TypeSafe before external AI chat. Selection is preserved and is not sent to Jev. Uncertain results retain the original context. Follow-up messages and Apple Intelligence skip ranking. Jev adds a separate API charge; savings depend on your requests.")
                        .font(Typography.footnote)
                    aiKeyRow(title: "TypeSafe", placeholder: "API key", value: $typeSafeAPIToken, provider: .typeSafe)
                        .accessibilityLabel("TypeSafe API key")
                    HStack {
                        Spacer()
                        Button("Done") { showJevContextRankingDialog = false }
                            .keyboardShortcut(.cancelAction)
                            .buttonStyle(.bordered)
                            .tint(.primary)
                    }
                }
                .padding(UI.space20)
            }
            .navigationTitle("Jev Context Ranking")
#if os(iOS) || os(visionOS)
            .navigationBarTitleDisplayMode(.inline)
#endif
        }
#if os(macOS)
        .frame(minWidth: 560, idealHeight: 320)
#endif
    }

    private var customProviderTimeoutControls: some View {
        CustomProviderConnectionControls(
            timeout: $customProviderTimeoutSeconds,
            connectionStatus: customProviderConnectionStatus,
            isTestingConnection: isTestingCustomProviderConnection,
            testConnection: testCustomProviderConnection
        )
    }

    private func testCustomProviderConnection() {
        let baseURL = customProviderBaseURL.trimmingCharacters(in: .whitespacesAndNewlines)
        let model = customProviderModel.trimmingCharacters(in: .whitespacesAndNewlines)
        guard isSecureOpenAICompatibleBaseURL(baseURL), !model.isEmpty else {
            customProviderConnectionStatus = "Enter a valid base URL and model first."
            return
        }

        let apiKey = customProviderAPIToken
        let timeout = customProviderTimeoutSeconds
        isTestingCustomProviderConnection = true
        customProviderConnectionStatus = ""
        Task {
            do {
                let roundTripMS = try await OpenAICompatibleAIClient.healthCheck(
                    baseURL: baseURL,
                    apiKey: apiKey,
                    timeoutInterval: timeout
                )
                await MainActor.run {
                    customProviderConnectionStatus = "Connected in \(Int(roundTripMS.rounded())) ms."
                    isTestingCustomProviderConnection = false
                }
            } catch {
                await MainActor.run {
                    customProviderConnectionStatus = "Connection failed: \(error.localizedDescription)"
                    isTestingCustomProviderConnection = false
                }
            }
        }
    }

    private var supportSection: some View {
#if os(iOS) || os(visionOS)
        settingsCardSection(
            title: "Support Development",
            icon: "heart.circle.fill",
            emphasis: .secondary,
            tip: "Support is optional. All editor features remain available without a purchase."
        ) {
            supportSectionContent
        }
        .frame(maxWidth: .infinity, alignment: .leading)
#else
        VStack(spacing: UI.space16) {
            GroupBox(localized("Support Development")) {
                supportSectionContent
                    .padding(UI.groupPadding)
            }
        }
        .frame(maxWidth: .infinity, alignment: .leading)
#endif
    }

    private var supportSectionContent: some View {
        VStack(alignment: .leading, spacing: UI.space12) {
            aboutSupportCard
            Text(localized("In-App Purchase is optional and only used to support the app."))
                .foregroundStyle(.secondary)
            Text(localized("Consumable support purchase. Can be purchased multiple times. No subscription and no auto-renewal."))
                .font(Typography.footnote)
                .foregroundStyle(.secondary)
            if shouldShowSupportPurchaseControls {
                VStack(alignment: .leading, spacing: UI.space8) {
                Text(localized("App Store Price"))
                    .font(.caption.weight(.semibold))
                    .foregroundStyle(.secondary)
                HStack(alignment: .firstTextBaseline, spacing: UI.space8) {
                    Text(supportPriceStateLabel)
                        .font(Typography.footnote)
                        .foregroundStyle(.secondary)
                    Spacer()
                    Text(supportPriceDisplayLabel)
                        .font(Typography.sectionTitle)
                        .monospacedDigit()
                        .accessibilityLabel(localized("App Store Price"))
                        .accessibilityValue(supportPriceDisplayLabel)
                }
                if supportPurchaseManager.shouldShowPriceRetry {
                    Text(localized("Tap Retry App Store to load the App Store price."))
                        .font(Typography.footnote)
                        .foregroundStyle(.secondary)
                }
                if let lastRefresh = supportPurchaseManager.lastSuccessfulPriceRefreshAt {
                    Text(
                        localized(
                            "Last updated: %@",
                            lastRefresh.formatted(date: .abbreviated, time: .shortened)
                        )
                    )
                    .font(Typography.footnote)
                    .foregroundStyle(.secondary)
                    .accessibilityLabel(localized("Last updated"))
                    .accessibilityValue(lastRefresh.formatted(date: .abbreviated, time: .shortened))
                }
                }
                .padding(UI.space12)
                .background(
                    RoundedRectangle(cornerRadius: UI.cardCorner, style: .continuous)
                        .fill(Color.primary.opacity(0.04))
                )
                .overlay(
                    RoundedRectangle(cornerRadius: UI.cardCorner, style: .continuous)
                        .stroke(Color.primary.opacity(UI.cardStrokeOpacity), lineWidth: 1)
                )

                supportActionGrid
                moreWaysToSupport

                if supportPurchaseManager.shouldShowStoreUnavailableMessage {
                    Text(localized("Direct notarized builds are unaffected: all editor features stay fully available without any purchase."))
                        .font(Typography.footnote)
                        .foregroundStyle(.secondary)
                }
            } else {
                Text(localized("Direct notarized builds are unaffected: all editor features stay fully available without any purchase."))
                    .font(Typography.footnote)
                    .foregroundStyle(.secondary)
                moreWaysToSupport
            }

            supportLinksGrid
        }
    }

    private var aboutSupportCard: some View {
        HStack(alignment: .top, spacing: UI.space12) {
            Image("NeonVision Editor")
                .resizable()
                .scaledToFit()
                .frame(width: 56, height: 56)
                .clipShape(RoundedRectangle(cornerRadius: UI.cardCorner, style: .continuous))
                .accessibilityLabel(localized("Neon Vision Editor app icon"))

            VStack(alignment: .leading, spacing: UI.space6) {
                Text(localized("About Neon Vision Editor"))
                    .font(Typography.sectionHeadline)
                Text(localized("Version %@ · Build %@", appVersion, appBuild))
                    .font(Typography.footnote)
                    .foregroundStyle(.secondary)
                Text(localized("Copyright © 2026 h3p"))
                    .font(Typography.footnote)
                    .foregroundStyle(.secondary)
            }

            Spacer(minLength: 0)
        }
        .padding(UI.space12)
        .frame(maxWidth: .infinity, alignment: .leading)
        .background(
            RoundedRectangle(cornerRadius: UI.cardCorner, style: .continuous)
                .fill(Color.primary.opacity(0.04))
        )
        .overlay(
            RoundedRectangle(cornerRadius: UI.cardCorner, style: .continuous)
                .stroke(Color.primary.opacity(UI.cardStrokeOpacity), lineWidth: 1)
        )
    }

    private var supportActionGrid: some View {
        SettingsFlowLayout(spacing: UI.space10, rowSpacing: UI.space8) {
            Button(supportPurchaseManager.isPurchasing ? localized("Purchasing…") : supportPurchaseManager.supportPurchaseButtonTitle) {
                guard supportPurchaseManager.canUseInAppPurchases else {
                    Task { await supportPurchaseManager.purchaseSupport { product in try await purchase(product) } }
                    return
                }
                guard supportPurchaseManager.supportProduct != nil else {
                    Task { await supportPurchaseManager.refreshPrice() }
                    supportPurchaseManager.statusMessage = localized("Loading App Store product. Please try again in a moment.")
                    return
                }
                showSupportPurchaseDialog = true
            }
            .buttonStyle(.borderedProminent)
            .accessibilityLabel(localized("Send Support Tip"))
            .accessibilityValue(supportPurchaseManager.availableSupportPriceLabel ?? localized("Unavailable"))
            .disabled(
                supportPurchaseManager.isPurchasing
                    || !supportPurchaseManager.hasCheckedStoreAvailability
                    || supportPurchaseManager.isLoadingProducts
            )

            if supportPurchaseManager.shouldShowPriceRetry {
                Button {
                    Task { await supportPurchaseManager.refreshPrice() }
                } label: {
                    Label(localized("Retry App Store"), systemImage: "arrow.clockwise")
                        .lineLimit(1)
                        .minimumScaleFactor(0.5)
                }
                .buttonStyle(.bordered)
            }

        }
        .frame(maxWidth: .infinity, alignment: .leading)
    }

    private var moreWaysToSupport: some View {
        VStack(alignment: .leading, spacing: UI.space8) {
            Text(localized("More ways to support"))
                .font(.caption.weight(.semibold))
                .foregroundStyle(.secondary)
            if let externalURL = SupportPurchaseManager.externalSupportURL {
                patreonSupportButton(for: externalURL)
            }
        }
    }

    @ViewBuilder
    private var patreonSupportButton: some View {
        if let externalURL = SupportPurchaseManager.externalSupportURL {
            patreonSupportButton(for: externalURL)
        }
    }

    private func patreonSupportButton(for externalURL: URL) -> some View {
        Button {
            openURL(externalURL)
        } label: {
            Label(localized("Support via Patreon"), systemImage: "safari")
        }
        .buttonStyle(.bordered)
    }

    private var supportLinksGrid: some View {
        SettingsFlowLayout(spacing: UI.space16, rowSpacing: UI.space8) {
            if let githubProjectURL {
                Link(destination: githubProjectURL) {
                    Label(localized("GitHub"), systemImage: "chevron.left.forwardslash.chevron.right")
                        .font(.footnote.weight(.semibold))
                }

                Link(destination: githubProjectURL) {
                    Label(localized("Star on GitHub"), systemImage: "star.fill")
                        .font(.footnote.weight(.semibold))
                }
                .buttonStyle(.borderedProminent)
                .accessibilityHint(localized("Opens the repository on GitHub, where you can choose Star."))
            }

            if let githubFeatureRequestURL {
                Link(destination: githubFeatureRequestURL) {
                    Label(localized("Feature Request"), systemImage: "lightbulb")
                        .font(.footnote.weight(.semibold))
                }
            }

            if let privacyPolicyURL {
                Link(destination: privacyPolicyURL) {
                    Label(localized("Privacy Policy"), systemImage: "hand.raised")
                        .font(.footnote.weight(.semibold))
                }
            }

            if let termsOfUseURL {
                Link(destination: termsOfUseURL) {
                    Label(localized("Terms of Use"), systemImage: "doc.text")
                        .font(.footnote.weight(.semibold))
                }
            }
        }
        .frame(maxWidth: .infinity, alignment: .leading)
    }

#if os(macOS)
    // MARK: - Command Line Helper

    @ViewBuilder
    private var commandLineHelperSection: some View {
        if !ReleaseRuntimePolicy.isMacAppStoreDistribution {
            GroupBox(localized("Command Line Helper")) {
                VStack(alignment: .leading, spacing: UI.space12) {
                    Text(localized("The bundled nve helper opens files and folders from Terminal through macOS Launch Services. It is optional and user-installed: Neon Vision Editor never creates shell links automatically."))
                        .font(Typography.footnote)
                        .foregroundStyle(.secondary)
                        .fixedSize(horizontal: false, vertical: true)

                    Text(commandLineHelperInstallCommand)
                        .font(.system(.caption, design: .monospaced))
                        .textSelection(.enabled)
                        .padding(UI.space10)
                        .frame(maxWidth: .infinity, alignment: .leading)
                        .background(
                            RoundedRectangle(cornerRadius: UI.cardCorner, style: .continuous)
                                .fill(Color.primary.opacity(0.04))
                        )
                        .accessibilityLabel(localized("Command line helper install command"))
                        .accessibilityValue(commandLineHelperInstallCommand)

                    HStack(spacing: UI.space12) {
                        Button {
                            copyCommandLineHelperInstallCommand()
                        } label: {
                            Label(localized("Copy Install Command"), systemImage: "doc.on.doc")
                        }
                        .buttonStyle(.bordered)

                        if !commandLineHelperCopyStatus.isEmpty {
                            Text(commandLineHelperCopyStatus)
                                .font(Typography.footnote)
                                .foregroundStyle(.secondary)
                        }
                    }

                    Text(localized("After linking, add $HOME/bin to PATH if your shell does not already include it, then use nve README.md or nve --new-window path/to/file. The helper does not run background services, collect telemetry, or request Full Disk Access, Accessibility, or administrator privileges."))
                        .font(Typography.footnote)
                        .foregroundStyle(.secondary)
                        .fixedSize(horizontal: false, vertical: true)
                }
                .padding(UI.groupPadding)
            }
            .frame(maxWidth: .infinity, alignment: .leading)
        }
    }

    private var commandLineHelperInstallCommand: String {
        let helperPath = Bundle.main.url(forResource: "nve", withExtension: nil)?.path
            ?? "\(Bundle.main.bundlePath)/Contents/Resources/nve"
        return """
        mkdir -p "$HOME/bin"
        ln -sf \(shellQuoted(helperPath)) "$HOME/bin/nve"
        """
    }

    private func copyCommandLineHelperInstallCommand() {
        NSPasteboard.general.clearContents()
        NSPasteboard.general.setString(commandLineHelperInstallCommand, forType: .string)
        commandLineHelperCopyStatus = localized("Copied.")
    }

    private func shellQuoted(_ value: String) -> String {
        "'\(value.replacingOccurrences(of: "'", with: "'\\''"))'"
    }
#endif

    // MARK: - Diagnostics and Updates

    private var diagnosticsSection: some View {
        let events = EditorPerformanceMonitor.shared.recentFileOpenEvents(limit: 8).reversed()
        return VStack(spacing: UI.space16) {
#if os(iOS) || os(visionOS)
            settingsCardSection(
                title: "Diagnostics",
                icon: "stethoscope",
                emphasis: .secondary,
                tip: "Safe local diagnostics for update and file-open troubleshooting."
            ) {
                diagnosticsSectionContent(events: Array(events))
            }
#else
            GroupBox("Diagnostics") {
                diagnosticsSectionContent(events: Array(events))
                    .padding(UI.groupPadding)
            }
#endif
        }
        .frame(maxWidth: .infinity, alignment: .leading)
    }

    private func diagnosticsSectionContent(events: [EditorPerformanceMonitor.FileOpenEvent]) -> some View {
        let reliability = RuntimeReliabilityMonitor.shared.diagnosticSnapshot()
        let minimapLatency = EditorPerformanceMonitor.shared.lastMinimapViewportLatencyMilliseconds
        return VStack(alignment: .leading, spacing: UI.space10) {
            Text("App")
                .font(.subheadline.weight(.semibold))
            Text(localized("Version: %@ (%@)", reliability.appVersion, reliability.buildNumber))
                .font(Typography.footnote)
                .foregroundStyle(.secondary)
            Text(localized("Last launch phase: %@", reliability.lastLaunchPhase))
                .font(Typography.footnote)
                .foregroundStyle(.secondary)
            Text(localized("Safe mode: %lld failed launches, next launch requested: %@", Int64(reliability.consecutiveFailedLaunches), reliability.safeModeRequestedForNextLaunch ? "yes" : "no"))
                .font(Typography.footnote)
                .foregroundStyle(.secondary)
            Text(localized("Markdown preview: %@ / %@", markdownPreviewTemplateRaw, markdownPreviewBackgroundStyleRaw))
                .font(Typography.footnote)
                .foregroundStyle(.secondary)
            Text("Minimap viewport: \(minimapLatency.map { "\($0) ms" } ?? "not measured")")
                .font(Typography.footnote)
                .foregroundStyle(.secondary)

            Divider()

            if ReleaseRuntimePolicy.isUpdaterEnabledForCurrentDistribution {
                Text("Updater")
                    .font(.subheadline.weight(.semibold))
                Text(localized("Last check result: %@", appUpdateManager.lastCheckResultSummary))
                    .font(Typography.footnote)
                    .foregroundStyle(.secondary)
                if let checkedAt = appUpdateManager.lastCheckedAt {
                    Text(localized("Last checked: %@", checkedAt.formatted(date: .abbreviated, time: .shortened)))
                        .font(Typography.footnote)
                        .foregroundStyle(.secondary)
                }
                if let pausedUntil = appUpdateManager.pausedUntil, pausedUntil > Date() {
                    Text(localized("Auto-check pause active until %@ (%lld consecutive failures).", pausedUntil.formatted(date: .abbreviated, time: .shortened), appUpdateManager.consecutiveFailureCount))
                        .font(Typography.footnote)
                        .foregroundStyle(.orange)
                }

                Text("Recent updater log")
                    .font(.subheadline.weight(.semibold))
                ScrollView {
                    Text(appUpdateManager.recentLogSnippet)
                        .font(Typography.monoBody)
                        .frame(maxWidth: .infinity, alignment: .leading)
                        .textSelection(.enabled)
                }
                .frame(maxHeight: 140)

                Divider()
            }

            Text("File Open Timing")
                .font(.subheadline.weight(.semibold))
            if events.isEmpty {
                Text("No recent file-open snapshots yet.")
                    .font(Typography.footnote)
                    .foregroundStyle(.secondary)
            } else {
                VStack(alignment: .leading, spacing: 6) {
                    ForEach(events) { event in
                        HStack(spacing: 8) {
                            Text(event.timestamp.formatted(date: .omitted, time: .shortened))
                                .font(.caption.monospacedDigit())
                                .foregroundStyle(.secondary)
                            Text("\(event.elapsedMilliseconds) ms")
                                .font(.caption.monospacedDigit())
                            Text(event.success ? "ok" : "fail")
                                .font(.caption.weight(.semibold))
                                .foregroundStyle(event.success ? .green : .red)
                            if let bytes = event.byteCount {
                                Text("\(bytes) bytes")
                                    .font(.caption.monospacedDigit())
                                    .foregroundStyle(.secondary)
                            }
                        }
                    }
                }
            }

            HStack(spacing: UI.space10) {
                Button("Copy Diagnostics") {
                    copyDiagnosticsToClipboard()
                }
                .buttonStyle(.borderedProminent)
                Button("Clear Diagnostics") {
                    appUpdateManager.resetDiagnostics()
                    EditorPerformanceMonitor.shared.clearRecentFileOpenEvents()
                    diagnosticsCopyStatus = "Cleared"
                }
                if !diagnosticsCopyStatus.isEmpty {
                    Text(diagnosticsCopyStatus)
                        .font(Typography.footnote)
                        .foregroundStyle(.secondary)
                }
            }
        }
    }

    private var diagnosticsExportText: String {
        let events = EditorPerformanceMonitor.shared.recentFileOpenEvents(limit: 12)
        let reliability = RuntimeReliabilityMonitor.shared.diagnosticSnapshot()
        let minimapLatency = EditorPerformanceMonitor.shared.lastMinimapViewportLatencyMilliseconds
        var lines: [String] = []
        lines.append("Neon Vision Editor Diagnostics")
        lines.append("Timestamp: \(Date().formatted(date: .abbreviated, time: .shortened))")
        lines.append("OS: \(ProcessInfo.processInfo.operatingSystemVersionString)")
        lines.append("App.version: \(reliability.appVersion)")
        lines.append("App.build: \(reliability.buildNumber)")
        lines.append("Editor.lineWrap: \(lineWrapEnabled)")
        lines.append("Editor.lineNumbers: \(showLineNumbers)")
        lines.append("Editor.fontSize: \(Int(editorFontSize.rounded()))")
        lines.append("Editor.performancePreset: \(performancePresetRaw)")
        lines.append("Editor.largeFileSyntax: \(largeFileSyntaxHighlightingRaw)")
        lines.append("Editor.largeFileOpenMode: \(largeFileOpenModeRaw)")
        lines.append("Editor.minimapViewportLatencyMs: \(minimapLatency.map { String($0) } ?? "not measured")")
        lines.append("Window.translucency: \(translucentWindow)")
        lines.append("Editor.opaqueSurface: \(opaqueEditorSurfaceMac)")
        lines.append("Reliability.lastLaunchPhase: \(reliability.lastLaunchPhase)")
        lines.append("Reliability.consecutiveFailedLaunches: \(reliability.consecutiveFailedLaunches)")
        lines.append("Reliability.safeModeRequestedForNextLaunch: \(reliability.safeModeRequestedForNextLaunch)")
        lines.append("MarkdownPreview.template: \(markdownPreviewTemplateRaw)")
        lines.append("MarkdownPreview.background: \(markdownPreviewBackgroundStyleRaw)")
        if ReleaseRuntimePolicy.isUpdaterEnabledForCurrentDistribution {
            lines.append("Updater.lastCheckResult: \(AppUpdateManager.sanitizedDiagnosticSummary(appUpdateManager.lastCheckResultSummary))")
            lines.append("Updater.lastCheckedAt: \(appUpdateManager.lastCheckedAt?.formatted(date: .abbreviated, time: .shortened) ?? "never")")
            if let pausedUntil = appUpdateManager.pausedUntil, pausedUntil > Date() {
                lines.append("Updater.pauseUntil: \(pausedUntil.formatted(date: .abbreviated, time: .shortened))")
            }
            lines.append("Updater.consecutiveFailures: \(appUpdateManager.consecutiveFailureCount)")
            lines.append("Updater.logSnippet:")
            lines.append(appUpdateManager.recentLogSnippet)
        }
        lines.append("FileOpenEvents.count: \(events.count)")
        for event in events {
            lines.append(
                "- \(event.timestamp.formatted(date: .omitted, time: .shortened)) | \(event.elapsedMilliseconds) ms | \(event.success ? "ok" : "fail") | bytes=\(event.byteCount.map(String.init) ?? "n/a")"
            )
        }
        return lines.joined(separator: "\n")
    }

    private func copyDiagnosticsToClipboard() {
        let text = diagnosticsExportText
#if os(macOS)
        NSPasteboard.general.clearContents()
        NSPasteboard.general.setString(text, forType: .string)
#elseif canImport(UIKit)
        UIPasteboard.general.string = text
#endif
        diagnosticsCopyStatus = "Copied"
    }

#if os(macOS)
    private var updatesTab: some View {
        settingsContainer(maxWidth: 620, tabID: "updates") {
            settingsSectionHeader(
                icon: "arrow.triangle.2.circlepath.circle",
                title: "Updates",
                subtitle: "Update checks, intervals, and automatic installation behavior."
            )
            GroupBox("GitHub Release Updates") {
                VStack(alignment: .leading, spacing: UI.space12) {
                    Toggle("Automatically check for updates", isOn: $autoCheckForUpdates)

                    HStack(alignment: .center, spacing: UI.space12) {
                        Text("Check Interval")
                            .frame(width: isCompactSettingsLayout ? nil : standardLabelWidth, alignment: .leading)
                        Picker("", selection: $updateCheckIntervalRaw) {
                            ForEach(AppUpdateCheckInterval.allCases) { interval in
                                Text(interval.title).tag(interval.rawValue)
                            }
                        }
                        .neonSettingsDropdown(maxWidth: isCompactSettingsLayout ? .infinity : 220)
                        .accessibilityLabel("Check Interval")
                    }
                    .disabled(!autoCheckForUpdates)

                    HStack(spacing: UI.space8) {
                        Button("Check Now") {
                            Task { await appUpdateManager.checkForUpdates(source: .manual) }
                        }
                        .buttonStyle(.borderedProminent)

                        if let checkedAt = appUpdateManager.lastCheckedAt {
                            Text(localized("Last checked: %@", checkedAt.formatted(date: .abbreviated, time: .shortened)))
                                .font(Typography.footnote)
                                .foregroundStyle(.secondary)
                        }
                    }

                    VStack(alignment: .leading, spacing: UI.space6) {
                        Text(localized("Last check result: %@", appUpdateManager.lastCheckResultSummary))
                            .font(Typography.footnote)
                            .foregroundStyle(.secondary)
                        if let pausedUntil = appUpdateManager.pausedUntil, pausedUntil > Date() {
                            Text(localized("Auto-check pause active until %@ (%lld consecutive failures).", pausedUntil.formatted(date: .abbreviated, time: .shortened), appUpdateManager.consecutiveFailureCount))
                                .font(Typography.footnote)
                                .foregroundStyle(.orange)
                        }
                    }

                    if appUpdateManager.isUserVisibleUpdateInProgress {
                        VStack(alignment: .leading, spacing: UI.space8) {
                            Text("Update Activity")
                                .font(.subheadline.weight(.semibold))
                            ProgressView {
                                Text(appUpdateManager.userVisibleUpdateStatusTitle)
                                    .font(Typography.footnote)
                            }
                            if let detail = appUpdateManager.userVisibleUpdateStatusDetail,
                               !detail.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty {
                                Text(detail)
                                    .font(Typography.footnote)
                                    .foregroundStyle(.secondary)
                                    .textSelection(.enabled)
                            }
                        }
                        .frame(maxWidth: .infinity, alignment: .leading)
                        .padding(UI.space12)
                        .background(
                            RoundedRectangle(cornerRadius: UI.cardCorner, style: .continuous)
                                .fill(Color.secondary.opacity(0.08))
                        )
                        .accessibilityElement(children: .combine)
                        .accessibilityLabel("Update activity")
                        .accessibilityValue(appUpdateManager.userVisibleUpdateStatusTitle)
                    }

                    Text("Uses GitHub release assets only. App Store Connect releases are not used by this updater.")
                        .font(Typography.footnote)
                        .foregroundStyle(.secondary)
                }
                .padding(UI.groupPadding)
            }
            .frame(maxWidth: .infinity, alignment: .leading)
        }
    }

    private var shortcutsTab: some View {
        settingsContainer(maxWidth: 620, tabID: "shortcuts") {
            settingsSectionHeader(
                icon: "command",
                title: "Keyboard Shortcuts",
                subtitle: "Customize key bindings for editor actions."
            )
#if os(macOS)
            GroupBox("Keyboard Shortcuts") {
                shortcutSettingsContent
                    .padding(UI.groupPadding)
            }
#else
            shortcutSettingsContent
                .padding(UI.space12)
                .background(settingsCardBackground(cornerRadius: UI.cardCorner))
#endif
        }
    }
#endif

    // MARK: - Shared Dialogs and Layout Helpers

    private var dataDisclosureDialog: some View {
        NavigationStack {
            ScrollView {
                VStack(alignment: .leading, spacing: UI.space16) {
                    Text("Data Disclosure")
                        .font(.title3.weight(.semibold))

                    Text("The application does not collect analytics data, usage telemetry, advertising identifiers, device fingerprints, or background behavioral metrics. No automatic data transmission to developer-controlled servers occurs.")
                    Text("AI-assisted code completion and AI chat are optional. External AI requests send the prompt and selected context to the configured provider. Editor context is sent after confirmation.")
                    Text("When AI completion is triggered, the application transmits only the minimal contextual text necessary to generate a completion suggestion. This typically includes the code immediately surrounding the cursor position or the active selection.")
                    Text("The application does not automatically transmit full project folders, unrelated files, entire file system contents, contact data, location data, or device-specific identifiers.")
                    Text("Authentication credentials (API keys) are stored securely in the system Keychain and are transmitted only to their respective providers for the purpose of completing the AI request.")
                    Text("Experimental Jev context ranking is disabled by default. When enabled and confirmed for external AI chat, your prompt and bounded Current File and Project Structure excerpts are also sent to TypeSafe. Selection and chat history are excluded from the Jev request. Apple Intelligence and Agent Mode never use Jev. No ranking runs in the background.")
                    Text("Jev communication uses encrypted HTTPS. External AI requests occur only when a user triggers AI completion or sends an AI chat request.")

                    HStack {
                        Spacer()
                        Button("Close") {
                            showDataDisclosureDialog = false
                        }
                        .buttonStyle(.bordered)
                    }
                    .padding(.top, UI.space8)
                }
                .font(Typography.footnote)
                .frame(maxWidth: .infinity, alignment: .leading)
                .padding(UI.space20)
            }
            .navigationTitle("AI Data Disclosure")
            #if os(iOS) || os(visionOS)
            .navigationBarTitleDisplayMode(.inline)
            #endif
        }
    }

    private func settingsSectionHeader(icon: String, title: LocalizedStringKey, subtitle: LocalizedStringKey) -> some View {
#if os(iOS) || os(visionOS)
        Group {
            if isIPadRegularSettingsLayout {
                HStack(alignment: .top, spacing: UI.space12) {
                    Image(systemName: icon)
                        .font(.title3.weight(.semibold))
                        .foregroundStyle(.secondary)
                        .frame(width: 34, height: 34, alignment: .center)
                        .background(
                            RoundedRectangle(cornerRadius: 10, style: .continuous)
                                .fill(Color.secondary.opacity(0.10))
                        )
                        .accessibilityHidden(true)

                    VStack(alignment: .leading, spacing: UI.space6) {
                        Text(title)
                            .font(Typography.sectionTitle)
                            .multilineTextAlignment(.leading)
                        Text(subtitle)
                            .font(Typography.footnote)
                            .foregroundStyle(.secondary)
                            .multilineTextAlignment(.leading)
                    }
                    Spacer(minLength: 0)
                }
                .frame(maxWidth: .infinity, alignment: .leading)
                .padding(.top, UI.space6)
                .padding(.bottom, UI.space6)
            } else {
                HStack(alignment: .top, spacing: UI.space12) {
                    Image(systemName: icon)
                        .font(.title3.weight(.semibold))
                        .foregroundStyle(.secondary)
                        .frame(width: 36, height: 36, alignment: .center)
                        .accessibilityHidden(true)

                    VStack(alignment: .leading, spacing: UI.space6) {
                        Text(title)
                            .font(Typography.sectionTitle)
                            .multilineTextAlignment(.leading)
                        Text(subtitle)
                            .font(Typography.footnote)
                            .foregroundStyle(.secondary)
                            .multilineTextAlignment(.leading)
                    }
                    Spacer(minLength: 0)
                }
                .frame(maxWidth: .infinity, alignment: .leading)
                .padding(.top, UI.mobileHeaderTopPadding)
                .padding(.bottom, UI.space6)
            }
        }
#else
        // The native Settings toolbar already supplies the selected pane icon
        // and title. A second in-content header duplicates accessibility labels
        // and can occupy the titlebar's full-size layout region.
        EmptyView()
#endif
    }

    private func settingsContainer<Content: View>(maxWidth: CGFloat = 560, tabID _: String? = nil, @ViewBuilder _ content: () -> Content) -> some View {
        let effectiveMaxWidth = settingsEffectiveMaxWidth(base: maxWidth)
#if os(macOS)
        let page = VStack(alignment: settingsShouldUseLeadingAlignment ? .leading : .center, spacing: settingsVerticalSpacing) {
            content()
        }
        .frame(maxWidth: effectiveMaxWidth, alignment: settingsShouldUseLeadingAlignment ? .leading : .center)
        .frame(maxWidth: .infinity, alignment: settingsShouldUseLeadingAlignment ? .topLeading : .top)
        .padding(.top, settingsTopPadding)
        .padding(.bottom, settingsBottomPadding)
        .padding(.horizontal, settingsHorizontalPadding)
#else
        let page = VStack(alignment: settingsShouldUseLeadingAlignment ? .leading : .center, spacing: settingsVerticalSpacing) {
            content()
        }
        .frame(maxWidth: effectiveMaxWidth, alignment: settingsShouldUseLeadingAlignment ? .leading : .center)
        .frame(maxWidth: .infinity, alignment: settingsShouldUseLeadingAlignment ? .topLeading : .top)
        .padding(.top, settingsTopPadding)
        .padding(.bottom, settingsBottomPadding)
        .padding(.horizontal, settingsHorizontalPadding)
#endif
#if os(macOS)
        // A macOS Settings scene uses the selected pane's intrinsic content size.
        // Keeping the pane out of a ScrollView lets the system resize the window
        // immediately, matching Apple's standard multi-pane Settings behavior.
        // Only a pane taller than the screen area above the Dock scrolls.
        return MacSettingsPaneHeightLimit { page }
        .background(settingsContainerBackground)
#else
        return ScrollView {
            page
                .animation(.easeOut(duration: 0.22), value: settingsActiveTab)
        }
        .scrollClipDisabled(false)
        .scrollIndicators(settingsActiveTab == "themes" ? .never : .automatic)
        .contentMargins(.top, settingsScrollContentTopMargin, for: .scrollContent)
        .background(settingsContainerBackground)
#endif
    }

    private var settingsScrollContentTopMargin: CGFloat {
#if os(macOS)
        // The native preference toolbar already owns its vertical space. Do not
        // add another top inset inside the pane; that creates the large blank band
        // visible above the Settings header.
        0
#else
        isIPadRegularSettingsLayout ? UI.space6 : 0
#endif
    }

#if os(iOS) || os(visionOS)
    private var settingsCloseButton: some View {
        Button {
            dismiss()
        } label: {
            Image(systemName: "xmark")
                .font(.subheadline.weight(.semibold))
                .frame(width: 30, height: 30)
        }
#if os(visionOS)
        .buttonStyle(.borderedProminent)
#else
        .buttonStyle(.bordered)
        .keyboardShortcut(.cancelAction)
#endif
        .buttonBorderShape(.circle)
        .accessibilityLabel("Close Settings")
    }
#endif

    private var settingsVerticalSpacing: CGFloat {
#if os(iOS) || os(visionOS)
        #if os(visionOS)
        return isIPadRegularSettingsLayout ? UI.space8 : UI.space16
        #else
        isIPadRegularSettingsLayout ? UI.space12 : UI.space20
        #endif
#else
        UI.space20
#endif
    }

    private var settingsTopPadding: CGFloat {
#if os(iOS) || os(visionOS)
        isIPadRegularSettingsLayout ? UI.space6 : UI.topPadding
#else
        UI.topPadding
#endif
    }

    private var settingsBottomPadding: CGFloat {
#if os(iOS) || os(visionOS)
        isIPadRegularSettingsLayout ? UI.space12 : UI.bottomPadding
#else
        UI.bottomPadding
#endif
    }

    private var settingsHorizontalPadding: CGFloat {
#if os(iOS) || os(visionOS)
        if isCompactSettingsLayout { return UI.sidePaddingCompact }
        #if os(visionOS)
        if useTwoColumnSettingsLayout { return UI.space20 }
        #endif
        if useTwoColumnSettingsLayout { return UI.sidePaddingIPadRegular }
        return UI.sidePaddingRegular
#else
        return isCompactSettingsLayout ? UI.sidePaddingCompact : 4
#endif
    }

    @ViewBuilder
    private var settingsContainerBackground: some View {
#if os(macOS)
        if usesTranslucentSettingsSurface {
            MacWindowBackdropView(
                enabled: true,
                modeRaw: effectiveMacTranslucencyModeRaw,
                isDarkMode: effectiveSettingsColorScheme == .dark
            )
            .allowsHitTesting(false)
            .ignoresSafeArea()
        } else {
            Color.clear.background(settingsWindowBackground)
        }
#elseif os(visionOS)
        Color.clear
#else
        Color.clear.background(.ultraThinMaterial)
#endif
    }

#if os(macOS)
    private var usesTranslucentSettingsSurface: Bool {
        supportsTranslucency
            && ContentView.MacEditorSurfacePolicy.nativeTranslucencyEnabled(
                translucent: translucentWindow,
                opaqueEditorCanvas: opaqueEditorSurfaceMac
            )
            && !reduceTransparency
    }

    private var effectiveMacTranslucencyModeRaw: String {
        ContentView.MacEditorSurfacePolicy.effectiveTranslucencyModeRaw(
            translucent: translucentWindow,
            opaqueEditorCanvas: opaqueEditorSurfaceMac,
            selectedModeRaw: macTranslucencyModeRaw
        )
    }

    private var settingsWindowBackground: AnyShapeStyle {
        let themeBackground = currentEditorTheme(colorScheme: effectiveSettingsColorScheme).background
        if usesTranslucentSettingsSurface {
            let nativeSurface = SettingsWindowConfigurator.settingsWindowBackgroundColor(
                translucentEnabled: true,
                translucencyModeRaw: macTranslucencyModeRaw,
                appearanceRaw: appearance,
                effectiveColorScheme: effectiveSettingsColorScheme
            )
            return AnyShapeStyle(Color(nsColor: nativeSurface))
        }
        guard opaqueEditorSurfaceMac else {
            let nativeSurface = SettingsWindowConfigurator.settingsWindowBackgroundColor(
                translucentEnabled: false,
                translucencyModeRaw: macTranslucencyModeRaw,
                appearanceRaw: appearance,
                effectiveColorScheme: effectiveSettingsColorScheme
            )
            return AnyShapeStyle(Color(nsColor: nativeSurface))
        }
        return AnyShapeStyle(themeBackground)
    }
#endif

    private func settingsEffectiveMaxWidth(base: CGFloat) -> CGFloat {
#if os(iOS) || os(visionOS)
        #if os(visionOS)
        if useTwoColumnSettingsLayout { return max(base, 880) }
        #endif
        if useTwoColumnSettingsLayout { return max(base, 1120) }
        return base
#else
        return min(max(base, macSettingsContentMaxWidth), macSettingsThemeContentMaxWidth)
#endif
    }

    private func settingsCardBackground(cornerRadius: CGFloat) -> some View {
        RoundedRectangle(cornerRadius: cornerRadius, style: .continuous)
            .fill(settingsCardFill)
            .overlay(
                RoundedRectangle(cornerRadius: cornerRadius, style: .continuous)
                    .stroke(Color.secondary.opacity(UI.cardStrokeOpacity), lineWidth: 1)
            )
    }

    private var settingsCardFill: some ShapeStyle {
#if os(macOS)
        effectiveSettingsColorScheme == .dark
            ? Color.white.opacity(0.08)
            : Color.black.opacity(0.08)
#elseif os(visionOS)
        effectiveSettingsColorScheme == .dark
            ? Color.white.opacity(0.08)
            : Color.white.opacity(0.16)
#else
        .regularMaterial
#endif
    }

    private var effectiveSettingsColorScheme: ColorScheme {
        preferredColorSchemeOverride ?? systemColorScheme
    }

    // MARK: - Theme and Form Helpers

    private func colorRow(
        title: String,
        color: Binding<Color>,
        effectiveColor: Color? = nil,
        labelWidth: CGFloat? = nil,
        onReset: (() -> Void)? = nil
    ) -> some View {
        let resolvedLabelWidth = labelWidth ?? (isCompactSettingsLayout ? 0 : standardLabelWidth)
        return HStack {
            Text(title)
                .frame(
                    width: isCompactSettingsLayout && labelWidth == nil ? nil : resolvedLabelWidth,
                    alignment: .leading
                )
            if let effectiveColor {
                Circle()
                    .fill(effectiveColor)
                    .frame(width: 8, height: 8)
                    .overlay(Circle().stroke(Color.primary.opacity(0.15), lineWidth: 0.5))
            }
            ColorPicker("", selection: color, supportsOpacity: true)
                .labelsHidden()
            if let onReset {
                Button {
                    onReset()
                } label: {
                    Image(systemName: "arrow.counterclockwise")
                        .font(.caption)
                        .foregroundStyle(.secondary)
                }
                .buttonStyle(.plain)
                .help("Reset to default")
                .accessibilityLabel("Reset \(title) to default")
            }
            Spacer()
        }
    }

    private func defaultHex(for colorKey: String, themeName: String) -> String {
        let palette = themePaletteColors(for: themeName)
        let color: Color
        switch colorKey {
        case "text": color = palette.text
        case "background": color = palette.background
        case "cursor": color = palette.cursor
        case "selection": color = palette.selection
        case "keyword": color = palette.keyword
        case "string": color = palette.string
        case "number": color = palette.number
        case "comment": color = palette.comment
        case "type": color = palette.type
        case "builtin": color = palette.builtin
        default: return "#000000"
        }
        return colorToHex(color)
    }

    private func aiKeyRow(title: String, placeholder: String, value: Binding<String>, provider: APITokenKey) -> some View {
        Group {
            if isCompactSettingsLayout {
                VStack(alignment: .leading, spacing: UI.space8) {
                    Text(title)
                    SecureField(placeholder, text: value)
                        .textFieldStyle(.plain)
                        .padding(.vertical, UI.space6)
                        .padding(.horizontal, UI.space8)
                        .background(inputFieldBackground)
                        .overlay(
                            RoundedRectangle(cornerRadius: UI.fieldCorner)
                                .stroke(Color.secondary.opacity(0.35), lineWidth: 1)
                        )
                        .cornerRadius(UI.fieldCorner)
                        .onChange(of: value.wrappedValue) { _, new in
                            SecureTokenStore.setToken(new, for: provider)
                        }
                }
            } else {
                HStack(spacing: UI.space12) {
                    Text(title)
                        .frame(width: standardLabelWidth, alignment: .leading)
                    SecureField(placeholder, text: value)
                        .textFieldStyle(.plain)
                        .padding(.vertical, UI.space6)
                        .padding(.horizontal, UI.space8)
                        .background(inputFieldBackground)
                        .overlay(
                            RoundedRectangle(cornerRadius: UI.fieldCorner)
                                .stroke(Color.secondary.opacity(0.35), lineWidth: 1)
                        )
                        .cornerRadius(UI.fieldCorner)
                        .frame(maxWidth: 360)
                        .onChange(of: value.wrappedValue) { _, new in
                            SecureTokenStore.setToken(new, for: provider)
                        }
                }
            }
        }
        .frame(maxWidth: .infinity, alignment: isCompactSettingsLayout ? .leading : .center)
    }

    // Plain-text settings row for non-secret provider config (base URL, model).
    // The binding is persisted by its @AppStorage source, so no extra write here.
    private func aiTextRow(title: String, placeholder: String, value: Binding<String>) -> some View {
        Group {
            if isCompactSettingsLayout {
                VStack(alignment: .leading, spacing: UI.space8) {
                    Text(title)
                    TextField(placeholder, text: value)
                        .textFieldStyle(.plain)
                        .padding(.vertical, UI.space6)
                        .padding(.horizontal, UI.space8)
                        .background(inputFieldBackground)
                        .overlay(
                            RoundedRectangle(cornerRadius: UI.fieldCorner)
                                .stroke(Color.secondary.opacity(0.35), lineWidth: 1)
                        )
                        .cornerRadius(UI.fieldCorner)
#if os(iOS) || os(visionOS)
                        .textInputAutocapitalization(.never)
                        .autocorrectionDisabled(true)
#endif
                }
            } else {
                HStack(spacing: UI.space12) {
                    Text(title)
                        .frame(width: standardLabelWidth, alignment: .leading)
                    TextField(placeholder, text: value)
                        .textFieldStyle(.plain)
                        .padding(.vertical, UI.space6)
                        .padding(.horizontal, UI.space8)
                        .background(inputFieldBackground)
                        .overlay(
                            RoundedRectangle(cornerRadius: UI.fieldCorner)
                                .stroke(Color.secondary.opacity(0.35), lineWidth: 1)
                        )
                        .cornerRadius(UI.fieldCorner)
                        .frame(maxWidth: 360)
#if os(iOS) || os(visionOS)
                        .textInputAutocapitalization(.never)
                        .autocorrectionDisabled(true)
#endif
                }
            }
        }
        .frame(maxWidth: .infinity, alignment: isCompactSettingsLayout ? .leading : .center)
    }

    private func languageLabel(for lang: String) -> String {
        switch lang {
        case "php": return "PHP"
        case "cobol": return "COBOL"
        case "dotenv": return "Dotenv"
        case "proto": return "Proto"
        case "graphql": return "GraphQL"
        case "rst": return "reStructuredText"
        case "nginx": return "Nginx"
        case "objective-c": return "Objective-C"
        case "csharp": return "C#"
        case "c": return "C"
        case "cpp": return "C++"
        case "json": return "JSON"
        case "xml": return "XML"
        case "yaml": return "YAML"
        case "toml": return "TOML"
        case "nix": return "Nix"
        case "eml": return "Email Message"
        case "csv": return "CSV"
        case "ini": return "INI"
        case "sql": return "SQL"
        case "vim": return "Vim"
        case "log": return "Log"
        case "ipynb": return "Jupyter Notebook"
        case "tex": return "TeX"
        case "typst": return "Typst"
        case "meierscript": return "MeierScript"
        case "html": return "HTML"
        case "expressionengine": return "ExpressionEngine"
        case "css": return "CSS"
        case "standard": return "Standard"
        default: return lang.capitalized
        }
    }

    // MARK: - Platform Layout

    private var settingsShouldUseLeadingAlignment: Bool {
#if os(iOS) || os(visionOS)
        true
#else
        false
#endif
    }

#if os(macOS)
    nonisolated static let macSettingsContentWidth: CGFloat = 900

    private var macSettingsContentMaxWidth: CGFloat {
        760
    }

    private var macSettingsThemeContentMaxWidth: CGFloat {
        960
    }

#endif

    // MARK: - Template Defaults

    private func migrateLegacyPinkSettingsIfNeeded() {
        if themeStringHex.uppercased() == "#FF7AD9" {
            themeStringHex = "#4EA4FF"
        }
    }

    private func templateOverrideKey(for language: String) -> String {
        CodeTemplateCatalog.overrideKey(for: language)
    }

    private func templateBinding(for language: String) -> Binding<String> {
        Binding<String>(
            get: { UserDefaults.standard.string(forKey: templateOverrideKey(for: language)) ?? defaultTemplate(for: language) ?? "" },
            set: { newValue in UserDefaults.standard.set(newValue, forKey: templateOverrideKey(for: language)) }
        )
    }

    private func defaultTemplate(for language: String) -> String? {
        CodeTemplateCatalog.defaultTemplate(for: language)
    }

    // MARK: - Shortcut and Preview Helpers

    @ViewBuilder
    private var shortcutSettingsContent: some View {
        VStack(alignment: .leading, spacing: UI.space8) {
            ForEach(EditorShortcutAction.allCases) { action in
                HStack(alignment: .center, spacing: UI.space10) {
                    Text(action.title)
                        .frame(maxWidth: .infinity, alignment: .leading)
                    TextField("cmd+shift+p", text: shortcutDraftBinding(for: action))
                        .textFieldStyle(.roundedBorder)
#if os(iOS) || os(visionOS)
                        .textInputAutocapitalization(.never)
                        .autocorrectionDisabled()
#endif
                        .font(.system(.body, design: .monospaced))
                        .frame(width: 190, alignment: .trailing)
                }
            }
            Text("Format: cmd+<key>, optional shift/alt/ctrl. Example: cmd+shift+f")
                .font(Typography.footnote)
                .foregroundStyle(.secondary)
#if os(iOS)
            Divider()
            Toggle("Show editor toolbar above the on-screen keyboard", isOn: $showKeyboardAccessoryBarIOS)
            Toggle("Show shortcut actions above the on-screen keyboard", isOn: $keyboardShortcutAccessoryBarEnabledIOS)
                .disabled(!showKeyboardAccessoryBarIOS)
            if showKeyboardAccessoryBarIOS && keyboardShortcutAccessoryBarEnabledIOS {
                ForEach(KeyboardAccessoryAction.allCases) { action in
                    Toggle(action.title, isOn: keyboardAccessoryActionBinding(for: action))
                }
                Text("The actions appear before bracket tokens whenever the on-screen keyboard is shown.")
                    .font(Typography.footnote)
                    .foregroundStyle(.secondary)
            }
#endif
            if !shortcutConflictMessage.isEmpty {
                Text(shortcutConflictMessage)
                    .font(Typography.footnote)
                    .foregroundStyle(.orange)
            }
            Button("Reset to Defaults") {
                resetShortcutDraftsToDefaults()
            }
            .buttonStyle(.bordered)
        }
    }

#if os(iOS)
    private func keyboardAccessoryActionBinding(for action: KeyboardAccessoryAction) -> Binding<Bool> {
        Binding(
            get: { KeyboardAccessoryAction.configuredActions(rawValue: keyboardShortcutAccessoryActionsIOS).contains(action) },
            set: { isEnabled in
                var actions = KeyboardAccessoryAction.configuredActions(rawValue: keyboardShortcutAccessoryActionsIOS)
                if isEnabled {
                    if !actions.contains(action) { actions.append(action) }
                } else {
                    actions.removeAll { $0 == action }
                }
                keyboardShortcutAccessoryActionsIOS = KeyboardAccessoryAction.storageValue(for: actions)
            }
        )
    }
#endif

    private var shortcutConflictMessage: String {
        var collisionMap: [EditorShortcutDescriptor: [String]] = [:]
        for action in EditorShortcutAction.allCases {
            let raw = shortcutDrafts[action] ?? ShortcutPreferences.rawShortcut(for: action)
            guard let descriptor = ShortcutPreferences.parseShortcut(raw) else { continue }
            if ShortcutPreferences.reservedMobileCommandShortcuts.contains(descriptor) {
                return String(format: NSLocalizedString("Conflict: %@ uses a reserved app shortcut.", comment: "Keyboard shortcut conflict"), action.title)
            }
            collisionMap[descriptor, default: []].append(action.title)
        }
        let collisions = collisionMap.values.filter { $0.count > 1 }
        guard let first = collisions.first else { return "" }
        return String(format: NSLocalizedString("Conflict: %@ share the same shortcut.", comment: "Keyboard shortcut conflict"), first.joined(separator: ", "))
    }

    private func loadShortcutDraftsIfNeeded() {
        if shortcutDrafts.count == EditorShortcutAction.allCases.count { return }
        var drafts: [EditorShortcutAction: String] = [:]
        for action in EditorShortcutAction.allCases {
            drafts[action] = ShortcutPreferences.rawShortcut(for: action)
        }
        shortcutDrafts = drafts
    }

    private func resetShortcutDraftsToDefaults() {
        ShortcutPreferences.resetAllToDefaults()
        var drafts: [EditorShortcutAction: String] = [:]
        for action in EditorShortcutAction.allCases {
            drafts[action] = action.defaultShortcut.normalizedStorageValue
        }
        shortcutDrafts = drafts
    }

    private func shortcutDraftBinding(for action: EditorShortcutAction) -> Binding<String> {
        Binding(
            get: {
                shortcutDrafts[action] ?? ShortcutPreferences.rawShortcut(for: action)
            },
            set: { newValue in
                shortcutDrafts[action] = newValue
                ShortcutPreferences.setRawShortcut(newValue, for: action)
            }
        )
    }

    private func themePreviewSnippet(previewTheme: EditorTheme, showsTitle: Bool = true) -> some View {
        VStack(alignment: .leading, spacing: 6) {
            if showsTitle {
                Text("Preview")
                    .font(.caption.weight(.semibold))
                    .foregroundStyle(.secondary)
            }
            VStack(alignment: .leading, spacing: 3) {
                themePreviewLine(
                    "# Release Notes",
                    color: previewTheme.syntax.meta,
                    weight: previewTheme.boldMarkdownHeadings ? .bold : .regular
                )
                themePreviewLine(
                    "[docs](https://example.com/theme-guide)",
                    color: previewTheme.syntax.string,
                    underline: previewTheme.underlineLinks
                )
                themePreviewLine(
                    "func computeTotal(_ values: [Int]) -> Int {",
                    color: previewTheme.syntax.keyword,
                    weight: previewTheme.boldKeywords ? .bold : .regular
                )
                Text("    let sum = values.reduce(0, +)")
                    .foregroundStyle(previewTheme.text)
                themePreviewLine(
                    "    // tax adjustment",
                    color: previewTheme.syntax.comment,
                    italic: previewTheme.italicComments
                )
                Text("    return sum + 42")
                    .foregroundStyle(previewTheme.syntax.number)
                themePreviewLine(
                    "}",
                    color: previewTheme.syntax.keyword,
                    weight: previewTheme.boldKeywords ? .bold : .regular
                )
            }
            .font(.system(size: 12, weight: .regular, design: .monospaced))
            .padding(UI.space10)
            .frame(maxWidth: .infinity, alignment: .leading)
            .background(
                RoundedRectangle(cornerRadius: 10, style: .continuous)
                    .fill(previewTheme.background)
                    .overlay(
                        RoundedRectangle(cornerRadius: 10, style: .continuous)
                            .stroke(previewTheme.selection.opacity(0.7), lineWidth: 1)
                    )
            )
        }
    }

    @ViewBuilder
    private func themePreviewLine(
        _ text: String,
        color: Color,
        weight: Font.Weight = .regular,
        italic: Bool = false,
        underline: Bool = false
    ) -> some View {
        let line = Text(text)
            .foregroundStyle(color)
            .font(.system(size: 12, weight: weight, design: .monospaced))
        let formattedLine = italic ? line.italic() : line
        if underline {
            formattedLine.underline()
        } else {
            formattedLine
        }
    }
}

private struct CustomProviderConnectionControls: View {
    @Binding var timeout: Double
    let connectionStatus: String
    let isTestingConnection: Bool
    let testConnection: () -> Void

    var body: some View {
        VStack(alignment: .leading, spacing: 8) {
            Picker("Request timeout", selection: $timeout) {
                ForEach(CustomProviderConfig.supportedTimeouts, id: \.self) { seconds in
                    Text(timeoutLabel(for: seconds)).tag(seconds)
                }
            }
            .accessibilityLabel("Custom provider request timeout")

            Button(isTestingConnection ? "Testing Connection…" : "Test Connection", action: testConnection)
                .disabled(isTestingConnection)

            if !connectionStatus.isEmpty {
                Text(connectionStatus)
                    .font(.footnote)
                    .foregroundStyle(.secondary)
            }
        }
    }

    private func timeoutLabel(for seconds: TimeInterval) -> String {
        switch seconds {
        case 120: "2 minutes"
        case 180: "3 minutes"
        case 300: "5 minutes"
        default: "\(Int(seconds)) seconds"
        }
    }
}

#if os(iOS)
// MARK: - System Font Picker

/// The system font picker with every face listed. It reports the PostScript
/// name of the chosen face, which the editor resolves with `UIFont(name:size:)`.
struct SystemEditorFontPicker: UIViewControllerRepresentable {
    let selectedPostScriptName: String
    let onPick: (String) -> Void
    let onCancel: () -> Void

    func makeCoordinator() -> Coordinator {
        Coordinator(onPick: onPick, onCancel: onCancel)
    }

    func makeUIViewController(context: Context) -> UIFontPickerViewController {
        let configuration = UIFontPickerViewController.Configuration()
        configuration.includeFaces = true
        let picker = UIFontPickerViewController(configuration: configuration)
        picker.delegate = context.coordinator
        if !selectedPostScriptName.isEmpty,
           UIFont(name: selectedPostScriptName, size: 12) != nil {
            picker.selectedFontDescriptor = UIFontDescriptor(name: selectedPostScriptName, size: 0)
        }
        return picker
    }

    func updateUIViewController(_ picker: UIFontPickerViewController, context: Context) {
        context.coordinator.onPick = onPick
        context.coordinator.onCancel = onCancel
    }

    /// The PostScript name of the face a descriptor from the picker names,
    /// or nil when no installed font matches it.
    static func postScriptName(for descriptor: UIFontDescriptor?) -> String? {
        guard let descriptor else { return nil }
        let name = UIFont(descriptor: descriptor, size: 12).fontName
        return name.isEmpty ? nil : name
    }

    final class Coordinator: NSObject, UIFontPickerViewControllerDelegate {
        var onPick: (String) -> Void
        var onCancel: () -> Void

        init(onPick: @escaping (String) -> Void, onCancel: @escaping () -> Void) {
            self.onPick = onPick
            self.onCancel = onCancel
        }

        func fontPickerViewControllerDidPickFont(_ viewController: UIFontPickerViewController) {
            guard let name = SystemEditorFontPicker.postScriptName(for: viewController.selectedFontDescriptor) else {
                onCancel()
                return
            }
            onPick(name)
        }

        func fontPickerViewControllerDidCancel(_ viewController: UIFontPickerViewController) {
            onCancel()
        }
    }
}

// MARK: - iPad Keyboard Shortcut Bridge

// Hidden responder used only to expose Command-Arrow tab switching on iPad hardware keyboards.
private struct SettingsKeyboardShortcutBridge: UIViewRepresentable {
    let onMoveToPreviousTab: () -> Void
    let onMoveToNextTab: () -> Void

    func makeUIView(context: Context) -> SettingsKeyboardCommandView {
        let view = SettingsKeyboardCommandView()
        view.onMoveToPreviousTab = onMoveToPreviousTab
        view.onMoveToNextTab = onMoveToNextTab
        return view
    }

    func updateUIView(_ uiView: SettingsKeyboardCommandView, context: Context) {
        uiView.onMoveToPreviousTab = onMoveToPreviousTab
        uiView.onMoveToNextTab = onMoveToNextTab
        uiView.refreshFirstResponderStatus()
    }
}

private final class SettingsKeyboardCommandView: UIView {
    var onMoveToPreviousTab: (() -> Void)?
    var onMoveToNextTab: (() -> Void)?

    override var canBecomeFirstResponder: Bool { true }

    override var keyCommands: [UIKeyCommand]? {
        guard UIDevice.current.userInterfaceIdiom == .pad else { return [] }
        let previousTabCommand = UIKeyCommand(input: UIKeyCommand.inputLeftArrow, modifierFlags: .command, action: #selector(handlePreviousTabCommand))
        previousTabCommand.discoverabilityTitle = "Previous Settings Tab"
        let nextTabCommand = UIKeyCommand(input: UIKeyCommand.inputRightArrow, modifierFlags: .command, action: #selector(handleNextTabCommand))
        nextTabCommand.discoverabilityTitle = "Next Settings Tab"
        return [previousTabCommand, nextTabCommand]
    }

    override func didMoveToWindow() {
        super.didMoveToWindow()
        refreshFirstResponderStatus()
    }

    func refreshFirstResponderStatus() {
        guard window != nil, UIDevice.current.userInterfaceIdiom == .pad else { return }
        DispatchQueue.main.async { [weak self] in
            _ = self?.becomeFirstResponder()
        }
    }

    @objc private func handlePreviousTabCommand() {
        onMoveToPreviousTab?()
    }

    @objc private func handleNextTabCommand() {
        onMoveToNextTab?()
    }
    }

#endif

#if os(macOS)
private enum DefaultFileAssociation {
    private static let contentTypes: [UTType] = [
        .plainText,
        .sourceCode,
        .swiftSource,
        .cSource,
        .cPlusPlusSource,
        .objectiveCSource,
        .pythonScript,
        .shellScript,
        .json,
        .xml,
        .html,
        UTType(importedAs: "public.css"),
        UTType(importedAs: "net.daringfireball.markdown")
    ]

    private static var applicationURL: URL {
        Bundle.main.bundleURL.standardizedFileURL.resolvingSymlinksInPath()
    }

    static var canSetDefault: Bool {
        let appURL = applicationURL
        let systemApplicationsURL = URL(fileURLWithPath: "/Applications", isDirectory: true).standardizedFileURL
        let userApplicationsURL = FileManager.default.homeDirectoryForCurrentUser
            .appending(path: "Applications", directoryHint: .isDirectory)
            .standardizedFileURL
        return appURL.deletingLastPathComponent() == systemApplicationsURL
            || appURL.deletingLastPathComponent() == userApplicationsURL
    }

    static func currentStatus() -> String {
        guard canSetDefault else {
            return NSLocalizedString("Install Neon Vision Editor in Applications to make it the default app.", comment: "Default app status")
        }
        let matchingTypeCount = contentTypes.reduce(into: 0) { count, contentType in
            if defaultApplicationURL(for: contentType) == applicationURL {
                count += 1
            }
        }
        if matchingTypeCount == contentTypes.count {
            return NSLocalizedString("Neon Vision Editor is the default for its supported text and source-code types.", comment: "Default app status")
        }
        return String(format: NSLocalizedString("Neon Vision Editor is the default for %d of %d text and source-code types.", comment: "Default app status"), matchingTypeCount, contentTypes.count)
    }

    static func setAsDefault() async -> String {
        guard canSetDefault else { return currentStatus() }
        var failedTypes: [UTType] = []
        for contentType in contentTypes {
            do {
                try await NSWorkspace.shared.setDefaultApplication(at: applicationURL, toOpen: contentType)
            } catch {
                failedTypes.append(contentType)
            }
        }
        if failedTypes.isEmpty {
            return currentStatus()
        }
        return String(format: NSLocalizedString("macOS set Neon Vision Editor for %d of %d types. You can change individual file types in Finder’s Get Info panel.", comment: "Default app status"), contentTypes.count - failedTypes.count, contentTypes.count)
    }

    private static func defaultApplicationURL(for contentType: UTType) -> URL? {
        NSWorkspace.shared.urlForApplication(toOpen: contentType)?
            .standardizedFileURL
            .resolvingSymlinksInPath()
    }
}

// MARK: - macOS Settings Pane Height Limit

// The native Settings window takes the selected pane's full intrinsic height.
// A pane taller than the visible screen pushed its bottom controls behind the
// Dock and compressed its text (#714, #898). Panes that fit keep the native
// unscrolled layout; a taller pane scrolls inside the visible screen height.
@MainActor
struct MacSettingsPaneHeightLimit<Content: View>: View {
    // Room for the Settings title bar and preference toolbar above the pane.
    nonisolated static var windowChromeAllowance: CGFloat { 100 }
    nonisolated static var minimumPaneHeight: CGFloat { 320 }

    let content: Content
    @State private var contentHeight: CGFloat = 0
    @State private var visibleScreenHeight: CGFloat? = NSScreen.main?.visibleFrame.height

    init(@ViewBuilder content: () -> Content) {
        self.content = content()
    }

    nonisolated static func maximumPaneHeight(visibleScreenHeight: CGFloat?) -> CGFloat {
        guard let visibleScreenHeight else { return .greatestFiniteMagnitude }
        return max(visibleScreenHeight - windowChromeAllowance, minimumPaneHeight)
    }

    nonisolated static func needsScrolling(contentHeight: CGFloat, maximumPaneHeight: CGFloat) -> Bool {
        contentHeight > maximumPaneHeight + 0.5
    }

    var body: some View {
        let maximumHeight = Self.maximumPaneHeight(visibleScreenHeight: visibleScreenHeight)
        Group {
            if Self.needsScrolling(contentHeight: contentHeight, maximumPaneHeight: maximumHeight) {
                ScrollView(.vertical) {
                    measuredContent
                }
                .scrollIndicators(.automatic)
                .frame(height: maximumHeight)
            } else {
                measuredContent
            }
        }
        .background(
            SettingsWindowScreenReader { height in
                if visibleScreenHeight != height {
                    visibleScreenHeight = height
                }
            }
        )
    }

    // Measure the pane at its ideal height so a clamped window cannot
    // compress it and hide the overflow.
    private var measuredContent: some View {
        content
            .fixedSize(horizontal: false, vertical: true)
            .onGeometryChange(for: CGFloat.self) { proxy in
                proxy.size.height
            } action: { height in
                contentHeight = height
            }
    }
}

// Reports the visible height of the screen that holds the Settings window, and
// again when the window moves to another display or the screen layout changes.
@MainActor
private struct SettingsWindowScreenReader: NSViewRepresentable {
    let onChange: (CGFloat?) -> Void

    func makeNSView(context: Context) -> SettingsWindowScreenTrackingView {
        let view = SettingsWindowScreenTrackingView(frame: .zero)
        view.onChange = onChange
        return view
    }

    func updateNSView(_ nsView: SettingsWindowScreenTrackingView, context: Context) {
        nsView.onChange = onChange
    }
}

@MainActor
private final class SettingsWindowScreenTrackingView: NSView {
    var onChange: ((CGFloat?) -> Void)?
    nonisolated(unsafe) private var observers: [NSObjectProtocol] = []

    deinit {
        for observer in observers {
            NotificationCenter.default.removeObserver(observer)
        }
    }

    override func viewDidMoveToWindow() {
        super.viewDidMoveToWindow()
        for observer in observers {
            NotificationCenter.default.removeObserver(observer)
        }
        observers.removeAll()
        guard let window else { return }
        let subscriptions: [(name: Notification.Name, object: AnyObject?)] = [
            (NSWindow.didChangeScreenNotification, window),
            (NSApplication.didChangeScreenParametersNotification, nil)
        ]
        for subscription in subscriptions {
            let observer = NotificationCenter.default.addObserver(
                forName: subscription.name,
                object: subscription.object,
                queue: .main
            ) { [weak self] _ in
                Task { @MainActor in
                    self?.reportScreen()
                }
            }
            observers.append(observer)
        }
        // Defer the first report so it does not mutate SwiftUI state during layout.
        Task { @MainActor [weak self] in
            self?.reportScreen()
        }
    }

    private func reportScreen() {
        guard let screen = window?.screen ?? NSScreen.main else { return }
        onChange?(screen.visibleFrame.height)
    }
}

// MARK: - macOS Settings Window Configurator

@MainActor
final class SettingsWindowAttachmentView: NSView {
    var onWindowAttached: ((NSWindow) -> Void)?

    override func viewDidMoveToWindow() {
        super.viewDidMoveToWindow()
        guard let window else { return }
        onWindowAttached?(window)
    }
}

// SwiftUI settings windows need a small AppKit bridge for stable chrome, sizing, and Escape/Command-W handling.
@MainActor
struct SettingsWindowConfigurator: NSViewRepresentable {
    let themeBackgroundRaw: String
    let opaqueEditorCanvasEnabled: Bool
    let translucentEnabled: Bool
    let translucencyModeRaw: String
    let appearanceRaw: String
    let effectiveColorScheme: ColorScheme

    final class Coordinator: @unchecked Sendable {
        var didInitialApply = false
        var pendingApply: DispatchWorkItem?
        var lastTranslucentEnabled: Bool?
        var lastTranslucencyModeRaw: String?
        var lastAppearanceRaw: String?
        var lastEffectiveColorScheme: ColorScheme?
        var lastThemeBackgroundRaw: String?
        var lastOpaqueEditorCanvasEnabled: Bool?
        var didConfigureWindowChrome = false
        var observedWindowNumber: Int?
        nonisolated(unsafe) var willCloseObserver: NSObjectProtocol?
        nonisolated(unsafe) var keyDownMonitor: Any?

        deinit {
            if let observer = willCloseObserver {
                NotificationCenter.default.removeObserver(observer)
            }
            if let monitor = keyDownMonitor {
                NSEvent.removeMonitor(monitor)
            }
        }
    }

    func makeCoordinator() -> Coordinator {
        Coordinator()
    }

    func makeNSView(context: Context) -> SettingsWindowAttachmentView {
        let view = SettingsWindowAttachmentView(frame: .zero)
        view.onWindowAttached = { [weak coordinator = context.coordinator] window in
            guard let coordinator else { return }
            apply(to: window, coordinator: coordinator)
        }
        return view
    }

    func updateNSView(_ nsView: SettingsWindowAttachmentView, context: Context) {
        let coordinator = context.coordinator
        nsView.onWindowAttached = { [weak coordinator] window in
            guard let coordinator else { return }
            apply(to: window, coordinator: coordinator)
        }
        let relevantThemeBackgroundRaw = Self.relevantThemeBackgroundRaw(
            themeBackgroundRaw: themeBackgroundRaw,
            opaqueEditorCanvasEnabled: opaqueEditorCanvasEnabled,
            translucentEnabled: translucentEnabled
        )
        if coordinator.didInitialApply,
           coordinator.lastTranslucentEnabled == translucentEnabled,
           coordinator.lastTranslucencyModeRaw == translucencyModeRaw,
           coordinator.lastAppearanceRaw == appearanceRaw,
           coordinator.lastEffectiveColorScheme == effectiveColorScheme,
           coordinator.lastThemeBackgroundRaw == relevantThemeBackgroundRaw,
           coordinator.lastOpaqueEditorCanvasEnabled == opaqueEditorCanvasEnabled {
            // Settings controls can invalidate the parent view frequently. Do
            // not re-enter AppKit window layout for changes that do not affect
            // the Settings window's actual chrome or surface.
            return
        }
        scheduleApply(to: nsView.window, coordinator: context.coordinator)
    }

    private func scheduleApply(to window: NSWindow?, coordinator: Coordinator) {
        coordinator.pendingApply?.cancel()
        guard let window else { return }
        // A representable update can run inside SwiftUI's layout pass. Coalesce
        // later preference changes; the initial pass is handled synchronously
        // by SettingsWindowAttachmentView when AppKit attaches the window.
        let work = DispatchWorkItem { [weak window, weak coordinator] in
            guard let coordinator else { return }
            coordinator.pendingApply = nil
            self.apply(to: window, coordinator: coordinator)
        }
        coordinator.pendingApply = work
        DispatchQueue.main.async(execute: work)
    }

    private func apply(to window: NSWindow?, coordinator: Coordinator) {
        guard let window else { return }
        ensureObservers(for: window, coordinator: coordinator)
        let relevantThemeBackgroundRaw = Self.relevantThemeBackgroundRaw(
            themeBackgroundRaw: themeBackgroundRaw,
            opaqueEditorCanvasEnabled: opaqueEditorCanvasEnabled,
            translucentEnabled: translucentEnabled
        )
        let wasInitiallyApplied = coordinator.didInitialApply
        let translucencyChanged = coordinator.lastTranslucentEnabled != translucentEnabled
        let appearanceChanged = coordinator.lastAppearanceRaw != appearanceRaw
            || coordinator.lastEffectiveColorScheme != effectiveColorScheme
        let surfaceChanged = translucencyChanged
            || coordinator.lastTranslucencyModeRaw != translucencyModeRaw
            || appearanceChanged
            || coordinator.lastThemeBackgroundRaw != relevantThemeBackgroundRaw
            || coordinator.lastOpaqueEditorCanvasEnabled != opaqueEditorCanvasEnabled
        coordinator.lastTranslucentEnabled = translucentEnabled
        coordinator.lastTranslucencyModeRaw = translucencyModeRaw
        coordinator.lastAppearanceRaw = appearanceRaw
        coordinator.lastEffectiveColorScheme = effectiveColorScheme
        coordinator.lastThemeBackgroundRaw = relevantThemeBackgroundRaw
        coordinator.lastOpaqueEditorCanvasEnabled = opaqueEditorCanvasEnabled
        let isInitialLayout = !wasInitiallyApplied

        if isInitialLayout {
            // Keep the Settings scene and its already-laid-out panes alive when
            // Command-W closes the window. Reopening must not repeat the cold
            // SwiftUI layout cost.
            window.isReleasedWhenClosed = false
        }

        if !coordinator.didConfigureWindowChrome {
            // The SwiftUI Settings scene already owns the native preference
            // toolbar and titlebar. Restore its standard material once because
            // a reused Settings window can retain the old transparent-titlebar
            // state. Avoid changing geometry-affecting chrome after attachment.
            Self.restoreNativeTitlebarMaterial(on: window)
            window.representedURL = nil
            coordinator.didConfigureWindowChrome = true
        }
        if isInitialLayout || translucencyChanged {
            window.isOpaque = !translucentEnabled
        }
        // The application owns the explicit Light/Dark override. The Settings
        // window must inherit it so System mode cannot retain the prior mode.
        if isInitialLayout || appearanceChanged {
            ReleaseRuntimePolicy.clearMacWindowAppearanceOverrides([window])
        }
        // Keep the native preference titlebar and pane on one surface. AppKit
        // draws the non-transparent preference-toolbar material over this
        // window background; the SwiftUI pane draws its matching backdrop.
        if isInitialLayout || surfaceChanged {
            let contentSurfaceColor = translucencyEnabledColor(enabled: translucentEnabled)
            let titlebarSurfaceColor = Self.settingsTitlebarBackgroundColor(
                contentBackgroundColor: contentSurfaceColor,
                translucentEnabled: translucentEnabled
            )
            if window.backgroundColor != titlebarSurfaceColor {
                window.backgroundColor = titlebarSurfaceColor
            }
            if window.contentView?.wantsLayer != true {
                window.contentView?.wantsLayer = true
            }
            if window.contentView?.layer?.backgroundColor != contentSurfaceColor.cgColor {
                window.contentView?.layer?.backgroundColor = contentSurfaceColor.cgColor
            }
            window.titlebarAppearsTransparent = false
        }
        coordinator.didInitialApply = true
    }

    static func restoreNativeTitlebarMaterial(on window: NSWindow) {
        // Use AppKit's native preferences chrome. A reused Settings window can
        // retain the editor's unified/full-glass toolbar style even after
        // `titlebarAppearsTransparent` is reset, leaving the complete tab strip
        // visually transparent over other windows.
        window.toolbarStyle = .preference
        window.titleVisibility = .hidden
        window.title = ""
        window.titlebarAppearsTransparent = false
        if #available(macOS 13.0, *) {
            window.titlebarSeparatorStyle = .automatic
        }
    }

    nonisolated static func relevantThemeBackgroundRaw(
        themeBackgroundRaw: String,
        opaqueEditorCanvasEnabled: Bool,
        translucentEnabled: Bool
    ) -> String {
        translucentEnabled || !opaqueEditorCanvasEnabled ? "" : themeBackgroundRaw
    }

    static func settingsWindowBackgroundColor(
        translucentEnabled: Bool,
        translucencyModeRaw: String,
        appearanceRaw: String,
        effectiveColorScheme: ColorScheme
    ) -> NSColor {
        guard translucentEnabled else { return NSColor.windowBackgroundColor }
        return .clear
    }

    static func settingsTitlebarBackgroundColor(
        contentBackgroundColor: NSColor,
        translucentEnabled: Bool
    ) -> NSColor {
        // With a non-transparent native titlebar, AppKit supplies the standard
        // preference-toolbar material. Keeping the window surface clear lets
        // that material match the translucent Settings pane instead of forcing
        // the light-mode default white behind the toolbar.
        translucentEnabled ? contentBackgroundColor : contentBackgroundColor.withAlphaComponent(1)
    }

    private func translucencyEnabledColor(enabled: Bool) -> NSColor {
        let nativeSurface = Self.settingsWindowBackgroundColor(
            translucentEnabled: enabled,
            translucencyModeRaw: translucencyModeRaw,
            appearanceRaw: appearanceRaw,
            effectiveColorScheme: effectiveColorScheme
        )
        if enabled || opaqueEditorCanvasEnabled {
            let fallback = Color(nsColor: nativeSurface.withAlphaComponent(1))
            let themeColor = NSColor(colorFromHex(themeBackgroundRaw, fallback: fallback))
            return enabled ? nativeSurface : themeColor.withAlphaComponent(1)
        }
        return nativeSurface.withAlphaComponent(1)
    }

    private func ensureObservers(for window: NSWindow, coordinator: Coordinator) {
        let windowNumber = window.windowNumber
        if coordinator.observedWindowNumber == windowNumber {
            ensureKeyboardMonitor(for: window, coordinator: coordinator)
            return
        }
        if let observer = coordinator.willCloseObserver {
            NotificationCenter.default.removeObserver(observer)
            coordinator.willCloseObserver = nil
        }
        if let monitor = coordinator.keyDownMonitor {
            NSEvent.removeMonitor(monitor)
            coordinator.keyDownMonitor = nil
        }
        coordinator.observedWindowNumber = windowNumber
        ensureKeyboardMonitor(for: window, coordinator: coordinator)

        coordinator.willCloseObserver = NotificationCenter.default.addObserver(
            forName: NSWindow.willCloseNotification,
            object: window,
            queue: .main
        ) { [weak coordinator] _ in
            Task { @MainActor in
                coordinator?.didInitialApply = false
            }
        }
    }

    private func ensureKeyboardMonitor(for window: NSWindow, coordinator: Coordinator) {
        if coordinator.keyDownMonitor != nil { return }
        coordinator.keyDownMonitor = NSEvent.addLocalMonitorForEvents(matching: .keyDown) { [weak window] event in
            guard let window, event.window === window else { return event }
            if event.keyCode == 53 {
                window.performClose(nil)
                return nil
            }
            let commandWPressed = event.modifierFlags.intersection(.deviceIndependentFlagsMask) == .command &&
                event.charactersIgnoringModifiers?.lowercased() == "w"
            if commandWPressed {
                window.performClose(nil)
                return nil
            }
            return event
        }
    }

}
#endif

#if DEBUG && canImport(SwiftUI) && canImport(PreviewsMacros)
#Preview {
    NeonSettingsView(
        supportsTranslucency: true
    )
}
#endif
