import SwiftUI
import WebKit

#if os(macOS)
import AppKit
#elseif os(iOS) || os(visionOS)
import UIKit
#endif

#if os(macOS)


// MARK: - Types

@MainActor
struct MarkdownPreviewWebView: NSViewRepresentable {
    let html: String
    var baseURL: URL?
    var allowsContentJavaScript: Bool = false
    var documentID: UUID?
    var documentURL: URL? = nil
    var synchronizedScrollFraction: CGFloat? = nil

    func makeCoordinator() -> Coordinator {
        Coordinator()
    }

    func makeNSView(context: Context) -> WKWebView {
        let webView = makeConfiguredWebView(allowsContentJavaScript: allowsContentJavaScript, scrollMessageHandler: context.coordinator)
        webView.wantsLayer = true
        webView.layer?.backgroundColor = NSColor.clear.cgColor
        webView.navigationDelegate = context.coordinator
        context.coordinator.loadedHTML = html
        context.coordinator.loadedBaseURL = baseURL
        context.coordinator.loadedDocumentID = documentID
        context.coordinator.canPatchContent = !allowsContentJavaScript
        webView.loadHTMLString(html, baseURL: baseURL)
        applyMacOverlayScrollerStyle(in: webView)
        DispatchQueue.main.async {
            applyMacOverlayScrollerStyle(in: webView)
        }
        context.coordinator.lastHTML = html
        context.coordinator.lastBaseURL = baseURL
        context.coordinator.documentID = documentID
        context.coordinator.documentURL = documentURL
        context.coordinator.updateSynchronizedScroll(webView: webView, fraction: synchronizedScrollFraction)
        return webView
    }

    func updateNSView(_ webView: WKWebView, context: Context) {
        let documentChanged = context.coordinator.documentID != documentID
        let policyChanged = webView.configuration.defaultWebpagePreferences.allowsContentJavaScript != allowsContentJavaScript
        webView.configuration.defaultWebpagePreferences.allowsContentJavaScript = allowsContentJavaScript
        context.coordinator.canPatchContent = !allowsContentJavaScript && !policyChanged
        applyMacOverlayScrollerStyle(in: webView)
        context.coordinator.documentID = documentID
        context.coordinator.documentURL = documentURL
        context.coordinator.updateSynchronizedScroll(webView: webView, fraction: synchronizedScrollFraction)
        guard documentChanged || policyChanged || context.coordinator.lastHTML != html || context.coordinator.lastBaseURL != baseURL else { return }
        context.coordinator.scheduleReloadPreservingScroll(webView: webView, html: html, baseURL: baseURL)
        context.coordinator.lastHTML = html
        context.coordinator.lastBaseURL = baseURL
    }

    @MainActor
    final class Coordinator: NSObject, WKNavigationDelegate, WKScriptMessageHandler {
        var lastHTML: String = ""
        var lastBaseURL: URL?
        var loadedHTML = ""
        var loadedBaseURL: URL?
        var loadedDocumentID: UUID?
        var isLoaded = false
        var canPatchContent = true
        private var pendingReload: DispatchWorkItem?
        private var reloadGeneration: Int = 0
        private let reloadCoalescingDelay: TimeInterval = 0.06
        private var pendingSynchronizedScrollFraction: CGFloat?
        private var lastAppliedSynchronizedScrollFraction: CGFloat?

        func updateSynchronizedScroll(webView: WKWebView, fraction: CGFloat?) {
            pendingSynchronizedScrollFraction = fraction.map { min(max($0, 0), 1) }
            guard let fraction = pendingSynchronizedScrollFraction,
                  lastAppliedSynchronizedScrollFraction.map({ abs($0 - fraction) > 0.001 }) ?? true else { return }
            let script = "(() => { const max = Math.max(0, document.documentElement.scrollHeight - window.innerHeight); window.__nveApplyingSynchronizedScroll = true; window.scrollTo({ top: max * \(fraction), left: 0, behavior: 'auto' }); requestAnimationFrame(() => { window.__nveApplyingSynchronizedScroll = false; }); })();"
            webView.evaluateJavaScript(script, completionHandler: nil)
            lastAppliedSynchronizedScrollFraction = fraction
        }

