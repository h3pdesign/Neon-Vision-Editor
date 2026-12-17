import Foundation
import WebKit

/// Local images in the live Markdown preview are served through a custom URL
/// scheme instead of base64 data URLs. The preview HTML stays small, so every
/// incremental update after a keystroke no longer sends all images to WebKit,
/// and large images show without a size limit.
///
/// Only files that the preview renderer resolved next to the open document are
/// registered, so document HTML can't use the scheme to read other files.
nonisolated enum MarkdownPreviewAssets {
    static let scheme = "nve-preview-asset"
    private static let host = "local"
    private static let maximumRegisteredCount = 4096

    private struct Registration {
        let accessURL: URL?
        var lastUse: UInt64
    }

    private struct Registry {
        var entries: [String: Registration] = [:]
        var clock: UInt64 = 0
    }

    private static let registry = NVELock(Registry())

    /// The scheme URL for a resolved local image. The version query changes with
    /// the file, so WebKit reloads an image that was edited on disk.
    static func url(for fileURL: URL, accessing accessURL: URL?) -> String? {
        let path = fileURL.standardizedFileURL.path
        guard let values = try? fileURL.resourceValues(forKeys: [.contentModificationDateKey, .fileSizeKey]),
              let fileSize = values.fileSize else { return nil }
        registry.withLock { registry in
            registry.clock += 1
            // Every render re-registers the images it shows, so evicting the least
            // recently rendered path keeps the URLs of open previews valid.
            if registry.entries[path] == nil, registry.entries.count >= maximumRegisteredCount,
               let oldest = registry.entries.min(by: { $0.value.lastUse < $1.value.lastUse })?.key {
                registry.entries[oldest] = nil
            }
            registry.entries[path] = Registration(accessURL: accessURL, lastUse: registry.clock)
        }
        var components = URLComponents()
        components.scheme = scheme
        components.host = host
        components.path = path
        let modified = Int((values.contentModificationDate?.timeIntervalSince1970 ?? 0) * 1000)
        components.queryItems = [URLQueryItem(name: "v", value: "\(modified)-\(fileSize)")]
        return components.url?.absoluteString
    }

    /// The registered file for a scheme request, or nil for anything else.
    static func registeredFile(for url: URL) -> (fileURL: URL, accessURL: URL?)? {
        guard url.scheme?.lowercased() == scheme,
              url.host?.lowercased() == host,
              let path = URLComponents(url: url, resolvingAgainstBaseURL: false)?.path,
              !path.isEmpty else { return nil }
        guard let registration = registry.withLock({ $0.entries[path] }) else { return nil }
        return (URL(fileURLWithPath: path), registration.accessURL)
    }

    static func read(_ fileURL: URL, accessing accessURL: URL?) -> Data? {
        let didAccessScope = accessURL?.startAccessingSecurityScopedResource() ?? false
        defer { if didAccessScope { accessURL?.stopAccessingSecurityScopedResource() } }
        return try? Data(contentsOf: fileURL, options: [.mappedIfSafe])
    }

    static func mimeType(forPathExtension pathExtension: String) -> String? {
        switch pathExtension.lowercased() {
        case "svg": return "image/svg+xml"
        case "png": return "image/png"
        case "jpg", "jpeg": return "image/jpeg"
        case "gif": return "image/gif"
        case "webp": return "image/webp"
        case "avif": return "image/avif"
        case "heic", "heif": return "image/heic"
        default: return nil
        }
    }
}

/// Serves registered preview images. Reads happen off the main thread.
@MainActor
final class MarkdownPreviewAssetSchemeHandler: NSObject, WKURLSchemeHandler {
    static let shared = MarkdownPreviewAssetSchemeHandler()

    private var stoppedTasks: Set<ObjectIdentifier> = []

    func webView(_ webView: WKWebView, start urlSchemeTask: any WKURLSchemeTask) {
        guard let url = urlSchemeTask.request.url,
              let file = MarkdownPreviewAssets.registeredFile(for: url),
              let mimeType = MarkdownPreviewAssets.mimeType(forPathExtension: file.fileURL.pathExtension) else {
            urlSchemeTask.didFailWithError(URLError(.fileDoesNotExist))
            return
        }
        let identifier = ObjectIdentifier(urlSchemeTask)
        Task {
            let data = await Task.detached(priority: .userInitiated) {
                MarkdownPreviewAssets.read(file.fileURL, accessing: file.accessURL)
            }.value
            guard stoppedTasks.remove(identifier) == nil else { return }
            guard let data else {
                urlSchemeTask.didFailWithError(URLError(.fileDoesNotExist))
                return
            }
            let response = URLResponse(
                url: url,
                mimeType: mimeType,
                expectedContentLength: data.count,
                textEncodingName: nil
            )
            urlSchemeTask.didReceive(response)
            urlSchemeTask.didReceive(data)
            urlSchemeTask.didFinish()
        }
    }

    func webView(_ webView: WKWebView, stop urlSchemeTask: any WKURLSchemeTask) {
        stoppedTasks.insert(ObjectIdentifier(urlSchemeTask))
    }
}
