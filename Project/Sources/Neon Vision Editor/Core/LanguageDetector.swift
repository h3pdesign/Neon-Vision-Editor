import Foundation



// MARK: - Types

public struct LanguageDetector: Sendable {
    public static let shared = LanguageDetector()
    nonisolated private static let regexCache = NVELock<[String: NSRegularExpression]>([:])
    nonisolated private static let detectionState = NVELock(DetectionState())
    private init() {}

    private struct DetectionState: Sendable {
        var csharpDetectionEnabled = true
        var cDetectionEnabled = true
    }

    // Detection toggles (enabled by default)
    nonisolated public static var csharpDetectionEnabled: Bool {
        get { detectionState.withLock { $0.csharpDetectionEnabled } }
        set { detectionState.withLock { $0.csharpDetectionEnabled = newValue } }
    }

    nonisolated public static var cDetectionEnabled: Bool {
        get { detectionState.withLock { $0.cDetectionEnabled } }
        set { detectionState.withLock { $0.cDetectionEnabled = newValue } }
    }

    // Known extension to language map
    private let extensionMap: [String: String] = [
        "swift": "swift",
        "ada": "ada",
        "adb": "ada",
        "ads": "ada",
        "py": "python",
        "pyi": "python",
        "pyw": "python",
        "js": "javascript",
        "mjs": "javascript",
        "cjs": "javascript",
        "ts": "typescript",
        "tsx": "typescript",
        "mts": "typescript",
        "cts": "typescript",
        "jsx": "javascript",
        "php": "php",
        "phtml": "php",
        "bak": "plain",
        "csv": "csv",
        "tsv": "csv",
        "cif": "plain",
        "mcif": "plain",
        "txt": "plain",
        "toml": "toml",
        "nix": "nix",
        "eml": "eml",
        "ini": "ini",
        "yaml": "yaml",
        "yml": "yaml",
        "xml": "xml",
        "svg": "xml",
        "plist": "xml",
        "xib": "xml",
        "storyboard": "xml",
        "entitlements": "xml",
        "xcprivacy": "xml",
        "xsd": "xml",
        "xsl": "xml",
        "xslt": "xml",
        "csproj": "xml",
        "crash": "crashlog",
        "ips": "crashlog",
        "sql": "sql",
        "log": "log",
        "vim": "vim",
        "ipynb": "ipynb",
        "java": "java",
        "kt": "kotlin",
        "kts": "kotlin",
        "go": "go",
        "rb": "ruby",
        "rake": "ruby",
        "gemspec": "ruby",
        "podspec": "ruby",
        "rs": "rust",
        "ps1": "powershell",
        "psm1": "powershell",
        "html": "html",
        "htm": "html",
        "xhtml": "html",
        "ee": "expressionengine",
        "exp": "expressionengine",
        "tmpl": "expressionengine",
        "css": "css",
        "scss": "css",
        "less": "css",
        "c": "c",
        "cpp": "cpp",
        "cc": "cpp",
        "hpp": "cpp",
        "hh": "cpp",
        "cxx": "cpp",
        "hxx": "cpp",
        "c++": "cpp",
        "h": "cpp",
        "m": "objective-c",
        "mm": "objective-c",
        "cs": "csharp",
        "json": "json",
        "jsonc": "json",
        "json5": "json",
        "ndjson": "json",
        "jsonl": "json",
        "geojson": "json",
        "webmanifest": "json",
        "md": "markdown",
        "markdown": "markdown",
        "mdown": "markdown",
        "mkdn": "markdown",
        "mdx": "markdown",
        "typ": "typst",
        "tex": "tex",
        "latex": "tex",
        "bib": "tex",
        "sty": "tex",
        "cls": "tex",
        "env": "dotenv",
        "proto": "proto",
        "graphql": "graphql",
        "gql": "graphql",
        "rst": "rst",
        "conf": "nginx",
        "nginx": "nginx",
        "cob": "cobol",
        "cbl": "cobol",
        "cobol": "cobol",
        "sh": "bash",
        "bash": "bash",
        "zsh": "zsh",
        "command": "bash",
        "fish": "fish",
        "pl": "perl",
        "pm": "perl",
        "lua": "lua",
        "meierscript": "meierscript",
        "r": "r",
        "tf": "hcl",
        "tfvars": "hcl",
        "hcl": "hcl",
        "xcconfig": "xcconfig",
        "strings": "strings",
        "stringsdict": "strings"
    ]

