import SwiftUI
import Foundation
#if os(macOS)
import AppKit
#endif

enum MarkdownFormattingAction: CaseIterable, Identifiable {
    case bold, italic, link, quote, inlineCode, codeBlock
    case heading, heading1, heading2, heading3, heading4, heading5
    case bulletList, numberedList, checklist, divider, image, table
    case toggleTask, formatTable
    case insertTableRow, deleteTableRow, insertTableColumn, deleteTableColumn
    case pasteAsTable, pasteAsMarkdown, renumberList, checkLinks

    var id: Self { self }

    var title: String {
        switch self {
        case .bold: "Bold"
        case .italic: "Italic"
        case .link: "Link"
        case .quote: "Quote"
        case .inlineCode: "Inline Code"
        case .codeBlock: "Code Block"
        case .heading: "Heading"
        case .heading1: "Heading 1"
        case .heading2: "Heading 2"
        case .heading3: "Heading 3"
        case .heading4: "Heading 4"
        case .heading5: "Heading 5"
        case .bulletList: "Bullet List"
        case .numberedList: "Numbered List"
        case .checklist: "Checklist"
        case .divider: "Divider"
        case .image: "Image"
        case .table: "Table"
        case .toggleTask: "Toggle Task"
        case .formatTable: "Format Table"
        case .insertTableRow: "Insert Table Row"
        case .deleteTableRow: "Delete Table Row"
        case .insertTableColumn: "Insert Table Column"
        case .deleteTableColumn: "Delete Table Column"
        case .pasteAsTable: "Paste as Table"
        case .pasteAsMarkdown: "Paste as Markdown"
        case .renumberList: "Renumber List"
        case .checkLinks: "Check Links"
        }
    }

    var icon: String {
        switch self {
        case .bold: "bold"
        case .italic: "italic"
        case .link: "link"
        case .quote: "text.quote"
        case .inlineCode: "chevron.left.forwardslash.chevron.right"
        case .codeBlock: "chevron.left.forwardslash.chevron.right"
        case .heading, .heading1, .heading2, .heading3, .heading4, .heading5: "textformat.size"
        case .bulletList: "list.bullet"
        case .numberedList: "list.number"
        case .checklist: "checklist"
        case .divider: "minus"
        case .image: "photo"
        case .table: "tablecells"
        case .toggleTask: "checkmark.square"
        case .formatTable: "tablecells.badge.ellipsis"
        case .insertTableRow: "plus.rectangle"
        case .deleteTableRow: "minus.rectangle"
        case .insertTableColumn: "rectangle.split.3x1"
        case .deleteTableColumn: "rectangle.split.2x1"
        case .pasteAsTable: "tablecells.fill"
        case .pasteAsMarkdown: "doc.richtext"
        case .renumberList: "list.number"
        case .checkLinks: "link.badge.plus"
        }
    }

    var shortcut: String? {
        switch self {
        case .bold: "Cmd-B"
        case .italic: "Cmd-I"
        case .link: "Cmd-K"
        case .toggleTask: "Shift-Cmd-X"
        default: nil
        }
    }

    init?(commandIdentifier: String) {
        switch commandIdentifier {
        case "bold": self = .bold
        case "italic": self = .italic
        case "link": self = .link
        case "toggleTask": self = .toggleTask
        case "formatTable": self = .formatTable
        case "renumberList": self = .renumberList
        default: return nil
        }
    }
}

enum MarkdownFormattingChromePolicy {
    nonisolated static func shouldShow(
        isMarkdown: Bool,
        isReadOnlyPreview: Bool,
        brainDumpLayoutEnabled: Bool,
        isLoadingContent: Bool,
        findPresented: Bool,
        findOccupiesEditorChrome: Bool,
        isReadingViewVisible: Bool = false
    ) -> Bool {
        isMarkdown
            && !isReadOnlyPreview
            && !brainDumpLayoutEnabled
            && !isLoadingContent
            && !isReadingViewVisible
            && !(findPresented && findOccupiesEditorChrome)
    }

    nonisolated static func shouldReserveMobileFormattingRow(
        isPhone: Bool,
        shouldShow: Bool,
        isCollapsed: Bool,
        keepCollapsedBelowTabs: Bool = false
    ) -> Bool {
        isPhone && shouldShow && (!isCollapsed || keepCollapsedBelowTabs)
    }

    nonisolated static func shouldRenderInEditorStack(
        shouldShow: Bool,
        overlaysEditor: Bool,
        reservesChromeRow: Bool
    ) -> Bool {
        shouldShow && !overlaysEditor && !reservesChromeRow
    }