        var documentID: UUID?
        var documentURL: URL?

        func userContentController(_ userContentController: WKUserContentController, didReceive message: WKScriptMessage) {
            if handleMarkdownPreviewCodeCopyMessage(message) { return }
            if handleMarkdownPreviewTaskToggleMessage(message, documentID: documentID) { return }
            guard message.name == Self.scrollMessageName,
                  let payload = message.body as? [String: Any],
                  let fraction = payload["fraction"] as? Double,
                  let documentID else { return }
            NotificationCenter.default.post(
                name: .markdownPreviewViewportDidChange,
                object: nil,
                userInfo: [
                    EditorCommandUserInfo.documentID: documentID.uuidString,
                    EditorCommandUserInfo.viewportTopFraction: min(max(fraction, 0), 1)
                ]
            )
        }

        private static let scrollMessageName = "nvePreviewScroll"

        func scheduleReloadPreservingScroll(webView: WKWebView, html: String, baseURL: URL?) {
            EditorPerformanceMonitor.shared.markPreviewReloadScheduled(coalesced: pendingReload != nil)
            pendingReload?.cancel()
            reloadGeneration &+= 1
            let generation = reloadGeneration
            let workItem = DispatchWorkItem { [weak self, weak webView] in
                guard let self, let webView, self.reloadGeneration == generation else { return }
                self.reloadPreservingScroll(webView: webView, html: html, baseURL: baseURL, generation: generation)
                self.pendingReload = nil
            }
            pendingReload = workItem
            DispatchQueue.main.asyncAfter(deadline: .now() + reloadCoalescingDelay, execute: workItem)
        }

        func reloadPreservingScroll(webView: WKWebView, html: String, baseURL: URL?, generation: Int) {
            if canPatchContent, isLoaded, loadedBaseURL == baseURL,
               loadedDocumentID == documentID,
               let script = MarkdownPreviewContentUpdate.script(from: loadedHTML, to: html) {
                webView.evaluateJavaScript(script) { [weak self, weak webView] value, error in
                    guard let self, let webView, self.reloadGeneration == generation else { return }
                    if error == nil, value as? Bool == true {
                        self.loadedHTML = html
                        self.lastAppliedSynchronizedScrollFraction = nil
                        self.updateSynchronizedScroll(webView: webView, fraction: self.pendingSynchronizedScrollFraction)
                        MarkdownPreviewPendingFragment.apply(in: webView, documentURL: self.documentURL)
                    } else {
                        self.loadFullPreview(webView: webView, html: html, baseURL: baseURL, generation: generation)
                    }
                }
                return
            }
            loadFullPreview(webView: webView, html: html, baseURL: baseURL, generation: generation)
        }

        private func loadFullPreview(webView: WKWebView, html: String, baseURL: URL?, generation: Int) {
            let capture = "(() => { const max = Math.max(1, document.documentElement.scrollHeight - window.innerHeight); return window.scrollY / max; })();"
            webView.evaluateJavaScript(capture) { [weak self, weak webView] value, _ in
                guard let self, let webView, self.reloadGeneration == generation else { return }
                let ratio = value as? Double ?? 0
                EditorPerformanceMonitor.shared.markPreviewReloadExecuted()
                self.isLoaded = false
                self.loadedHTML = html
                self.loadedBaseURL = baseURL
                self.loadedDocumentID = self.documentID
                webView.loadHTMLString(html, baseURL: baseURL)
                let clamped = min(1.0, max(0.0, ratio))
                DispatchQueue.main.asyncAfter(deadline: .now() + 0.06) { [weak self, weak webView] in
                    guard let self, let webView, self.reloadGeneration == generation else { return }
                    let restore = "(() => { const max = Math.max(0, document.documentElement.scrollHeight - window.innerHeight); window.__nveApplyingSynchronizedScroll = true; window.scrollTo({ top: max * \(clamped), left: 0, behavior: 'auto' }); requestAnimationFrame(() => { window.__nveApplyingSynchronizedScroll = false; }); })();"
                    webView.evaluateJavaScript(restore, completionHandler: nil)
                    self.lastAppliedSynchronizedScrollFraction = nil
                    self.updateSynchronizedScroll(webView: webView, fraction: self.pendingSynchronizedScrollFraction)
                }
            }
        }

