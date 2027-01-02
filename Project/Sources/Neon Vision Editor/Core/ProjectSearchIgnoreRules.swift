import Foundation
import Darwin

/// Search-local rule cache. Skips symbolic links below the user-selected project.
nonisolated final class ProjectSearchIgnoreRules {
    private let root: URL
    private let rootPrefix: String
    private let excludedFolders: Set<String>
    /// One decision per folder, so the files in it share the work.
    private var states: [String: DirectoryState] = [:]

    private struct DirectoryState {
        let excluded: Bool
        /// The rules that apply inside the folder, each with the depth of its .gitignore.
        let rules: [(depth: Int, rules: [Rule])]
    }

    fileprivate struct Rule {
        let pattern: String
        let patternComponents: [String]
        let negated: Bool
        let directoryOnly: Bool
        let anchored: Bool

        init?(_ line: String) {
            var value = line
            while value.last == " " {
                let preceding = value.dropLast().reversed().prefix { $0 == "\\" }.count
                if preceding % 2 == 1 { break }
                value.removeLast()
            }
            guard !value.isEmpty, !value.hasPrefix("#") else { return nil }
            negated = value.hasPrefix("!")
            if negated { value.removeFirst() }
            directoryOnly = value.hasSuffix("/")
            if directoryOnly { value.removeLast() }
            anchored = value.contains("/")
            if value.hasPrefix("/") { value.removeFirst() }
            guard !value.isEmpty else { return nil }
            pattern = value
            patternComponents = value.split(separator: "/").map(String.init)
        }

        func matches(_ components: [String], isDirectory: Bool) -> Bool {
            guard !directoryOnly || isDirectory else { return false }
            if !anchored {
                return fnmatch(pattern, components.last ?? "", 0) == 0
            }
            let patterns = patternComponents
            var memo: [Int: Bool] = [:]
            func match(_ p: Int, _ c: Int) -> Bool {
                let key = p * (components.count + 1) + c
                if let cached = memo[key] { return cached }
                let result: Bool
                if p == patterns.count {
                    result = c == components.count
                } else if patterns[p] == "**" {
                    // A trailing /** matches descendants, not the directory itself.
                    result = p == patterns.count - 1
                        ? c < components.count
                        : match(p + 1, c) || (c < components.count && match(p, c + 1))
                } else {
                    result = c < components.count && fnmatch(patterns[p], components[c], 0) == 0 && match(p + 1, c + 1)
                }
                memo[key] = result
                return result
            }
            return match(0, 0)
        }
    }

    init(root: URL, excludedFolders: Set<String>) {
        self.root = root.standardizedFileURL
        let path = self.root.path
        rootPrefix = path.hasSuffix("/") ? path : path + "/"
        self.excludedFolders = excludedFolders
    }

    func excludes(_ url: URL, isDirectory: Bool) -> Bool {
        let path = url.standardizedFileURL.path
        guard path.hasPrefix(rootPrefix) else { return true }
        let components = String(path.dropFirst(rootPrefix.count)).split(separator: "/").map(String.init)
        guard !components.isEmpty else { return false }
        return excludes(components, isDirectory: isDirectory, in: state(ofFolder: Array(components.dropLast())))
    }

    private func excludes(_ components: [String], isDirectory: Bool, in folder: DirectoryState) -> Bool {
        // Git cannot re-include a child of an excluded directory.
        if folder.excluded { return true }
        if isDirectory, let name = components.last, excludedFolders.contains(name) { return true }
        var ignored = false
        for (depth, rules) in folder.rules {
            let relative = Array(components[depth...])
            for rule in rules where rule.matches(relative, isDirectory: isDirectory) {
                ignored = !rule.negated
            }
        }
        return ignored
    }

    private func state(ofFolder components: [String]) -> DirectoryState {
        let key = components.joined(separator: "/")
        if let cached = states[key] { return cached }
        let result: DirectoryState
        let url = components.reduce(root) { $0.appendingPathComponent($1) }
        if components.isEmpty {
            result = DirectoryState(excluded: false, rules: [(0, loadRules(in: url))].filter { !$0.1.isEmpty })
        } else {
            let parent = state(ofFolder: Array(components.dropLast()))
            // An indexed candidate may traverse a symlinked directory even
            // though the candidate file itself is a regular file.
            if excludes(components, isDirectory: true, in: parent)
                || (try? url.resourceValues(forKeys: [.isSymbolicLinkKey]))?.isSymbolicLink == true {
                result = DirectoryState(excluded: true, rules: [])
            } else {
                let own = loadRules(in: url)
                result = DirectoryState(
                    excluded: false,
                    rules: own.isEmpty ? parent.rules : parent.rules + [(components.count, own)]
                )
            }
        }
        states[key] = result
        return result
    }

    private func loadRules(in directory: URL) -> [Rule] {
        let ignoreURL = directory.appendingPathComponent(".gitignore")
        // Do not follow ignore-file symlinks outside the project.
        let values = try? ignoreURL.resourceValues(forKeys: [.isSymbolicLinkKey])
        guard values?.isSymbolicLink != true,
              let source = try? String(contentsOf: ignoreURL, encoding: .utf8) else { return [] }
        return source.components(separatedBy: .newlines).compactMap(Rule.init)
    }
}

/// The "Files to include" field of Find in Files: patterns as in .gitignore,
/// separated by commas. A file has to match one of them, and a pattern that
/// starts with "!" leaves files or folders out. Letter case doesn't matter.
nonisolated struct ProjectSearchFileFilter {
    private let rootPrefix: String
    private let included: [ProjectSearchIgnoreRules.Rule]
    private let excluded: [ProjectSearchIgnoreRules.Rule]

    /// Nil when the patterns don't limit the search.
    init?(root: URL, patterns: String) {
        let rules = patterns.lowercased()
            .split(separator: ",")
            .compactMap { ProjectSearchIgnoreRules.Rule($0.trimmingCharacters(in: .whitespacesAndNewlines)) }
        guard !rules.isEmpty else { return nil }
        let path = root.standardizedFileURL.path
        rootPrefix = path.hasSuffix("/") ? path : path + "/"
        included = rules.filter { !$0.negated }
        excluded = rules.filter(\.negated)
    }

    func allows(_ url: URL, isDirectory: Bool) -> Bool {
        let path = url.standardizedFileURL.path
        guard path.hasPrefix(rootPrefix) else { return false }
        let components = path.dropFirst(rootPrefix.count).lowercased().split(separator: "/").map(String.init)
        // A pattern that names a folder covers everything inside it.
        func matches(_ rule: ProjectSearchIgnoreRules.Rule) -> Bool {
            components.indices.contains { index in
                rule.matches(Array(components[...index]), isDirectory: isDirectory || index < components.count - 1)
            }
        }
        if excluded.contains(where: matches) { return false }
        return isDirectory || included.isEmpty || included.contains(where: matches)
    }
}