    private let dotfileMap: [String: String] = [
        ".zshrc": "zsh",
        ".zprofile": "zsh",
        ".zlogin": "zsh",
        ".zlogout": "zsh",
        ".zshenv": "zsh",
        ".bashrc": "bash",
        ".bash_profile": "bash",
        ".bash_login": "bash",
        ".bash_logout": "bash",
        ".profile": "bash",
        ".vimrc": "vim",
        ".env": "dotenv",
        ".envrc": "dotenv",
        ".gitconfig": "ini",
        ".gitmodules": "ini",
        ".editorconfig": "ini",
        ".npmrc": "ini"
    ]

    private let filenameMap: [String: String] = [
        "package.resolved": "json",
        "dockerfile": "dockerfile",
        "makefile": "makefile",
        "gnumakefile": "makefile",
        "containerfile": "dockerfile",
        "gemfile": "ruby",
        "rakefile": "ruby",
        "podfile": "ruby",
        "brewfile": "ruby",
        "vagrantfile": "ruby",
        "fastfile": "ruby",
        "pipfile": "toml"
    ]

    public struct Result {
        public let lang: String
        public let scores: [String: Int]
        public let confidence: Int // difference between top-1 and top-2
    }

    public func preferredLanguage(for fileURL: URL?) -> String? {
        guard let fileURL else { return nil }
        let fileName = fileURL.lastPathComponent.lowercased()
        if fileName.hasPrefix(".env") { return "dotenv" }
        if let mapped = dotfileMap[fileName] { return mapped }
        if let mapped = filenameMap[fileName] { return mapped }
        let ext = fileURL.pathExtension.lowercased()
        return extensionMap[ext]
    }