        func webView(
            _ webView: WKWebView,
            decidePolicyFor navigationAction: WKNavigationAction,
            decisionHandler: @escaping @MainActor @Sendable (WKNavigationActionPolicy) -> Void
        ) {
            if navigationAction.navigationType == .linkActivated,
               let url = navigationAction.request.url,
               Self.isExternalHTTPURL(url) {
                Task { @MainActor in
                    openExternalPreviewURL(url)
                }
                decisionHandler(.cancel)
                return
            }
            if navigationAction.navigationType == .linkActivated,
               let url = navigationAction.request.url {
                handleMarkdownPreviewLocalLink(url, in: webView, documentID: documentID)
                decisionHandler(.cancel)
                return
            }
            guard navigationAction.navigationType == .other,
                  let url = navigationAction.request.url,
                  isSafePreviewNavigationURL(url, relativeTo: lastBaseURL) else {
                decisionHandler(.cancel)
                return
            }
            decisionHandler(.allow)
        }

        func webView(_ webView: WKWebView, didFinish navigation: WKNavigation!) {
            isLoaded = true
            applyMacOverlayScrollerStyle(in: webView)
            lastAppliedSynchronizedScrollFraction = nil
            updateSynchronizedScroll(webView: webView, fraction: pendingSynchronizedScrollFraction)
            // After the scroll position restore of a full reload.
            let documentURL = self.documentURL
            DispatchQueue.main.asyncAfter(deadline: .now() + 0.15) { [weak webView] in
                guard let webView else { return }
                MarkdownPreviewPendingFragment.apply(in: webView, documentURL: documentURL)
            }
        }

        private static func isExternalHTTPURL(_ url: URL) -> Bool {
            let scheme = url.scheme?.lowercased()
            return scheme == "http" || scheme == "https"
        }
    }
}
#elseif os(iOS) || os(visionOS)
@MainActor
struct MarkdownPreviewWebView: UIViewRepresentable {
    let html: String
    var baseURL: URL?
    var allowsContentJavaScript: Bool = false
    var documentID: UUID?
    var documentURL: URL? = nil
    var synchronizedScrollFraction: CGFloat? = nil

    func makeCoordinator() -> Coordinator {
        Coordinator()
    }

    func makeUIView(context: Context) -> WKWebView {
        let webView = makeConfiguredWebView(allowsContentJavaScript: allowsContentJavaScript, scrollMessageHandler: context.coordinator)
        webView.navigationDelegate = context.coordinator
        context.coordinator.loadedHTML = html
        context.coordinator.loadedBaseURL = baseURL
        context.coordinator.loadedDocumentID = documentID
        context.coordinator.canPatchContent = !allowsContentJavaScript
        webView.loadHTMLString(html, baseURL: baseURL)
        context.coordinator.lastHTML = html
        context.coordinator.lastBaseURL = baseURL
        context.coordinator.documentID = documentID
        context.coordinator.documentURL = documentURL
        context.coordinator.updateSynchronizedScroll(webView: webView, fraction: synchronizedScrollFraction)
        return webView
    }

    func updateUIView(_ webView: WKWebView, context: Context) {
        let documentChanged = context.coordinator.documentID != documentID
        let policyChanged = webView.configuration.defaultWebpagePreferences.allowsContentJavaScript != allowsContentJavaScript
        webView.configuration.defaultWebpagePreferences.allowsContentJavaScript = allowsContentJavaScript
        context.coordinator.canPatchContent = !allowsContentJavaScript && !policyChanged
        context.coordinator.documentID = documentID
        context.coordinator.documentURL = documentURL
        context.coordinator.updateSynchronizedScroll(webView: webView, fraction: synchronizedScrollFraction)
        guard documentChanged || policyChanged || context.coordinator.lastHTML != html || context.coordinator.lastBaseURL != baseURL else { return }
        context.coordinator.scheduleReloadPreservingScroll(webView: webView, html: html, baseURL: baseURL)
        context.coordinator.lastHTML = html
        context.coordinator.lastBaseURL = baseURL
    }