    nonisolated static func usesTranslucentControlSurface(
        isCollapsed: Bool,
        liquidGlassEnabled: Bool,
        windowTranslucent: Bool
    ) -> Bool {
        liquidGlassEnabled || windowTranslucent
    }
}

extension ContentView {
    var markdownFormattingOverlayAlignment: Alignment {
#if os(macOS)
        .topTrailing
#elseif os(iOS)
        .topTrailing
#else
        .topLeading
#endif
    }

    var shouldShowMarkdownFormattingControls: Bool {
#if os(iOS)
        let findOccupiesEditorChrome = true
#else
        let findOccupiesEditorChrome = false
#endif
        return MarkdownFormattingChromePolicy.shouldShow(
            isMarkdown: currentLanguage == "markdown",
            isReadOnlyPreview: viewModel.selectedTab?.isReadOnlyPreview == true,
            brainDumpLayoutEnabled: brainDumpLayoutEnabled,
            isLoadingContent: viewModel.selectedTab?.isLoadingContent == true,
            findPresented: showFindReplace,
            findOccupiesEditorChrome: findOccupiesEditorChrome,
            isReadingViewVisible: isMarkdownPreviewReadingViewVisible
        )
    }

#if os(iOS) || os(visionOS)
    var shouldEmbedMarkdownFormattingInMobileStatusRow: Bool {
        usesCompactIOSLayout
            && shouldPinFloatingStatusToTop
            && shouldShowMarkdownFormattingControls
            && !shouldPlaceMarkdownFormattingBelowTabs
    }

    var iPhoneMarkdownFormattingStatusControl: some View {
        iPhoneMarkdownFormattingChrome
    }

    var iPhoneMarkdownFormattingChrome: some View {
        GlassSurface(
            enabled: MarkdownFormattingChromePolicy.usesTranslucentControlSurface(
                isCollapsed: markdownFormattingToolbarCollapsed,
                liquidGlassEnabled: shouldUseLiquidGlass,
                windowTranslucent: enableTranslucentWindow
            ),
            material: .ultraThinMaterial,
            fallbackColor: markdownFormattingToolbarCollapsed
                ? Color(uiColor: .secondarySystemBackground)
                : toolbarFallbackColor,
            shape: .capsule,
            chromeStyle: .single
        ) {
            markdownFormattingToolbar
        }
        .tint(iOSToolbarForegroundColor)
        .padding(.trailing, 12)
        .accessibilityLabel("Markdown Formatting")
    }
#endif

    /// iPhone landscape keeps the collapsed Aa control in the tab row, so it
    /// no longer covers the first lines; expanded, it overlays as before.
    var markdownFormattingLivesInTabRow: Bool {
#if os(iOS)
        showsIPadInlineToolbar && usesPhoneLandscapeChrome && markdownFormattingToolbarCollapsed
#else
        false
#endif
    }

    var shouldOverlayMarkdownFormattingControls: Bool {
#if os(iOS) || os(visionOS)
        if usesCompactIOSLayout {
            return useIOSUnifiedTopHost
                && shouldShowMarkdownFormattingControls
                && !shouldEmbedMarkdownFormattingInMobileStatusRow
        }
        return shouldShowMarkdownFormattingControls && !markdownFormattingLivesInTabRow
#else
        // The window toolbar always offers the commands; the floating bar is opt-in.
        return shouldShowMarkdownFormattingControls && showMarkdownFloatingFormattingBarMac
#endif
    }

    var shouldPlaceMarkdownFormattingBelowTabs: Bool {
#if os(iOS)
        MarkdownFormattingChromePolicy.shouldReserveMobileFormattingRow(
            isPhone: usesCompactIOSLayout,
            shouldShow: shouldShowMarkdownFormattingControls,
            isCollapsed: markdownFormattingToolbarCollapsed,
            keepCollapsedBelowTabs: shouldPinFloatingStatusToTop
        )
        #elseif os(visionOS)
        return shouldShowMarkdownFormattingControls
        #else
        return false
        #endif
    }

    var markdownFormattingOverlayTopInset: CGFloat {
#if os(macOS)
        // Native tabs sit outside the editor, so the bar starts at its top edge.
        8
#else
        0
#endif
    }

