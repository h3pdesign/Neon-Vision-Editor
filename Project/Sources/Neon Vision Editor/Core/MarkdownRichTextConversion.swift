import Foundation
#if os(macOS)
import AppKit
#else
import UIKit
#endif

/// Turns rich text (from a web page, Notes, Pages or Word) into Markdown:
/// headings, bold, italic, inline code, links and bullet or numbered lists.
nonisolated enum MarkdownRichTextConversion {
    /// Converts HTML or RTF data. Parsing HTML uses WebKit, so call on the main thread.
    @MainActor
    static func markdown(fromHTML data: Data) -> String? {
        let options: [NSAttributedString.DocumentReadingOptionKey: Any] = [
            .documentType: NSAttributedString.DocumentType.html,
            .characterEncoding: String.Encoding.utf8.rawValue
        ]
        guard let attributed = try? NSAttributedString(data: data, options: options, documentAttributes: nil) else {
            return nil
        }
        return markdown(from: attributed)
    }

    @MainActor
    static func markdown(fromRTF data: Data) -> String? {
        guard let attributed = try? NSAttributedString(
            data: data,
            options: [.documentType: NSAttributedString.DocumentType.rtf],
            documentAttributes: nil
        ) else { return nil }
        return markdown(from: attributed)
    }

    static func markdown(from attributed: NSAttributedString) -> String {
        let text = attributed.string as NSString
        let bodySize = mostCommonFontSize(in: attributed)
        var blocks: [(markdown: String, isListItem: Bool)] = []
        var listCounters: [Int: Int] = [:]
        var location = 0
        while location < text.length {
            var paragraphEnd = 0
            var contentsEnd = 0
            text.getParagraphStart(nil, end: &paragraphEnd, contentsEnd: &contentsEnd, for: NSRange(location: location, length: 0))
            let range = NSRange(location: location, length: contentsEnd - location)
            location = max(paragraphEnd, location + 1)
            guard range.length > 0 else {
                listCounters.removeAll()
                continue
            }
            let paragraph = attributed.attributedSubstring(from: range)
            let style = paragraph.attribute(.paragraphStyle, at: 0, effectiveRange: nil) as? NSParagraphStyle
            let lists = style?.textLists ?? []
            var (content, markerless) = inlineMarkdown(paragraph, stripListMarker: !lists.isEmpty)
            content = content.trimmingCharacters(in: .whitespaces)
            guard !content.isEmpty else { continue }
            if let list = lists.last {
                let depth = lists.count - 1
                listCounters = listCounters.filter { $0.key <= depth }
                let indent = String(repeating: "  ", count: depth * (isOrdered(list) ? 3 : 2) / 2)
                if isOrdered(list) {
                    let number = (listCounters[depth] ?? (list.startingItemNumber - 1)) + 1
                    listCounters[depth] = number
                    blocks.append(("\(indent)\(number). \(content)", true))
                } else {
                    listCounters[depth] = nil
                    blocks.append(("\(indent)- \(content)", true))
                }
                continue
            }
            listCounters.removeAll()
            if let level = headingLevel(for: paragraph, bodySize: bodySize, plainText: markerless) {
                blocks.append((String(repeating: "#", count: level) + " " + escaped(markerless.trimmingCharacters(in: .whitespaces)), false))
            } else {
                blocks.append((content, false))
            }
        }
        var output = ""
        for (index, block) in blocks.enumerated() {
            if index > 0 {
                output += block.isListItem && blocks[index - 1].isListItem ? "\n" : "\n\n"
            }
            output += block.markdown
        }
        return output
    }

    // MARK: Inline

    /// Markdown for one paragraph, and its plain text (for headings).
    private static func inlineMarkdown(_ paragraph: NSAttributedString, stripListMarker: Bool) -> (String, String) {
        var output = ""
        var plain = ""
        let full = NSRange(location: 0, length: paragraph.length)
        var skip = 0
        if stripListMarker {
            // HTML and RTF import put the marker into the text: "\t•\t" or "\t1.\t".
            let string = paragraph.string
            if let match = string.range(of: #"^\t?[^\t]{0,8}\t"#, options: .regularExpression) {
                skip = (String(string[match]) as NSString).length
            }
        }
        // Adjacent runs with the same formatting (fonts often split runs) are
        // merged first, so each styled span gets one pair of markers.
        var runs: [(text: String, bold: Bool, italic: Bool, monospace: Bool, link: String?)] = []
        paragraph.enumerateAttributes(in: full) { attributes, range, _ in
            var runRange = range
            if runRange.location < skip {
                let cut = min(skip - runRange.location, runRange.length)
                runRange = NSRange(location: runRange.location + cut, length: runRange.length - cut)
            }
            guard runRange.length > 0 else { return }
            let raw = (paragraph.string as NSString).substring(with: runRange)
                .replacingOccurrences(of: "\u{2028}", with: " ")
                .replacingOccurrences(of: "\n", with: " ")
            let traits = fontTraits(attributes[.font])
            let link = attributes[.link].flatMap { ($0 as? URL)?.absoluteString ?? ($0 as? String) }
            if let last = runs.last, last.bold == traits.bold, last.italic == traits.italic,
               last.monospace == traits.monospace, last.link == link {
                runs[runs.count - 1].text += raw
            } else {
                runs.append((raw, traits.bold, traits.italic, traits.monospace, link))
            }
        }
        for run in runs {
            plain += run.text
            var piece: String
            if run.monospace {
                piece = run.text.trimmingCharacters(in: .whitespaces).isEmpty ? run.text : "`\(run.text.replacingOccurrences(of: "`", with: "'"))`"
            } else {
                piece = wrap(escaped(run.text), bold: run.bold, italic: run.italic)
            }
            if let destination = run.link, !destination.isEmpty, !piece.trimmingCharacters(in: .whitespaces).isEmpty {
                piece = "[\(piece)](\(destination.replacingOccurrences(of: ")", with: "%29").replacingOccurrences(of: " ", with: "%20")))"
            }
            output += piece
        }
        return (output, plain)
    }

    /// Bold and italic around the text, keeping surrounding spaces outside the markers.
    private static func wrap(_ text: String, bold: Bool, italic: Bool) -> String {
        guard bold || italic, !text.trimmingCharacters(in: .whitespaces).isEmpty else { return text }
        let leading = String(text.prefix { $0 == " " })
        let trailing = String(text.reversed().prefix { $0 == " " })
        let core = text.trimmingCharacters(in: .whitespaces)
        let marker = (bold ? "**" : "") + (italic ? "*" : "")
        return leading + marker + core + String(marker.reversed()) + trailing
    }

    private static func escaped(_ text: String) -> String {
        var result = ""
        for character in text {
            if "*_`[]\\".contains(character) { result.append("\\") }
            result.append(character)
        }
        return result
    }

    // MARK: Fonts and structure

    private static func fontTraits(_ value: Any?) -> (bold: Bool, italic: Bool, monospace: Bool) {
#if os(macOS)
        guard let font = value as? NSFont else { return (false, false, false) }
        let traits = font.fontDescriptor.symbolicTraits
        return (traits.contains(.bold), traits.contains(.italic), traits.contains(.monoSpace))
#else
        guard let font = value as? UIFont else { return (false, false, false) }
        let traits = font.fontDescriptor.symbolicTraits
        return (traits.contains(.traitBold), traits.contains(.traitItalic), traits.contains(.traitMonoSpace))
#endif
    }

    private static func fontSize(_ value: Any?) -> CGFloat? {
#if os(macOS)
        (value as? NSFont)?.pointSize
#else
        (value as? UIFont)?.pointSize
#endif
    }

    private static func mostCommonFontSize(in attributed: NSAttributedString) -> CGFloat {
        var lengths: [CGFloat: Int] = [:]
        attributed.enumerateAttribute(.font, in: NSRange(location: 0, length: attributed.length)) { value, range, _ in
            if let size = fontSize(value) { lengths[size, default: 0] += range.length }
        }
        return lengths.max { $0.value < $1.value }?.key ?? 12
    }

    /// A short paragraph set clearly larger than body text is a heading.
    private static func headingLevel(for paragraph: NSAttributedString, bodySize: CGFloat, plainText: String) -> Int? {
        guard paragraph.length > 0, plainText.count <= 120 else { return nil }
        let size = fontSize(paragraph.attribute(.font, at: 0, effectiveRange: nil)) ?? bodySize
        let ratio = size / max(bodySize, 1)
        if ratio >= 1.75 { return 1 }
        if ratio >= 1.4 { return 2 }
        if ratio >= 1.15 { return 3 }
        return nil
    }

    private static func isOrdered(_ list: NSTextList) -> Bool {
        let format = list.markerFormat.rawValue.lowercased()
        return format.contains("decimal") || format.contains("alpha") || format.contains("roman")
    }
}
