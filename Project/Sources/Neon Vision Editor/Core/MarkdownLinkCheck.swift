import Foundation
import Markdown

/// Finds links and images in a Markdown document whose local target doesn't
/// exist: missing files, and `#heading` anchors that no heading produces.
/// Web links aren't fetched, so the check never touches the network.
nonisolated enum MarkdownLinkCheck {
    struct Problem: Equatable, Sendable {
        enum Kind: Equatable, Sendable {
            case missingFile
            case missingHeading
        }

        /// One-based line of the link in the document.
        let line: Int
        let destination: String
        let kind: Kind
    }

    /// Checks `markdown`. `documentURL` resolves relative paths; without it only
    /// in-document anchors are checked. `fileText` loads another Markdown file's
    /// text for anchor checks (nil skips that check).
    static func problems(
        in markdown: String,
        documentURL: URL?,
        fileExists: (URL) -> Bool = { FileManager.default.fileExists(atPath: $0.path) },
        fileText: (URL) -> String? = { try? String(contentsOf: $0, encoding: .utf8) }
    ) -> [Problem] {
        var collector = DestinationCollector()
        collector.visit(Document(parsing: markdown, options: [.disableSmartOpts]))
        var anchorCache: [String: Set<String>] = [:]
        func anchors(forMarkdown text: String, key: String) -> Set<String> {
            if let cached = anchorCache[key] { return cached }
            let ids = headingIDs(in: text)
            anchorCache[key] = ids
            return ids
        }
        let baseDirectory = documentURL?.deletingLastPathComponent()
        var problems: [Problem] = []
        for link in collector.destinations {
            let destination = link.destination.trimmingCharacters(in: .whitespaces)
            guard !destination.isEmpty, !hasScheme(destination), !destination.hasPrefix("//") else { continue }
            let parts = destination.split(separator: "#", maxSplits: 1, omittingEmptySubsequences: false)
            let pathPart = String(parts[0]).components(separatedBy: "?")[0]
            let fragment = parts.count > 1 ? (String(parts[1]).removingPercentEncoding ?? String(parts[1])) : nil
            if pathPart.isEmpty {
                guard let fragment, !fragment.isEmpty else { continue }
                if !anchors(forMarkdown: markdown, key: "").contains(fragment) {
                    problems.append(Problem(line: link.line, destination: destination, kind: .missingHeading))
                }
                continue
            }
            guard let baseDirectory, !pathPart.hasPrefix("/") else { continue }
            let decodedPath = pathPart.removingPercentEncoding ?? pathPart
            let target = baseDirectory.appendingPathComponent(decodedPath).standardizedFileURL
            guard fileExists(target) else {
                problems.append(Problem(line: link.line, destination: destination, kind: .missingFile))
                continue
            }
            if let fragment, !fragment.isEmpty, isMarkdownFile(target),
               let text = fileText(target),
               !anchors(forMarkdown: text, key: target.path).contains(fragment) {
                problems.append(Problem(line: link.line, destination: destination, kind: .missingHeading))
            }
        }
        return problems
    }

    /// Heading ids exactly as the preview renders them.
    static func headingIDs(in markdown: String) -> Set<String> {
        let html = MarkdownHTMLRenderer.render(markdown, dialect: .gfm)
        guard let regex = try? NSRegularExpression(pattern: #"<h[1-6] id="([^"]+)""#) else { return [] }
        let ns = html as NSString
        var ids = Set<String>()
        for match in regex.matches(in: html, range: NSRange(location: 0, length: ns.length)) {
            let id = ns.substring(with: match.range(at: 1))
            ids.insert(id.replacingOccurrences(of: "&amp;", with: "&").replacingOccurrences(of: "&quot;", with: "\""))
        }
        return ids
    }

    private static func hasScheme(_ destination: String) -> Bool {
        guard let colon = destination.firstIndex(of: ":") else { return false }
        let scheme = destination[..<colon]
        return !scheme.isEmpty && scheme.allSatisfy { $0.isLetter || $0.isNumber || $0 == "+" || $0 == "-" || $0 == "." }
    }

    private static func isMarkdownFile(_ url: URL) -> Bool {
        ["md", "markdown", "mdown", "mkd", "mdx"].contains(url.pathExtension.lowercased())
    }

    private struct DestinationCollector: MarkupWalker {
        var destinations: [(destination: String, line: Int)] = []

        mutating func visitLink(_ link: Link) {
            if let destination = link.destination {
                destinations.append((destination, link.range?.lowerBound.line ?? 0))
            }
            descendInto(link)
        }

        mutating func visitImage(_ image: Image) {
            if let source = image.source {
                destinations.append((source, image.range?.lowerBound.line ?? 0))
            }
            descendInto(image)
        }
    }
}