    @ViewBuilder
    var markdownFormattingControlBar: some View {
#if os(iOS) || os(visionOS)
        if usesCompactIOSLayout,
           shouldEmbedMarkdownFormattingInMobileStatusRow {
            EmptyView()
        } else {
            // iPad uses the same control treatment as iPhone.
            iPhoneMarkdownFormattingChrome
        }
#else
        if #available(macOS 26.0, *) {
            markdownFormattingToolbar
                .glassEffect(.regular, in: Capsule(style: .continuous))
        } else {
            markdownFormattingToolbar
                .background(.regularMaterial, in: Capsule(style: .continuous))
                .overlay(
                    Capsule(style: .continuous)
                        .strokeBorder(.primary.opacity(0.12))
                )
        }
#endif
    }

    /// Type-erased: the bar is part of the main window's view type, and SwiftUI
    /// resolves that type recursively on the main thread. Its nested menus made the
    /// type deep enough to overflow the 1 MB main-thread stack of an iPad at launch.
    @ViewBuilder
    var markdownFormattingToolbar: some View {
        if markdownFormattingToolbarCollapsed {
            AnyView(markdownFormattingCollapsedToolbar)
        } else {
            AnyView(markdownFormattingCapsule)
        }
    }

    private var markdownFormattingCollapsedToolbar: some View {
        HStack {
            Menu {
                markdownFormattingMenuItems(primaryOnly: false)
            } label: {
                Image(systemName: "textformat")
                    .frame(width: 24, height: 24)
            }
            .accessibilityLabel("Markdown Formatting")
            .menuStyle(.borderlessButton)

            Button {
                markdownFormattingToolbarCollapsed = false
            } label: {
                Image(systemName: "chevron.down")
                    .frame(width: 20, height: 24)
            }
            .buttonStyle(.plain)
            .accessibilityLabel("Expand Markdown Formatting Toolbar")
        }
        .padding(2)
        .padding(.horizontal, 8)
        .padding(.vertical, 2)
        .frame(minWidth: 72, minHeight: 32)
    }

    private var markdownFormattingCapsule: some View {
#if os(iOS) || os(visionOS)
        ScrollView(.horizontal, showsIndicators: false) {
            markdownFormattingCapsuleContent
                .fixedSize(horizontal: true, vertical: false)
        }
        .defaultScrollAnchor(.leading)
        .accessibilityHint("Scroll horizontally for additional Markdown formatting controls.")
        .padding(.horizontal, 10)
        .padding(.vertical, 6)
#else
        ViewThatFits(in: .horizontal) {
            markdownFormattingCapsuleContent
                .fixedSize(horizontal: true, vertical: false)

            ScrollView(.horizontal, showsIndicators: false) {
                markdownFormattingCapsuleContent
            }
            .defaultScrollAnchor(.leading)
            .accessibilityHint("Scroll horizontally for additional Markdown formatting controls.")
        }
        .padding(.horizontal, 10)
        .padding(.vertical, 6)
#endif
    }

    private var markdownFormattingCapsuleContent: some View {
        HStack(spacing: 2) {
            markdownFormattingButton(.bold)
            markdownFormattingButton(.italic)
            markdownFormattingButton(.link)
            Divider().frame(height: 18)
            markdownFormattingButton(.quote)
            markdownFormattingButton(.inlineCode)
            markdownFormattingButton(.codeBlock)
            Divider().frame(height: 18)
            markdownHeadingMenu
            markdownFormattingButton(.bulletList)
            markdownFormattingButton(.numberedList)
            markdownFormattingButton(.checklist)
            Divider().frame(height: 18)
            markdownFormattingButton(.divider)
            markdownFormattingButton(.image)
            markdownFormattingButton(.table)
            Menu {
                markdownFormattingMoreMenuItems
            } label: {
                Image(systemName: "ellipsis.circle")
                    .frame(width: 28, height: 28)
            }
            .accessibilityLabel("More Markdown Commands")
            Divider().frame(height: 18)
            Button {
                markdownFormattingToolbarCollapsed = true
            } label: {
                Image(systemName: "chevron.up")
                    .frame(width: 24, height: 28)
            }
            .buttonStyle(.plain)
            .accessibilityLabel("Collapse Markdown Formatting Toolbar")
        }
        .padding(4)
    }

    @ViewBuilder
    func markdownFormattingMenuItems(primaryOnly: Bool) -> some View {
        if !primaryOnly {
            markdownFormattingMenuButton(.bold)
            markdownFormattingMenuButton(.italic)
            markdownFormattingMenuButton(.link)
            Divider()
            markdownFormattingMenuButton(.quote)
            markdownFormattingMenuButton(.inlineCode)
            markdownFormattingMenuButton(.codeBlock)
            Divider()
        } else {
            markdownFormattingMenuButton(.codeBlock)
            Divider()
        }
        markdownHeadingMenuItems
        markdownFormattingMenuButton(.bulletList)
        markdownFormattingMenuButton(.numberedList)
        markdownFormattingMenuButton(.checklist)
        Divider()
        markdownFormattingMenuButton(.divider)
        markdownFormattingMenuButton(.image)
        markdownFormattingMenuButton(.table)
        Divider()
        markdownFormattingMoreMenuItems
    }

    /// Commands that have no toolbar button of their own.
    @ViewBuilder
    private var markdownFormattingMoreMenuItems: some View {
        markdownFormattingMenuButton(.toggleTask)
        markdownFormattingMenuButton(.renumberList)
        Divider()
        markdownFormattingMenuButton(.formatTable)
        Menu {
            markdownFormattingMenuButton(.insertTableRow)
            markdownFormattingMenuButton(.deleteTableRow)
            markdownFormattingMenuButton(.insertTableColumn)
            markdownFormattingMenuButton(.deleteTableColumn)
        } label: {
            Label("Table Rows and Columns", systemImage: "tablecells")
        }
        Divider()
        markdownFormattingMenuButton(.pasteAsTable)
        markdownFormattingMenuButton(.pasteAsMarkdown)
        Divider()
        markdownFormattingMenuButton(.checkLinks)
    }

    private var markdownHeadingMenu: some View {
        Menu {
            markdownHeadingMenuItems
        } label: {
            Image(systemName: "textformat.size")
                .frame(width: 28, height: 28)
        }
        .accessibilityLabel("Markdown Heading Level")
    }

    @ViewBuilder
    private var markdownHeadingMenuItems: some View {
        markdownFormattingMenuButton(.heading1)
        markdownFormattingMenuButton(.heading2)
        markdownFormattingMenuButton(.heading3)
        markdownFormattingMenuButton(.heading4)
        markdownFormattingMenuButton(.heading5)
    }

    private func markdownFormattingButton(_ action: MarkdownFormattingAction) -> some View {
        Button {
            applyMarkdownFormatting(action)
        } label: {
            Image(systemName: action.icon)
                .frame(width: 28, height: 28)
        }
        .buttonStyle(.plain)
        .foregroundStyle(markdownFormattingActionIsActive(action) ? Color.accentColor : Color.primary)
        .background(
            Circle().fill(markdownFormattingActionIsActive(action) ? Color.accentColor.opacity(0.16) : .clear)
        )
        .accessibilityLabel(action.title)
    }

    private func markdownFormattingMenuButton(_ action: MarkdownFormattingAction) -> some View {
        Button {
            applyMarkdownFormatting(action)
        } label: {
            if let shortcut = action.shortcut {
                Label("\(action.title) (\(shortcut))", systemImage: action.icon)
            } else {
                Label(action.title, systemImage: action.icon)
            }
        }
    }

    private func markdownFormattingActionIsActive(_ action: MarkdownFormattingAction) -> Bool {
        let text = currentContent as NSString
        let location = min(max(0, lastCaretLocation), text.length)
        let before = text.substring(with: NSRange(location: max(0, location - 4), length: min(4, location)))
        let after = text.substring(with: NSRange(location: location, length: min(4, text.length - location)))
        switch action {
        case .bold: return before.hasSuffix("**") && after.hasPrefix("**")
        case .italic: return before.hasSuffix("*") && after.hasPrefix("*")
        case .inlineCode: return before.hasSuffix("`") && after.hasPrefix("`")
        case .quote:
            let lineRange = text.lineRange(for: NSRange(location: location, length: 0))
            return text.substring(with: lineRange).trimmingCharacters(in: .whitespaces).hasPrefix(">")
        case .heading1, .heading2, .heading3, .heading4, .heading5:
            let lineRange = text.lineRange(for: NSRange(location: location, length: 0))
            let line = text.substring(with: lineRange).trimmingCharacters(in: .whitespaces)
            let level: Int
            switch action {
            case .heading1: level = 1
            case .heading2: level = 2
            case .heading3: level = 3
            case .heading4: level = 4
            case .heading5: level = 5
            default: level = 2
            }
            return line.hasPrefix(String(repeating: "#", count: level) + " ")
        case .codeBlock:
            return before.hasSuffix("```") || after.hasPrefix("```")
        default: return false
        }
    }

    func applyMarkdownFormatting(_ action: MarkdownFormattingAction) {
        switch action {
        case .checkLinks:
            checkMarkdownLinks()
            return
        case .pasteAsTable, .pasteAsMarkdown:
            guard let pasted = markdownFromPasteboard(asTable: action == .pasteAsTable) else {
                markdownExportErrorTitle = action == .pasteAsTable ? "Paste as Table" : "Paste as Markdown"
                markdownPDFExportErrorMessage = action == .pasteAsTable
                    ? NSLocalizedString("The clipboard has no comma, semicolon or tab separated rows with the same number of columns.", comment: "")
                    : NSLocalizedString("The clipboard has no rich text to convert.", comment: "")
                return
            }
            applyMarkdownEdit { _, selection, apply in
                let caret = selection.location + (pasted as NSString).length
                apply((selection, pasted, NSRange(location: caret, length: 0)))
            }
            return
        default:
            break
        }
        applyMarkdownEdit { text, selection, apply in
            applyMarkdownFormatting(action, text: text, selection: selection, apply: apply)
        }
    }

    /// Runs a Markdown text transform on the active editor's text and selection
    /// and applies its single replacement through the platform editor.
    func applyMarkdownEdit(
        _ transform: (String, NSRange, ((range: NSRange, text: String, selection: NSRange)) -> Void) -> Void
    ) {
#if os(macOS)
        guard let tab = viewModel.selectedTab,
              let selection = currentSelectionSnapshotRange,
              NSMaxRange(selection) <= tab.document.utf16Length,
              !requiresMaterializedEditorTransform() else { return }
        transform(tab.document.string(), selection) { replacement in
            NotificationCenter.default.post(
                name: .replaceEditorRangeRequested,
                object: nil,
                userInfo: [
                    EditorCommandUserInfo.documentID: tab.id.uuidString,
                    EditorCommandUserInfo.rangeLocation: replacement.range.location,
                    EditorCommandUserInfo.rangeLength: replacement.range.length,
                    EditorCommandUserInfo.replacementText: replacement.text,
                    EditorCommandUserInfo.windowNumber: hostWindowNumber as Any
                ]
            )
            currentLanguageBinding.wrappedValue = "markdown"
            scheduleHighlightRefresh()
        }
#elseif canImport(UIKit)
        guard let textView = activeEditorInputTextView() else { return }
        transform(textView.text ?? "", textView.selectedRange) { replacement in
            guard NSMaxRange(replacement.range) <= textView.textStorage.length else { return }
            textView.textStorage.replaceCharacters(in: replacement.range, with: replacement.text)
            textView.selectedRange = Self.clampedSelection(replacement.selection, textLength: textView.textStorage.length)
            textView.delegate?.textViewDidChange?(textView)
            finalizeMarkdownFormattingMutation(textView.text ?? "")
            textView.becomeFirstResponder()
        }
#endif
    }

    func toggleMarkdownTaskFromPreview(line: Int) {
#if os(macOS)
        // Reading View replaces the editor, so no source editor may exist to take the edit.
        if isMarkdownPreviewReadingViewVisible, let tab = viewModel.selectedTab {
            guard let replacement = MarkdownEditing.toggleTask(in: tab.document.string(), line: line) else { return }
            viewModel.applyTabContentEdit(tabID: tab.id, range: replacement.range, replacement: replacement.text)
            return
        }
#endif
        applyMarkdownEdit { text, _, apply in
            guard let replacement = MarkdownEditing.toggleTask(in: text, line: line) else { return }
            apply((replacement.range, replacement.text, replacement.selection))
        }
    }

    func insertMarkdownImageFiles(_ urls: [URL]) {
        guard !urls.isEmpty else { return }
        let documentID = viewModel.selectedTab?.id
        Task {
            // Large images are read off the main thread so the editor stays responsive.
            let images = await Task.detached(priority: .userInitiated) { () -> [MarkdownImagePayload] in
                urls.compactMap { url in
                    let didAccess = url.startAccessingSecurityScopedResource()
                    defer { if didAccess { url.stopAccessingSecurityScopedResource() } }
                    guard let data = try? Data(contentsOf: url) else { return nil }
                    return MarkdownImagePayload(
                        data: data,
                        fileExtension: url.pathExtension,
                        name: url.deletingPathExtension().lastPathComponent
                    )
                }
            }.value
            // The images belong to the document they were dropped on, not one selected meanwhile.
            guard viewModel.selectedTab?.id == documentID else { return }
            insertMarkdownImages(images)
        }
    }

    /// Saves pasted or dropped images in an `assets` folder next to the saved
    /// Markdown document and inserts image references at the selection.
    func insertMarkdownImages(_ images: [MarkdownImagePayload]) {
        guard !images.isEmpty else { return }
        guard let documentURL = viewModel.selectedTab?.fileURL, documentURL.isFileURL else {
            markdownExportErrorTitle = "Image Not Added"
            markdownPDFExportErrorMessage = NSLocalizedString("Save the document before adding images.", comment: "")
            return
        }
        // Sandboxed builds can write next to the document only inside an opened project folder.
        let scope = projectRootFolderURL.flatMap { root in
            documentURL.standardizedFileURL.path.hasPrefix(root.standardizedFileURL.path + "/") ? root : nil
        }
        let documentID = viewModel.selectedTab?.id
        Task {
            var result = await Self.storeMarkdownImages(images, nextTo: documentURL, accessing: scope)
#if os(macOS)
            if result.references.isEmpty, result.failed,
               let grantedFolder = requestMarkdownImageFolderAccess(for: documentURL) {
                result = await Self.storeMarkdownImages(images, nextTo: documentURL, accessing: grantedFolder)
            }
#endif
            if result.failed {
                markdownExportErrorTitle = "Image Not Added"
                markdownPDFExportErrorMessage = NSLocalizedString(
                    "Couldn't save the image next to the document. Open its folder as a project to allow this.",
                    comment: ""
                )
            }
            guard !result.references.isEmpty, viewModel.selectedTab?.id == documentID else { return }
            let markdown = result.references.joined(separator: "\n")
            applyMarkdownEdit { _, selection, apply in
                let caret = selection.location + (markdown as NSString).length
                apply((selection, markdown, NSRange(location: caret, length: 0)))
            }
        }
    }

    nonisolated private static func storeMarkdownImages(
        _ images: [MarkdownImagePayload],
        nextTo documentURL: URL,
        accessing scope: URL?
    ) async -> (references: [String], failed: Bool) {
        await Task.detached(priority: .userInitiated) {
            MarkdownEditing.storeImages(images, nextTo: documentURL, accessing: scope)
        }.value
    }