    @MainActor
    final class Coordinator: NSObject, WKNavigationDelegate, WKScriptMessageHandler {
        var lastHTML: String = ""
        var lastBaseURL: URL?
        var loadedHTML = ""
        var loadedBaseURL: URL?
        var loadedDocumentID: UUID?
        var isLoaded = false
        var canPatchContent = true
        private var pendingReload: DispatchWorkItem?
        private var reloadGeneration: Int = 0
        private let reloadCoalescingDelay: TimeInterval = 0.06
        private var pendingSynchronizedScrollFraction: CGFloat?
        private var lastAppliedSynchronizedScrollFraction: CGFloat?

        func updateSynchronizedScroll(webView: WKWebView, fraction: CGFloat?) {
            pendingSynchronizedScrollFraction = fraction.map { min(max($0, 0), 1) }
            guard let fraction = pendingSynchronizedScrollFraction,
                  lastAppliedSynchronizedScrollFraction.map({ abs($0 - fraction) > 0.001 }) ?? true else { return }
            let script = "(() => { const max = Math.max(0, document.documentElement.scrollHeight - window.innerHeight); window.__nveApplyingSynchronizedScroll = true; window.scrollTo({ top: max * \(fraction), left: 0, behavior: 'auto' }); requestAnimationFrame(() => { window.__nveApplyingSynchronizedScroll = false; }); })();"
            webView.evaluateJavaScript(script, completionHandler: nil)
            lastAppliedSynchronizedScrollFraction = fraction
        }

        var documentID: UUID?
        var documentURL: URL?

        func userContentController(_ userContentController: WKUserContentController, didReceive message: WKScriptMessage) {
            if handleMarkdownPreviewCodeCopyMessage(message) { return }
            if handleMarkdownPreviewTaskToggleMessage(message, documentID: documentID) { return }
            guard message.name == Self.scrollMessageName,
                  let payload = message.body as? [String: Any],
                  let fraction = payload["fraction"] as? Double,
                  let documentID else { return }
            NotificationCenter.default.post(
                name: .markdownPreviewViewportDidChange,
                object: nil,
                userInfo: [
                    EditorCommandUserInfo.documentID: documentID.uuidString,
                    EditorCommandUserInfo.viewportTopFraction: min(max(fraction, 0), 1)
                ]
            )
        }

        private static let scrollMessageName = "nvePreviewScroll"

        func scheduleReloadPreservingScroll(webView: WKWebView, html: String, baseURL: URL?) {
            EditorPerformanceMonitor.shared.markPreviewReloadScheduled(coalesced: pendingReload != nil)
            pendingReload?.cancel()
            reloadGeneration &+= 1
            let generation = reloadGeneration
            let workItem = DispatchWorkItem { [weak self, weak webView] in
                guard let self, let webView, self.reloadGeneration == generation else { return }
                self.reloadPreservingScroll(webView: webView, html: html, baseURL: baseURL, generation: generation)
                self.pendingReload = nil
            }
            pendingReload = workItem
            DispatchQueue.main.asyncAfter(deadline: .now() + reloadCoalescingDelay, execute: workItem)
        }

        func reloadPreservingScroll(webView: WKWebView, html: String, baseURL: URL?, generation: Int) {
            if canPatchContent, isLoaded, loadedBaseURL == baseURL,
               loadedDocumentID == documentID,
               let script = MarkdownPreviewContentUpdate.script(from: loadedHTML, to: html) {
                webView.evaluateJavaScript(script) { [weak self, weak webView] value, error in
                    guard let self, let webView, self.reloadGeneration == generation else { return }
                    if error == nil, value as? Bool == true {
                        self.loadedHTML = html
                        self.lastAppliedSynchronizedScrollFraction = nil
                        self.updateSynchronizedScroll(webView: webView, fraction: self.pendingSynchronizedScrollFraction)
                        MarkdownPreviewPendingFragment.apply(in: webView, documentURL: self.documentURL)
                    } else {
                        self.loadFullPreview(webView: webView, html: html, baseURL: baseURL, generation: generation)
                    }
                }
                return
            }
            loadFullPreview(webView: webView, html: html, baseURL: baseURL, generation: generation)
        }