    /// Returns true only when Markdown has structure beyond lines that could be
    /// ordinary `#` comments in Python, Shell, or YAML.
    public func isStrongMarkdown(text: String) -> Bool {
        // The start of the text is enough, as in `detect`.
        let lines = text.prefix(120_000).split(whereSeparator: \.isNewline).map(String.init)
        let hasHeading = lines.contains { line in
            let trimmed = line.trimmingCharacters(in: .whitespaces)
            return trimmed.range(of: #"^#{1,6}\s+\S+"#, options: .regularExpression) != nil
        }
        let hasSecondaryMarkdownSyntax = lines.contains { line in
            let trimmed = line.trimmingCharacters(in: .whitespaces)
            return trimmed.range(of: #"^(?:[-*+]\s+|\d+\.\s+|>\s+|```|\|.+\|)$"#, options: .regularExpression) != nil
                || trimmed.range(of: #"^\[[^\]]+\]:\s+\S+"#, options: .regularExpression) != nil
        }
        let hasBodyText = lines.contains { line in
            let trimmed = line.trimmingCharacters(in: .whitespaces)
            guard !trimmed.isEmpty else { return false }
            if trimmed.range(of: #"^#{1,6}\s+"#, options: .regularExpression) != nil { return false }
            if trimmed.hasPrefix("//") || trimmed.hasPrefix("--") || trimmed.hasPrefix("/*") || trimmed.hasPrefix("*") || trimmed.hasPrefix("#") {
                return false
            }
            return true
        }
        return hasSecondaryMarkdownSyntax || (hasHeading && hasBodyText)
    }

    public func detect(text: String, name: String?, fileURL: URL?, allowsDelimitedTextDetection: Bool? = nil) -> Result {
        let sample = String(text.prefix(120_000))
        let lower = sample.lowercased()
        let trimForDetection = UserDefaults.standard.bool(forKey: "SettingsTrimWhitespaceForSyntaxDetection")
        let detectionInput = trimForDetection ? lower.trimmingCharacters(in: .whitespacesAndNewlines) : lower

        var scores: [String: Int] = [:]
        let languages = [
            "swift", "csharp", "php", "csv", "python", "javascript", "typescript", "java", "kotlin",
            "go", "ruby", "rust", "dotenv", "proto", "graphql", "rst", "nginx", "cpp", "c",
            "css", "markdown", "json", "html", "expressionengine", "sql", "xml", "yaml", "toml", "nix", "eml", "ini", "vim",
            "log", "crashlog", "ipynb", "powershell", "cobol", "objective-c", "bash", "zsh", "tex", "typst"
        ]
        for lang in languages { scores[lang] = 0 }

        func bump(_ lang: String, _ amount: Int) {
            scores[lang, default: 0] += amount
        }

        // Apple crash reports are often saved as .txt. Require multiple distinctive
        // markers so regular text and generic logs remain plain text or log files.
        if looksLikeAppleCrashReport(sample) {
            bump("crashlog", 450)
        }

        // Extension/dotfile hint
        var extensionHint: String?
        if let byURL = preferredLanguage(for: fileURL) {
            extensionHint = byURL
            if byURL != "plain" {
                bump(byURL, 300)
            }
        } else if let name {
            let lowerName = name.lowercased()
            if let mapped = dotfileMap[lowerName] {
                extensionHint = mapped
                if mapped != "plain" {
                    bump(mapped, 300)
                }
            } else {
                let ext = URL(fileURLWithPath: lowerName).pathExtension.lowercased()
                if let mapped = extensionMap[ext] {
                    extensionHint = mapped
                    bump(mapped, 300)
                }
            }
        }

        // Shebangs
        if detectionInput.hasPrefix("#!") {
            if detectionInput.contains("python") { bump("python", 400) }
            if detectionInput.contains("bash") { bump("bash", 350) }
            if detectionInput.contains("zsh") { bump("zsh", 350) }
            if detectionInput.contains("/bin/sh") { bump("bash", 200) }
            if detectionInput.contains("node") { bump("javascript", 300) }
            if detectionInput.contains("ruby") { bump("ruby", 300) }
            if detectionInput.contains("php") { bump("php", 300) }
            if detectionInput.contains("pwsh") || detectionInput.contains("powershell") { bump("powershell", 300) }
            if detectionInput.prefix(while: { $0 != "\n" && $0 != "\r" }).lowercased().contains("meierscript") {
                bump("meierscript", 400)
            }
        }

        // JSON / ipynb
        if looksLikeJSON(detectionInput, trimEdges: false) { bump("json", 140) }
        if lower.contains("\"cells\"") && lower.contains("\"cell_type\"") {
            bump("ipynb", 220)
            bump("json", 40)
        }

        // XML / HTML
        if lower.contains("<?xml") { bump("xml", 200) }
        if regexBool(lower, pattern: "<!doctype\\s+html") || lower.contains("<html") || lower.contains("<body") {
            bump("html", 160)
        }
        if regexBool(lower, pattern: "(?m)^\\s*<[^>]+>") { bump("html", 40) }
        if regexBool(lower, pattern: "\\{/?exp:[a-z0-9_:-]+[^}]*\\}") {
            bump("expressionengine", 220)
            bump("html", 40)
        }
        if regexBool(lower, pattern: "\\{if(?::elseif)?\\b[^}]*\\}|\\{\\/if\\}|\\{:else\\}") { bump("expressionengine", 140) }
        if regexBool(lower, pattern: "\\{!--[\\s\\S]*?--\\}") { bump("expressionengine", 120) }

        // CSS
        let cssPropertyCount = regexCount(lower, pattern: "(?m)^\\s*[a-z-]+\\s*:\\s*[^;]+;\\s*$")
        if cssPropertyCount >= 2 { bump("css", min(160, cssPropertyCount * 18)) }
        if regexBool(lower, pattern: "(?m)[^\\S\\n]*[#\\.][A-Za-z0-9_-]+\\s*\\{") { bump("css", 60) }
        if lower.contains("@media") || lower.contains("@keyframes") { bump("css", 80) }

        // YAML / TOML / INI / dotenv / CSV
        if regexBool(lower, pattern: "(?m)^\\s*---\\s*$|(?m)^\\s*\\.\\.\\.\\s*$") { bump("yaml", 120) }
        let yamlKeyCount = regexCount(lower, pattern: "(?m)^\\s*[A-Za-z0-9_.-]+\\s*:\\s+.+$")
        let yamlListCount = regexCount(lower, pattern: "(?m)^\\s*-\\s+.+$")
        if yamlKeyCount > 0 { bump("yaml", min(200, yamlKeyCount * 14)) }
        if yamlListCount > 0 { bump("yaml", min(120, yamlListCount * 8)) }

        let tomlSectionCount = regexCount(lower, pattern: "(?m)^\\s*\\[[^\\]\\n]+\\]\\s*$")
        let tomlAssignCount = regexCount(lower, pattern: "(?m)^\\s*[A-Za-z0-9_.-]+\\s+=\\s+.+$")
        if tomlSectionCount > 0 && tomlAssignCount > 0 {
            bump("toml", min(180, (tomlSectionCount + tomlAssignCount) * 10))
        }

        // Nix expressions use a distinctive combination of attribute sets,
        // angle-bracket lookup paths, interpolation, and package helpers.
        if lower.contains("<nixpkgs>") || lower.contains("builtins.") || lower.contains("mkderivation") {
            bump("nix", 220)
        }
        if regexBool(lower, pattern: #"(?m)^\s*\{[^}\n]*\}\s*:"#) {
            bump("nix", 120)
        }
        if regexBool(lower, pattern: #"\$\{[^}\n]+\}"#) && regexBool(lower, pattern: #"(?m)^\s*[A-Za-z_][A-Za-z0-9_'-]*\s*="#) {
            bump("nix", 80)
        }

        // RFC 5322 messages are identified by several leading mail headers,
        // not by a single ordinary "Subject:" line in prose.
        let emailHeaderCount = regexCount(
            lower,
            pattern: #"(?mi)^(from|to|cc|bcc|subject|date|message-id|reply-to|mime-version|content-type|content-transfer-encoding):\s*.+$"#
        )
        if emailHeaderCount >= 3 {
            bump("eml", min(260, emailHeaderCount * 35))
        }

        let iniAssignCount = regexCount(lower, pattern: "(?m)^\\s*[A-Za-z0-9_.-]+=.+$")
        if tomlSectionCount > 0 && iniAssignCount > 0 {
            bump("ini", min(220, (tomlSectionCount + iniAssignCount) * 12))
            bump("bash", -40)
            bump("zsh", -40)
        }

        // TeX / LaTeX
        if regexBool(lower, pattern: #"\\documentclass(\[[^\]]*\])?\{[^}]+\}"#) { bump("tex", 240) }
        if regexBool(lower, pattern: #"\\usepackage(\[[^\]]*\])?\{[^}]+\}"#) { bump("tex", 180) }
        if regexBool(lower, pattern: #"\\begin\{document\}|\\end\{document\}"#) { bump("tex", 220) }
        if regexBool(lower, pattern: #"\\begin\{[A-Za-z*]+\}|\\end\{[A-Za-z*]+\}"#) { bump("tex", 90) }
        if regexBool(lower, pattern: #"\\(section|subsection|chapter|paragraph)\*?\{[^}]+\}"#) { bump("tex", 80) }
        if regexBool(lower, pattern: #"\\cite\{[^}]+\}|\\bibliography\{[^}]+\}"#) { bump("tex", 70) }

        // Typst / CeTZ markers support content-based detection for untitled or renamed documents.
        if regexBool(lower, pattern: #"(?m)^\s*#(?:let|set|show|import|include|context|canvas)\b"#) {
            bump("typst", 220)
        }
        if regexBool(lower, pattern: #"(?s)\$[^$]+\$"#) && regexBool(lower, pattern: #"\b(?:pt|mm|cm|em|canvas|draw)\b"#) {
            bump("typst", 120)
        }

        let dotenvCount = regexCount(lower, pattern: "(?m)^[A-Za-z_][A-Za-z0-9_]*=.+$")
        if dotenvCount > 0 && tomlSectionCount == 0 {
            bump("dotenv", min(220, dotenvCount * 30))
            if !detectionInput.hasPrefix("#!") {
                bump("bash", -20)
                bump("zsh", -20)
            }
        }

        let detectDelimitedText = allowsDelimitedTextDetection
            ?? (UserDefaults.standard.object(forKey: "SettingsDelimitedTableViewEnabled") as? Bool ?? true)
        if detectDelimitedText && looksLikeCSV(sample) { bump("csv", 140) }

        // Markdown
        let mdHeadingCount = regexCount(lower, pattern: "(?m)^\\s{0,3}#{1,6}\\s+.+$")
        if mdHeadingCount > 0 { bump("markdown", min(200, mdHeadingCount * 20)) }
        let mdListCount = regexCount(lower, pattern: "(?m)^\\s*([-*+]\\s+|\\d+\\.\\s+).+$")
        if mdListCount > 1 { bump("markdown", min(120, mdListCount * 8)) }
        let mdTaskListCount = regexCount(lower, pattern: "(?m)^\\s*[-*+]\\s+\\[[ x]\\]\\s+.+$")
        if mdTaskListCount > 0 { bump("markdown", min(120, mdTaskListCount * 24)) }
        let mdTableSeparatorCount = regexCount(lower, pattern: "(?m)^\\s*\\|?\\s*:?-{3,}:?\\s*(\\|\\s*:?-{3,}:?\\s*)+\\|?\\s*$")
        if mdTableSeparatorCount > 0 { bump("markdown", 100) }
        let mdReferenceLinkCount = regexCount(lower, pattern: "(?m)^\\s{0,3}\\[[^\\]\\n]+\\]:\\s+\\S+.*$")
        if mdReferenceLinkCount > 0 { bump("markdown", min(120, mdReferenceLinkCount * 40)) }
        if regexBool(lower, pattern: "(?m)^\\s{0,3}([*\\-_])(?:\\s*\\1){2,}\\s*$") { bump("markdown", 35) }
        if regexBool(lower, pattern: "(?s)^\\s*---\\s*\\n[\\s\\S]*?\\n---\\s*\\n\\s*#{1,6}\\s+") {
            bump("markdown", 180)
            bump("yaml", -60)
        }
        if lower.contains("```") { bump("markdown", 90) }
        if regexBool(lower, pattern: "(?m)^\\s*>\\s+.+$") { bump("markdown", 40) }
        if regexBool(lower, pattern: "\\[[^\\]]+\\]\\([^\\)]+\\)") { bump("markdown", 40) }

        // SQL
        if regexBool(lower, pattern: "\\b(select|insert|update|delete|from|where|join|group by|order by|create table|alter table)\\b") {
            bump("sql", 120)
        }

        // Swift
        if lower.contains("import swiftui") { bump("swift", 200) }
        if lower.contains("import foundation") { bump("swift", 80) }
        if regexBool(lower, pattern: "\\bstruct\\s+\\w+\\s*:\\s*view\\b") { bump("swift", 120) }
        if lower.contains("@main") { bump("swift", 80) }
        if lower.contains("func ") { bump("swift", 40) }
        if regexBool(lower, pattern: "\\b(let|var)\\s+\\w+\\s*:\\s*") { bump("swift", 40) }

        // Objective-C
        if lower.contains("@interface") || lower.contains("@implementation") { bump("objective-c", 160) }
        if lower.contains("#import") { bump("objective-c", 80); bump("c", 40); bump("cpp", 40) }
        if lower.contains("nslog") { bump("objective-c", 60) }
        if regexBool(lower, pattern: "@autoreleasepool|@property") { bump("objective-c", 60) }

        // C / C++
        if LanguageDetector.cDetectionEnabled {
            if lower.contains("#include") { bump("c", 80); bump("cpp", 80) }
            if regexBool(lower, pattern: "\\bint\\s+main\\s*\\(") { bump("c", 60); bump("cpp", 60) }
            if lower.contains("printf(") { bump("c", 40) }
            if lower.contains("<stdio.h>") { bump("c", 120) }
            if lower.contains("std::") || lower.contains("cout <<") || lower.contains("template<") { bump("cpp", 120) }
        }

        // C#
        if LanguageDetector.csharpDetectionEnabled {
            if lower.contains("using system") { bump("csharp", 160) }
            if lower.contains("namespace ") { bump("csharp", 80) }
            if regexBool(lower, pattern: "\\bpublic\\s+static\\s+void\\s+main\\s*\\(") { bump("csharp", 80) }
            if lower.contains("console.writeline") { bump("csharp", 80) }
        }

        // Java
        if lower.contains("public class ") { bump("java", 120) }
        if lower.contains("package ") { bump("java", 40); bump("kotlin", 30); bump("go", 30) }
        if lower.contains("system.out.println") { bump("java", 80) }
        if regexBool(lower, pattern: "\\bimport\\s+java\\.") { bump("java", 60) }

        // Kotlin
        if lower.contains("fun ") { bump("kotlin", 80) }
        if lower.contains("data class ") { bump("kotlin", 100) }
        if regexBool(lower, pattern: "\\bval\\s+\\w+\\s*[:=]") { bump("kotlin", 60) }
        if regexBool(lower, pattern: "\\bvar\\s+\\w+\\s*[:=]") { bump("kotlin", 60) }

        // Go
        if regexBool(lower, pattern: "\\bpackage\\s+\\w+") { bump("go", 80) }
        if regexBool(lower, pattern: "\\bfunc\\s+\\w+\\s*\\(") { bump("go", 60) }
        if lower.contains(":=") { bump("go", 40) }
        if lower.contains("fmt.") { bump("go", 40) }

        // Rust
        if regexBool(lower, pattern: "\\bfn\\s+\\w+\\s*\\(") { bump("rust", 60) }
        if lower.contains("let mut") { bump("rust", 60) }
        if lower.contains("crate::") || regexBool(lower, pattern: #"(?m)^\s*use\s+[A-Za-z_:][A-Za-z0-9_:]*(::|\s*;)"#) { bump("rust", 40) }

        // Ruby
        if regexBool(lower, pattern: "(?m)^\\s*def\\s+\\w+[!?=]?\\s*(\\([^\\)]*\\))?\\s*$") { bump("ruby", 90) }
        if regexBool(lower, pattern: "(?m)^\\s*end\\s*$") { bump("ruby", 40) }
        if lower.contains("puts ") { bump("ruby", 40) }

        // Python
        if regexBool(lower, pattern: "(?m)^\\s*def\\s+\\w+\\s*\\(") { bump("python", 80) }
        if regexBool(lower, pattern: "(?m)^\\s*class\\s+\\w+") { bump("python", 60) }
        if lower.contains("import ") { bump("python", 30) }
        if lower.contains("if __name__ == \"__main__\"") { bump("python", 120) }
        if lower.contains("elif ") { bump("python", 20) }
        if lower.contains("self") { bump("python", 20) }

        // JavaScript / TypeScript
        if regexBool(lower, pattern: "\\bfunction\\s+\\w+\\s*\\(") { bump("javascript", 50); bump("typescript", 20) }
        if lower.contains("=>") { bump("javascript", 40); bump("typescript", 20) }
        if regexBool(lower, pattern: "\\b(const|let|var)\\s+\\w+") { bump("javascript", 40); bump("typescript", 20) }
        if lower.contains("console.log") { bump("javascript", 40) }
        if regexBool(lower, pattern: "\\bimport\\s+.+from\\s+['\"]") { bump("javascript", 40); bump("typescript", 40) }
        if regexBool(lower, pattern: "\\bexport\\s+(default\\s+)?") { bump("javascript", 30); bump("typescript", 30) }
        if regexBool(lower, pattern: "\\binterface\\s+\\w+") { bump("typescript", 100) }
        if regexBool(lower, pattern: "\\btype\\s+\\w+\\s*=") { bump("typescript", 80) }
        if regexBool(lower, pattern: "\\bimplements\\b|\\breadonly\\b") { bump("typescript", 60) }
        if regexBool(lower, pattern: "\\b[A-Za-z_][A-Za-z0-9_]*\\s*:\\s*(string|number|boolean|any|unknown|never)\\b") {
            bump("typescript", 80)
        }

        // PHP
        if lower.contains("<?php") || lower.contains("<?=") { bump("php", 180) }
        if regexBool(lower, pattern: "\\$[A-Za-z_][A-Za-z0-9_]*") { bump("php", 40) }
        if regexBool(lower, pattern: "\\bnamespace\\s+\\w+") { bump("php", 40) }

        // Bash / Zsh
        if regexBool(lower, pattern: "(?m)^\\s*#!.*\\b(bash|zsh|sh)\\b") { bump("bash", 60) }
        if regexBool(lower, pattern: "(?m)^\\s*(export\\s+)?[A-Za-z_][A-Za-z0-9_]*=") { bump("bash", 20); bump("zsh", 20) }
        if lower.contains("set -e") || lower.contains("set -u") { bump("bash", 40); bump("zsh", 40) }
        if lower.contains("autoload") || lower.contains("typeset -") { bump("zsh", 60) }

        // GraphQL / Proto / Nginx / RST / Vim / PowerShell / COBOL / Log
        if regexBool(lower, pattern: "\\b(schema|type|query|mutation|fragment)\\b") && lower.contains("{") { bump("graphql", 100) }
        if lower.contains("syntax = \"proto") || lower.contains("message ") { bump("proto", 120) }
        if lower.contains("service ") && lower.contains("rpc ") { bump("proto", 80) }
        if lower.contains("server {") || lower.contains("location /") || lower.contains("http {") { bump("nginx", 120) }
        if lower.contains(".. toctree::") || lower.contains(".. code-block::") { bump("rst", 120) }
        if lower.contains("nnoremap") || lower.contains("inoremap") || regexBool(lower, pattern: "(?m)^\\s*set\\s+") { bump("vim", 80) }
        if lower.contains("write-host") || lower.contains("param(") || lower.contains("$psversiontable") { bump("powershell", 120) }
        if lower.contains("identification division") || lower.contains("program-id") { bump("cobol", 180) }
        if regexBool(lower, pattern: "(?m)^\\s*(error|warn|warning|info|debug|trace|fatal)\\b") { bump("log", 80) }
        if regexBool(lower, pattern: "(?m)^\\s*\\[(error|warn|warning|info|debug|trace|fatal)\\]") { bump("log", 80) }

        // A .txt file may be a log export. Require a repeated line-oriented
        // signature rather than a single word such as "error" in normal prose.
        let timestampedLogLines = regexMatchCount(
            lower,
            pattern: "(?m)^\\s*(?:\\d{4}-\\d{2}-\\d{2}[ t]\\d{2}:\\d{2}:\\d{2}|\\d{1,2}/\\d{1,2}/\\d{2,4}[ ,]\\d{2}:\\d{2}:\\d{2}).{0,80}\\b(error|warn|warning|info|debug|trace|fatal)\\b",
            limit: 2
        )
        let bracketedLogLines = regexMatchCount(
            lower,
            pattern: "(?m)^\\s*\\[[^\\]\\n]{1,48}\\]\\s+(?:\\[[^\\]\\n]{1,32}\\]\\s+)?(error|warn|warning|info|debug|trace|fatal)\\b",
            limit: 2
        )
        if timestampedLogLines >= 2 || bracketedLogLines >= 2 {
            bump("log", 180)
        }

        // Prefer higher of JS/TS when both present
        if scores["typescript", default: 0] > scores["javascript", default: 0] {
            bump("javascript", -15)
        }

        // Prefer YAML when both YAML and Markdown are present
        if scores["yaml", default: 0] > scores["markdown", default: 0] {
            bump("markdown", -10)
        }

        // Pick top 2
        let sorted = scores.sorted { $0.value > $1.value }
        let top = sorted.first ?? ("plain", 0)
        let second = sorted.dropFirst().first ?? ("plain", 0)
        let confidence = max(0, top.value - second.value)
        let minScore = 10
        var lang = top.value >= minScore ? top.key : "plain"
        // Keep explicit Markdown filenames stable even if body text contains SQL-like terms.
        if extensionHint == "markdown" {
            lang = "markdown"
        }
        return Result(lang: lang, scores: scores, confidence: confidence)
    }

    private func regexBool(_ text: String, pattern: String) -> Bool {
        guard let regex = cachedRegex(for: pattern) else { return false }
        let range = NSRange(text.startIndex..<text.endIndex, in: text)
        return regex.firstMatch(in: text, options: [], range: range) != nil
    }

    private func regexMatchCount(_ text: String, pattern: String, limit: Int) -> Int {
        guard let regex = cachedRegex(for: pattern) else { return 0 }
        let range = NSRange(text.startIndex..<text.endIndex, in: text)
        var count = 0
        regex.enumerateMatches(in: text, options: [], range: range) { _, _, stop in
            count += 1
            if count >= limit {
                stop.pointee = true
            }
        }
        return count
    }

    private func looksLikeAppleCrashReport(_ text: String) -> Bool {
        let sample = String(text.prefix(16_000)).lowercased()
        let legacyMarkers = [
            "incident identifier:", "exception type:", "termination reason:",
            "crashed thread:", "binary images:", "thread 0 crashed:"
        ]
        if legacyMarkers.filter(sample.contains).count >= 2 {
            return true
        }

        let jsonLines = sample.split(whereSeparator: \.isNewline)
        guard let metadataLine = jsonLines.first(where: { $0.trimmingCharacters(in: .whitespaces).first == "{" }) else { return false }
        if metadataLine.contains("\"bug_type\"") && metadataLine.contains("309") {
            return true
        }
        let jsonMarkers = ["\"incident\"", "\"exception\"", "\"termination\"", "\"threads\"", "\"usedimages\""]
        return jsonMarkers.filter(sample.contains).count >= 3
    }

    private func regexCount(_ text: String, pattern: String) -> Int {
        guard let regex = cachedRegex(for: pattern) else { return 0 }
        let range = NSRange(text.startIndex..<text.endIndex, in: text)
        return regex.numberOfMatches(in: text, options: [], range: range)
    }

    private func cachedRegex(for pattern: String) -> NSRegularExpression? {
        if let cached = Self.regexCache.withLock({ $0[pattern] }) {
            return cached
        }
        guard let compiled = try? NSRegularExpression(pattern: pattern, options: []) else {
            return nil
        }
        return Self.regexCache.withLock { regexCache in
            if let cached = regexCache[pattern] {
                return cached
            }
            regexCache[pattern] = compiled
            return compiled
        }
    }

    private func looksLikeJSON(_ text: String, trimEdges: Bool = false) -> Bool {
        let candidate = trimEdges ? text.trimmingCharacters(in: .whitespacesAndNewlines) : text
        guard candidate.hasPrefix("{") || candidate.hasPrefix("[") else { return false }
        guard let data = candidate.data(using: .utf8) else { return false }
        return (try? JSONSerialization.jsonObject(with: data, options: [])) != nil
    }

    private func looksLikeCSV(_ text: String) -> Bool {
        let rows = text.split(whereSeparator: \.isNewline).prefix(6)
            .filter { !$0.allSatisfy(\.isWhitespace) }
        guard rows.count >= 2 else { return false }
        var expectedDelimiterCount: Int?
        var hasUnambiguousSeparator = false
        for row in rows {
            var inQuotes = false
            var atFieldStart = true
            var delimiterCount = 0
            for index in row.indices {
                let character = row[index]
                if character == "\"", inQuotes || atFieldStart {
                    inQuotes.toggle()
                } else if character == ",", !inQuotes {
                    delimiterCount += 1
                    let next = row.index(after: index)
                    if next == row.endIndex || !row[next].isWhitespace {
                        hasUnambiguousSeparator = true
                    }
                    atFieldStart = true
                    continue
                }
                atFieldStart = false
            }
            guard !inQuotes, delimiterCount > 0,
                  expectedDelimiterCount == nil || expectedDelimiterCount == delimiterCount else { return false }
            expectedDelimiterCount = delimiterCount
        }
        return hasUnambiguousSeparator
    }
}