#if os(macOS)
    /// Asks for access to the document's folder when the sandbox blocked saving
    /// an image there. The grant lasts until the app quits.
    private func requestMarkdownImageFolderAccess(for documentURL: URL) -> URL? {
        let folder = documentURL.deletingLastPathComponent().standardizedFileURL
        let panel = NSOpenPanel()
        panel.canChooseDirectories = true
        panel.canChooseFiles = false
        panel.allowsMultipleSelection = false
        panel.canCreateDirectories = false
        panel.directoryURL = folder
        panel.message = NSLocalizedString(
            "Allow Neon Vision Editor to save images in the document's folder.",
            comment: "Open panel message when a pasted image needs folder access"
        )
        panel.prompt = NSLocalizedString("Allow", comment: "Open panel button that grants folder access")
        guard panel.runModal() == .OK, let grantedURL = panel.url else { return nil }
        let grantedPath = grantedURL.standardizedFileURL.path
        guard folder.path == grantedPath || folder.path.hasPrefix(grantedPath + "/") else { return nil }
        return grantedURL
    }
#endif

    private func finalizeMarkdownFormattingMutation(_ text: String) {
        // Direct text-storage edits bypass SwiftUI's normal binding update. Keep the document
        // classified as Markdown and force the editor bridge to restore syntax attributes.
        currentContentBinding.wrappedValue = text
        currentLanguageBinding.wrappedValue = "markdown"
        scheduleHighlightRefresh()
    }

    private static func clampedSelection(_ selection: NSRange, textLength: Int) -> NSRange {
        let location = min(max(0, selection.location), textLength)
        let length = min(max(0, selection.length), textLength - location)
        return NSRange(location: location, length: length)
    }

    private func applyMarkdownFormatting(
        _ action: MarkdownFormattingAction,
        text: String,
        selection: NSRange,
        apply: ((range: NSRange, text: String, selection: NSRange)) -> Void
    ) {
        let source = text as NSString
        let location = min(max(0, selection.location), source.length)
        let length = min(max(0, selection.length), source.length - location)
        let range = NSRange(location: location, length: length)
        let selected = source.substring(with: range)

        func replace(_ replacement: String, caretOffset: Int, selectedLength: Int = 0) {
            apply((range, replacement, NSRange(location: location + caretOffset, length: selectedLength)))
        }

        switch action {
        case .bold: wrap(selected, prefix: "**", suffix: "**", replace: replace)
        case .italic: wrap(selected, prefix: "*", suffix: "*", replace: replace)
        case .inlineCode: wrap(selected, prefix: "`", suffix: "`", replace: replace)
        case .link: wrap(selected, prefix: "[", suffix: "](url)", replace: replace)
        case .quote:
            if selected.isEmpty { replace("> ", caretOffset: 2) }
            else { replace(selected.split(separator: "\n", omittingEmptySubsequences: false).map { "> \($0)" }.joined(separator: "\n"), caretOffset: 0, selectedLength: selected.utf16.count + 2) }
        case .codeBlock: wrap(selected, prefix: "```\n", suffix: "\n```", replace: replace)
        case .heading, .heading1, .heading2, .heading3, .heading4, .heading5:
            let level: Int
            switch action {
            case .heading1: level = 1
            case .heading2, .heading: level = 2
            case .heading3: level = 3
            case .heading4: level = 4
            case .heading5: level = 5
            default: level = 2
            }
            guard let replacement = Self.headingReplacement(
                in: source,
                selection: range,
                level: level
            ) else { return }
            apply(replacement)
        case .bulletList: replace("- \(selected)", caretOffset: selected.isEmpty ? 2 : 0, selectedLength: selected.isEmpty ? 0 : selected.utf16.count)
        case .numberedList: replace("1. \(selected)", caretOffset: selected.isEmpty ? 3 : 0, selectedLength: selected.isEmpty ? 0 : selected.utf16.count)
        case .checklist: replace("- [ ] \(selected)", caretOffset: selected.isEmpty ? 6 : 0, selectedLength: selected.isEmpty ? 0 : selected.utf16.count)
        case .divider: replace("---\n", caretOffset: 4)
        case .image: replace("![alt text](url)", caretOffset: 2)
        case .table: replace("| Column | Column |\n| --- | --- |\n| Value | Value |", caretOffset: 2)
        case .toggleTask:
            guard let replacement = MarkdownEditing.toggleTasks(in: text, selection: range) else { return }
            apply((replacement.range, replacement.text, replacement.selection))
        case .formatTable:
            guard let replacement = MarkdownEditing.formatTable(in: text, selection: range) else { return }
            apply((replacement.range, replacement.text, replacement.selection))
        case .insertTableRow, .deleteTableRow, .insertTableColumn, .deleteTableColumn:
            let edit: MarkdownEditing.TableEdit
            switch action {
            case .insertTableRow: edit = .insertRowBelow
            case .deleteTableRow: edit = .deleteRow
            case .insertTableColumn: edit = .insertColumnRight
            default: edit = .deleteColumn
            }
            guard let replacement = MarkdownEditing.editTable(edit, in: text, selection: range) else { return }
            apply((replacement.range, replacement.text, replacement.selection))
        case .renumberList:
            guard let replacement = MarkdownEditing.renumberOrderedList(in: text, at: range.location) else { return }
            apply((replacement.range, replacement.text, replacement.selection))
        case .pasteAsTable, .pasteAsMarkdown, .checkLinks:
            break
        }
    }

    /// Clipboard contents as a Markdown table (delimited rows) or as Markdown
    /// converted from rich text, with a blank line around a table.
    private func markdownFromPasteboard(asTable: Bool) -> String? {
#if os(macOS)
        let pasteboard = NSPasteboard.general
        if asTable {
            guard let text = pasteboard.string(forType: .string) else { return nil }
            return MarkdownEditing.markdownTable(fromDelimitedText: text).map { "\n\($0)\n" }
        }
        if let html = pasteboard.data(forType: .html), let markdown = MarkdownRichTextConversion.markdown(fromHTML: html) {
            return markdown
        }
        if let rtf = pasteboard.data(forType: .rtf), let markdown = MarkdownRichTextConversion.markdown(fromRTF: rtf) {
            return markdown
        }
        return nil
#else
        let pasteboard = UIPasteboard.general
        if asTable {
            guard let text = pasteboard.string else { return nil }
            return MarkdownEditing.markdownTable(fromDelimitedText: text).map { "\n\($0)\n" }
        }
        if let html = pasteboard.data(forPasteboardType: "public.html"),
           let markdown = MarkdownRichTextConversion.markdown(fromHTML: html) {
            return markdown
        }
        if let rtf = pasteboard.data(forPasteboardType: "public.rtf"),
           let markdown = MarkdownRichTextConversion.markdown(fromRTF: rtf) {
            return markdown
        }
        return nil
#endif
    }

    /// Lists links and images whose local file or #heading doesn't exist.
    private func checkMarkdownLinks() {
        let text = currentContent
        let documentURL = viewModel.selectedTab?.fileURL
        let accessURL = projectFolderSecurityURL
        Task {
            let result = await Task.detached(priority: .userInitiated) { () -> (problems: [MarkdownLinkCheck.Problem], canReadFolder: Bool) in
                let didAccess = accessURL?.startAccessingSecurityScopedResource() ?? false
                defer { if didAccess { accessURL?.stopAccessingSecurityScopedResource() } }
                // In the sandbox a document opened on its own may not grant its
                // folder: every sibling would look missing, so check anchors only.
                let folder = documentURL?.deletingLastPathComponent().path
                let canReadFolder = folder.map { (try? FileManager.default.contentsOfDirectory(atPath: $0)) != nil } ?? false
                return (MarkdownLinkCheck.problems(in: text, documentURL: canReadFolder ? documentURL : nil), canReadFolder)
            }.value
            markdownExportErrorTitle = "Check Links"
            markdownPDFExportErrorMessage = Self.markdownLinkCheckMessage(
                result.problems,
                hasDocumentURL: documentURL != nil,
                canReadFolder: result.canReadFolder
            )
        }
    }

    nonisolated static func markdownLinkCheckMessage(
        _ problems: [MarkdownLinkCheck.Problem],
        hasDocumentURL: Bool,
        canReadFolder: Bool = true
    ) -> String {
        let folderNote = hasDocumentURL && !canReadFolder
            ? NSLocalizedString("Links to files weren't checked because the document's folder isn't open. Open the folder as a project to check them too.", comment: "Link check note")
            : nil
        guard !problems.isEmpty else {
            if let folderNote {
                return NSLocalizedString("All #heading links point to existing headings.", comment: "") + "\n" + folderNote
            }
            return hasDocumentURL
                ? NSLocalizedString("All local links and images point to existing files and headings.", comment: "")
                : NSLocalizedString("All #heading links point to existing headings. Save the document to check links to files too.", comment: "")
        }
        let lineFormat = NSLocalizedString("Line %d: %@", comment: "Link check result row")
        let rows = problems.prefix(20).map { problem -> String in
            let reason = problem.kind == .missingFile
                ? NSLocalizedString("file not found", comment: "Link check reason")
                : NSLocalizedString("heading not found", comment: "Link check reason")
            return String(format: lineFormat, problem.line, "\(problem.destination) (\(reason))")
        }
        var message = rows.joined(separator: "\n")
        if problems.count > 20 {
            message += "\n" + String(format: NSLocalizedString("and %d more", comment: "Link check overflow"), problems.count - 20)
        }
        if let folderNote { message += "\n\n" + folderNote }
        return message
    }

    private func wrap(
        _ selected: String,
        prefix: String,
        suffix: String,
        replace: (String, Int, Int) -> Void
    ) {
        let replacement = prefix + selected + suffix
        if selected.isEmpty {
            replace(replacement, prefix.utf16.count, 0)
        } else {
            replace(replacement, prefix.utf16.count, selected.utf16.count)
        }
    }

    private static func headingReplacement(
        in source: NSString,
        selection: NSRange,
        level: Int
    ) -> (range: NSRange, text: String, selection: NSRange)? {
        guard source.length > 0 else {
            let prefix = String(repeating: "#", count: level) + " "
            return (NSRange(location: 0, length: 0), prefix, NSRange(location: prefix.utf16.count, length: 0))
        }

        let safeSelection = clampedSelection(selection, textLength: source.length)
        let firstLineRange = source.lineRange(for: NSRange(location: safeSelection.location, length: 0))
        let affectedRange: NSRange
        if safeSelection.length == 0 {
            affectedRange = firstLineRange
        } else {
            let endLocation = safeSelection.location + safeSelection.length - 1
            affectedRange = NSUnionRange(firstLineRange, source.lineRange(for: NSRange(location: endLocation, length: 0)))
        }

        let prefix = String(repeating: "#", count: level) + " "
        let affectedText = source.substring(with: affectedRange)
        let lines = affectedText.split(separator: "\n", omittingEmptySubsequences: false)
        let replacement = lines.map { line -> String in
            guard !line.isEmpty else { return "" }
            let rawLine = String(line)
            let indentationLength = rawLine.prefix(while: { $0 == " " || $0 == "\t" }).count
            let indentation = String(rawLine.prefix(indentationLength))
            let remainder = String(rawLine.dropFirst(indentationLength))
            let markerCount = remainder.prefix(while: { $0 == "#" }).count
            let content: String
            if (1...6).contains(markerCount),
               remainder.dropFirst(markerCount).first?.isWhitespace == true {
                content = remainder.dropFirst(markerCount).trimmingCharacters(in: .whitespaces)
            } else {
                content = remainder
            }
            return indentation + prefix + content
        }.joined(separator: "\n")

        let replacementLength = (replacement as NSString).length
        let replacementSelection: NSRange
        if safeSelection.length == 0 {
            let indentationLength = (source.substring(with: firstLineRange)
                .prefix(while: { $0 == " " || $0 == "\t" }) as NSString).length
            replacementSelection = NSRange(
                location: affectedRange.location + indentationLength + prefix.utf16.count,
                length: 0
            )
        } else {
            replacementSelection = NSRange(location: affectedRange.location, length: replacementLength)
        }
        return (affectedRange, replacement, replacementSelection)
    }
}