        private func loadFullPreview(webView: WKWebView, html: String, baseURL: URL?, generation: Int) {
            let capture = "(() => { const max = Math.max(1, document.documentElement.scrollHeight - window.innerHeight); return window.scrollY / max; })();"
            webView.evaluateJavaScript(capture) { [weak self, weak webView] value, _ in
                guard let self, let webView, self.reloadGeneration == generation else { return }
                let ratio = value as? Double ?? 0
                EditorPerformanceMonitor.shared.markPreviewReloadExecuted()
                self.isLoaded = false
                self.loadedHTML = html
                self.loadedBaseURL = baseURL
                self.loadedDocumentID = self.documentID
                webView.loadHTMLString(html, baseURL: baseURL)
                let clamped = min(1.0, max(0.0, ratio))
                DispatchQueue.main.asyncAfter(deadline: .now() + 0.06) { [weak self, weak webView] in
                    guard let self, let webView, self.reloadGeneration == generation else { return }
                    let restore = "(() => { const max = Math.max(0, document.documentElement.scrollHeight - window.innerHeight); window.__nveApplyingSynchronizedScroll = true; window.scrollTo({ top: max * \(clamped), left: 0, behavior: 'auto' }); requestAnimationFrame(() => { window.__nveApplyingSynchronizedScroll = false; }); })();"
                    webView.evaluateJavaScript(restore, completionHandler: nil)
                    self.lastAppliedSynchronizedScrollFraction = nil
                    self.updateSynchronizedScroll(webView: webView, fraction: self.pendingSynchronizedScrollFraction)
                }
            }
        }

        func webView(_ webView: WKWebView, didFinish navigation: WKNavigation!) {
            isLoaded = true
            lastAppliedSynchronizedScrollFraction = nil
            updateSynchronizedScroll(webView: webView, fraction: pendingSynchronizedScrollFraction)
            // After the scroll position restore of a full reload.
            let documentURL = self.documentURL
            DispatchQueue.main.asyncAfter(deadline: .now() + 0.15) { [weak webView] in
                guard let webView else { return }
                MarkdownPreviewPendingFragment.apply(in: webView, documentURL: documentURL)
            }
        }

        func webView(
            _ webView: WKWebView,
            decidePolicyFor navigationAction: WKNavigationAction,
            decisionHandler: @escaping @MainActor @Sendable (WKNavigationActionPolicy) -> Void
        ) {
            if navigationAction.navigationType == .linkActivated,
               let url = navigationAction.request.url,
               Self.isExternalHTTPURL(url) {
                Task { @MainActor in
                    openExternalPreviewURL(url)
                }
                decisionHandler(.cancel)
                return
            }
            if navigationAction.navigationType == .linkActivated,
               let url = navigationAction.request.url {
                handleMarkdownPreviewLocalLink(url, in: webView, documentID: documentID)
                decisionHandler(.cancel)
                return
            }
            guard navigationAction.navigationType == .other,
                  let url = navigationAction.request.url,
                  isSafePreviewNavigationURL(url, relativeTo: lastBaseURL) else {
                decisionHandler(.cancel)
                return
            }
            decisionHandler(.allow)
        }

        private static func isExternalHTTPURL(_ url: URL) -> Bool {
            let scheme = url.scheme?.lowercased()
            return scheme == "http" || scheme == "https"
        }
    }
}
#endif

private func isSafePreviewNavigationURL(_ url: URL, relativeTo baseURL: URL?) -> Bool {
    if url.scheme?.lowercased() == "about" {
        return url.absoluteString == "about:blank"
    }
    guard url.isFileURL, let baseURL, baseURL.isFileURL else { return false }
    let basePath = baseURL.standardizedFileURL.path.hasSuffix("/")
        ? baseURL.standardizedFileURL.path
        : baseURL.standardizedFileURL.path + "/"
    let standardizedURLPath = url.standardizedFileURL.path
    let standardizedBasePath = baseURL.standardizedFileURL.path
    return standardizedURLPath == standardizedBasePath || standardizedURLPath.hasPrefix(basePath)
}

