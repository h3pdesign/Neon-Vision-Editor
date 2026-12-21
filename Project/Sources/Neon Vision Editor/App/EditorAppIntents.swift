import AppIntents
import Foundation

// App Intents for the Shortcuts app, Spotlight and Siri.
//
// The intent type names, parameter names and App Shortcut phrases are a public
// contract: saved shortcuts replay an intent by its type name. Add new ones;
// do not rename or remove shipped ones.

enum EditorIntentError: Error, CustomLocalizedStringResourceConvertible {
    case invalidJSON(String)
    case noEditorWindow
    case unreadableFile

    var localizedStringResource: LocalizedStringResource {
        switch self {
        case .invalidJSON(let reason): return "The text is not valid JSON: \(reason)"
        case .noEditorWindow: return "Neon Vision Editor could not open an editor window."
        case .unreadableFile: return "Neon Vision Editor could not read the file."
        }
    }
}

/// Pretty-prints or minifies JSON without opening the app.
struct FormatJSONIntent: AppIntent {
    static let title: LocalizedStringResource = "Format JSON"
    static let description = IntentDescription(
        "Formats JSON text with indentation, or combines it into one line."
    )

    @Parameter(title: "JSON", inputOptions: String.IntentInputOptions(multiline: true))
    var text: String

    @Parameter(title: "One Line", default: false)
    var minify: Bool

    static var parameterSummary: some ParameterSummary {
        Summary("Format \(\.$text) as JSON") {
            \.$minify
        }
    }

    func perform() async throws -> some ReturnsValue<String> {
        do {
            let output = try JSONPreviewDocument.formattedText(text, prettyPrinted: !minify)
            return .result(value: output)
        } catch {
            throw EditorIntentError.invalidJSON(error.localizedDescription)
        }
    }
}

#if os(macOS)
import AppKit

/// Opens text in a new, unsaved editor tab.
struct NewTabWithTextIntent: AppIntent {
    static let title: LocalizedStringResource = "New Tab with Text"
    static let description = IntentDescription("Opens text in a new, unsaved Neon Vision Editor tab.")
    static let openAppWhenRun = true

    @Parameter(
        title: "Text",
        inputOptions: String.IntentInputOptions(multiline: true),
        requestValueDialog: "What text should the new tab have?"
    )
    var text: String

    static var parameterSummary: some ParameterSummary {
        Summary("Open \(\.$text) in a new tab")
    }

    @MainActor
    func perform() async throws -> some IntentResult {
        guard let delegate = AppDelegate.current else { throw EditorIntentError.noEditorWindow }
        delegate.openUntitledText(text)
        return .result()
    }
}

/// Opens files in the editor, or a folder as the project.
struct OpenInEditorIntent: AppIntent {
    static let title: LocalizedStringResource = "Open in Neon Vision Editor"
    static let description = IntentDescription(
        "Opens files in Neon Vision Editor. A folder opens as the project."
    )
    static let openAppWhenRun = true

    @Parameter(title: "Files")
    var files: [IntentFile]

    static var parameterSummary: some ParameterSummary {
        Summary("Open \(\.$files) in Neon Vision Editor")
    }

    @MainActor
    func perform() async throws -> some IntentResult {
        guard let delegate = AppDelegate.current else { throw EditorIntentError.noEditorWindow }
        var urls: [URL] = []
        for file in files {
            if let url = file.fileURL {
                // Shortcuts hands over security-scoped URLs; keep access for
                // the open, which reads the file after this returns.
                _ = url.startAccessingSecurityScopedResource()
                urls.append(url)
            } else if let text = String(data: file.data, encoding: .utf8) {
                // A file without a location (for example from another action)
                // still opens, as an unsaved tab.
                delegate.openUntitledText(text)
            } else {
                throw EditorIntentError.unreadableFile
            }
        }
        if !urls.isEmpty {
            delegate.handleExternalOpenURLs(urls)
        }
        return .result()
    }
}

struct EditorAppShortcuts: AppShortcutsProvider {
    static var appShortcuts: [AppShortcut] {
        AppShortcut(
            intent: NewTabWithTextIntent(),
            phrases: [
                "New tab in \(.applicationName)",
                "Paste into a new \(.applicationName) tab"
            ],
            shortTitle: "New Tab with Text",
            systemImageName: "doc.badge.plus"
        )
        AppShortcut(
            intent: OpenInEditorIntent(),
            phrases: ["Open files in \(.applicationName)"],
            shortTitle: "Open Files",
            systemImageName: "folder"
        )
        AppShortcut(
            intent: FormatJSONIntent(),
            phrases: ["Format JSON with \(.applicationName)"],
            shortTitle: "Format JSON",
            systemImageName: "curlybraces"
        )
    }
}
#else
struct EditorAppShortcuts: AppShortcutsProvider {
    static var appShortcuts: [AppShortcut] {
        AppShortcut(
            intent: FormatJSONIntent(),
            phrases: ["Format JSON with \(.applicationName)"],
            shortTitle: "Format JSON",
            systemImageName: "curlybraces"
        )
    }
}
#endif