@MainActor
private func makeConfiguredWebView(
    allowsContentJavaScript: Bool,
    scrollMessageHandler: WKScriptMessageHandler? = nil
) -> WKWebView {
    let configuration = WKWebViewConfiguration()
    configuration.websiteDataStore = .nonPersistent()
    configuration.defaultWebpagePreferences.allowsContentJavaScript = allowsContentJavaScript
    configuration.setURLSchemeHandler(MarkdownPreviewAssetSchemeHandler.shared, forURLScheme: MarkdownPreviewAssets.scheme)
    if let scrollMessageHandler {
        configuration.userContentController.add(scrollMessageHandler, name: "nvePreviewScroll")
        configuration.userContentController.addUserScript(
            WKUserScript(
                source: """
                (() => {
                  let lastFraction = -1;
                  let postScroll = () => {
                    const max = Math.max(1, document.documentElement.scrollHeight - window.innerHeight);
                    const fraction = Math.min(1, Math.max(0, window.scrollY / max));
                    if (window.__nveApplyingSynchronizedScroll) {
                      lastFraction = fraction;
                      return;
                    }
                    if (Math.abs(fraction - lastFraction) > 0.002) {
                      lastFraction = fraction;
                      window.webkit.messageHandlers.nvePreviewScroll.postMessage({ fraction });
                    }
                  };
                  window.addEventListener('scroll', postScroll, { passive: true });
                  window.addEventListener('load', postScroll, { once: true });
                })();
                """,
                injectionTime: .atDocumentEnd,
                forMainFrameOnly: true
            )
        )
    }
    if let scrollMessageHandler {
        installMarkdownPreviewCodeCopyBridge(in: configuration.userContentController, handler: scrollMessageHandler)
        installMarkdownPreviewTaskToggleBridge(in: configuration.userContentController, handler: scrollMessageHandler)
    }
#if os(macOS)
    configuration.userContentController.addUserScript(makeMacPreviewOverlayScrollerUserScript())
#endif
    let webView = WKWebView(frame: .zero, configuration: configuration)
#if os(macOS)
    webView.setValue(false, forKey: "drawsBackground")
    applyMacOverlayScrollerStyle(in: webView)
#else
    webView.isOpaque = false
    webView.backgroundColor = .clear
    webView.scrollView.backgroundColor = .clear
    webView.scrollView.alwaysBounceHorizontal = false
    webView.scrollView.showsHorizontalScrollIndicator = false
#endif
    webView.allowsBackForwardNavigationGestures = false
#if os(iOS) || os(visionOS)
    webView.scrollView.contentInsetAdjustmentBehavior = .never
#endif
    return webView
}

#if os(macOS)
@MainActor
func makeMacPreviewOverlayScrollerUserScript() -> WKUserScript {
    WKUserScript(
        source: """
        (() => {
          const styleID = 'nve-overlay-scrollbars';
          if (!document.getElementById(styleID)) {
            const style = document.createElement('style');
            style.id = styleID;
            style.textContent = `
              *::-webkit-scrollbar {
                width: 8px;
                height: 8px;
              }
              *::-webkit-scrollbar-track,
              *::-webkit-scrollbar-corner {
                background: transparent;
              }
              *::-webkit-scrollbar-thumb {
                background-color: transparent;
                background-clip: padding-box;
                border: 2px solid transparent;
                border-radius: 999px;
              }
              html.nve-scroll-active *::-webkit-scrollbar-thumb,
              html.nve-scroll-active::-webkit-scrollbar-thumb {
                background-color: rgba(128, 128, 128, 0.72);
              }
            `;
            (document.head || document.documentElement).appendChild(style);
          }

          let hideTask;
          const showOverlayScroller = () => {
            document.documentElement.classList.add('nve-scroll-active');
            clearTimeout(hideTask);
            hideTask = setTimeout(() => {
              document.documentElement.classList.remove('nve-scroll-active');
            }, 850);
          };
          window.addEventListener('scroll', showOverlayScroller, { capture: true, passive: true });
        })();
        """,
        injectionTime: .atDocumentStart,
        forMainFrameOnly: false
    )
}
#endif

let markdownPreviewCodeCopyMessageName = "nvePreviewCopyCode"

/// The Markdown preview runs with page JavaScript disabled, so the code block
/// Handles a clicked non-web link without navigating the preview: in-page
/// anchors scroll to their heading or footnote, and local files are offered to
/// the editor, which opens supported documents in a tab.
@MainActor
func handleMarkdownPreviewLocalLink(_ url: URL, in webView: WKWebView, documentID: UUID?) {
    if let fragment = markdownPreviewInPageFragment(of: url, documentURL: webView.url) {
        scrollMarkdownPreview(webView, toFragment: fragment, completion: nil)
        return
    }
    guard url.isFileURL, !url.hasDirectoryPath else { return }
    var userInfo: [String: Any] = [EditorCommandUserInfo.fileURL: url]
    if let documentID {
        userInfo[EditorCommandUserInfo.documentID] = documentID.uuidString
    }
    NotificationCenter.default.post(name: .markdownPreviewOpenLocalDocument, object: nil, userInfo: userInfo)
}

/// Scrolls to the element whose id or name is `fragment`; reports whether it exists.
@MainActor
func scrollMarkdownPreview(
    _ webView: WKWebView,
    toFragment fragment: String,
    completion: (@MainActor @Sendable (Bool) -> Void)?
) {
    guard let data = try? JSONSerialization.data(withJSONObject: [fragment]),
          let encoded = String(data: data, encoding: .utf8) else {
        completion?(false)
        return
    }
    let script = "(() => { const id = \(encoded)[0]; const target = document.getElementById(id) || document.getElementsByName(id)[0]; if (target) { target.scrollIntoView({ block: 'start' }); } return !!target; })();"
    webView.evaluateJavaScript(script) { value, _ in
        completion?(value as? Bool == true)
    }
}

/// A `#heading` from a link such as `other.md#setup`, shown once the linked
/// document's preview has loaded. Kept briefly, since the document may still be loading.
@MainActor
enum MarkdownPreviewPendingFragment {
    private static var entries: [String: (fragment: String, date: Date)] = [:]
    private static let lifetime: TimeInterval = 15

    static func set(_ fragment: String, for fileURL: URL) {
        entries[fileURL.standardizedFileURL.path] = (fragment, Date())
    }

    static func apply(in webView: WKWebView, documentURL: URL?) {
        guard let documentURL, !entries.isEmpty else { return }
        let key = documentURL.standardizedFileURL.path
        guard let entry = entries[key] else { return }
        guard Date().timeIntervalSince(entry.date) < lifetime else {
            entries[key] = nil
            return
        }
        scrollMarkdownPreview(webView, toFragment: entry.fragment) { found in
            if found { entries[key] = nil }
        }
    }
}

/// The decoded fragment when `url` points into the loaded preview document.
nonisolated func markdownPreviewInPageFragment(of url: URL, documentURL: URL?) -> String? {
    guard let components = URLComponents(url: url, resolvingAgainstBaseURL: true),
          let fragment = components.fragment, !fragment.isEmpty else { return nil }
    func withoutFragment(_ value: URL?) -> String? {
        guard let value else { return nil }
        return value.absoluteString.components(separatedBy: "#").first
    }
    let target = withoutFragment(url)
    if url.scheme?.lowercased() == "about" || target == withoutFragment(documentURL) || url.hasDirectoryPath {
        return fragment
    }
    return nil
}

let markdownPreviewTaskToggleMessageName = "nvePreviewToggleTask"

/// Task checkboxes stay disabled and inert for document content. This app-owned
/// script runs in an isolated world and reports a click on a checkbox together
/// with the task's source line, so the editor can toggle it.
@MainActor
func installMarkdownPreviewTaskToggleBridge(in controller: WKUserContentController, handler: WKScriptMessageHandler) {
    controller.add(handler, contentWorld: .defaultClient, name: markdownPreviewTaskToggleMessageName)
    controller.addUserScript(
        WKUserScript(
            source: """
            (() => {
              document.addEventListener('click', (event) => {
                if (!event.isTrusted) return;
                const target = event.target;
                const item = target && target.closest ? target.closest('li.task-list-item[data-source-line]') : null;
                if (!item) return;
                const box = item.querySelector(':scope > input[type="checkbox"]');
                if (!box) return;
                const rect = box.getBoundingClientRect();
                const slop = 4;
                if (event.clientX < rect.left - slop || event.clientX > rect.right + slop ||
                    event.clientY < rect.top - slop || event.clientY > rect.bottom + slop) return;
                event.preventDefault();
                event.stopPropagation();
                const line = Number(item.dataset.sourceLine);
                if (!Number.isInteger(line) || line < 0) return;
                window.webkit.messageHandlers.\(markdownPreviewTaskToggleMessageName).postMessage({ line });
              }, true);
            })();
            """,
            injectionTime: .atDocumentEnd,
            forMainFrameOnly: true,
            in: .defaultClient
        )
    )
}

/// Returns true when the message was a task toggle request (handled or rejected).
@MainActor
func handleMarkdownPreviewTaskToggleMessage(_ message: WKScriptMessage, documentID: UUID?) -> Bool {
    guard message.name == markdownPreviewTaskToggleMessageName else { return false }
    guard message.frameInfo.isMainFrame,
          let documentID,
          let payload = message.body as? [String: Any],
          let line = (payload["line"] as? NSNumber)?.intValue,
          line >= 0 else { return true }
    NotificationCenter.default.post(
        name: .markdownPreviewToggleTaskRequested,
        object: nil,
        userInfo: [
            EditorCommandUserInfo.documentID: documentID.uuidString,
            EditorCommandUserInfo.lineNumber: line
        ]
    )
    return true
}

/// Copy button needs an app-owned script. It lives in an isolated content world:
/// authored HTML/SVG preview content can neither see nor call this handler (#1081).
@MainActor
func installMarkdownPreviewCodeCopyBridge(in controller: WKUserContentController, handler: WKScriptMessageHandler) {
    controller.add(handler, contentWorld: .defaultClient, name: markdownPreviewCodeCopyMessageName)
    controller.addUserScript(
        WKUserScript(
            source: makeMarkdownPreviewCodeCopyScriptSource(),
            injectionTime: .atDocumentEnd,
            forMainFrameOnly: true,
            in: .defaultClient
        )
    )
}

@MainActor
func makeMarkdownPreviewCodeCopyScriptSource() -> String {
    """
    (() => {
      const copyCode = (button) => {
        const figure = button.closest('.code-block');
        const code = figure ? figure.querySelector('pre code') : null;
        if (!code) return false;
        let text = code.dataset.rawText || code.textContent || '';
        if (!code.dataset.rawText && text.endsWith('\\n')) text = text.slice(0, -1);
        window.webkit.messageHandlers.\(markdownPreviewCodeCopyMessageName).postMessage({ text });
        if (!button.dataset.nveOriginalLabel) button.dataset.nveOriginalLabel = button.textContent;
        button.textContent = 'Copied';
        clearTimeout(button.__nveCopyReset);
        button.__nveCopyReset = setTimeout(() => {
          button.textContent = button.dataset.nveOriginalLabel || 'Copy';
        }, 1200);
        return true;
      };
      // Visible only inside this isolated world; tests call it directly.
      window.__nveCopyCodeBlock = copyCode;
      document.addEventListener('click', (event) => {
        if (!event.isTrusted) return;
        const target = event.target;
        const button = target && target.closest ? target.closest('.code-block-copy') : null;
        if (!button) return;
        event.preventDefault();
        event.stopPropagation();
        copyCode(button);
      }, true);
    })();
    """
}

/// Returns true when the message was a code-copy request (handled or rejected).
@MainActor
func handleMarkdownPreviewCodeCopyMessage(_ message: WKScriptMessage) -> Bool {
    guard message.name == markdownPreviewCodeCopyMessageName else { return false }
    guard message.frameInfo.isMainFrame,
          let payload = message.body as? [String: Any],
          let text = payload["text"] as? String else { return true }
#if os(macOS)
    let pasteboard = NSPasteboard.general
    pasteboard.clearContents()
    pasteboard.setString(text, forType: .string)
#elseif os(iOS) || os(visionOS)
    UIPasteboard.general.string = text
#endif
    return true
}

@MainActor
private func openExternalPreviewURL(_ url: URL) {
#if os(macOS)
    NSWorkspace.shared.open(url)
#elseif os(iOS) || os(visionOS)
    UIApplication.shared.open(url)
#endif
}
