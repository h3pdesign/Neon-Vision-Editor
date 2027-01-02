#if os(macOS)
import AppKit
import CoreText
import OSLog
import SwiftUI

struct VirtualEditorHexColorLiteral: Equatable {
    let range: NSRange
    let token: String
    let color: NSColor
}

/// Where the AI ghost text goes: inline after the caret, or in a bubble on
/// the next row when text follows the caret on the same row (#1116).
nonisolated enum VirtualEditorInlineSuggestionPlacement {
    static func usesBubble(trailingText: String) -> Bool {
        !trailingText.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty
    }

    /// Baseline for the bubble in flipped canvas coordinates: one row below
    /// the caret's row, one row above when the canvas ends below it, or the
    /// caret's own row when neither fits (a one-line canvas), where the
    /// opaque bubble still keeps the suggestion readable.
    static func bubbleBaseline(
        rowBaseline: CGFloat,
        lineHeight: CGFloat,
        ascent: CGFloat,
        descent: CGFloat,
        minY: CGFloat,
        maxY: CGFloat
    ) -> CGFloat {
        let below = rowBaseline + lineHeight
        if below + descent + 3 <= maxY { return below }
        let above = rowBaseline - lineHeight
        if above - ascent - 3 >= minY { return above }
        return rowBaseline
    }

    enum BubblePosition: Equatable {
        /// After the text of the caret's own row, where nothing can be covered.
        case lineEnd
        /// The row below or above, only where that row's text ends before the bubble.
        case below, above
        /// No free place: the row below (or above), covering its text as before.
        case fallback
    }

    /// Where the bubble covers no document text (#1126 review): after the
    /// caret row's text when it fits the visible width, else a neighboring
    /// row whose text ends left of the caret. Text-end positions are in
    /// canvas x; nil means the neighbor row doesn't exist (nothing to cover).
    static func bubblePosition(
        caretX: CGFloat,
        bubbleWidth: CGFloat,
        rowTextEndX: CGFloat,
        visibleMaxX: CGFloat,
        belowTextEndX: CGFloat?,
        aboveTextEndX: CGFloat?,
        hasRoomBelow: Bool,
        hasRoomAbove: Bool
    ) -> BubblePosition {
        let gap: CGFloat = 12
        if rowTextEndX + gap + bubbleWidth <= visibleMaxX { return .lineEnd }
        if hasRoomBelow, (belowTextEndX ?? 0) + gap <= caretX { return .below }
        if hasRoomAbove, (aboveTextEndX ?? 0) + gap <= caretX { return .above }
        return .fallback
    }
}

enum VirtualEditorHexColorPreview {
    private static let supportedLanguages: Set<String> = ["css", "html", "xml", "svg", "json", "jsonc", "json5"]
    private static let literalRegex = try! NSRegularExpression(pattern: "#[0-9A-Fa-f]{3,8}")

    static func isSupported(language: String) -> Bool {
        supportedLanguages.contains(language.lowercased())
    }

    static func literals(in line: String, absoluteStart: Int) -> [VirtualEditorHexColorLiteral] {
        let source = line as NSString
        let matches = literalRegex.matches(in: line, range: NSRange(location: 0, length: source.length))
        return matches.compactMap { match in
            let token = source.substring(with: match.range)
            let digitCount = token.dropFirst().utf16.count
            guard [3, 4, 6, 8].contains(digitCount),
                  isBoundary(source, before: match.range.location),
                  isBoundary(source, after: NSMaxRange(match.range)),
                  let color = color(for: token) else { return nil }
            return VirtualEditorHexColorLiteral(
                range: NSRange(location: absoluteStart + match.range.location, length: match.range.length),
                token: token,
                color: color
            )
        }
    }

    static func replacement(for color: NSColor, preserving token: String) -> String? {
        guard let rgb = color.usingColorSpace(.deviceRGB) else { return nil }
        let red = Int((rgb.redComponent * 255).rounded())
        let green = Int((rgb.greenComponent * 255).rounded())
        let blue = Int((rgb.blueComponent * 255).rounded())
        let alpha = Int((rgb.alphaComponent * 255).rounded())
        let digitCount = token.dropFirst().utf16.count
        let includesAlpha = [4, 8].contains(digitCount)
        let full = includesAlpha
            ? String(format: "#%02X%02X%02X%02X", red, green, blue, alpha)
            : String(format: "#%02X%02X%02X", red, green, blue)
        if [3, 4].contains(digitCount),
           red % 17 == 0, green % 17 == 0, blue % 17 == 0,
           !includesAlpha || alpha % 17 == 0 {
            let components = [red, green, blue].map { String(format: "%X", $0 / 17) }
            return includesAlpha
                ? "#\(components.joined())\(String(format: "%X", alpha / 17))"
                : "#\(components.joined())"
        }
        return full
    }

    private static func color(for token: String) -> NSColor? {
        let digits = Array(token.dropFirst())
        let values: [Int]
        switch digits.count {
        case 3, 4:
            values = digits.map { Int(String(repeating: String($0), count: 2), radix: 16) ?? 0 }
        case 6, 8:
            values = stride(from: 0, to: digits.count, by: 2).map {
                Int(String(digits[$0..<$0 + 2]), radix: 16) ?? 0
            }
        default:
            return nil
        }
        let alpha = values.count == 4 ? values[3] : 255
        return NSColor(
            calibratedRed: CGFloat(values[0]) / 255,
            green: CGFloat(values[1]) / 255,
            blue: CGFloat(values[2]) / 255,
            alpha: CGFloat(alpha) / 255
        )
    }

    private static func isBoundary(_ source: NSString, before index: Int) -> Bool {
        guard index > 0 else { return true }
        return !isHexDigit(source.character(at: index - 1))
    }

    private static func isBoundary(_ source: NSString, after index: Int) -> Bool {
        guard index < source.length else { return true }
        return !isHexDigit(source.character(at: index))
    }

    private static func isHexDigit(_ codeUnit: unichar) -> Bool {
        switch codeUnit {
        case 48...57, 65...70, 97...102:
            return true
        default:
            return false
        }
    }
}

@MainActor
private final class VirtualEditorColorPickerState {
    var literal: VirtualEditorHexColorLiteral

    init(literal: VirtualEditorHexColorLiteral) {
        self.literal = literal
    }
}

@MainActor
private final class VirtualEditorColorPickerViewController: NSViewController {
    let colorWell: NSColorWell
    var onColorChange: ((NSColor) -> Void)?

    init(color: NSColor, token: String, isReadOnly: Bool) {
        colorWell = NSColorWell(style: .expanded)
        super.init(nibName: nil, bundle: nil)
        colorWell.color = color
        colorWell.isEnabled = !isReadOnly
        colorWell.toolTip = String.localizedStringWithFormat(
            NSLocalizedString("Edit %@", comment: "Edit color token tooltip"), token
        )
        colorWell.setAccessibilityLabel(String.localizedStringWithFormat(
            NSLocalizedString("Color for %@", comment: "Accessibility label for a color token well"), token
        ))
        colorWell.target = self
        colorWell.action = #selector(colorChanged(_:))
    }

    required init?(coder: NSCoder) { fatalError("init(coder:) has not been implemented") }

    override func loadView() {
        let container = NSView(frame: NSRect(x: 0, y: 0, width: 280, height: 220))
        let stack = NSStackView(views: [colorWell])
        stack.orientation = .vertical
        stack.alignment = .centerX
        stack.translatesAutoresizingMaskIntoConstraints = false
        container.addSubview(stack)
        NSLayoutConstraint.activate([
            stack.leadingAnchor.constraint(equalTo: container.leadingAnchor, constant: 12),
            stack.trailingAnchor.constraint(equalTo: container.trailingAnchor, constant: -12),
            stack.topAnchor.constraint(equalTo: container.topAnchor, constant: 12),
            stack.bottomAnchor.constraint(equalTo: container.bottomAnchor, constant: -12),
            colorWell.widthAnchor.constraint(equalToConstant: 256),
            colorWell.heightAnchor.constraint(equalToConstant: 196)
        ])
        view = container
    }

    @objc private func colorChanged(_ sender: NSColorWell) {
        onColorChange?(sender.color)
    }
}

struct VirtualEditorVisualFragment {
    let absoluteStartUTF16: Int
    let lengthUTF16: Int
    let line: CTLine
}

/// The selected part of one visual row. `continuesPastRowEnd` is true when
/// the selection covers the row's line break or wraps on to the next row, so
/// the highlight runs to the right edge like NSTextView and stays continuous
/// across blank lines (#1230).
struct VirtualEditorRowSelection: Equatable {
    let start: Int
    let end: Int
    let continuesPastRowEnd: Bool

    static func make(
        rowStart: Int,
        rowLength: Int,
        endsLogicalLine: Bool,
        selectionStart: Int,
        selectionEnd: Int
    ) -> VirtualEditorRowSelection? {
        guard selectionEnd > selectionStart else { return nil }
        let rowEnd = rowStart + rowLength
        let start = max(rowStart, selectionStart)
        let end = min(rowEnd, selectionEnd)
        // A wrapped row's end is the next row's start, so a selection that
        // begins there belongs to the next row. A logical line's end is its
        // line break, which a selection starting there does include.
        let startsBeforeBreak = endsLogicalLine ? selectionStart <= rowEnd : selectionStart < rowEnd
        let continues = selectionEnd > rowEnd && startsBeforeBreak
        guard start < end || continues else { return nil }
        return VirtualEditorRowSelection(start: start, end: max(start, end), continuesPastRowEnd: continues)
    }
}

struct VirtualEditorViewportLine: Sendable {
    let localLine: Int
    let startUTF16: Int
    let text: String
}

nonisolated private struct VirtualEditorSyntaxSpan: Sendable {
    let range: NSRange
    let color: Color?
    let bold: Bool
    let italic: Bool
    let underline: Bool

    private init(range: NSRange, color: Color?, bold: Bool, italic: Bool, underline: Bool) {
        self.range = range
        self.color = color
        self.bold = bold
        self.italic = italic
        self.underline = underline
    }

    init(range: NSRange, color: Color) {
        self.init(range: range, color: color, bold: false, italic: false, underline: false)
    }

    init(range: NSRange, bold: Bool = false, italic: Bool = false, underline: Bool = false) {
        self.init(range: range, color: nil, bold: bold, italic: italic, underline: underline)
    }
}

nonisolated private struct VirtualEditorSyntaxLineCacheKey: Hashable, Sendable {
    let language: String
    let theme: String
    let text: String
}

private enum VirtualEditorSyntaxLineCache {
    nonisolated private static let maximumEntryCount = 2_048
    nonisolated private static let maximumCachedLineLength = 8_192
    nonisolated static let storage = NVELock<[VirtualEditorSyntaxLineCacheKey: [VirtualEditorSyntaxSpan]]>([:])

    nonisolated static func spans(for key: VirtualEditorSyntaxLineCacheKey) -> [VirtualEditorSyntaxSpan]? {
        guard key.text.utf16.count <= maximumCachedLineLength else { return nil }
        return storage.withLock { $0[key] }
    }

    nonisolated static func store(_ spans: [VirtualEditorSyntaxSpan], for key: VirtualEditorSyntaxLineCacheKey) {
        guard key.text.utf16.count <= maximumCachedLineLength else { return }
        storage.withLock { cache in
            if cache[key] == nil, cache.count >= maximumEntryCount, let evictionKey = cache.keys.first {
                cache.removeValue(forKey: evictionKey)
            }
            cache[key] = spans
        }
    }
}

struct VirtualEditorVisualFragmentCache {
    private struct Entry {
        let width: CGFloat
        let wraps: Bool
        let fragments: [VirtualEditorVisualFragment]
    }

    private var entries: [Int: Entry] = [:]

    mutating func fragments(
        for attributed: NSAttributedString,
        localLine: Int,
        lineStartUTF16: Int,
        width: CGFloat,
        wraps: Bool
    ) -> [VirtualEditorVisualFragment] {
        if let cached = entries[localLine],
           abs(cached.width - width) < 0.5,
           cached.wraps == wraps {
            return cached.fragments
        }
        let fragments = VirtualEditorVisualLayout.fragments(
            for: attributed,
            lineStartUTF16: lineStartUTF16,
            width: width,
            wraps: wraps
        )
        entries[localLine] = Entry(width: width, wraps: wraps, fragments: fragments)
        return fragments
    }

    mutating func removeAll(keepingCapacity: Bool = false) {
        entries.removeAll(keepingCapacity: keepingCapacity)
    }
}

enum VirtualEditorVisualLayout {
    /// Room above the first line, so it does not sit right under the path bar.
    /// Line numbers, the caret and clicks all follow the row baselines.
    static let textTopInset: CGFloat = 10

    static func baseline(
        rowOrigin: Int,
        lineHeight: CGFloat,
        fontAscender: CGFloat,
        topInset: CGFloat = textTopInset
    ) -> CGFloat {
        CGFloat(rowOrigin) * lineHeight + fontAscender + topInset
    }

    static func lineNumberOriginY(baseline: CGFloat, fontAscender: CGFloat) -> CGFloat {
        baseline - fontAscender
    }

    static func fragments(
        for attributed: NSAttributedString,
        lineStartUTF16: Int,
        width: CGFloat,
        wraps: Bool
    ) -> [VirtualEditorVisualFragment] {
        let length = attributed.length
        guard length > 0 else {
            return [VirtualEditorVisualFragment(
                absoluteStartUTF16: lineStartUTF16,
                lengthUTF16: 0,
                line: CTLineCreateWithAttributedString(attributed)
            )]
        }
        guard wraps else {
            return [VirtualEditorVisualFragment(
                absoluteStartUTF16: lineStartUTF16,
                lengthUTF16: length,
                line: CTLineCreateWithAttributedString(attributed)
            )]
        }
        let typesetter = CTTypesetterCreateWithAttributedString(attributed)
        var result: [VirtualEditorVisualFragment] = []
        var location = 0
        while location < length {
            let count = max(1, CTTypesetterSuggestLineBreak(typesetter, location, max(1, width)))
            let safeCount = min(count, length - location)
            result.append(VirtualEditorVisualFragment(
                absoluteStartUTF16: lineStartUTF16 + location,
                lengthUTF16: safeCount,
                line: CTTypesetterCreateLine(typesetter, CFRange(location: location, length: safeCount))
            ))
            location += safeCount
        }
        return result
    }
}

enum VirtualEditorWheelZoom {
    static func fontSizeDelta(
        scrollingDeltaY: CGFloat,
        fallbackDeltaY: CGFloat,
        hasPreciseScrollingDeltas: Bool = true
    ) -> CGFloat {
        let rawDelta = abs(scrollingDeltaY) > 0.001 ? scrollingDeltaY : fallbackDeltaY
        if !hasPreciseScrollingDeltas, abs(rawDelta) > 0.001 {
            return rawDelta.sign == .minus ? -1 : 1
        }
        return rawDelta * 0.2
    }
}

/// Bounded row accounting for wrapped text. Unloaded logical lines use an
/// estimate; the loaded viewport supplies exact fragment rows.
struct VirtualEditorVisualRowIndex {
    let logicalLineCount: Int
    let estimatedRowsPerLogicalLine: CGFloat

    var estimatedRowCount: Int {
        max(1, Int(ceil(CGFloat(max(1, logicalLineCount)) * estimatedRowsPerLogicalLine)))
    }

    func rowOrigin(forLogicalLine line: Int) -> Int {
        min(estimatedRowCount - 1, max(0, Int(floor(CGFloat(max(0, line)) * estimatedRowsPerLogicalLine))))
    }

    /// Whether a new measurement should replace the current estimate. Small
    /// per-line differences still add whole rows in a long document: a 0.01
    /// increase over 500 lines is five wrapped rows the scroll extent would
    /// never reach (#1269). Growth by at least one row always applies;
    /// shrinking keeps the tolerance so samples do not make the scrollbar jump,
    /// unless the measurement covered every line.
    static func shouldApplyMeasurement(
        previous: CGFloat,
        observed: CGFloat,
        logicalLineCount: Int,
        measurementIsComplete: Bool
    ) -> Bool {
        guard observed.isFinite else { return false }
        if abs(observed - previous) > 0.05 { return true }
        let lines = CGFloat(max(1, logicalLineCount))
        let previousRows = ceil(lines * max(1, previous))
        let observedRows = ceil(lines * max(1, observed))
        if observedRows > previousRows { return true }
        return measurementIsComplete && observedRows != previousRows
    }

    /// The estimate whose scroll extent holds every row from the loaded
    /// window's first line to the document end, or nil when the current
    /// extent already does. Used when the laid-out rows reach the document's
    /// last line, so the end is always reachable (#1269).
    ///
    /// The window's own row origin moves with the estimate, so the result is
    /// solved for both: with e = rows / (lines - origin),
    /// floor(origin * e) + rows <= lines * e. One step is enough; growing by
    /// the bare row count would creep toward this value over many redraws.
    func estimateCovering(rowsFromLine windowLineOrigin: Int, rowCount: Int) -> CGFloat? {
        let lines = max(1, logicalLineCount)
        let origin = min(max(0, windowLineOrigin), lines - 1)
        guard rowOrigin(forLogicalLine: origin) + rowCount > estimatedRowCount else { return nil }
        return max(estimatedRowsPerLogicalLine, 1, CGFloat(rowCount) / CGFloat(lines - origin))
    }

    static func smoothedEstimate(previous: CGFloat, observed: CGFloat) -> CGFloat {
        min(4, max(1, previous * 0.75 + observed * 0.25))
    }

    /// Growing the scroll extent must happen in one pass. A smoothed increase
    /// can leave wrapped rows beyond AppKit's reachable document height until
    /// another unrelated resize occurs. Shrinking remains gradual so ordinary
    /// viewport samples do not make the scrollbar jump inward.
    static func scrollExtentEstimate(
        previous: CGFloat,
        observed: CGFloat,
        measurementIsComplete: Bool = false
    ) -> CGFloat {
        guard observed.isFinite else { return max(1, previous) }
        let safeObserved = max(1, observed)
        if measurementIsComplete { return safeObserved }
        guard safeObserved < previous else { return safeObserved }
        return max(safeObserved, previous * 0.75 + safeObserved * 0.25)
    }
}

enum VirtualEditorVisualMetricSampling {
    /// Lines measured for the rows-per-line estimate: every line up to the
    /// limit, otherwise evenly spread blocks of consecutive lines. Single lines
    /// at a fixed stride alias with regular patterns such as Markdown's
    /// alternating paragraph and blank lines, which hid every wrapped
    /// paragraph from the estimate and left the document end out of reach
    /// of the scroll extent (#1228).
    static func sampledLineIndices(lineCount: Int, limit: Int, blockLength: Int = 8) -> [Int] {
        guard lineCount > 0, limit > 0 else { return [] }
        guard lineCount > limit else { return Array(0..<lineCount) }
        let block = max(1, min(blockLength, limit))
        let blockCount = max(1, limit / block)
        let lastStart = lineCount - block
        var indices: [Int] = []
        indices.reserveCapacity(blockCount * block)
        for blockIndex in 0..<blockCount {
            let start = blockCount == 1 ? 0 : blockIndex * lastStart / (blockCount - 1)
            for offset in 0..<block { indices.append(start + offset) }
        }
        return indices
    }
}

enum VirtualEditorScrollAnchorPolicy {
    static func anchorLine(
        scrollY: CGFloat,
        lineHeight: CGFloat,
        estimatedRowsPerLogicalLine: CGFloat,
        prefetchLines: Int,
        documentLineCount: Int,
        isAtBottom: Bool
    ) -> Int {
        if isAtBottom {
            return max(0, documentLineCount - 1)
        }

        let rowHeight = max(1, lineHeight * max(1, estimatedRowsPerLogicalLine))
        return max(0, Int(scrollY / rowHeight) - max(0, prefetchLines))
    }

    /// Reload before the visible viewport reaches the end of the currently
    /// decoded window. The anchor already includes a prefetch margin, so the
    /// boundary must also account for the number of logical lines visible on
    /// screen; otherwise a bounded window can expose a blank tail while the
    /// user is still scrolling toward the next window.
    static func shouldReloadViewport(
        targetLine: Int,
        viewportLineOrigin: Int,
        loadedLineCount: Int,
        lineHeight: CGFloat,
        estimatedRowsPerLogicalLine: CGFloat,
        viewportHeight: CGFloat,
        prefetchLines: Int
    ) -> Bool {
        guard loadedLineCount > 0 else { return true }
        let rowHeight = max(1, lineHeight * max(1, estimatedRowsPerLogicalLine))
        let visibleLineCount = max(1, Int(ceil(max(lineHeight, viewportHeight) / rowHeight)))
        let reloadBoundary = viewportLineOrigin + loadedLineCount - visibleLineCount - max(0, prefetchLines)
        return targetLine < viewportLineOrigin || targetLine >= reloadBoundary
    }
}

struct VirtualEditorVisualRowsCacheKey: Equatable {
    let configuration: String
    let contentRevision: Int?
    let externalContentRevision: Int?
    let viewportLineOrigin: Int
    let availableWidthInHalfPoints: Int
    let lineHeightInHundredths: Int
}

enum VirtualEditorVisualRowWindowPolicy {
    /// Keeps one full viewport of rows prepared beyond the visible bottom. The
    /// coverage boundary advances one page at a time, so subpoint scrolling
    /// never invalidates an otherwise reusable Core Text row snapshot.
    static func coveredMaxY(
        visibleMaxY: CGFloat,
        viewportHeight: CGFloat,
        lineHeight: CGFloat
    ) -> CGFloat {
        let safeLineHeight = max(1, lineHeight)
        let rowsPerPage = max(1, Int(ceil(max(safeLineHeight, viewportHeight) / safeLineHeight)))
        let requiredRow = max(1, Int(ceil((max(0, visibleMaxY) + max(safeLineHeight, viewportHeight)) / safeLineHeight)))
        let coveredRows = Int(ceil(Double(requiredRow) / Double(rowsPerPage))) * rowsPerPage
        return CGFloat(coveredRows) * safeLineHeight
    }
}

struct VirtualEditorViewportPublicationSnapshot: Equatable {
    let documentIdentifier: String?
    let topFraction: Double
    let heightFraction: Double
}

enum VirtualEditorViewportPublicationPolicy {
    static let minimumFractionDelta = 0.001

    static func shouldPublish(
        previous: VirtualEditorViewportPublicationSnapshot?,
        next: VirtualEditorViewportPublicationSnapshot,
        force: Bool = false
    ) -> Bool {
        guard !force, let previous else { return true }
        guard previous.documentIdentifier == next.documentIdentifier else { return true }
        return abs(previous.topFraction - next.topFraction) >= minimumFractionDelta ||
            abs(previous.heightFraction - next.heightFraction) >= minimumFractionDelta
    }
}

enum VirtualEditorCanvasInvalidationPolicy {
    static func requiresFullInvalidation(didReloadViewport: Bool, didResize: Bool) -> Bool {
        didReloadViewport || didResize
    }

    static func requiresVisibleInvalidation(
        didScroll: Bool,
        didReloadViewport: Bool,
        didResize: Bool
    ) -> Bool {
        didScroll && !requiresFullInvalidation(
            didReloadViewport: didReloadViewport,
            didResize: didResize
        )
    }
}

/// The macOS production editor surface. It intentionally does not use NSTextView
/// or TextKit: only a bounded EditorDocument viewport is decoded and laid out.
struct VirtualEditorView: NSViewRepresentable {
    let document: (any EditorDocument)?
    let documentID: UUID?
    let documentResourceID: String
    let documentDisplayName: String
    let contentRevision: Int
    let externalContentRevision: Int
    let storedCaretLocation: Int?
    let language: String
    let colorScheme: ColorScheme
    let themeRefreshToken: Int
    let fontSize: CGFloat
    let fontName: String
    let lineHeightMultiplier: CGFloat
    let isReadOnly: Bool
    let translucentBackgroundEnabled: Bool
    let showsLineNumbers: Bool
    let highlightCurrentLine: Bool
    let lineWrapEnabled: Bool
    let showsInvisibleCharacters: Bool
    let showsIndentationGuides: Bool
    let showsScopeGuides: Bool
    let highlightsScopeBackground: Bool
    let highlightsMatchingBrackets: Bool
    let autoIndentEnabled: Bool
    let autoCloseBracketsEnabled: Bool
    let indentStyle: String
    let indentWidth: Int
    var columnGuide: Int = 0
    var bookmarkedLines: [Int] = []
    let isSplitPaneResizeInProgress: Bool
    let preferredLayoutWidth: CGFloat?
    let focusesEditorOnInitialWindowAttachment: Bool
    let onFontSizeChange: ((CGFloat) -> Void)?
    let onTextMutation: ((EditorTextMutation) -> Bool)?
    var onFirstDraw: ((UUID, String) -> Void)? = nil

    func sizeThatFits(_ proposal: ProposedViewSize, nsView: VirtualEditorScrollView, context: Context) -> CGSize? {
        VirtualEditorLayoutSizing.sizeThatFits(
            proposedWidth: proposal.width,
            proposedHeight: proposal.height,
            preferredWidth: preferredLayoutWidth
        )
    }

    func makeNSView(context: Context) -> VirtualEditorScrollView {
        makeEditorView()
    }

    /// The AppKit document controller uses the same engine and configuration as
    /// the representable, without installing a SwiftUI graph around the canvas.
    func makeEditorView() -> VirtualEditorScrollView {
        let view = VirtualEditorScrollView()
        view.focusesEditorOnInitialWindowAttachment = focusesEditorOnInitialWindowAttachment
        updateEditorView(view)
        return view
    }

    func updateNSView(_ nsView: VirtualEditorScrollView, context: Context) {
        updateEditorView(nsView)
    }

    func updateEditorView(_ nsView: VirtualEditorScrollView) {
        nsView.configure(
            document: document,
            documentID: documentID,
            resourceID: documentResourceID,
            displayName: documentDisplayName,
            contentRevision: contentRevision,
            externalContentRevision: externalContentRevision,
            caret: storedCaretLocation,
            language: language,
            colorScheme: colorScheme,
            themeRefreshToken: themeRefreshToken,
            fontSize: fontSize,
            fontName: fontName,
            lineHeightMultiplier: lineHeightMultiplier,
            isReadOnly: isReadOnly,
            translucentBackgroundEnabled: translucentBackgroundEnabled,
            showsLineNumbers: showsLineNumbers,
            highlightCurrentLine: highlightCurrentLine,
            lineWrapEnabled: lineWrapEnabled,
            showsInvisibleCharacters: showsInvisibleCharacters,
            showsIndentationGuides: showsIndentationGuides,
            showsScopeGuides: showsScopeGuides,
            highlightsScopeBackground: highlightsScopeBackground,
            highlightsMatchingBrackets: highlightsMatchingBrackets,
            autoIndentEnabled: autoIndentEnabled,
            autoCloseBracketsEnabled: autoCloseBracketsEnabled,
            indentStyle: indentStyle,
            indentWidth: indentWidth,
            columnGuide: columnGuide,
            bookmarkedLines: bookmarkedLines,
            isSplitPaneResizeInProgress: isSplitPaneResizeInProgress,
            onFontSizeChange: onFontSizeChange,
            onTextMutation: onTextMutation,
            onFirstDraw: onFirstDraw
        )
    }
}

/// A vertical line after a fixed number of characters (80, 100 or 120).
enum VirtualEditorColumnGuide {
    static let choices = [80, 100, 120]

    /// 0 (off) or one of `choices`; any other stored value turns the guide off.
    static func normalized(_ column: Int) -> Int {
        choices.contains(column) ? column : 0
    }

    static func lineX(column: Int, characterWidth: CGFloat, textOriginX: CGFloat) -> CGFloat? {
        let column = normalized(column)
        guard column > 0, characterWidth > 0 else { return nil }
        return textOriginX + CGFloat(column) * characterWidth
    }
}

enum VirtualEditorLayoutSizing {
    static let minimumUsableWidth: CGFloat = 90

    static func sizeThatFits(
        proposedWidth: CGFloat?,
        proposedHeight: CGFloat?,
        preferredWidth: CGFloat?
    ) -> CGSize? {
        if let proposedWidth, proposedWidth >= minimumUsableWidth {
            return CGSize(
                width: min(proposedWidth, preferredWidth ?? proposedWidth),
                height: max(proposedHeight ?? 400, 1)
            )
        }
        guard let preferredWidth else { return nil }
        return CGSize(
            width: max(preferredWidth, minimumUsableWidth),
            height: max(proposedHeight ?? 400, 1)
        )
    }
}

enum VirtualEditorViewportGeometry {
    static func stabilizedSize(
        _ candidate: CGSize,
        previous: CGSize,
        minimumUsableWidth: CGFloat
    ) -> CGSize? {
        guard candidate.width < minimumUsableWidth else { return candidate }
        guard previous.width >= minimumUsableWidth else { return nil }
        return CGSize(width: previous.width, height: candidate.height)
    }

    static func visibleSize(
        contentBounds: CGSize,
        scrollViewBounds: CGSize,
        verticalScrollerWidth: CGFloat
    ) -> CGSize {
        // The clip view can retain the document's previous width while SwiftUI
        // has already changed the scroll view allocation. Only trust that
        // width once it agrees with the allocation; otherwise use the current
        // allocation so wrapping catches up after a sidebar closes as well as
        // while one opens. Excluding the vertical scroller also prevents
        // trailing glyphs from being placed underneath it.
        let allocatedContentWidth = max(1, scrollViewBounds.width - verticalScrollerWidth)
        let width: CGFloat
        if contentBounds.width > 1,
           abs(contentBounds.width - allocatedContentWidth) <= 1 {
            width = contentBounds.width
        } else if scrollViewBounds.width > 1 {
            width = allocatedContentWidth
        } else {
            width = contentBounds.width
        }
        let height = scrollViewBounds.height > 1 ? scrollViewBounds.height : contentBounds.height
        return CGSize(
            width: max(width, 1),
            height: max(height, 1)
        )
    }
}

enum VirtualEditorCoreTextDrawing {
    static func textMatrix(forFlippedCoordinates isFlipped: Bool) -> CGAffineTransform {
        isFlipped ? CGAffineTransform(scaleX: 1, y: -1) : .identity
    }

    static func draw(
        _ line: CTLine,
        in context: CGContext,
        at textPosition: CGPoint,
        flippedCoordinates: Bool
    ) {
        let inheritedTextMatrix = context.textMatrix
        let inheritedTextPosition = context.textPosition
        context.saveGState()
        defer {
            context.restoreGState()
            context.textMatrix = inheritedTextMatrix
            context.textPosition = inheritedTextPosition
        }
        context.textMatrix = textMatrix(forFlippedCoordinates: flippedCoordinates)
        context.textPosition = textPosition
        CTLineDraw(line, context)
    }
}

enum VirtualEditorResizePolicy {
    static func shouldReflow(isSplitPaneResizeInProgress: Bool) -> Bool {
        !isSplitPaneResizeInProgress
    }
}

enum VirtualEditorKeyRouting {
    // Carbon virtual key code for the physical W key.
    private static let physicalWKeyCode: UInt16 = 13

    static func matches(_ event: NSEvent, shortcut: EditorShortcutDescriptor) -> Bool {
        matches(
            charactersIgnoringModifiers: event.charactersIgnoringModifiers,
            keyCode: event.keyCode,
            modifiers: event.modifierFlags,
            shortcut: shortcut
        )
    }

    static func matches(
        charactersIgnoringModifiers: String?,
        keyCode: UInt16,
        modifiers: NSEvent.ModifierFlags,
        shortcut: EditorShortcutDescriptor
    ) -> Bool {
        let flags = modifiers.intersection(.deviceIndependentFlagsMask)
        var resolvedModifiers: EditorShortcutModifiers = []
        if flags.contains(.command) { resolvedModifiers.insert(.command) }
        if flags.contains(.shift) { resolvedModifiers.insert(.shift) }
        if flags.contains(.option) { resolvedModifiers.insert(.alternate) }
        if flags.contains(.control) { resolvedModifiers.insert(.control) }
        guard resolvedModifiers == shortcut.modifiers else { return false }

        switch shortcut.key {
        case "←": return keyCode == 123
        case "→": return keyCode == 124
        case "↓": return keyCode == 125
        case "↑": return keyCode == 126
        case "w" where keyCode == physicalWKeyCode:
            return true
        default:
            return charactersIgnoringModifiers?.lowercased() == shortcut.key.lowercased()
        }
    }

    static func shouldInterpretArrow(modifiers: NSEvent.ModifierFlags) -> Bool {
        modifiers.contains(.command) || modifiers.contains(.control)
    }
}

/// Word list for system dictionary completion (#926), drawn above the
/// editor's scroll view so it is never clipped by a short document.
@MainActor
final class VirtualEditorCompletionListView: NSView {
    static let inset: CGFloat = 4
    var onSelect: ((Int) -> Void)?
    private var words: [String] = []
    private var selection = 0
    private var rowHeight: CGFloat = 18
    private var font = NSFont.monospacedSystemFont(ofSize: 13, weight: .regular)

    override var isFlipped: Bool { true }
    override func acceptsFirstMouse(for event: NSEvent?) -> Bool { true }

    func update(words: [String], selection: Int, rowHeight: CGFloat, font: NSFont, appearance: NSAppearance?) {
        self.words = words
        self.selection = selection
        self.rowHeight = rowHeight
        self.font = font
        self.appearance = appearance
        needsDisplay = true
    }

    private func rowRect(_ index: Int) -> NSRect {
        NSRect(x: Self.inset, y: Self.inset + CGFloat(index) * rowHeight,
               width: bounds.width - Self.inset * 2, height: rowHeight)
    }

    override func draw(_ dirtyRect: NSRect) {
        let panel = NSBezierPath(roundedRect: bounds.insetBy(dx: 0.5, dy: 0.5), xRadius: 6, yRadius: 6)
        NSColor.controlBackgroundColor.setFill()
        panel.fill()
        NSColor.separatorColor.setStroke()
        panel.lineWidth = 1
        panel.stroke()
        for (index, word) in words.enumerated() {
            let rect = rowRect(index)
            let isSelected = index == selection
            if isSelected {
                NSColor.selectedContentBackgroundColor.setFill()
                NSBezierPath(roundedRect: rect, xRadius: 4, yRadius: 4).fill()
            }
            (word as NSString).draw(
                at: NSPoint(x: rect.minX + 6, y: rect.minY + 3),
                withAttributes: [
                    .font: font,
                    .foregroundColor: isSelected ? NSColor.alternateSelectedControlTextColor : NSColor.labelColor
                ]
            )
        }
    }

    override func mouseDown(with event: NSEvent) {
        let point = convert(event.locationInWindow, from: nil)
        guard let index = words.indices.first(where: { rowRect($0).contains(point) }) else { return }
        onSelect?(index)
    }
}

/// A mouse wheel notch arrives as whole lines, which AppKit multiplies by the
/// scroll view's line scroll. NSScrollView defaults to 10 points, a quarter of
/// the 40 points WebKit moves the Markdown preview per notch, so the editor felt
/// four times slower under the same wheel. Trackpad and Magic Mouse deltas are
/// in points and do not use this value.
@MainActor
enum VirtualEditorWheelScrollPolicy {
    static let pointsPerLine: CGFloat = 40

    static func apply(to scrollView: NSScrollView) {
        scrollView.verticalLineScroll = pointsPerLine
        scrollView.horizontalLineScroll = pointsPerLine
    }
}

@MainActor
final class VirtualEditorScrollView: NSScrollView {
    private let canvas = VirtualEditorCanvas()
    private var lastUsableViewportSize = CGSize.zero
    private var isSplitPaneResizeInProgress = false
    private var viewportGeometryRetryCount = 0
    private var isViewportGeometryRetryScheduled = false
    private var isViewportPublicationScheduled = false
    private var lastPublishedViewport: VirtualEditorViewportPublicationSnapshot?
    var focusesEditorOnInitialWindowAttachment = false
    override func viewWillMove(toWindow newWindow: NSWindow?) {
        if let window {
            NotificationCenter.default.removeObserver(self, name: NSWindow.didBecomeKeyNotification, object: window)
            if window.initialFirstResponder === canvas {
                window.initialFirstResponder = nil
            }
        }
        super.viewWillMove(toWindow: newWindow)
    }

    override init(frame frameRect: NSRect) {
        super.init(frame: frameRect)
        drawsBackground = false
        hasVerticalScroller = true
        hasHorizontalScroller = true
        // The canvas owns the solid fallback fill. Keeping both scroll-view
        // layers clear is required in translucent mode; otherwise AppKit's
        // clip view paints its default white surface behind the canvas.
        MacOverlayScrollerPolicy.configure(self, clearBackground: true)
        borderType = .noBorder
        VirtualEditorWheelScrollPolicy.apply(to: self)
        documentView = canvas
        contentView.postsBoundsChangedNotifications = true
        postsFrameChangedNotifications = true
        NotificationCenter.default.addObserver(
            self,
            selector: #selector(boundsDidChange),
            name: NSView.boundsDidChangeNotification,
            object: contentView
        )
        NotificationCenter.default.addObserver(
            self,
            selector: #selector(frameDidChange),
            name: NSView.frameDidChangeNotification,
            object: self
        )
        NotificationCenter.default.addObserver(
            self,
            selector: #selector(handleEditorViewportCommand(_:)),
            name: .scrollEditorViewportToFraction,
            object: nil
        )
        NotificationCenter.default.addObserver(
            self,
            selector: #selector(handleEditorViewportRequest(_:)),
            name: .requestEditorViewport,
            object: nil
        )
    }

    required init?(coder: NSCoder) { fatalError("init(coder:) has not been implemented") }
    deinit { NotificationCenter.default.removeObserver(self) }

    @objc private func handleEditorViewportCommand(_ notification: Notification) {
        guard let fraction = notification.userInfo?[EditorCommandUserInfo.viewportTopFraction] as? Double else { return }
        guard let requestedID = notification.userInfo?[EditorCommandUserInfo.documentID] as? String,
              requestedID == canvas.documentIdentifier else { return }
        let maximum = max(0, canvas.logicalHeight - contentView.bounds.height)
        contentView.scroll(to: NSPoint(x: contentView.bounds.minX, y: CGFloat(min(max(fraction, 0), 1)) * maximum))
        reflectScrolledClipView(contentView)
        canvas.reloadViewportIfNeeded(scrollY: contentView.bounds.minY)
    }

    @objc private func handleEditorViewportRequest(_ notification: Notification) {
        guard let requestedID = notification.userInfo?[EditorCommandUserInfo.documentID] as? String,
              requestedID == canvas.documentIdentifier else { return }
        publishViewport(force: true)
    }

    override func magnify(with event: NSEvent) {
        canvas.adjustFontSize(by: event.magnification * 10)
    }

    override func scrollWheel(with event: NSEvent) {
        let flags = event.modifierFlags.intersection(.deviceIndependentFlagsMask)
        guard flags.contains(.shift) else {
            super.scrollWheel(with: event)
            return
        }

        let delta = VirtualEditorWheelZoom.fontSizeDelta(
            scrollingDeltaY: event.scrollingDeltaY,
            fallbackDeltaY: event.deltaY,
            hasPreciseScrollingDeltas: event.hasPreciseScrollingDeltas
        )
        guard abs(delta) >= 0.01 else { return }
        canvas.adjustFontSize(by: delta)
    }

    func configure(
        document: (any EditorDocument)?, documentID: UUID?, resourceID: String, displayName: String,
        contentRevision: Int, externalContentRevision: Int,
        caret: Int?, language: String, colorScheme: ColorScheme,
        themeRefreshToken: Int = 0, fontSize: CGFloat,
        fontName: String, lineHeightMultiplier: CGFloat,
        isReadOnly: Bool, translucentBackgroundEnabled: Bool, showsLineNumbers: Bool, highlightCurrentLine: Bool,
        lineWrapEnabled: Bool, showsInvisibleCharacters: Bool, showsIndentationGuides: Bool,
        showsScopeGuides: Bool, highlightsScopeBackground: Bool,
        highlightsMatchingBrackets: Bool, autoIndentEnabled: Bool, autoCloseBracketsEnabled: Bool,
        indentStyle: String = "spaces", indentWidth: Int = 4, columnGuide: Int = 0,
        bookmarkedLines: [Int] = [],
        isSplitPaneResizeInProgress: Bool,
        onFontSizeChange: ((CGFloat) -> Void)?, onTextMutation: ((EditorTextMutation) -> Bool)?,
        onFirstDraw: ((UUID, String) -> Void)? = nil
    ) {
        self.isSplitPaneResizeInProgress = isSplitPaneResizeInProgress
        hasHorizontalScroller = !lineWrapEnabled
        MacOverlayScrollerPolicy.configure(self, clearBackground: true)
        canvas.configure(
            document: document, documentID: documentID, resourceID: resourceID, displayName: displayName,
            contentRevision: contentRevision, externalContentRevision: externalContentRevision,
            caret: caret, language: language, colorScheme: colorScheme,
            themeRefreshToken: themeRefreshToken,
            fontSize: fontSize, fontName: fontName, lineHeightMultiplier: lineHeightMultiplier,
            isReadOnly: isReadOnly,
            translucentBackgroundEnabled: translucentBackgroundEnabled,
            showsLineNumbers: showsLineNumbers, highlightCurrentLine: highlightCurrentLine,
            lineWrapEnabled: lineWrapEnabled, showsInvisibleCharacters: showsInvisibleCharacters,
            showsIndentationGuides: showsIndentationGuides,
            showsScopeGuides: showsScopeGuides,
            highlightsScopeBackground: highlightsScopeBackground,
            highlightsMatchingBrackets: highlightsMatchingBrackets,
            autoIndentEnabled: autoIndentEnabled,
            autoCloseBracketsEnabled: autoCloseBracketsEnabled,
            indentStyle: indentStyle,
            indentWidth: indentWidth,
            columnGuide: columnGuide,
            bookmarkedLines: bookmarkedLines,
            onFontSizeChange: onFontSizeChange, onTextMutation: onTextMutation,
            onFirstDraw: onFirstDraw
        )
        if let documentID {
            EditorPerformanceMonitor.shared.markSwiftUIEditorUpdated(tabID: documentID)
        }
        if VirtualEditorResizePolicy.shouldReflow(isSplitPaneResizeInProgress: isSplitPaneResizeInProgress) {
            updateCanvasGeometry()
        }
    }

    override func layout() {
        super.layout()
        updateCanvasGeometry()
    }

    override func viewDidMoveToWindow() {
        super.viewDidMoveToWindow()
        guard let window else { return }

        if focusesEditorOnInitialWindowAttachment {
            NotificationCenter.default.addObserver(
                self, selector: #selector(restoreEditorFocusIfUnclaimed),
                name: NSWindow.didBecomeKeyNotification, object: window
            )
            restoreEditorFocusIfUnclaimed()
        }

        // SwiftUI can replace the surrounding hierarchy (for example when a
        // workspace mode hides every sidebar) before the scroll view receives
        // its final bounds. Restart the bounded retry budget at the AppKit
        // attachment point so the canvas is remeasured after that layout pass.
        viewportGeometryRetryCount = 0
        scheduleViewportGeometryRetry()
    }

    @objc private func restoreEditorFocusIfUnclaimed() {
        guard let window, window.attachedSheet == nil else { return }
        let responder = window.firstResponder
        let hostingPlaceholder = (responder as? NSView).map {
            $0 === window.contentView || ($0 !== self && self.isDescendant(of: $0))
        } ?? false
        guard responder == nil || responder === window || hostingPlaceholder else { return }
        window.initialFirstResponder = canvas
        window.makeFirstResponder(canvas)
    }

    private func updateCanvasGeometry() {
        guard VirtualEditorResizePolicy.shouldReflow(isSplitPaneResizeInProgress: isSplitPaneResizeInProgress) else {
            return
        }
        guard let viewportSize = visibleViewportSize else {
            scheduleViewportGeometryRetry()
            return
        }
        viewportGeometryRetryCount = 0
        let didResize = canvas.setViewportSize(viewportSize)
        guard didResize || canvas.frame.width <= 1 else { return }
        canvas.recalculateVisualMetrics()
        canvas.setFrameSize(NSSize(width: canvas.contentWidth, height: canvas.logicalHeight))
        // A resize (window resize, move to another display) changes the visible
        // fraction without a scroll, and the bounds handler then sees no resize.
        // Publish here so the minimap viewport marker follows the new geometry.
        scheduleViewportPublication()
    }

    private var visibleViewportSize: CGSize? {
        let candidate = VirtualEditorViewportGeometry.visibleSize(
            contentBounds: contentView.bounds.size,
            scrollViewBounds: bounds.size,
            verticalScrollerWidth: scrollerStyle == .overlay
                ? 0
                : (verticalScroller?.frame.width ?? 0)
        )
        let stabilized = VirtualEditorViewportGeometry.stabilizedSize(
            candidate,
            previous: lastUsableViewportSize,
            minimumUsableWidth: canvas.minimumUsableViewportWidth
        )
        if stabilized != nil, candidate.width >= canvas.minimumUsableViewportWidth {
            lastUsableViewportSize = candidate
        }
        return stabilized
    }

    private func scheduleViewportGeometryRetry() {
        guard !isViewportGeometryRetryScheduled, viewportGeometryRetryCount < 3 else { return }
        isViewportGeometryRetryScheduled = true
        viewportGeometryRetryCount += 1
        DispatchQueue.main.asyncAfter(deadline: .now() + 0.02) { [weak self] in
            guard let self else { return }
            self.isViewportGeometryRetryScheduled = false
            self.updateCanvasGeometry()
        }
    }

    @objc private func frameDidChange() {
        updateCanvasGeometry()
    }

    @objc private func boundsDidChange() {
        updateForVisibleBoundsChange()
    }

    func updateForVisibleBoundsChange() {
        let scrollY = contentView.bounds.minY
        let didScroll = abs(scrollY - canvas.lastScrollY) >= 0.5
        let didResize: Bool
        if VirtualEditorResizePolicy.shouldReflow(isSplitPaneResizeInProgress: isSplitPaneResizeInProgress),
           let viewportSize = visibleViewportSize {
            viewportGeometryRetryCount = 0
            didResize = canvas.setViewportSize(viewportSize)
        } else {
            scheduleViewportGeometryRetry()
            didResize = false
        }
        guard didScroll || didResize else { return }
        canvas.lastScrollY = scrollY
        let previousViewportOrigin = canvas.viewportLineOrigin
        canvas.reloadViewportIfNeeded(scrollY: scrollY)
        let didReloadViewport = previousViewportOrigin != canvas.viewportLineOrigin
        if VirtualEditorCanvasInvalidationPolicy.requiresFullInvalidation(
            didReloadViewport: didReloadViewport,
            didResize: didResize
        ) {
            if didReloadViewport && !didResize {
                canvas.scheduleVisualMetricsRecalculation()
            } else {
                canvas.recalculateVisualMetrics()
            }
            canvas.setFrameSize(NSSize(width: canvas.contentWidth, height: canvas.logicalHeight))
            canvas.lastReloadAnchorLine = canvas.viewportLineOrigin
            // Viewport replacement and geometry changes alter pixels. Ordinary
            // scrolling only moves the clip view across the existing canvas.
            canvas.needsLayout = true
            canvas.needsDisplay = true
            reflectScrolledClipView(contentView)
        } else if VirtualEditorCanvasInvalidationPolicy.requiresVisibleInvalidation(
            didScroll: didScroll,
            didReloadViewport: didReloadViewport,
            didResize: didResize
        ) {
            // AppKit can copy stale Core Text backing pixels during smooth
            // scrolling. Repaint only the visible document rect so glyph rows
            // stay intact without relaying out or invalidating the full canvas.
            canvas.setNeedsDisplay(canvas.visibleRect)
        }
        scheduleViewportPublication()
    }

    private func scheduleViewportPublication() {
        guard !isViewportPublicationScheduled else { return }
        isViewportPublicationScheduled = true
        DispatchQueue.main.async { [weak self] in
            guard let self else { return }
            self.isViewportPublicationScheduled = false
            self.publishViewport()
        }
    }

    private func publishViewport(force: Bool = false) {
        let maximum = max(1, canvas.logicalHeight - contentView.bounds.height)
        let next = VirtualEditorViewportPublicationSnapshot(
            documentIdentifier: canvas.documentIdentifier,
            topFraction: Double(contentView.bounds.minY / maximum),
            heightFraction: Double(contentView.bounds.height / max(1, canvas.logicalHeight))
        )
        guard VirtualEditorViewportPublicationPolicy.shouldPublish(
            previous: lastPublishedViewport,
            next: next,
            force: force
        ) else { return }
        lastPublishedViewport = next
        NotificationCenter.default.post(
            name: .editorViewportDidChange,
            object: nil,
            userInfo: [
                EditorCommandUserInfo.documentID: next.documentIdentifier as Any,
                EditorCommandUserInfo.viewportTopFraction: next.topFraction,
                EditorCommandUserInfo.viewportHeightFraction: next.heightFraction
            ]
        )
    }
}

struct VirtualEditorAccessibilityContext: Equatable {
    let documentName: String
    let line: Int
    let column: Int
    let isReadOnly: Bool
    let selectionLength: Int

    var label: String { String(format: NSLocalizedString("%@, editor", comment: "Editor accessibility label"), documentName) }

    var help: String {
        let editability = isReadOnly ? NSLocalizedString("read only", comment: "Editor accessibility status") : NSLocalizedString("editable", comment: "Editor accessibility status")
        let selectionStatus = selectionLength > 0
            ? String(format: NSLocalizedString("%d characters selected", comment: "Editor accessibility status"), selectionLength)
            : NSLocalizedString("no selection", comment: "Editor accessibility status")
        return String(format: NSLocalizedString("Line %d, column %d, %@, %@.", comment: "Editor accessibility help"), line, column, editability, selectionStatus)
    }
}

@MainActor
enum VirtualEditorSelectionPolicy {
    static func anchor(for selection: NSRange, caret: Int, existingAnchor: Int?) -> Int {
        if let existingAnchor { return existingAnchor }
        guard selection.length > 0 else { return caret }
        return caret == selection.location ? NSMaxRange(selection) : selection.location
    }

    static func autoScrollStep(at y: CGFloat, visibleRect: NSRect, lineHeight: CGFloat) -> CGFloat {
        autoScrollStep(at: y, visibleMin: visibleRect.minY, visibleMax: visibleRect.maxY, lineHeight: lineHeight)
    }

    /// Unwrapped lines are wider than the viewport, so a drag past the left or
    /// right edge must scroll horizontally to reveal the text being selected.
    static func horizontalAutoScrollStep(at x: CGFloat, visibleRect: NSRect, lineHeight: CGFloat) -> CGFloat {
        autoScrollStep(at: x, visibleMin: visibleRect.minX, visibleMax: visibleRect.maxX, lineHeight: lineHeight)
    }

    /// The clip origin after one drag auto-scroll tick, kept inside the document.
    static func dragAutoScrollOrigin(
        for point: NSPoint, visibleRect: NSRect, documentSize: NSSize, lineHeight: CGFloat
    ) -> NSPoint {
        let dx = horizontalAutoScrollStep(at: point.x, visibleRect: visibleRect, lineHeight: lineHeight)
        let dy = autoScrollStep(at: point.y, visibleRect: visibleRect, lineHeight: lineHeight)
        let maximumX = max(0, documentSize.width - visibleRect.width)
        let maximumY = max(0, documentSize.height - visibleRect.height)
        return NSPoint(x: min(max(0, visibleRect.minX + dx), maximumX),
                       y: min(max(0, visibleRect.minY + dy), maximumY))
    }

    private static func autoScrollStep(
        at value: CGFloat, visibleMin: CGFloat, visibleMax: CGFloat, lineHeight: CGFloat
    ) -> CGFloat {
        let edge: CGFloat = 20
        let distance: CGFloat
        if value < visibleMin + edge {
            distance = value - visibleMin - edge
        } else if value > visibleMax - edge {
            distance = value - visibleMax + edge
        } else {
            return 0
        }
        return (distance < 0 ? -1 : 1) * min(max(lineHeight, abs(distance) * 0.5), lineHeight * 3)
    }

    static func lineRange(in text: String, at utf16Offset: Int) -> NSRange {
        let source = text as NSString
        guard source.length > 0 else { return NSRange(location: 0, length: 0) }
        let location = min(max(0, utf16Offset), source.length)
        return source.lineRange(for: NSRange(location: location, length: 0))
    }

    static func wordRange(in text: String, at utf16Offset: Int) -> NSRange {
        let units = Array(text.utf16)
        guard !units.isEmpty else { return NSRange(location: 0, length: 0) }
        let location = min(max(0, utf16Offset), units.count - 1)
        guard isWordUnit(units[location]) else {
            return NSRange(location: location, length: 0)
        }
        var start = location
        while start > 0, isWordUnit(units[start - 1]) { start -= 1 }
        var end = location + 1
        while end < units.count, isWordUnit(units[end]) { end += 1 }
        return NSRange(location: start, length: end - start)
    }

    private static func isWordUnit(_ unit: UInt16) -> Bool {
        guard let scalar = UnicodeScalar(unit) else { return false }
        return CharacterSet.alphanumerics.contains(scalar)
            || CharacterSet.nonBaseCharacters.contains(scalar) || scalar.value == 95
    }
}

final class VirtualEditorCanvas: NSView, NSTextInputClient {
    private enum Geometry {
        static let gutterTextInset: CGFloat = 8
        static let lineNumberTrailingInset: CGFloat = 8
    }

    /// The editor each window last focused. Side by Side puts two canvases in
    /// one window, so commands without a document ID target this one.
    private static let activeCanvasByWindow = NSMapTable<NSWindow, VirtualEditorCanvas>.weakToWeakObjects()

    /// The focused editor in `window`, or the one it last focused while focus
    /// is in a surrounding panel or field.
    static func activeCanvas(in window: NSWindow?) -> VirtualEditorCanvas? {
        guard let window else { return nil }
        if let focused = window.firstResponder as? VirtualEditorCanvas { return focused }
        guard let canvas = activeCanvasByWindow.object(forKey: window), canvas.window === window else { return nil }
        return canvas
    }

    private var document: (any EditorDocument)?
    /// The document as configured. `document` is its folded view while
    /// folds exist; canvas offsets and lines are then folded coordinates.
    private var baseDocument: (any EditorDocument)?
    let foldModel = StructureFoldModel()
    private var foldedDocument: FoldedEditorDocument?
    private var stashedFoldsByResource: [String: StashedFolds] = [:]
    private var foldableLineCache: [Int: Bool] = [:]
    private struct StashedFolds {
        let contentRevision: Int?
        let externalContentRevision: Int?
        let folds: [StructureFold]
    }
    private var documentID: UUID?
    private var resourceID = ""
    private var onFirstDraw: ((UUID, String) -> Void)?
    private var language = "plain"
    private var scheme: ColorScheme = .light
    private var resolvedEditorTheme = currentEditorTheme(colorScheme: .light)
    private var resolvedSyntaxColors = SyntaxColors.from(theme: currentEditorTheme(colorScheme: .light))
    private var editorFontSize: CGFloat = 14
    private var editorFontName = ""
    private var lineHeightMultiplier: CGFloat = 1
    private var resolvedEditorFont = NSFont.monospacedSystemFont(ofSize: 14, weight: .regular)
    private var isReadOnly = false
    private var translucentBackgroundEnabled = false
    private var showsLineNumbers = true
    private var highlightCurrentLine = false
    private var lineWrapEnabled = true
    /// The last Up/Down move by line number, for its goal column.
    private var logicalVerticalMove: LogicalLineVerticalMove?
    private var showsInvisibleCharacters = false
    private var showsIndentationGuides = false
    private var showsScopeGuides = false
    private var highlightsScopeBackground = false
    private var highlightsMatchingBrackets = false
    private var autoIndentEnabled = true
    private var autoCloseBracketsEnabled = false
    private var indentStyle = "spaces"
    private var indentWidth = 4
    private var columnGuide = 0
    private var bookmarkedLines: Set<Int> = []
    private var isVimInsertMode = true
    private var inlineSuggestion: String?
    private var inlineSuggestionLocation: Int?
    // A Text Replacement phrase replaces the typed shortcut before the caret
    // instead of being appended to it (#959).
    private var inlineSuggestionReplacesPrefix = false
    private var inlineSuggestionSelectsCallArgument = false
    // System dictionary completion lists every match below the caret (#926).
    // The selected row is also the inline suggestion that Tab accepts.
    // Each row is the text to insert; rows flagged in
    // completionListReplacesPrefix replace completionListPrefix instead.
    private var completionListSuffixes: [String] = []
    private var completionListReplacesPrefix: [Bool] = []
    private var completionListPrefix = ""
    private var completionListSelection = 0
    private var completionListNavigated = false
    private var completionListOverlay: VirtualEditorCompletionListView?
    private var completionListScrollObserver: NSObjectProtocol?
    private var onFontSizeChange: ((CGFloat) -> Void)?
    private var onTextMutation: ((EditorTextMutation) -> Bool)?
    private var pendingFontSizeDelta: CGFloat = 0
    private var viewport: EditorDocumentViewport?
    private var viewportText = ""
    private var lineStarts: [Int] = [0]
    private var viewportLines: [VirtualEditorViewportLine] = []
    var viewportLineOrigin = 0
    private var absoluteCaret = 0
    private var selection = NSRange(location: 0, length: 0)
    private var findMatchRanges: [NSRange] = []
    private var selectedFindMatchRange: NSRange?
    private var markedText: String?
    private var markedTextRange = NSRange(location: NSNotFound, length: 0)
    private var markedTextSelectedRange = NSRange(location: 0, length: 0)
    private var markedReplacementRange: NSRange?
    private var selectionAnchor: Int?
    /// The word or line a double or triple click selected. Dragging on extends
    /// the selection by whole words or lines and never shrinks it below this.
    private var pointerSelectionUnit: (range: NSRange, isLine: Bool)?
    private var isRestoringEditAnchor = false
    private var spellCheckTask: Task<Void, Never>?
    private var pendingDragPublication: DispatchWorkItem?
    private var dragAutoScrollTimer: Timer?
    private let documentUndoManager = UndoManager()
    /// Edits this view applied that a configured content revision has not yet
    /// reflected. A larger revision step means the text changed elsewhere.
    private var pendingOwnMutationCount = 0
    private var lastConfigurationKey = ""
    private var lastStructuralConfigurationKey = ""
    private var lastThemeConfigurationKey = ""
    private var documentDisplayName = "Untitled"
    private var layoutCache: [Int: CTLine] = [:]
    private var attributedLineCache: [Int: NSAttributedString] = [:]
    private var visualFragmentCache = VirtualEditorVisualFragmentCache()
    private struct VisualRowsSnapshot {
        let key: VirtualEditorVisualRowsCacheKey
        let coveredMaxY: CGFloat
        let nextLineIndex: Int
        let nextBaseline: CGFloat
        let rows: [VisualRow]
    }
    private var visualRowsSnapshot: VisualRowsSnapshot?
    private var syntaxSpansByLine: [Int: [VirtualEditorSyntaxSpan]] = [:]
    private(set) var syntaxHighlightTask: Task<Void, Never>?
    private var deferredViewportTask: Task<Void, Never>?
    private var viewportReadFailed = false
    private var viewportReadFailureMessage: String {
        NSLocalizedString("Unable to load the selected document. Reopen the file to try again.", comment: "Bounded editor read failure")
    }
    private var activationGeneration: UInt64 = 0
    private var deferredSyntaxHighlighting = false
    private var deferredUnwrappedWidth = false
    private var syntaxHighlightingComplete = false
    private var installedDocumentID: UUID?
    private var installedResourceID = ""
    private var installedContentRevision: Int?
    private var installedExternalContentRevision: Int?
    private struct ViewportCacheKey: Hashable {
        let resourceID: String
        let documentID: UUID?
        let contentRevision: Int
        let externalContentRevision: Int
        let caret: Int
        let configuration: String
        let width: CGFloat
    }
    private struct CachedRenderState {
        let viewport: EditorDocumentViewport
        let layouts: [Int: CTLine]
        let attributedLines: [Int: NSAttributedString]
        let spans: [Int: [VirtualEditorSyntaxSpan]]
        let fragments: VirtualEditorVisualFragmentCache
        let rows: VisualRowsSnapshot?
        let contentWidth: CGFloat
        let estimatedRowsPerLogicalLine: CGFloat
        let hasValidVisualMetrics: Bool
        let syntaxComplete: Bool
    }
    private var renderCache = BoundedLRUCache<ViewportCacheKey, CachedRenderState>(
        maximumCount: 8, maximumCost: 16 * 1024 * 1024
    )
    private(set) var activationCacheHit = false
    var isViewportActivationPending: Bool { deferredViewportTask != nil }
    var installedViewportTextForTesting: String { viewportText }
    var cachedRenderStateCountForTesting: Int { renderCache.count }
    private var htmlContextDocument: ObjectIdentifier?
    private var htmlContextGeneration: UInt64?
    private var htmlContexts: [Int: HTMLSyntaxState] = [:]
    private var literalContextKey: (document: ObjectIdentifier, generation: UInt64, scanner: SyntaxLiteralScanner)?
    private var literalContexts: [Int: SyntaxLiteralScanner.State] = [:]
    private var syntaxHighlightGeneration = 0
    private var visibleColors: [NSRange: NSColor] = [:]
    private var colorPickerPopover: NSPopover?
    private var viewportSize: CGSize = .zero {
        didSet {
            guard viewportSize != oldValue else { return }
            if viewportSize.width != oldValue.width { hasValidVisualMetrics = false }
            visualFragmentCache.removeAll(keepingCapacity: true)
            visualRowsSnapshot = nil
            invalidateIntrinsicContentSize()
            needsDisplay = true
        }
    }
    var lastScrollY: CGFloat = -1
    var lastReloadAnchorLine = -1
    private var estimatedRowsPerLogicalLine: CGFloat = 1
    private var hasValidVisualMetrics = false
    private var configuredContentRevision: Int?
    private var configuredExternalContentRevision: Int?
    private var visualMetricsGeneration = 0
    private var deferredContentWidthGeneration = 0
    private let viewportMaximumByteCount = 256_000
    private let editRefreshMaximumByteCount = 128_000
    private let visualMetricSampleLineLimit = 128
    private var lineHeight: CGFloat { max(1, (editorFont.ascender - editorFont.descender + editorFont.leading + 4) * lineHeightMultiplier) }
    private var editorFont: NSFont { resolvedEditorFont }
    private var gutterWidth: CGFloat {
        let lineNumberWidth = CGFloat(max(1, (baseDocument ?? document)?.lineCount ?? 1).description.count) * editorFontSize * 0.7
        let colorPreviewAllowance: CGFloat = VirtualEditorHexColorPreview.isSupported(language: language) ? 18 : 0
        return max(44, lineNumberWidth + 18 + colorPreviewAllowance + foldControlAllowance)
    }
    /// Room at the gutter's trailing edge for fold controls.
    private var foldControlAllowance: CGFloat { foldSyntax == nil ? 0 : 14 }
    var foldSyntax: StructureFoldSyntax? { StructureFoldSyntax.forLanguage(language) }
    var minimumUsableViewportWidth: CGFloat {
        let characterWidth = ("m" as NSString).size(withAttributes: [.font: editorFont]).width
        return gutterWidth + 16 + characterWidth * 4
    }
    private var visualRowIndex: VirtualEditorVisualRowIndex {
        VirtualEditorVisualRowIndex(logicalLineCount: document?.lineCount ?? 1, estimatedRowsPerLogicalLine: estimatedRowsPerLogicalLine)
    }
    var logicalHeight: CGFloat { CGFloat(visualRowIndex.estimatedRowCount) * lineHeight + 14 + VirtualEditorVisualLayout.textTopInset }
    private(set) var contentWidth: CGFloat = 1
    var documentIdentifier: String? { documentID?.uuidString }

    @discardableResult
    func setViewportSize(_ size: CGSize) -> Bool {
        guard viewportSize != size else { return false }
        viewportSize = size
        return true
    }

    func recalculateVisualMetrics() {
        // A one-point fallback width is not a measurement of this viewport.
        // Wait for allocation, and never blend estimates from different widths.
        guard viewportSize.width >= minimumUsableViewportWidth else { return }
        guard lineWrapEnabled, !viewportText.isEmpty else {
            estimatedRowsPerLogicalLine = 1
            contentWidth = max(viewportSize.width, 1)
            if !lineWrapEnabled {
                scheduleDeferredUnwrappedContentWidth()
            }
            return
        }
        let measurement = EditorPerformanceMonitor.shared.measureVirtualEditorLayout {
            measuredRowsPerLogicalLine()
        }
        let observed = measurement.rowsPerLogicalLine
        if !hasValidVisualMetrics || VirtualEditorVisualRowIndex.shouldApplyMeasurement(
            previous: estimatedRowsPerLogicalLine,
            observed: observed,
            logicalLineCount: document?.lineCount ?? 1,
            measurementIsComplete: measurement.isComplete
        ) {
            estimatedRowsPerLogicalLine = VirtualEditorVisualRowIndex.scrollExtentEstimate(
                previous: estimatedRowsPerLogicalLine,
                observed: observed,
                measurementIsComplete: measurement.isComplete || !hasValidVisualMetrics
            )
            hasValidVisualMetrics = true
            visualRowsSnapshot = nil
        }
        contentWidth = max(viewportSize.width, 1)
        invalidateIntrinsicContentSize()
    }

    /// Visual-row measurement can touch hundreds of Core Text lines. Defer it
    /// until after the representable update has returned so selecting a tab can
    /// publish its already-loaded viewport in the current run loop.
    fileprivate func scheduleVisualMetricsRecalculation() {
        visualMetricsGeneration &+= 1
        let generation = visualMetricsGeneration
        DispatchQueue.main.async { [weak self] in
            guard let self, self.visualMetricsGeneration == generation else { return }
            let anchor = self.editAnchor(at: self.absoluteCaret)
            self.recalculateVisualMetrics()
            self.setFrameSize(NSSize(width: self.contentWidth, height: self.logicalHeight))
            self.restore(anchor)
            self.needsLayout = true
            self.needsDisplay = true
        }
    }

    /// Keep tab activation on the bounded viewport path. Measuring every
    /// visible line with Core Text is useful for horizontal scrolling, but it
    /// must not block the first draw of a newly selected tab.
    private func scheduleDeferredUnwrappedContentWidth() {
        guard !lineWrapEnabled else { return }
        deferredContentWidthGeneration &+= 1
        let generation = deferredContentWidthGeneration
        let resource = resourceID
        DispatchQueue.main.async { [weak self] in
            guard let self,
                  generation == self.deferredContentWidthGeneration,
                  resource == self.resourceID,
                  !self.lineWrapEnabled else { return }
            let measuredWidth = self.unwrappedContentWidth()
            self.contentWidth = max(self.viewportSize.width, measuredWidth)
            self.setFrameSize(NSSize(width: self.contentWidth, height: self.logicalHeight))
            self.needsLayout = true
            self.needsDisplay = true
        }
    }

    private func measuredRowsPerLogicalLine() -> (rowsPerLogicalLine: CGFloat, isComplete: Bool) {
        guard !viewportLines.isEmpty else { return (1, true) }
        let availableWidth = max(1, viewportSize.width - gutterWidth - 16)
        var sampledLineCount = 0
        var measuredRowCount = 0
        for index in VirtualEditorVisualMetricSampling.sampledLineIndices(
            lineCount: viewportLines.count,
            limit: visualMetricSampleLineLimit
        ) {
            let viewportLine = viewportLines[index]
            measuredRowCount += cachedVisualFragments(
                for: viewportLine.text,
                localLine: viewportLine.localLine,
                absoluteStart: viewportLine.startUTF16,
                width: availableWidth
            ).count
            sampledLineCount += 1
        }
        let coversWholeDocument = viewport?.lineRange.lowerBound == 0
            && (viewport?.lineRange.upperBound ?? -1) >= max(0, (document?.lineCount ?? 1) - 1)
        let isComplete = coversWholeDocument && sampledLineCount == viewportLines.count
        return (
            CGFloat(max(1, measuredRowCount)) / CGFloat(max(1, sampledLineCount)),
            isComplete
        )
    }

    override var isFlipped: Bool { true }
    override var acceptsFirstResponder: Bool { true }
    override var mouseDownCanMoveWindow: Bool { false }
    override var undoManager: UndoManager? { documentUndoManager }
    override func acceptsFirstMouse(for event: NSEvent?) -> Bool { true }
    override func isAccessibilityElement() -> Bool { true }
    override func accessibilityRole() -> NSAccessibility.Role? { .textArea }
    override func accessibilityLabel() -> String? {
        String(format: NSLocalizedString("%@, editor", comment: "Editor accessibility label"), documentDisplayName)
    }
    override func accessibilityValue() -> Any? {
        if viewportReadFailed { return viewportReadFailureMessage }
        guard installedDocumentID == documentID, installedResourceID == resourceID else { return "" }
        return viewportText
    }
    override func accessibilityHelp() -> String? {
        if isViewportActivationPending { return NSLocalizedString("Loading document…", comment: "Editor accessibility help during activation") }
        return accessibilityContext.help
    }
    override func accessibilityNumberOfCharacters() -> Int { document?.utf16Length ?? 0 }
    override func accessibilityVisibleCharacterRange() -> NSRange {
        guard installedDocumentID == documentID, installedResourceID == resourceID else { return NSRange(location: 0, length: 0) }
        return NSRange(location: viewportStartUTF16, length: viewportText.utf16.count)
    }
    override func accessibilitySelectedTextRange() -> NSRange { selection }
    override func accessibilitySelectedText() -> String? {
        guard selection.length > 0 else { return "" }
        return try? document?.text(inUTF16Range: selection)
    }
    override func accessibilityString(for range: NSRange) -> String? {
        try? document?.text(inUTF16Range: range)
    }
    override func setAccessibilitySelectedTextRange(_ range: NSRange) {
        guard let document else { return }
        guard ensureCurrentViewportForInput() else { return }
        let location = min(max(0, range.location), document.utf16Length)
        let length = min(max(0, range.length), document.utf16Length - location)
        selection = NSRange(location: location, length: length)
        absoluteCaret = NSMaxRange(selection)
        selectionAnchor = selection.length > 0 ? selection.location : nil
        reloadViewport(anchorLine: lineForAbsoluteOffset(absoluteCaret))
        ensureCaretVisible()
        publishCaret()
        needsDisplay = true
    }

    private var accessibilityContext: VirtualEditorAccessibilityContext {
        if (absoluteCaret < viewportLineOriginStartUTF16 || absoluteCaret > viewportLineOriginStartUTF16 + viewportText.utf16.count),
           let position = try? document?.position(atUTF16Offset: absoluteCaret) {
            return VirtualEditorAccessibilityContext(
                documentName: documentDisplayName, line: position.line + 1,
                column: position.column + 1, isReadOnly: isReadOnly, selectionLength: selection.length)
        }
        let localCaret = max(0, min(viewportText.utf16.count, absoluteCaret - viewportLineOriginStartUTF16))
        let localLine = newlineCount(inUTF16PrefixOf: viewportText, length: localCaret)
        let lineStart = lineStarts[min(localLine, max(0, lineStarts.count - 1))]
        return VirtualEditorAccessibilityContext(
            documentName: documentDisplayName,
            line: viewportLineOrigin + localLine + 1,
            column: localCaret - lineStart + 1 + (localLine == 0 ? viewport?.startColumnUTF16 ?? 0 : 0),
            isReadOnly: isReadOnly,
            selectionLength: selection.length
        )
    }

    override init(frame frameRect: NSRect) {
        super.init(frame: frameRect)
        NotificationCenter.default.addObserver(self, selector: #selector(cancelPointerSelectionForWindowMove(_:)), name: NSWindow.willMoveNotification, object: nil)
        NotificationCenter.default.addObserver(self, selector: #selector(moveToLine(_:)), name: .moveCursorToLine, object: nil)
        NotificationCenter.default.addObserver(self, selector: #selector(moveToRange(_:)), name: .moveCursorToRange, object: nil)
        NotificationCenter.default.addObserver(self, selector: #selector(updateFindHighlights(_:)), name: .updateEditorFindHighlights, object: nil)
        NotificationCenter.default.addObserver(self, selector: #selector(replaceRange(_:)), name: .replaceEditorRangeRequested, object: nil)
        NotificationCenter.default.addObserver(self, selector: #selector(moveSelectedLines(_:)), name: .moveSelectedLinesRequested, object: nil)
        NotificationCenter.default.addObserver(self, selector: #selector(transformSelectedLines(_:)), name: .transformSelectedLinesRequested, object: nil)
        NotificationCenter.default.addObserver(self, selector: #selector(insertBracketHelperToken(_:)), name: .insertBracketHelperTokenRequested, object: nil)
        NotificationCenter.default.addObserver(self, selector: #selector(inspectWhitespaceScalars(_:)), name: .inspectWhitespaceScalarsRequested, object: nil)
        NotificationCenter.default.addObserver(self, selector: #selector(updateVimMode(_:)), name: .vimModeStateDidChange, object: nil)
        NotificationCenter.default.addObserver(self, selector: #selector(showInlineSuggestion(_:)), name: .showVirtualEditorInlineSuggestion, object: nil)
        NotificationCenter.default.addObserver(self, selector: #selector(handleFoldCommand(_:)), name: .editorFoldCommandRequested, object: nil)
        registerForDraggedTypes([.fileURL, .URL, .string, .rtf])
    }

    required init?(coder: NSCoder) { fatalError("init(coder:) has not been implemented") }
    deinit {
        syntaxHighlightTask?.cancel()
        deferredViewportTask?.cancel()
        NotificationCenter.default.removeObserver(self)
    }

    @objc private func cancelPointerSelectionForWindowMove(_ notification: Notification) {
        guard let movedWindow = notification.object as? NSWindow,
              movedWindow === window else { return }
        // A titlebar drag can interrupt the editor's mouse-up event. Clear the
        // editor's in-progress drag anchor before AppKit starts moving the
        // window, otherwise subsequent drag events can extend the text range.
        selectionAnchor = nil
        pointerSelectionUnit = nil
        stopDragAutoScroll()
        pendingDragPublication?.cancel()
        pendingDragPublication = nil
    }

    @objc private func moveToLine(_ notification: Notification) {
        guard matchesDocument(notification), let line = notification.object as? Int else { return }
        clearInlineSuggestion()
        let targetLine = canvasLineRevealing(documentLine: max(0, line - 1))
        reloadViewport(anchorLine: targetLine)
        let localLine = targetLine - viewportLineOrigin
        guard lineStarts.indices.contains(localLine) else { return }
        let column = notification.userInfo?[EditorCommandUserInfo.column] as? Int
        let lineEnd = lineStarts.indices.contains(localLine + 1)
            ? lineStarts[localLine + 1] - 1
            : viewportText.utf16.count
        absoluteCaret = viewportLineOriginStartUTF16 + lineStarts[localLine]
            + EditorLineReference(line: line, column: column).offset(inLineOfLength: lineEnd - lineStarts[localLine])
        selection = NSRange(location: absoluteCaret, length: 0)
        selectionAnchor = nil
        recalculateVisualMetrics()
        setFrameSize(NSSize(width: contentWidth, height: logicalHeight))
        // The target line is known even when it is outside the currently
        // rendered rows. Do not call ensureCaretVisible here: caretPoint()
        // intentionally falls back to the top when the row is not rendered,
        // which would undo this exact-line scroll and spring back to line 1.
        ensureLineVisible(targetLine)
        // A column can be past the right edge, or on a later wrapped row.
        if column != nil { ensureCaretVisible() }
        publishCaret()
        needsDisplay = true
    }

    @objc private func moveToRange(_ notification: Notification) {
        guard matchesDocument(notification),
              let documentLocation = notification.userInfo?[EditorCommandUserInfo.rangeLocation] as? Int,
              let documentLength = notification.userInfo?[EditorCommandUserInfo.rangeLength] as? Int else { return }
        clearInlineSuggestion()
        let canvasRange = canvasRangeRevealing(NSRange(location: documentLocation, length: documentLength))
        let location = canvasRange.location
        let length = canvasRange.length
        let line = max(0, lineForAbsoluteOffset(location))
        reloadViewport(anchorLine: line)
        absoluteCaret = max(0, min(document?.utf16Length ?? location, location))
        selection = NSRange(location: absoluteCaret, length: max(0, min(length, (document?.utf16Length ?? absoluteCaret) - absoluteCaret)))
        selectionAnchor = absoluteCaret
        if notification.userInfo?[EditorCommandUserInfo.centerSelection] as? Bool == true {
            ensureLineVisible(line)
        } else {
            ensureCaretVisible()
        }
        publishCaret()
        needsDisplay = true
    }

    @objc private func updateFindHighlights(_ notification: Notification) {
        if let targetDocumentID = notification.userInfo?[EditorCommandUserInfo.documentID] as? String,
           documentID?.uuidString != targetDocumentID {
            return
        }
        findMatchRanges = (notification.userInfo?[EditorCommandUserInfo.findMatchRanges] as? [NSValue] ?? [])
            .compactMap { visibleCanvasRange(forDocumentRange: $0.rangeValue) }
        selectedFindMatchRange = ((notification.userInfo?[EditorCommandUserInfo.selectedFindMatchRange] as? NSValue)?.rangeValue)
            .flatMap { visibleCanvasRange(forDocumentRange: $0) }
        needsDisplay = true
    }

    @objc private func moveSelectedLines(_ notification: Notification) {
        guard matchesDocument(notification),
              let rawDirection = notification.object as? String,
              let direction = EditorLineMoveDirection(rawValue: rawDirection) else { return }
        applyViewportLineEdit { text, localSelection in
            editorLineMove(in: text, selectedRange: localSelection, direction: direction)
        }
    }

    @objc private func transformSelectedLines(_ notification: Notification) {
        guard matchesDocument(notification),
              let rawTransform = notification.object as? String,
              let transform = EditorLineTransform(rawValue: rawTransform),
              viewport?.startColumnUTF16 == 0 else { return }
        let language = notification.userInfo?[EditorCommandUserInfo.language] as? String ?? self.language
        var editSelection = selection
        if let document, let viewport,
           editorLineTransformTargetsDocument(transform, selection: selection, documentLength: document.utf16Length) {
            if foldModel.isEmpty, viewport.startUTF16Offset == 0, viewport.text.utf16.count == document.utf16Length {
                // The whole document is loaded: edit it like a selection, so
                // the change is one undo step.
                editSelection = NSRange(location: 0, length: document.utf16Length)
            } else {
                transformWholeDocument(transform, language: language)
                return
            }
        }
        applyViewportLineEdit(selection: editSelection) { text, localSelection in
            editorLineTransform(in: text, selectedRange: localSelection, transform: transform, language: language, indentWidth: indentWidth)
        }
    }

    /// Applies a whole-document line transform to a document longer than the
    /// loaded lines, or a folded one, through the document-range replacement.
    private func transformWholeDocument(_ transform: EditorLineTransform, language: String) {
        guard let baseDocument, baseDocument.storageKind == .inMemory, !isReadOnly else { return }
        let text = baseDocument.string()
        guard let result = editorLineTransform(
            in: text,
            selectedRange: NSRange(location: 0, length: (text as NSString).length),
            transform: transform,
            language: language,
            indentWidth: indentWidth
        ) else { return }
        replaceDocumentRange(result.replacementRange, with: result.replacement)
    }

    /// Applies a line edit computed on the loaded viewport text, which holds
    /// whole lines around the selection.
    private func applyViewportLineEdit(
        selection: NSRange? = nil,
        _ edit: (String, NSRange) -> EditorLineMoveResult?
    ) {
        let sourceSelection = selection ?? self.selection
        guard let documentID,
              let viewport,
              !isReadOnly else { return }
        let viewportRange = NSRange(location: viewport.startUTF16Offset, length: viewport.text.utf16.count)
        guard NSLocationInRange(sourceSelection.location, viewportRange) || sourceSelection.location == NSMaxRange(viewportRange),
              NSMaxRange(sourceSelection) <= NSMaxRange(viewportRange) else { return }
        let localSelection = NSRange(
            location: sourceSelection.location - viewport.startUTF16Offset,
            length: sourceSelection.length
        )
        guard let result = edit(viewport.text, localSelection) else { return }
        let absoluteSelection = NSRange(
            location: viewport.startUTF16Offset + result.selectedRange.location,
            length: result.selectedRange.length
        )
        guard onTextMutation?(EditorTextMutation(
            documentID: documentID,
            range: result.replacementRange,
            replacement: result.replacement,
            viewport: viewport
        )) == true else { return }
        self.selection = absoluteSelection
        absoluteCaret = NSMaxRange(absoluteSelection)
        selectionAnchor = absoluteSelection.location
        reloadViewport(anchorLine: lineForAbsoluteOffset(absoluteCaret))
        ensureCaretVisible()
        publishCaret()
        needsDisplay = true
    }

    @objc private func replaceRange(_ notification: Notification) {
        guard matchesDocument(notification),
              let documentLocation = notification.userInfo?[EditorCommandUserInfo.rangeLocation] as? Int,
              let documentLength = notification.userInfo?[EditorCommandUserInfo.rangeLength] as? Int,
              let replacement = notification.userInfo?[EditorCommandUserInfo.replacementText] as? String,
              !isReadOnly else { return }
        replaceDocumentRange(NSRange(location: documentLocation, length: documentLength), with: replacement)
    }

    /// Replaces a range given in document coordinates, revealing folded text.
    private func replaceDocumentRange(_ documentRange: NSRange, with replacement: String) {
        guard let documentID else { return }
        let canvasRange = canvasRangeRevealing(documentRange)
        let location = canvasRange.location
        let length = canvasRange.length
        let boundedLocation = max(0, min(document?.utf16Length ?? location, location))
        let boundedLength = max(0, min(length, (document?.utf16Length ?? boundedLocation) - boundedLocation))
        reloadViewport(anchorLine: lineForAbsoluteOffset(boundedLocation))
        guard let viewport else { return }
        guard boundedLocation >= viewport.startUTF16Offset,
              boundedLocation + boundedLength <= viewport.startUTF16Offset + viewport.text.utf16.count else {
            guard onTextMutation?(EditorTextMutation(
                documentID: documentID,
                range: NSRange(location: boundedLocation, length: boundedLength),
                replacement: replacement
            )) == true else {
                reloadViewport(anchorLine: viewport.lineRange.lowerBound)
                return
            }
            absoluteCaret = boundedLocation + replacement.utf16.count
            selection = NSRange(location: absoluteCaret, length: 0)
            reloadViewport(anchorLine: lineForAbsoluteOffset(absoluteCaret))
            publishCaret()
            return
        }
        selection = NSRange(location: boundedLocation, length: boundedLength)
        absoluteCaret = boundedLocation
        replaceSelection(with: replacement)
    }

    @objc private func insertBracketHelperToken(_ notification: Notification) {
        guard matchesDocument(notification),
              let token = notification.userInfo?[EditorCommandUserInfo.bracketToken] as? String,
              !token.isEmpty,
              !isReadOnly else { return }
        replaceSelection(with: token)
    }

    private func matchesDocument(_ notification: Notification) -> Bool {
        if let requestedWindow = notification.userInfo?[EditorCommandUserInfo.windowNumber] as? Int,
           window?.windowNumber != requestedWindow {
            return false
        }
        guard let requestedID = notification.userInfo?[EditorCommandUserInfo.documentID] as? String else {
            return Self.activeCanvas(in: window).map { $0 === self } ?? true
        }
        return requestedID == documentIdentifier
    }

    private func newlineCount(inUTF16PrefixOf text: String, length: Int) -> Int {
        let nsText = text as NSString
        let safeLength = min(max(0, length), nsText.length)
        var count = 0
        for index in 0..<safeLength where nsText.character(at: index) == 10 {
            count += 1
        }
        return count
    }

    private func lineForAbsoluteOffset(_ offset: Int) -> Int {
        guard let document else { return 0 }
        if installedDocumentID == documentID, installedResourceID == resourceID,
           offset >= viewportLineOriginStartUTF16 && offset <= viewportLineOriginStartUTF16 + viewportText.utf16.count {
            return viewportLineOrigin + newlineCount(inUTF16PrefixOf: viewportText, length: offset - viewportLineOriginStartUTF16)
        }
        return (try? document.position(atUTF16Offset: offset).line) ?? 0
    }

    func configure(
        document: (any EditorDocument)?, documentID: UUID?, resourceID: String, displayName: String,
        contentRevision: Int, externalContentRevision: Int,
        caret: Int?, language: String, colorScheme: ColorScheme,
        themeRefreshToken: Int = 0, fontSize: CGFloat,
        fontName: String, lineHeightMultiplier: CGFloat,
        isReadOnly: Bool, translucentBackgroundEnabled: Bool, showsLineNumbers: Bool, highlightCurrentLine: Bool,
        lineWrapEnabled: Bool, showsInvisibleCharacters: Bool, showsIndentationGuides: Bool,
        showsScopeGuides: Bool, highlightsScopeBackground: Bool,
        highlightsMatchingBrackets: Bool, autoIndentEnabled: Bool, autoCloseBracketsEnabled: Bool,
        indentStyle: String = "spaces", indentWidth: Int = 4, columnGuide: Int = 0,
        bookmarkedLines: [Int] = [],
        onFontSizeChange: ((CGFloat) -> Void)?, onTextMutation: ((EditorTextMutation) -> Bool)?,
        onFirstDraw: ((UUID, String) -> Void)? = nil
    ) {
        self.onFirstDraw = onFirstDraw
        let nextBookmarkedLines = Set(bookmarkedLines)
        if nextBookmarkedLines != self.bookmarkedLines {
            self.bookmarkedLines = nextBookmarkedLines
            needsDisplay = true
        }
        let previousResourceID = self.resourceID
        let previousDocumentID = self.documentID
        let isNewDocument = previousResourceID != resourceID || previousDocumentID != documentID
        if isNewDocument {
            discardMarkedText()
            cacheCurrentRenderState()
        }
        if isNewDocument { viewportReadFailed = false }
        // Content length and dirty state are document mutations, not editor
        // configuration. Including either here rebuilds the native viewport
        // configuration on every keystroke and causes visible frame churn.
        // Content revisions are handled separately below without replacing
        // the editor's structural state.
        // Resolve the theme once per representable update. Re-resolving it for
        // each part of the configuration key repeated UserDefaults reads and
        // theme-key generation on the main actor during every tab switch.
        let resolvedTheme = currentEditorTheme(colorScheme: colorScheme)
        let structuralConfigurationKey = "\(resourceID)|\(language)|\(fontSize)|\(fontName)|\(lineHeightMultiplier)|\(colorScheme)|\(translucentBackgroundEnabled)|\(showsLineNumbers)|\(highlightCurrentLine)|\(lineWrapEnabled)|\(showsInvisibleCharacters)|\(showsIndentationGuides)|\(showsScopeGuides)|\(highlightsScopeBackground)|\(highlightsMatchingBrackets)|\(autoIndentEnabled)|\(autoCloseBracketsEnabled)|\(indentStyle)|\(indentWidth)|\(columnGuide)"
        let themeConfigurationKey = "\(themeRefreshToken)|\(syntaxThemeKey(for: resolvedTheme))|\(editorBaseThemeKey(for: resolvedTheme))"
        let key = "\(structuralConfigurationKey)|\(themeConfigurationKey)"
        let contentChanged = configuredContentRevision != contentRevision || configuredExternalContentRevision != externalContentRevision
        var foldsInvalidated = false
        // Undo entries hold ranges into the text this view last saw. Another
        // document, or an edit made elsewhere (the other Side by Side pane, a
        // command, a reload from disk), invalidates them. Saving an untitled
        // document changes only its resource ID, not its text.
        if previousDocumentID != documentID {
            pendingOwnMutationCount = 0
            documentUndoManager.removeAllActions()
        } else if contentChanged {
            let revisionStep = contentRevision &- (configuredContentRevision ?? contentRevision)
            if configuredExternalContentRevision != externalContentRevision
                || revisionStep < 0 || revisionStep > pendingOwnMutationCount {
                pendingOwnMutationCount = 0
                documentUndoManager.removeAllActions()
                discardMarkedText()
                // Fold coordinates follow this view's own edits only.
                foldsInvalidated = true
            } else {
                pendingOwnMutationCount -= revisionStep
            }
        }
        let nextFoldSyntax = StructureFoldSyntax.forLanguage(language)
        if isNewDocument {
            stashFolds(forResource: previousResourceID)
            foldModel.removeAll()
            restoreFolds(
                forResource: resourceID,
                contentRevision: contentRevision,
                externalContentRevision: externalContentRevision,
                syntax: nextFoldSyntax
            )
        } else if !foldModel.isEmpty, foldsInvalidated || nextFoldSyntax != foldSyntax {
            absoluteCaret = foldModel.documentOffset(forFoldedOffset: absoluteCaret)
            selection = NSRange(location: absoluteCaret, length: 0)
            selectionAnchor = nil
            foldModel.removeAll()
            // The installed window is in the former folded coordinates.
            viewport = nil
            viewportText = ""
            lineStarts = [0]
            viewportLines = []
        }
        let themeOnlyChanged = !isNewDocument && !lastConfigurationKey.isEmpty
            && structuralConfigurationKey == lastStructuralConfigurationKey
            && themeConfigurationKey != lastThemeConfigurationKey
            && !contentChanged
        self.baseDocument = document
        self.document = foldAwareDocument(for: document)
        self.documentID = documentID
        self.resourceID = resourceID
        self.documentDisplayName = displayName
        self.language = language
        self.scheme = colorScheme
        self.resolvedEditorTheme = resolvedTheme
        self.resolvedSyntaxColors = SyntaxColors.from(theme: resolvedEditorTheme)
        self.editorFontName = fontName
        resolvedEditorFont = fontName.isEmpty
            ? NSFont.monospacedSystemFont(ofSize: fontSize, weight: .regular)
            : (NSFont(name: fontName, size: fontSize) ?? NSFont.monospacedSystemFont(ofSize: fontSize, weight: .regular))
        self.lineHeightMultiplier = lineHeightMultiplier
        self.isReadOnly = isReadOnly
        self.translucentBackgroundEnabled = translucentBackgroundEnabled
        self.showsLineNumbers = showsLineNumbers
        self.highlightCurrentLine = highlightCurrentLine
        self.lineWrapEnabled = lineWrapEnabled
        self.showsInvisibleCharacters = showsInvisibleCharacters
        self.showsIndentationGuides = showsIndentationGuides
        self.showsScopeGuides = showsScopeGuides
        self.highlightsScopeBackground = highlightsScopeBackground
        self.highlightsMatchingBrackets = highlightsMatchingBrackets
        self.autoIndentEnabled = autoIndentEnabled
        self.autoCloseBracketsEnabled = autoCloseBracketsEnabled
        self.indentStyle = indentStyle
        self.indentWidth = max(1, indentWidth)
        self.columnGuide = VirtualEditorColumnGuide.normalized(columnGuide)
        self.onFontSizeChange = onFontSizeChange
        self.onTextMutation = onTextMutation.map { apply in
            { [weak self] mutation in
                guard let self else { return apply(mutation) }
                guard let translated = self.documentMutationForFolds(mutation) else { return false }
                let applied = apply(translated.mutation)
                if applied {
                    self.pendingOwnMutationCount += 1
                    if let edit = translated.edit {
                        self.foldModel.applyEdit(
                            range: edit.range,
                            replacementUTF16Length: edit.replacementLength,
                            lineDelta: edit.lineDelta
                        )
                        self.document = self.foldAwareDocument(for: self.baseDocument)
                    }
                }
                return applied
            }
        }
        if isNewDocument {
            colorPickerPopover?.close()
            colorPickerPopover = nil
            clearInlineSuggestion()
            isVimInsertMode = !vimModeIsEnabled
        }
        if abs(editorFontSize - fontSize) > 0.01 {
            editorFontSize = fontSize
            pendingFontSizeDelta = 0
            layoutCache.removeAll()
        }
        if themeOnlyChanged {
            lastConfigurationKey = key
            lastThemeConfigurationKey = themeConfigurationKey
            configuredContentRevision = contentRevision
            configuredExternalContentRevision = externalContentRevision
            syntaxSpansByLine.removeAll(keepingCapacity: true)
            attributedLineCache.removeAll(keepingCapacity: true)
            visualFragmentCache.removeAll(keepingCapacity: true)
            visualRowsSnapshot = nil
            layoutCache.removeAll(keepingCapacity: true)
            scheduleSyntaxHighlighting()
            scheduleVisualMetricsRecalculation()
            needsLayout = true
            needsDisplay = true
            return
        }
        if key == lastConfigurationKey && !isNewDocument {
            configuredContentRevision = contentRevision
            configuredExternalContentRevision = externalContentRevision
            guard contentChanged else { return }
            deferredViewportTask?.cancel()
            deferredViewportTask = nil
            activationGeneration &+= 1
            clearInlineSuggestion()
            let anchor = editAnchor(at: absoluteCaret)
            reloadViewport(anchorLine: lineForAbsoluteOffset(absoluteCaret), maximumByteCount: editRefreshMaximumByteCount)
            setFrameSize(NSSize(width: contentWidth, height: logicalHeight))
            restore(anchor)
            scheduleVisualMetricsRecalculation()
            needsLayout = true
            needsDisplay = true
            return
        }
        guard key != lastConfigurationKey || isNewDocument else { return }
        lastConfigurationKey = key
        lastStructuralConfigurationKey = structuralConfigurationKey
        lastThemeConfigurationKey = themeConfigurationKey
        hasValidVisualMetrics = false
        configuredContentRevision = contentRevision
        configuredExternalContentRevision = externalContentRevision
        deferredViewportTask?.cancel()
        deferredViewportTask = nil
        activationGeneration &+= 1
        let currentActivationGeneration = activationGeneration
        // Unit-level canvases are configured before attachment to a window and
        // still require synchronous setup. Real editor windows can preserve the
        // current frame while activation work is deferred.
        let shouldDeferActivation = isNewDocument && window?.isVisible == true
        let preservePreviousFrame = shouldDeferActivation && viewport != nil
        if !preservePreviousFrame {
            viewport = nil
            viewportText = ""
            lineStarts = [0]
        }
        layoutCache.removeAll()
        attributedLineCache.removeAll()
        visualFragmentCache.removeAll()
        visualRowsSnapshot = nil
        syntaxSpansByLine.removeAll(keepingCapacity: true)
        if isNewDocument {
            absoluteCaret = min(max(0, canvasOffset(forDocumentOffset: caret ?? 0)), self.document?.utf16Length ?? 0)
            selection = NSRange(location: absoluteCaret, length: 0)
            selectionAnchor = nil
        } else {
            let documentLength = self.document?.utf16Length ?? absoluteCaret
            absoluteCaret = min(max(0, absoluteCaret), documentLength)
            let selectionLocation = min(max(0, selection.location), documentLength)
            let selectionLength = min(max(0, selection.length), documentLength - selectionLocation)
            selection = NSRange(location: selectionLocation, length: selectionLength)
        }
        activationCacheHit = false
        if shouldDeferActivation {
            let cacheKey = ViewportCacheKey(
                resourceID: resourceID,
                documentID: documentID,
                contentRevision: contentRevision,
                externalContentRevision: externalContentRevision,
                caret: absoluteCaret, configuration: key, width: viewportSize.width
            )
            renderCache.remove { $0.resourceID == resourceID &&
                ($0.contentRevision != contentRevision || $0.externalContentRevision != externalContentRevision) }
            if let cached = renderCache.value(for: cacheKey) {
                activationCacheHit = true
                installViewport(cached.viewport, deferExpensiveWork: true)
                layoutCache = cached.layouts
                attributedLineCache = cached.attributedLines
                syntaxSpansByLine = cached.spans
                visualFragmentCache = cached.fragments
                visualRowsSnapshot = cached.rows
                contentWidth = cached.contentWidth
                estimatedRowsPerLogicalLine = cached.estimatedRowsPerLogicalLine
                hasValidVisualMetrics = cached.hasValidVisualMetrics
                syntaxHighlightingComplete = cached.syntaxComplete
                deferredSyntaxHighlighting = !cached.syntaxComplete
                deferredUnwrappedWidth = false
                setFrameSize(NSSize(width: contentWidth, height: logicalHeight))
                restoreScrollPositionForActivatedDocument(at: activationLine(in: cached.viewport, caret: absoluteCaret))
            } else {
                scheduleDeferredViewportLoad(
                    cacheKey: cacheKey,
                    generation: currentActivationGeneration
                )
            }
        } else {
            let targetLine = (try? self.document?.position(atUTF16Offset: absoluteCaret).line) ?? 0
            reloadViewport(anchorLine: targetLine)
            setFrameSize(NSSize(width: contentWidth, height: logicalHeight))
            if isNewDocument {
                restoreScrollPositionForActivatedDocument(at: targetLine)
            }
            scheduleVisualMetricsRecalculation()
        }
        needsDisplay = true
        if isNewDocument {
            // Publish after the representable update so the status bar reflects
            // the selected document without mutating SwiftUI during configure.
            Task { @MainActor [weak self] in
                guard let self, self.documentID == documentID, !self.isViewportActivationPending,
                      self.installedDocumentID == documentID, self.installedResourceID == resourceID else { return }
                self.publishCaret()
            }
        }
    }

    override func draw(_ dirtyRect: NSRect) {
        guard let context = NSGraphicsContext.current?.cgContext else { return }
        defer {
            if let documentID,
               installedDocumentID == documentID,
               installedResourceID == resourceID,
               installedContentRevision == configuredContentRevision,
               installedExternalContentRevision == configuredExternalContentRevision {
                EditorPerformanceMonitor.shared.markTabSwitchFirstDraw(tabID: documentID)
                if let onFirstDraw {
                    self.onFirstDraw = nil
                    let drawnResourceID = resourceID
                    Task { @MainActor [weak self] in
                        guard let self, self.window != nil,
                              self.documentID == documentID, self.resourceID == drawnResourceID else { return }
                        onFirstDraw(documentID, drawnResourceID)
                    }
                }
                if deferredUnwrappedWidth {
                    deferredUnwrappedWidth = false
                    scheduleDeferredUnwrappedContentWidth()
                }
                if deferredSyntaxHighlighting {
                    deferredSyntaxHighlighting = false
                    let generation = activationGeneration
                    DispatchQueue.main.async { [weak self] in
                        guard let self, self.activationGeneration == generation else { return }
                        self.scheduleSyntaxHighlighting()
                    }
                }
            }
        }
        context.saveGState()
        context.clip(to: dirtyRect)
        defer { context.restoreGState() }
        if !translucentBackgroundEnabled {
            NSColor(resolvedEditorTheme.background).setFill()
            dirtyRect.fill()
        }
        if viewportReadFailed {
            (viewportReadFailureMessage as NSString).draw(in: bounds.insetBy(dx: 24, dy: 24),
                withAttributes: [.font: editorFont, .foregroundColor: NSColor(resolvedEditorTheme.text)])
            return
        }
        guard viewport != nil else { return }
        guard !lineStarts.isEmpty else { return }
        let dark = scheme == .dark
        let rows = visualRows()
        let visibleRows = rows[visibleVisualRowRange(in: rows, dirtyRect: dirtyRect)]
        drawCurrentLineHighlight(rows: rows)
        drawFindMatchBackgrounds(rows: visibleRows)
        drawSelectionBackground(rows: visibleRows)
        drawColumnGuide(in: dirtyRect, dark: dark)
        for row in visibleRows {
            context.saveGState()
            if row.isFirstFragment, !bookmarkedLines.isEmpty,
               bookmarkedLines.contains(documentLine(forCanvasLine: row.logicalLine)) {
                drawBookmarkMarker(for: row)
            }
            if showsLineNumbers, row.isFirstFragment {
                let lineNumber = "\(documentLine(forCanvasLine: row.logicalLine) + 1)" as NSString
                let numberWidth = lineNumber.size(withAttributes: [.font: editorFont]).width
                lineNumber.draw(at: NSPoint(
                    x: gutterWidth - numberWidth - Geometry.lineNumberTrailingInset - foldControlAllowance,
                    y: VirtualEditorVisualLayout.lineNumberOriginY(
                        baseline: row.baseline,
                        fontAscender: editorFont.ascender
                    )
                ), withAttributes: [
                    .font: editorFont,
                    .foregroundColor: NSColor(resolvedEditorTheme.text).withAlphaComponent(0.58)
                ])
            }
            VirtualEditorCoreTextDrawing.draw(
                row.fragment.line,
                in: context,
                at: CGPoint(x: gutterWidth + Geometry.gutterTextInset, y: row.baseline),
                flippedCoordinates: isFlipped
            )
            context.restoreGState()
            drawWhitespaceAndIndentationDecorations(for: row, dark: dark)
        }
        drawHexColorSwatches(rows: visibleRows, dirtyRect: dirtyRect)
        drawFoldDecorations(rows: visibleRows, dark: dark)
        drawMarkedText(rows: rows, context: context)
        drawInlineSuggestion(rows: rows, context: context)
        drawCaret(rows: rows)
    }

    private func visibleVisualRowRange(in rows: [VisualRow], dirtyRect: NSRect) -> Range<Int> {
        func firstIndex(atOrAfter baseline: CGFloat) -> Int {
            var lower = 0
            var upper = rows.count
            while lower < upper {
                let midpoint = (lower + upper) / 2
                if rows[midpoint].baseline < baseline { lower = midpoint + 1 }
                else { upper = midpoint }
            }
            return lower
        }
        let lower = firstIndex(atOrAfter: dirtyRect.minY - lineHeight)
        let upper = firstIndex(atOrAfter: dirtyRect.maxY.nextUp)
        return lower..<max(lower, upper)
    }

    private func drawInlineSuggestion(rows: [VisualRow], context: CGContext) {
        guard let inlineSuggestion,
              let inlineSuggestionLocation,
              selection.length == 0,
              absoluteCaret == inlineSuggestionLocation else { return }
        let local = inlineSuggestionLocation - viewportLineOriginStartUTF16
        guard let row = visualRow(containing: local, in: rows) else { return }
        let x = CGFloat(CTLineGetOffsetForStringIndex(
            row.fragment.line,
            row.coreTextStringIndex(forViewportOffset: local),
            nil
        ))
        let fragmentEnd = viewportLineOriginStartUTF16 + row.fragment.absoluteStartUTF16 + row.fragment.lengthUTF16
        // If the text after the caret can't be read, assume it is there and
        // use the bubble rather than risk drawing over it.
        let trailingText = fragmentEnd > inlineSuggestionLocation
            ? (try? document?.text(inUTF16Range: NSRange(
                location: inlineSuggestionLocation,
                length: fragmentEnd - inlineSuggestionLocation
            ))) ?? "\u{FFFC}"
            : ""
        // Text after the caret would sit under the ghost text and neither
        // could be read (#1116): show the suggestion in a bubble on the next
        // row instead, unless the word list already shows the candidates.
        let usesBubble = VirtualEditorInlineSuggestionPlacement.usesBubble(trailingText: trailingText)
        if usesBubble, isCompletionListVisible { return }
        let line = CTLineCreateWithAttributedString(NSAttributedString(
            string: inlineSuggestionReplacesPrefix
                ? " \u{2192} " + SystemWordCompletion.previewLine(forPhrase: inlineSuggestion)
                : inlineSuggestion,
            attributes: [
                .font: editorFont,
                .foregroundColor: usesBubble
                    ? NSColor.secondaryLabelColor
                    : NSColor.secondaryLabelColor.withAlphaComponent(0.6)
            ]
        ))
        var originX = gutterWidth + Geometry.gutterTextInset + x
        var baseline = row.baseline
        if usesBubble {
            let width = CGFloat(CTLineGetTypographicBounds(line, nil, nil, nil))
            let textInset = gutterWidth + Geometry.gutterTextInset
            func textEndX(_ visualRow: VisualRow) -> CGFloat {
                textInset + CGFloat(CTLineGetOffsetForStringIndex(
                    visualRow.fragment.line,
                    visualRow.coreTextStringIndex(forViewportOffset: Int.max / 2),
                    nil
                ))
            }
            let rowIndex = rows.firstIndex { $0.baseline == row.baseline && $0.localStart == row.localStart }
            let below = rowIndex.flatMap { rows.indices.contains($0 + 1) ? rows[$0 + 1] : nil }
            let above = rowIndex.flatMap { $0 > 0 ? rows[$0 - 1] : nil }
            let ascent = editorFont.ascender
            let descent = -editorFont.descender
            let visibleMaxX = min(bounds.maxX, visibleRect.maxX) - 4
            let position = VirtualEditorInlineSuggestionPlacement.bubblePosition(
                caretX: originX,
                bubbleWidth: width + 10,
                rowTextEndX: textEndX(row),
                visibleMaxX: visibleMaxX,
                belowTextEndX: below.map(textEndX),
                aboveTextEndX: above.map(textEndX),
                hasRoomBelow: row.baseline + lineHeight + descent + 3 <= bounds.maxY,
                hasRoomAbove: row.baseline - lineHeight - ascent - 3 >= bounds.minY
            )
            switch position {
            case .lineEnd:
                originX = textEndX(row) + 12
            case .below:
                baseline = row.baseline + lineHeight
            case .above:
                baseline = row.baseline - lineHeight
            case .fallback:
                baseline = VirtualEditorInlineSuggestionPlacement.bubbleBaseline(
                    rowBaseline: row.baseline,
                    lineHeight: lineHeight,
                    ascent: ascent,
                    descent: descent,
                    minY: bounds.minY,
                    maxY: bounds.maxY
                )
            }
            let bubble = NSRect(
                x: originX - 5,
                y: baseline - editorFont.ascender - 3,
                width: width + 10,
                height: editorFont.ascender - editorFont.descender + 6
            )
            let path = NSBezierPath(roundedRect: bubble, xRadius: 5, yRadius: 5)
            NSColor(resolvedEditorTheme.background).setFill()
            path.fill()
            NSColor.separatorColor.setStroke()
            path.lineWidth = 1
            path.stroke()
        }
        VirtualEditorCoreTextDrawing.draw(
            line,
            in: context,
            at: CGPoint(x: originX, y: baseline),
            flippedCoordinates: isFlipped
        )
    }

    private var isCompletionListVisible: Bool {
        !completionListSuffixes.isEmpty && inlineSuggestion != nil
            && inlineSuggestionLocation == absoluteCaret && selection.length == 0
    }

    /// The list lives in an overlay on the scroll view, not in the canvas:
    /// a short document's canvas ends below its last line, so drawing there
    /// would clip the list.
    private func updateCompletionListOverlay() {
        guard isCompletionListVisible,
              let inlineSuggestionLocation,
              let scrollView = enclosingScrollView else {
            removeCompletionListOverlay()
            return
        }
        let font = editorFont
        let words = completionListSuffixes.indices.map(completionListWord(at:))
        let attributes: [NSAttributedString.Key: Any] = [.font: font]
        let textWidth = words.map { ($0 as NSString).size(withAttributes: attributes).width }.max() ?? 0
        let rowHeight = ceil(font.ascender - font.descender + font.leading + 6)
        let size = NSSize(
            width: ceil(textWidth) + 20,
            height: rowHeight * CGFloat(words.count) + VirtualEditorCompletionListView.inset * 2
        )
        // Canvas coordinates: the caret's line top, and the whole viewport
        // (the clip view's bounds), which can reach past the canvas.
        let lineTop = caretPoint(localLocation: inlineSuggestionLocation - viewportLineOriginStartUTF16)
        let viewportRect = scrollView.contentView.bounds
        let prefixWidth = (completionListPrefix as NSString).size(withAttributes: attributes).width
        var originX = lineTop.x - prefixWidth - 10
        originX = min(max(viewportRect.minX + 4, originX), max(viewportRect.minX + 4, viewportRect.maxX - size.width - 4))
        let below = lineTop.y + lineHeight + 2
        let above = lineTop.y - size.height - 2
        let originY = below + size.height <= viewportRect.maxY || above < viewportRect.minY ? below : above
        let canvasFrame = NSRect(origin: NSPoint(x: originX, y: originY), size: size)
        let overlay: VirtualEditorCompletionListView
        if let existing = completionListOverlay, existing.superview === scrollView {
            overlay = existing
        } else {
            removeCompletionListOverlay()
            overlay = VirtualEditorCompletionListView()
            overlay.onSelect = { [weak self] index in self?.acceptCompletionListRow(index) }
            scrollView.addSubview(overlay, positioned: .above, relativeTo: nil)
            completionListOverlay = overlay
            completionListScrollObserver = NotificationCenter.default.addObserver(
                forName: NSView.boundsDidChangeNotification,
                object: scrollView.contentView,
                queue: .main
            ) { [weak self] _ in
                MainActor.assumeIsolated { self?.updateCompletionListOverlay() }
            }
        }
        overlay.frame = convert(canvasFrame, to: scrollView)
        overlay.update(
            words: words,
            selection: completionListSelection,
            rowHeight: rowHeight,
            font: font,
            appearance: NSAppearance(named: scheme == .dark ? .darkAqua : .aqua)
        )
    }

    private func removeCompletionListOverlay() {
        if let completionListScrollObserver {
            NotificationCenter.default.removeObserver(completionListScrollObserver)
        }
        completionListScrollObserver = nil
        completionListOverlay?.removeFromSuperview()
        completionListOverlay = nil
    }

    /// The row as shown in the list: the completed word, or the Text
    /// Replacement phrase that replaces the typed shortcut.
    private func completionListWord(at index: Int) -> String {
        let insertion = completionListSuffixes[index]
        return completionListRowReplacesPrefix(index)
            ? SystemWordCompletion.previewLine(forPhrase: insertion)
            : completionListPrefix + insertion
    }

    private func completionListRowReplacesPrefix(_ index: Int) -> Bool {
        completionListReplacesPrefix.indices.contains(index) && completionListReplacesPrefix[index]
    }

    private func acceptCompletionListRow(_ index: Int) {
        guard isCompletionListVisible, completionListSuffixes.indices.contains(index),
              let location = inlineSuggestionLocation else { return }
        // Taking focus back can clear the list (the Vim mode refresh does),
        // so read the word first and restore it only if the caret is unchanged.
        let suffix = completionListSuffixes[index]
        let replacesPrefix = completionListRowReplacesPrefix(index)
        let prefix = completionListPrefix
        window?.makeFirstResponder(self)
        guard absoluteCaret == location, selection.length == 0 else { return }
        inlineSuggestion = suffix
        inlineSuggestionLocation = location
        inlineSuggestionReplacesPrefix = replacesPrefix
        completionListPrefix = prefix
        acceptInlineSuggestion()
    }

    private func moveCompletionListSelection(by delta: Int) {
        let count = completionListSuffixes.count
        guard count > 0 else { return }
        completionListSelection = (completionListSelection + delta + count) % count
        completionListNavigated = true
        inlineSuggestion = completionListSuffixes[completionListSelection]
        inlineSuggestionReplacesPrefix = completionListRowReplacesPrefix(completionListSelection)
        announceCompletionListSelection()
        updateCompletionListOverlay()
        needsDisplay = true
    }

    private func announceCompletionListSelection() {
        guard completionListSuffixes.indices.contains(completionListSelection) else { return }
        NSAccessibility.post(
            element: self,
            notification: .announcementRequested,
            userInfo: [
                .announcement: completionListWord(at: completionListSelection),
                .priority: NSAccessibilityPriorityLevel.medium.rawValue
            ]
        )
    }

    private func drawHexColorSwatches(rows: ArraySlice<VisualRow>, dirtyRect: NSRect) {
        guard VirtualEditorHexColorPreview.isSupported(language: language) else { return }
        for target in hexColorSwatchTargets(rows: rows) where target.rect.intersects(dirtyRect) {
            target.literal.color.setFill()
            let path = NSBezierPath(roundedRect: target.rect, xRadius: 2.5, yRadius: 2.5)
            path.fill()
            NSColor.separatorColor.withAlphaComponent(0.75).setStroke()
            path.lineWidth = 0.75
            path.stroke()
        }
    }

    private func drawMarkedText(rows: [VisualRow], context: CGContext) {
        guard let markedText, markedTextRange.location != NSNotFound else { return }
        let start = markedTextRange.location - viewportLineOriginStartUTF16
        guard start >= 0, start <= viewportText.utf16.count else { return }
        let attributes: [NSAttributedString.Key: Any] = [
            .font: editorFont,
            .foregroundColor: NSColor(resolvedEditorTheme.text),
            .underlineStyle: NSUnderlineStyle.single.rawValue,
            .underlineColor: NSColor(resolvedEditorTheme.cursor)
        ]
        let line = CTLineCreateWithAttributedString(NSAttributedString(string: markedText, attributes: attributes))
        // caretPoint is the row's top edge, but Core Text draws from the
        // baseline: drawing there put dictation and IME text a line too high,
        // under the line above (#1268). Draw on the caret row's baseline over
        // an editor-colored backing, so the text after the insertion point
        // does not show through the composed text.
        let point = caretPoint(localLocation: start)
        let baseline = point.y + lineHeight - 2
        let width = CGFloat(CTLineGetTypographicBounds(line, nil, nil, nil))
        NSColor(resolvedEditorTheme.background).setFill()
        NSRect(x: point.x, y: point.y, width: ceil(width) + 2, height: lineHeight).fill()
        VirtualEditorCoreTextDrawing.draw(
            line,
            in: context,
            at: CGPoint(x: point.x, y: baseline),
            flippedCoordinates: isFlipped
        )
    }

    private func drawBookmarkMarker(for row: VisualRow) {
        NSColor.controlAccentColor.setFill()
        NSBezierPath(
            roundedRect: NSRect(x: 4, y: row.baseline - lineHeight + 3, width: 4, height: max(4, lineHeight - 4)),
            xRadius: 2, yRadius: 2
        ).fill()
    }

    private func drawColumnGuide(in dirtyRect: NSRect, dark: Bool) {
        let characterWidth = ("m" as NSString).size(withAttributes: [.font: editorFont]).width
        guard let x = VirtualEditorColumnGuide.lineX(
            column: columnGuide,
            characterWidth: characterWidth,
            textOriginX: gutterWidth + Geometry.gutterTextInset
        ), x >= dirtyRect.minX - 1, x <= dirtyRect.maxX + 1 else { return }
        (dark ? NSColor.secondaryLabelColor : NSColor.tertiaryLabelColor).withAlphaComponent(0.35).setFill()
        NSRect(x: x.rounded(.down), y: dirtyRect.minY, width: 1, height: dirtyRect.height).fill()
    }

    private func drawWhitespaceAndIndentationDecorations(for row: VisualRow, dark: Bool) {
        guard showsInvisibleCharacters || showsIndentationGuides else { return }
        let start = row.fragment.absoluteStartUTF16
        let length = min(row.fragment.lengthUTF16, max(0, viewportText.utf16.count - start))
        let line = (viewportText as NSString).substring(with: NSRange(location: start, length: length))
        let baseline = row.baseline
        let leadingWhitespace = line.prefix { $0 == " " || $0 == "\t" }
        let markerColor = (dark ? NSColor.secondaryLabelColor : NSColor.tertiaryLabelColor).withAlphaComponent(0.45)
        let characterWidth = ("m" as NSString).size(withAttributes: [.font: editorFont]).width
        let originX = gutterWidth + Geometry.gutterTextInset
        var column = 0
        for character in leadingWhitespace {
            let x = originX + CGFloat(column) * characterWidth
            if showsIndentationGuides, character == " " {
                markerColor.setFill()
                NSRect(x: x + characterWidth * 0.5, y: baseline - lineHeight + 3, width: 1, height: lineHeight - 5).fill()
            }
            if showsInvisibleCharacters {
                let marker = character == "\t" ? "⇥" : "·"
                (marker as NSString).draw(
                    at: NSPoint(x: x, y: baseline),
                    withAttributes: [.font: editorFont, .foregroundColor: markerColor]
                )
            }
            column += character == "\t" ? 4 : 1
        }
        guard showsInvisibleCharacters else { return }
        for (offset, character) in line.enumerated() where character == "\t" {
            if offset >= leadingWhitespace.count {
                ("⇥" as NSString).draw(
                    at: NSPoint(x: originX + CGFloat(offset) * characterWidth, y: baseline),
                    withAttributes: [.font: editorFont, .foregroundColor: markerColor]
                )
            }
        }
    }

    struct VisualRow {
        let logicalLine: Int
        let localStart: Int
        let fragment: VirtualEditorVisualFragment
        let baseline: CGFloat
        let isFirstFragment: Bool
        var isLastFragment = true

        private var fragmentStartInLine: Int {
            fragment.absoluteStartUTF16 - localStart
        }

        private var fragmentEndInLine: Int {
            fragmentStartInLine + fragment.lengthUTF16
        }

        func coreTextStringIndex(forViewportOffset offset: Int) -> Int {
            min(max(offset - localStart, fragmentStartInLine), fragmentEndInLine)
        }

        func viewportOffset(forCoreTextStringIndex index: CFIndex, trailingFallback: Bool) -> Int {
            guard index != kCFNotFound else {
                return trailingFallback
                    ? fragment.absoluteStartUTF16 + fragment.lengthUTF16
                    : fragment.absoluteStartUTF16
            }
            return localStart + min(max(Int(index), fragmentStartInLine), fragmentEndInLine)
        }
    }

    private func visualRows() -> [VisualRow] {
        // `bounds.width` is the document canvas width. During an AppKit resize
        // it still contains the previous pane allocation until after visual
        // metrics have been recalculated. The viewport is the current editor
        // allocation and is therefore the authoritative wrapping width.
        let availableWidth = max(1, viewportSize.width - gutterWidth - 16)
        let snapshotKey = VirtualEditorVisualRowsCacheKey(
            configuration: lastConfigurationKey,
            contentRevision: configuredContentRevision,
            externalContentRevision: configuredExternalContentRevision,
            viewportLineOrigin: viewportLineOrigin,
            availableWidthInHalfPoints: Int((availableWidth * 2).rounded()),
            lineHeightInHundredths: Int((lineHeight * 100).rounded())
        )
        let visibleBounds = enclosingScrollView?.contentView.bounds
        let coveredMaxY = VirtualEditorVisualRowWindowPolicy.coveredMaxY(
            visibleMaxY: visibleBounds?.maxY ?? viewportSize.height,
            viewportHeight: visibleBounds?.height ?? viewportSize.height,
            lineHeight: lineHeight
        )
        let reusableSnapshot = visualRowsSnapshot?.key == snapshotKey ? visualRowsSnapshot : nil
        if let reusableSnapshot, reusableSnapshot.coveredMaxY >= coveredMaxY {
            return reusableSnapshot.rows
        }
        var rows = reusableSnapshot?.rows ?? []
        var baseline = reusableSnapshot?.nextBaseline ?? VirtualEditorVisualLayout.baseline(
            rowOrigin: visualRowIndex.rowOrigin(forLogicalLine: viewportLineOrigin),
            lineHeight: lineHeight,
            fontAscender: editorFont.ascender
        )
        var lineIndex = reusableSnapshot?.nextLineIndex ?? 0
        while lineIndex < viewportLines.count && baseline <= coveredMaxY {
            let viewportLine = viewportLines[lineIndex]
            let fragments = cachedVisualFragments(
                for: viewportLine.text,
                localLine: viewportLine.localLine,
                absoluteStart: viewportLine.startUTF16,
                width: availableWidth
            )
            for (index, fragment) in fragments.enumerated() {
                rows.append(VisualRow(
                    logicalLine: viewportLineOrigin + viewportLine.localLine,
                    localStart: viewportLine.startUTF16,
                    fragment: fragment,
                    baseline: baseline,
                    isFirstFragment: index == 0,
                    isLastFragment: index == fragments.count - 1
                ))
                baseline += lineHeight
            }
            lineIndex += 1
        }
        visualRowsSnapshot = VisualRowsSnapshot(
            key: snapshotKey, coveredMaxY: coveredMaxY,
            nextLineIndex: lineIndex, nextBaseline: baseline, rows: rows
        )
        if lineIndex == viewportLines.count {
            growScrollExtentToLaidOutDocumentEnd(rowCount: rows.count)
        }
        return rows
    }

    /// The rows are laid out up to the window's last line. When that is the
    /// document's last line, the real row count is known; if the estimated
    /// scroll extent is shorter, the final rows would sit below the reachable
    /// scroll position (#1269). Grow the extent after the current draw.
    private func growScrollExtentToLaidOutDocumentEnd(rowCount: Int) {
        guard let viewport, let document,
              viewport.lineRange.upperBound >= document.lineCount - 1,
              let estimate = visualRowIndex.estimateCovering(rowsFromLine: viewportLineOrigin, rowCount: rowCount) else { return }
        let resource = resourceID
        let revision = configuredContentRevision
        DispatchQueue.main.async { [weak self] in
            guard let self, self.resourceID == resource, self.configuredContentRevision == revision,
                  estimate > self.estimatedRowsPerLogicalLine else { return }
            let anchor = self.editAnchor(at: self.absoluteCaret)
            self.estimatedRowsPerLogicalLine = estimate
            self.visualRowsSnapshot = nil
            self.setFrameSize(NSSize(width: self.contentWidth, height: self.logicalHeight))
            self.restore(anchor)
            self.needsDisplay = true
        }
    }

    func attributedLine(_ line: String, localLine: Int) -> NSAttributedString {
        let base = NSMutableAttributedString(string: line, attributes: [
            .font: editorFont,
            .foregroundColor: NSColor(resolvedEditorTheme.text)
        ])
        let utf16Length = (line as NSString).length
        for span in syntaxSpansByLine[localLine] ?? [] where isSyntaxHighlightRangeValid(span.range, utf16Length: utf16Length) {
            if let color = span.color {
                base.addAttribute(.foregroundColor, value: NSColor(color), range: span.range)
            }
            if span.bold || span.italic {
                var updates: [(NSRange, NSFont)] = []
                base.enumerateAttribute(.font, in: span.range) { value, range, _ in
                    let currentFont = value as? NSFont ?? editorFont
                    var traits = currentFont.fontDescriptor.symbolicTraits
                    if span.bold { traits.insert(.bold) }
                    if span.italic { traits.insert(.italic) }
                    let descriptor = currentFont.fontDescriptor.withSymbolicTraits(traits)
                    updates.append((range, NSFont(descriptor: descriptor, size: currentFont.pointSize) ?? currentFont))
                }
                for (range, font) in updates {
                    base.addAttribute(.font, value: font, range: range)
                }
            }
            if span.underline {
                base.addAttribute(.underlineStyle, value: NSUnderlineStyle.single.rawValue, range: span.range)
            }
        }
        return base
    }

    private func cachedAttributedLine(
        _ line: String,
        localLine: Int
    ) -> NSAttributedString {
        if let cached = attributedLineCache[localLine] {
            return cached
        }
        let created = attributedLine(line, localLine: localLine)
        attributedLineCache[localLine] = created
        return created
    }

    private func cachedVisualFragments(
        for line: String,
        localLine: Int,
        absoluteStart: Int,
        width: CGFloat
    ) -> [VirtualEditorVisualFragment] {
        visualFragmentCache.fragments(
            for: cachedAttributedLine(
                line,
                localLine: localLine
            ),
            localLine: localLine,
            lineStartUTF16: absoluteStart,
            width: width,
            wraps: lineWrapEnabled
        )
    }

    func visualRow(containing localLocation: Int, in rows: [VisualRow]) -> VisualRow? {
        guard let index = visualRowIndex(containing: localLocation, in: rows) else { return nil }
        return rows[index]
    }

    func visualRow(closestToBaseline y: CGFloat, in rows: [VisualRow]) -> VisualRow? {
        guard !rows.isEmpty else { return nil }
        var lower = 0
        var upper = rows.count
        while lower < upper {
            let midpoint = (lower + upper) / 2
            if rows[midpoint].baseline < y { lower = midpoint + 1 }
            else { upper = midpoint }
        }
        if lower == 0 { return rows[0] }
        if lower == rows.count { return rows[rows.count - 1] }
        return y - rows[lower - 1].baseline <= rows[lower].baseline - y
            ? rows[lower - 1] : rows[lower]
    }

    private func visualRowIndex(containing localLocation: Int, in rows: [VisualRow]) -> Int? {
        guard !rows.isEmpty else { return nil }

        // visualRows() is ordered by fragment start, so find the last row whose
        // start is at or before the location instead of scanning every row.
        var lower = 0
        var upper = rows.count
        while lower < upper {
            let midpoint = (lower + upper) / 2
            if rows[midpoint].fragment.absoluteStartUTF16 <= localLocation {
                lower = midpoint + 1
            } else {
                upper = midpoint
            }
        }
        let index = lower - 1
        guard rows.indices.contains(index) else { return nil }

        let row = rows[index]
        let start = row.fragment.absoluteStartUTF16
        let end = start + row.fragment.lengthUTF16
        guard localLocation >= start,
              (localLocation < end || ownsVisualRowEndpoint(
                  localLocation,
                  rowIndex: index,
                  end: end,
                  rows: rows
              )) else { return nil }
        return index
    }

    private func ownsVisualRowEndpoint(
        _ localLocation: Int,
        rowIndex: Int,
        end: Int,
        rows: [VisualRow]
    ) -> Bool {
        guard localLocation == end else { return false }
        return rowIndex == rows.count - 1 ||
            rows[rowIndex + 1].fragment.absoluteStartUTF16 > localLocation
    }

    private func syntaxThemeKey(for theme: EditorTheme) -> String {
        let syntax = theme.syntax
        return [
            syntax.keyword, syntax.string, syntax.number, syntax.comment, syntax.attribute,
            syntax.variable, syntax.def, syntax.property, syntax.meta, syntax.tag,
            syntax.atom, syntax.builtin, syntax.type
        ].map { NSColor($0).description }.joined(separator: "|") +
            "|bold-keywords:\(theme.boldKeywords)|italic-comments:\(theme.italicComments)" +
            "|underline-links:\(theme.underlineLinks)|bold-markdown-headings:\(theme.boldMarkdownHeadings)"
    }

    private func editorBaseThemeKey(for theme: EditorTheme) -> String {
        return [theme.text, theme.background, theme.cursor, theme.selection]
            .map { NSColor($0).description }
            .joined(separator: "|")
    }

    private func drawCurrentLineHighlight(rows: [VisualRow]) {
        guard highlightCurrentLine else { return }
        let local = absoluteCaret - viewportLineOriginStartUTF16
        guard let row = visualRow(containing: local, in: rows) else { return }
        NSColor(resolvedEditorTheme.selection)
            .withAlphaComponent(0.12)
            .setFill()
        NSRect(x: gutterWidth, y: row.baseline - lineHeight + 2, width: max(0, bounds.width - gutterWidth), height: lineHeight).fill()
    }

    private func drawSelectionBackground(rows: ArraySlice<VisualRow>) {
        guard selection.length > 0 else { return }
        let selectedStart = selection.location - viewportLineOriginStartUTF16
        let selectedEnd = NSMaxRange(selection) - viewportLineOriginStartUTF16
        NSColor(resolvedEditorTheme.selection)
            .withAlphaComponent(0.32)
            .setFill()
        let textOriginX = gutterWidth + Geometry.gutterTextInset
        for row in rows {
            guard let rowSelection = VirtualEditorRowSelection.make(
                rowStart: row.fragment.absoluteStartUTF16,
                rowLength: row.fragment.lengthUTF16,
                endsLogicalLine: row.isLastFragment,
                selectionStart: selectedStart,
                selectionEnd: selectedEnd
            ) else { continue }
            let x = CGFloat(CTLineGetOffsetForStringIndex(
                row.fragment.line,
                row.coreTextStringIndex(forViewportOffset: rowSelection.start),
                nil
            ))
            let rightX: CGFloat
            if rowSelection.continuesPastRowEnd {
                rightX = max(x + 2, bounds.maxX - textOriginX)
            } else {
                rightX = CGFloat(CTLineGetOffsetForStringIndex(
                    row.fragment.line,
                    row.coreTextStringIndex(forViewportOffset: rowSelection.end),
                    nil
                ))
            }
            NSRect(x: textOriginX + x, y: row.baseline - lineHeight + 2, width: max(2, rightX - x), height: lineHeight).fill()
        }
    }

    private func drawFindMatchBackgrounds(rows: ArraySlice<VisualRow>) {
        guard !findMatchRanges.isEmpty else { return }
        let viewportStart = viewportLineOriginStartUTF16
        let visibleStart = rows.first?.fragment.absoluteStartUTF16 ?? 0
        let visibleEnd = rows.last.map { $0.fragment.absoluteStartUTF16 + $0.fragment.lengthUTF16 } ?? 0
        for match in findMatchRanges where match.length > 0 {
            let selected = match == selectedFindMatchRange
            (selected ? NSColor.systemBlue : NSColor.systemYellow)
                .withAlphaComponent(selected ? 0.42 : 0.28)
                .setFill()
            let matchStart = match.location - viewportStart
            let matchEnd = NSMaxRange(match) - viewportStart
            guard matchEnd > visibleStart, matchStart < visibleEnd else { continue }
            for row in rows {
                let rowStart = row.fragment.absoluteStartUTF16
                let rowEnd = rowStart + row.fragment.lengthUTF16
                let left = max(rowStart, matchStart)
                let right = min(rowEnd, matchEnd)
                guard left < right else { continue }
                let x = CGFloat(CTLineGetOffsetForStringIndex(
                    row.fragment.line,
                    row.coreTextStringIndex(forViewportOffset: left),
                    nil
                ))
                let rightX = CGFloat(CTLineGetOffsetForStringIndex(
                    row.fragment.line,
                    row.coreTextStringIndex(forViewportOffset: right),
                    nil
                ))
                NSRect(
                    x: gutterWidth + Geometry.gutterTextInset + x,
                    y: row.baseline - lineHeight + 2,
                    width: max(2, rightX - x),
                    height: lineHeight
                ).fill()
            }
        }
    }

    private func drawCaret(rows: [VisualRow]) {
        if let original = markedReplacementRange, let markedText {
            // During composition the caret lives inside the marked string. The
            // backing selection stays at the replaced range, so draw from the
            // composition's own selection without moving it.
            guard markedTextSelectedRange.length == 0 else { return }
            let local = original.location - viewportLineOriginStartUTF16
            guard local >= 0, local <= viewportText.utf16.count, visualRow(containing: local, in: rows) != nil else { return }
            let anchor = caretPoint(localLocation: local)
            let offset = max(0, min(markedTextSelectedRange.location - original.location, markedText.utf16.count))
            let line = CTLineCreateWithAttributedString(NSAttributedString(string: markedText, attributes: [.font: editorFont]))
            NSColor(resolvedEditorTheme.cursor).setFill()
            NSRect(x: anchor.x + CTLineGetOffsetForStringIndex(line, offset, nil), y: anchor.y,
                   width: 1.5, height: lineHeight).fill()
            return
        }
        guard selection.length == 0 else { return }
        let local = absoluteCaret - viewportLineOriginStartUTF16
        guard let row = visualRow(containing: local, in: rows) else { return }
        let x = CGFloat(CTLineGetOffsetForStringIndex(
            row.fragment.line,
            row.coreTextStringIndex(forViewportOffset: local),
            nil
        ))
        NSColor(resolvedEditorTheme.cursor).setFill()
        NSRect(x: gutterWidth + Geometry.gutterTextInset + x, y: row.baseline - lineHeight + 2, width: 1.5, height: lineHeight).fill()
    }

    private var viewportLineOriginStartUTF16: Int { viewport?.startUTF16Offset ?? 0 }

    override func mouseDown(with event: NSEvent) {
        guard ensureCurrentViewportForInput() else { return }
        window?.makeFirstResponder(self)
        clearInlineSuggestion()
        let point = convert(event.locationInWindow, from: nil)
        if event.clickCount == 1, !event.modifierFlags.contains(.shift), handleFoldClick(at: point) {
            return
        }
        if let target = hexColorSwatchTargets(rows: visualRows()).first(where: { $0.rect.contains(point) }) {
            presentColorPicker(for: target.literal, relativeTo: target.rect)
            return
        }
        colorPickerPopover?.close()
        colorPickerPopover = nil
        let clickedOffset = documentOffset(at: point)
        if event.clickCount == 1, event.modifierFlags.contains(.shift) {
            pointerSelectionUnit = nil
            selectionAnchor = VirtualEditorSelectionPolicy.anchor(
                for: selection, caret: absoluteCaret, existingAnchor: selectionAnchor
            )
            applyCaretLocation(clickedOffset, extending: true)
            publishCaret()
            needsDisplay = true
            return
        }
        pointerSelectionUnit = nil
        switch event.clickCount {
        case 2...:
            let isLine = event.clickCount > 2
            selection = pointerUnitRange(at: point, isLine: isLine)
            pointerSelectionUnit = (selection, isLine)
            absoluteCaret = NSMaxRange(selection)
            selectionAnchor = selection.location
        default:
            absoluteCaret = clickedOffset
            selection = NSRange(location: absoluteCaret, length: 0)
            selectionAnchor = absoluteCaret
        }
        publishCaret()
        needsDisplay = true
    }

    /// The word or line under the pointer, in canvas coordinates.
    private func pointerUnitRange(at point: NSPoint, isLine: Bool) -> NSRange {
        let start = viewportLineOriginStartUTF16
        let range = isLine
            ? VirtualEditorSelectionPolicy.lineRange(in: viewportText, at: documentOffset(at: point) - start)
            : VirtualEditorSelectionPolicy.wordRange(in: viewportText, at: characterOffset(at: point) - start)
        return NSRange(location: start + range.location, length: range.length)
    }

    private struct HexColorSwatchTarget {
        let literal: VirtualEditorHexColorLiteral
        let rect: NSRect
    }

    private func hexColorSwatchTargets(rows: some Collection<VisualRow>) -> [HexColorSwatchTarget] {
        guard VirtualEditorHexColorPreview.isSupported(language: language) else { return [] }
        var targets: [HexColorSwatchTarget] = []
        var linesWithSwatches: Set<Int> = []
        for row in rows where row.isFirstFragment {
            let localLine = row.logicalLine - viewportLineOrigin
            guard viewportLines.indices.contains(localLine) else { continue }
            let viewportLine = viewportLines[localLine]
            let literals = VirtualEditorHexColorPreview.literals(
                in: viewportLine.text,
                absoluteStart: viewportLine.startUTF16
            )
            guard !literals.isEmpty, !linesWithSwatches.contains(row.logicalLine) else { continue }
            let lineNumber = "\(documentLine(forCanvasLine: row.logicalLine) + 1)" as NSString
            let numberWidth = lineNumber.size(withAttributes: [.font: editorFont]).width
            let swatchSize: CGFloat = 10
            let rect = NSRect(
                x: max(2, gutterWidth - numberWidth - Geometry.lineNumberTrailingInset - foldControlAllowance - 14),
                y: row.baseline - lineHeight + 5,
                width: swatchSize,
                height: swatchSize
            )
            targets.append(HexColorSwatchTarget(literal: literals[0], rect: rect))
            linesWithSwatches.insert(row.logicalLine)
        }
        return targets
    }

    private func presentColorPicker(for literal: VirtualEditorHexColorLiteral, relativeTo rect: NSRect) {
        colorPickerPopover?.close()
        let state = VirtualEditorColorPickerState(literal: literal)
        let picker = VirtualEditorColorPickerViewController(
            color: literal.color,
            token: literal.token,
            isReadOnly: isReadOnly
        )
        picker.onColorChange = { [weak self, weak picker] color in
            guard let self,
                  let replacement = VirtualEditorHexColorPreview.replacement(for: color, preserving: state.literal.token),
                  replacement != state.literal.token else { return }
            // The document may have changed while the picker was open; never write
            // over text that is no longer the literal the picker was opened for.
            guard (try? self.document?.text(inUTF16Range: state.literal.range)) == state.literal.token else {
                self.colorPickerPopover?.close()
                return
            }
            self.selection = state.literal.range
            self.absoluteCaret = state.literal.range.location
            guard self.replaceSelection(with: replacement) else { return }
            state.literal = VirtualEditorHexColorLiteral(
                range: NSRange(location: state.literal.range.location, length: replacement.utf16.count),
                token: replacement,
                color: color
            )
            picker?.view.window?.makeFirstResponder(picker?.colorWell)
        }
        let popover = NSPopover()
        popover.behavior = .transient
        popover.animates = true
        popover.contentViewController = picker
        popover.contentSize = NSSize(width: 280, height: 220)
        colorPickerPopover = popover
        popover.show(relativeTo: rect, of: self, preferredEdge: .maxX)
    }

    override func mouseDragged(with event: NSEvent) {
        guard selectionAnchor != nil else { return }
        let point = convert(event.locationInWindow, from: nil)
        updateDragSelection(at: point)
        let visible = visibleRect
        if VirtualEditorSelectionPolicy.autoScrollStep(at: point.y, visibleRect: visible, lineHeight: lineHeight) != 0
            || VirtualEditorSelectionPolicy.horizontalAutoScrollStep(at: point.x, visibleRect: visible, lineHeight: lineHeight) != 0 {
            startDragAutoScroll()
        } else {
            stopDragAutoScroll()
        }
    }

    private func updateDragSelection(at point: NSPoint) {
        guard let selectionAnchor else { return }
        if let unit = pointerSelectionUnit {
            // A click almost always comes with a few points of pointer travel,
            // which must not cut the selected word short (#1312).
            let target = pointerUnitRange(at: point, isLine: unit.isLine)
            let extendsBackwards = target.location < unit.range.location
            selection = NSUnionRange(unit.range, target)
            absoluteCaret = extendsBackwards ? selection.location : NSMaxRange(selection)
            // Extending further from the keyboard keeps the clicked word.
            self.selectionAnchor = extendsBackwards ? NSMaxRange(unit.range) : unit.range.location
        } else {
            let caret = documentOffset(at: point)
            absoluteCaret = caret
            selection = NSRange(location: min(selectionAnchor, caret), length: abs(selectionAnchor - caret))
        }
        scheduleDragPublication()
        needsDisplay = true
    }

    private func startDragAutoScroll() {
        guard dragAutoScrollTimer == nil else { return }
        let timer = Timer(timeInterval: 1.0 / 30.0, repeats: true) { [weak self] timer in
            guard let self else {
                timer.invalidate()
                return
            }
            MainActor.assumeIsolated { self.advanceDragAutoScroll() }
        }
        dragAutoScrollTimer = timer
        RunLoop.main.add(timer, forMode: .common)
        RunLoop.main.add(timer, forMode: .eventTracking)
    }

    private func stopDragAutoScroll() {
        dragAutoScrollTimer?.invalidate()
        dragAutoScrollTimer = nil
    }

    private func advanceDragAutoScroll() {
        guard selectionAnchor != nil,
              NSEvent.pressedMouseButtons & 1 != 0,
              let window,
              let scrollView = enclosingScrollView as? VirtualEditorScrollView else {
            stopDragAutoScroll()
            return
        }
        let point = convert(window.mouseLocationOutsideOfEventStream, from: nil)
        let clipView = scrollView.contentView
        let next = VirtualEditorSelectionPolicy.dragAutoScrollOrigin(
            for: point, visibleRect: clipView.bounds,
            documentSize: NSSize(width: contentWidth, height: logicalHeight), lineHeight: lineHeight
        )
        guard next != clipView.bounds.origin else {
            // At the document boundary: still extend the selection to the pointer.
            updateDragSelection(at: point)
            stopDragAutoScroll()
            return
        }
        clipView.scroll(to: next)
        scrollView.reflectScrolledClipView(clipView)
        scrollView.updateForVisibleBoundsChange()
        // Scrolling moved the document under the pointer; select up to where it is now.
        updateDragSelection(at: convert(window.mouseLocationOutsideOfEventStream, from: nil))
    }

    override func mouseUp(with event: NSEvent) {
        stopDragAutoScroll()
        pendingDragPublication?.cancel()
        pendingDragPublication = nil
        publishCaret()
        super.mouseUp(with: event)
    }

    override func draggingEntered(_ sender: NSDraggingInfo) -> NSDragOperation {
        let pasteboard = sender.draggingPasteboard
        let hasFile = pasteboard.canReadObject(
            forClasses: [NSURL.self],
            options: [.urlReadingFileURLsOnly: true]
        )
        return hasFile || plainString(from: pasteboard)?.isEmpty == false ? .copy : []
    }

    override func performDragOperation(_ sender: NSDraggingInfo) -> Bool {
        let pasteboard = sender.draggingPasteboard
        if publishFileURLs(from: pasteboard) { return true }
        guard !isReadOnly,
              let raw = plainString(from: pasteboard),
              !raw.isEmpty else { return false }
        absoluteCaret = documentOffset(at: convert(sender.draggingLocation, from: nil))
        selection = NSRange(location: absoluteCaret, length: 0)
        selectionAnchor = nil
        let sanitized = EditorTextSanitizer.sanitize(raw)
        guard replaceSelection(with: sanitized) else { return false }
        revealCaretAfterInsertion()
        publishClipboardNotification(.pastedText, value: sanitized)
        return true
    }

    override func menu(for event: NSEvent) -> NSMenu? {
        let menu = NSMenu()
        if !isReadOnly {
            menu.addItem(withTitle: "Cut", action: #selector(cut(_:)), keyEquivalent: "")
        }
        menu.addItem(withTitle: "Copy", action: #selector(copy(_:)), keyEquivalent: "")
        if !isReadOnly {
            menu.addItem(withTitle: "Paste", action: #selector(paste(_:)), keyEquivalent: "")
        }
        menu.addItem(withTitle: "Select All", action: #selector(selectAll(_:)), keyEquivalent: "")
        for item in menu.items { item.target = self }
        addFoldMenuItems(to: menu)
        if selection.length > 0 {
            menu.addItem(.separator())
            let snapshot = NSMenuItem(
                title: "Create Code Snapshot",
                action: #selector(createCodeSnapshotFromSelection(_:)),
                keyEquivalent: ""
            )
            snapshot.target = self
            snapshot.image = NSImage(
                systemSymbolName: "camera.viewfinder",
                accessibilityDescription: "Create Code Snapshot"
            )
            menu.addItem(snapshot)
        }
        return menu
    }

    @objc private func createCodeSnapshotFromSelection(_ sender: Any?) {
        guard selection.length > 0 else { return }
        publishCaret()
        NotificationCenter.default.post(name: .editorRequestCodeSnapshotFromSelection, object: nil)
    }

    private func scheduleDragPublication() {
        guard pendingDragPublication == nil else { return }
        let work = DispatchWorkItem { [weak self] in
            guard let self else { return }
            self.pendingDragPublication = nil
            self.publishCaret()
        }
        pendingDragPublication = work
        DispatchQueue.main.asyncAfter(deadline: .now() + 0.05, execute: work)
    }

    override func magnify(with event: NSEvent) {
        adjustFontSize(by: event.magnification * 10)
    }

    fileprivate func adjustFontSize(by delta: CGFloat) {
        guard abs(delta) >= 0.01 else { return }
        pendingFontSizeDelta += delta
        let next = min(28, max(10, (editorFontSize + pendingFontSizeDelta).rounded()))
        guard next != editorFontSize else { return }
        pendingFontSizeDelta = 0
        onFontSizeChange?(next)
    }

    /// Only the window that owns this editor applies the command.
    private func postMarkdownFormattingRequest(_ command: String) {
        var userInfo: [String: Any] = [:]
        if let window { userInfo[EditorCommandUserInfo.windowNumber] = window.windowNumber }
        NotificationCenter.default.post(name: .markdownFormattingRequested, object: command, userInfo: userInfo)
    }

    override func keyDown(with event: NSEvent) {
        if VirtualEditorKeyRouting.matches(
            event,
            shortcut: ShortcutPreferences.shortcut(for: .closeTab)
        ) {
            requestCloseSelectedTab()
            return
        }
        guard ensureCurrentViewportForInput() else { return }
        let modifiers = event.modifierFlags.intersection(.deviceIndependentFlagsMask)
        if language == "markdown",
           modifiers == .command,
           let command = EditorCommandSemantics.markdownCommand(for: event.charactersIgnoringModifiers) {
            postMarkdownFormattingRequest(command)
            return
        }
        if language == "markdown",
           modifiers == [.command, .shift],
           let command = EditorCommandSemantics.markdownShiftCommand(for: event.charactersIgnoringModifiers) {
            postMarkdownFormattingRequest(command)
            return
        }
        // Arrow keys always carry the function and numeric-pad flags, and
        // Caps Lock is a state, so none of them count as modifiers here.
        let typedModifiers = modifiers.subtracting([.function, .numericPad, .capsLock])
        if typedModifiers.isEmpty, isCompletionListVisible {
            switch event.keyCode {
            case 125:
                moveCompletionListSelection(by: 1)
                return
            case 126:
                moveCompletionListSelection(by: -1)
                return
            case 53:
                clearInlineSuggestion()
                return
            case 36, 76:
                // Return accepts only a word the user picked with the arrow
                // keys, so ending a line after a complete word stays a newline.
                // A Text Replacement the user defined is accepted directly (#959).
                // The Xcode-style setting makes Return accept any listed one.
                if completionListNavigated || inlineSuggestionReplacesPrefix
                    || UserDefaults.standard.bool(forKey: CompletionHeuristics.returnAcceptsCompletionDefaultsKey),
                   acceptInlineSuggestion() { return }
            default:
                break
            }
        }
        if typedModifiers.isEmpty,
           (event.keyCode == 48 || event.keyCode == 124),
           acceptInlineSuggestion() {
            return
        }
        if vimModeIsEnabled,
           !modifiers.contains(.command),
           !modifiers.contains(.option),
           !modifiers.contains(.control) {
            if !isVimInsertMode {
                if handleVimCommand(event.charactersIgnoringModifiers ?? "", keyCode: event.keyCode) { return }
            } else if event.keyCode == 53 || event.characters == "\u{1B}" {
                isVimInsertMode = false
                postVimModeState()
                clearInlineSuggestion()
                return
            }
        }
        if VirtualEditorKeyRouting.shouldInterpretArrow(modifiers: modifiers) {
            interpretKeyEvents([event])
            return
        }
        let extending = event.modifierFlags.contains(.shift)
        let byWord = event.modifierFlags.contains(.option)
        switch event.keyCode {
        case 123: moveCaret(byWord ? wordBoundary(from: absoluteCaret, direction: -1) - absoluteCaret : -1, extending: extending)
        case 124: moveCaret(byWord ? wordBoundary(from: absoluteCaret, direction: 1) - absoluteCaret : 1, extending: extending)
        case 125: moveCaretVertically(1, extending: extending)
        case 126: moveCaretVertically(-1, extending: extending)
        // Home and End move to the start and end of the line, as in other code
        // editors. AppKit's default binding only scrolls the document, which
        // this view does not implement, so the keys did nothing (#1123).
        case 115: moveToLineBoundary(end: false, extending: extending)
        case 119: moveToLineBoundary(end: true, extending: extending)
        default: interpretKeyEvents([event])
        }
    }

    override func becomeFirstResponder() -> Bool {
        let accepted = super.becomeFirstResponder()
        if accepted, let window { Self.activeCanvasByWindow.setObject(self, forKey: window) }
        if accepted, vimModeIsEnabled {
            isVimInsertMode = false
            postVimModeState()
        }
        return accepted
    }

    @discardableResult
    func handleVimCommand(_ key: String, keyCode: UInt16? = nil) -> Bool {
        guard !isVimInsertMode else { return false }
        switch keyCode {
        case 123: moveCaret(-1, extending: false); return true
        case 124: moveCaret(1, extending: false); return true
        case 125: moveCaretVertically(1, extending: false); return true
        case 126: moveCaretVertically(-1, extending: false); return true
        case 115: moveToLineBoundary(end: false); return true
        case 119: moveToLineBoundary(end: true); return true
        default: break
        }
        switch key {
        case "h": moveCaret(-1, extending: false)
        case "j": moveCaretVertically(1, extending: false)
        case "k": moveCaretVertically(-1, extending: false)
        case "l": moveCaret(1, extending: false)
        case "w": moveCaret(to: wordBoundary(from: absoluteCaret, direction: 1), extending: false)
        case "b": moveCaret(to: wordBoundary(from: absoluteCaret, direction: -1), extending: false)
        case "0": moveToLineBoundary(end: false)
        case "$": moveToLineBoundary(end: true)
        case "x": deleteForward()
        case "p": pasteSelection()
        case "i": isVimInsertMode = true; postVimModeState()
        case "a": moveCaret(1, extending: false); isVimInsertMode = true; postVimModeState()
        case "\u{1B}": break
        default: break
        }
        return true
    }

    private func moveToLineBoundary(end: Bool, extending: Bool = false) {
        if let viewport, viewport.startColumnUTF16 > 0,
           let document, let position = try? document.position(atUTF16Offset: absoluteCaret) {
            if !end {
                moveCaret(to: absoluteCaret - position.column, extending: extending)
                return
            }
            if position.line == document.lineCount - 1 {
                moveCaret(to: document.utf16Length, extending: extending)
                return
            }
            if let nextLine = try? document.viewport(aroundLine: position.line + 1, maximumByteCount: 8, maximumLineCount: 1) {
                var target = max(0, nextLine.startUTF16Offset - 1)
                if let tail = try? document.viewport(containingUTF16Offset: target, maximumByteCount: 16, maximumLineCount: 1) {
                    let local = target - tail.startUTF16Offset
                    if local > 0, (tail.text as NSString).character(at: local - 1) == 13 { target -= 1 }
                }
                moveCaret(to: target, extending: extending)
                return
            }
        }
        let local = max(0, min(viewportText.utf16.count, absoluteCaret - viewportLineOriginStartUTF16))
        let source = viewportText as NSString
        let lineRange = source.lineRange(for: NSRange(location: local, length: 0))
        var target = end ? NSMaxRange(lineRange) : lineRange.location
        while end, target > lineRange.location,
              source.character(at: target - 1) == 10 || source.character(at: target - 1) == 13 {
            target -= 1
        }
        moveCaret(to: viewportLineOriginStartUTF16 + target, extending: extending)
    }

    private func requestCloseSelectedTab() {
        var userInfo: [AnyHashable: Any] = [:]
        if let windowNumber = window?.windowNumber {
            userInfo[EditorCommandUserInfo.windowNumber] = windowNumber
        }
        NotificationCenter.default.post(
            name: .closeSelectedTabRequested,
            object: nil,
            userInfo: userInfo.isEmpty ? nil : userInfo
        )
    }

    private func wordBoundary(from position: Int, direction: Int) -> Int {
        let local = max(0, min(viewportText.utf16.count, position - viewportLineOriginStartUTF16))
        let wordUnits = viewportText.unicodeScalars.flatMap { scalar in
            let isWord = CharacterSet.alphanumerics.contains(scalar)
                || CharacterSet.nonBaseCharacters.contains(scalar) || scalar == "_"
            return Array(repeating: isWord, count: scalar.utf16.count)
        }
        guard !wordUnits.isEmpty else { return position }
        var cursor = local
        if direction < 0 {
            while cursor > 0 && !wordUnits[cursor - 1] { cursor -= 1 }
            while cursor > 0 && wordUnits[cursor - 1] { cursor -= 1 }
        } else {
            while cursor < wordUnits.count && !wordUnits[cursor] { cursor += 1 }
            while cursor < wordUnits.count && wordUnits[cursor] { cursor += 1 }
        }
        return viewportLineOriginStartUTF16 + cursor
    }

    func insertText(_ string: Any, replacementRange: NSRange) {
        guard !isReadOnly else { return }
        guard ensureCurrentViewportForInput() else { return }
        clearInlineSuggestion()
        let value = (string as? String) ?? (string as? NSAttributedString)?.string ?? ""
        guard !value.isEmpty else { return }
        if let original = markedReplacementRange {
            // The committed string replaces the composition, or the document
            // range the input method names (in coordinates including it).
            var target = original
            if replacementRange.location != NSNotFound {
                guard let backing = backingRange(forComposedRange: replacementRange, original: original),
                      let valid = validTextInputRange(backing, length: document?.utf16Length ?? 0) else { return }
                target = valid
            }
            discardMarkedText()
            selection = target
            replaceSelection(with: value)
            return
        } else if replacementRange.location != NSNotFound {
            guard let range = validTextInputRange(replacementRange, length: document?.utf16Length ?? 0) else { return }
            selection = range
            absoluteCaret = range.location
        }
        if let pair = autoClosingPair(for: value) {
            replaceSelection(with: pair)
            absoluteCaret = max(0, absoluteCaret - 1)
            selection = NSRange(location: absoluteCaret, length: 0)
            publishCaret()
            needsDisplay = true
        } else if shouldSkipClosingDelimiter(value) {
            moveCaret(1, extending: false)
        } else {
            replaceSelection(with: value)
        }
    }

    override func doCommand(by selector: Selector) {
        switch selector {
        case #selector(deleteBackward(_:)): deleteBackward()
        case #selector(deleteWordBackward(_:)): deleteWordBackward()
        case #selector(deleteForward(_:)): deleteForward()
        case #selector(insertNewline(_:)): insertNewline()
        case #selector(insertTab(_:)):
            if !acceptInlineSuggestion(), !expandEmmetAtCaret(), !moveToAdjacentMarkdownTableCell(backwards: false) {
                insertConfiguredIndentation()
            }
        case #selector(insertBacktab(_:)):
            if !moveToAdjacentMarkdownTableCell(backwards: true) { super.doCommand(by: selector) }
        case #selector(moveLeft(_:)): moveCaret(-1, extending: false)
        case #selector(moveRight(_:)): moveCaret(1, extending: false)
        case #selector(moveUp(_:)): moveCaretVertically(-1, extending: false)
        case #selector(moveDown(_:)): moveCaretVertically(1, extending: false)
        case #selector(moveToBeginningOfLine(_:)): moveToLineBoundary(end: false)
        case #selector(moveToEndOfLine(_:)): moveToLineBoundary(end: true)
        case #selector(moveToBeginningOfLineAndModifySelection(_:)):
            moveToLineBoundary(end: false, extending: true)
        case #selector(moveToEndOfLineAndModifySelection(_:)):
            moveToLineBoundary(end: true, extending: true)
        // Selectors that DefaultKeyBinding.dict files often bind to Home/End.
        case #selector(moveToLeftEndOfLine(_:)), #selector(moveToBeginningOfParagraph(_:)):
            moveToLineBoundary(end: false)
        case #selector(moveToRightEndOfLine(_:)), #selector(moveToEndOfParagraph(_:)):
            moveToLineBoundary(end: true)
        case #selector(moveToLeftEndOfLineAndModifySelection(_:)),
             #selector(moveToBeginningOfParagraphAndModifySelection(_:)):
            moveToLineBoundary(end: false, extending: true)
        case #selector(moveToRightEndOfLineAndModifySelection(_:)),
             #selector(moveToEndOfParagraphAndModifySelection(_:)):
            moveToLineBoundary(end: true, extending: true)
        case #selector(moveToBeginningOfDocument(_:)): moveCaret(to: 0, extending: false)
        case #selector(moveToEndOfDocument(_:)):
            moveCaret(to: document?.utf16Length ?? viewportText.utf16.count, extending: false)
        case #selector(moveToBeginningOfDocumentAndModifySelection(_:)):
            moveCaret(to: 0, extending: true)
        case #selector(moveToEndOfDocumentAndModifySelection(_:)):
            moveCaret(to: document?.utf16Length ?? viewportText.utf16.count, extending: true)
        case #selector(copy(_:)): copySelection()
        case #selector(cut(_:)): cutSelection()
        case #selector(paste(_:)): pasteSelection()
        case #selector(selectAll(_:)): selectAllContent()
        case #selector(cancelOperation(_:)): discardMarkedText()
        default: super.doCommand(by: selector)
        }
    }

    @objc func cut(_ sender: Any?) { cutSelection() }
    @objc func copy(_ sender: Any?) { copySelection() }
    @objc func paste(_ sender: Any?) { pasteSelection() }
    override func selectAll(_ sender: Any?) { selectAllContent() }

    // MARK: Spelling

    /// Edit > Spelling and Grammar > Show Spelling and Grammar.
    @objc func showGuessPanel(_ sender: Any?) {
        NSSpellChecker.shared.spellingPanel.orderFront(sender)
        checkSpelling(sender)
    }

    /// Selects the next misspelled word after the selection, wrapping to the
    /// start, and shows it in the Spelling panel when that is open. The scan
    /// pauses between chunks and stops when the text or selection changes.
    @objc func checkSpelling(_ sender: Any?) {
        spellCheckTask?.cancel()
        guard let baseDocument, let documentID else { return }
        let resource = resourceID
        let revision = configuredContentRevision
        let startSelection = selection
        let start = NSMaxRange(documentRange(forCanvasRange: selection))
        spellCheckTask = Task { [weak self] in
            let range = await Self.nextMisspelledRange(
                in: baseDocument, from: start, tag: SpellDocumentTags.tag(for: documentID)
            ) { [weak self] in
                guard let self else { return false }
                return self.documentID == documentID && self.resourceID == resource
                    && self.configuredContentRevision == revision && self.selection == startSelection
            }
            guard !Task.isCancelled, let self, self.documentID == documentID, self.resourceID == resource,
                  self.configuredContentRevision == revision, self.selection == startSelection else { return }
            self.showMisspelling(range, in: baseDocument)
        }
    }

    private func showMisspelling(_ range: NSRange?, in document: any EditorDocument) {
        let checker = NSSpellChecker.shared
        guard let range, let word = try? document.text(inUTF16Range: range) else {
            checker.updateSpellingPanel(withMisspelledWord: "")
            return
        }
        clearInlineSuggestion()
        selection = canvasRangeRevealing(range)
        absoluteCaret = NSMaxRange(selection)
        selectionAnchor = selection.location
        ensureCaretVisible()
        publishCaret()
        needsDisplay = true
        checker.updateSpellingPanel(withMisspelledWord: word)
    }

    /// The Spelling panel's Change button.
    @objc func changeSpelling(_ sender: Any?) {
        guard !isReadOnly, selection.length > 0,
              let replacement = (sender as? NSControl)?.selectedCell()?.stringValue,
              !replacement.isEmpty else { return }
        replaceSelection(with: EditorTextSanitizer.sanitize(replacement))
    }

    /// The Spelling panel's Ignore button.
    @objc func ignoreSpelling(_ sender: Any?) {
        guard let documentID,
              let word = (sender as? NSControl)?.selectedCell()?.stringValue, !word.isEmpty else { return }
        NSSpellChecker.shared.ignoreWord(word, inSpellDocumentWithTag: SpellDocumentTags.tag(for: documentID))
    }

    /// The next misspelled word that ends after `start`, wrapping around.
    /// Reads the document in bounded chunks so a large file is never turned
    /// into one string, and lets the app handle events between chunks.
    static func nextMisspelledRange(
        in document: any EditorDocument, from start: Int, chunkLength: Int = 32_768, tag: Int = 0,
        shouldContinue: () -> Bool = { true }
    ) async -> NSRange? {
        let length = document.utf16Length
        guard length > 0 else { return nil }
        let start = min(max(0, start), length)
        // Both passes cover the whole word at `start`, so a correct word with
        // the caret inside it is never checked in two halves.
        let word = wordBounds(around: start, in: document)
        for (lower, upper, minimumEnd) in [(word.lowerBound, length, start), (0, word.upperBound, 0)] {
            var offset = lower
            while offset < upper {
                let count = min(chunkLength, upper - offset)
                guard let text = try? document.text(inUTF16Range: NSRange(location: offset, length: count)) else { return nil }
                let source = text as NSString
                var usable = source.length
                if offset + count < upper {
                    // Keep a word that crosses the chunk end for the next chunk.
                    let lastBreak = source.rangeOfCharacter(from: .whitespacesAndNewlines, options: .backwards)
                    if lastBreak.location != NSNotFound { usable = NSMaxRange(lastBreak) }
                }
                let chunk = source.substring(to: usable)
                var searchStart = 0
                while searchStart < usable {
                    let found = NSSpellChecker.shared.checkSpelling(
                        of: chunk, startingAt: searchStart, language: nil,
                        wrap: false, inSpellDocumentWithTag: tag, wordCount: nil
                    )
                    guard found.location != NSNotFound, found.length > 0 else { break }
                    if offset + NSMaxRange(found) > minimumEnd {
                        return NSRange(location: offset + found.location, length: found.length)
                    }
                    searchStart = NSMaxRange(found)
                }
                offset += max(1, usable)
                try? await Task.sleep(for: .milliseconds(1))
                guard !Task.isCancelled, shouldContinue() else { return nil }
            }
        }
        return nil
    }

    /// The whitespace-delimited text around an offset, within a bounded reach.
    private static func wordBounds(around offset: Int, in document: any EditorDocument) -> Range<Int> {
        let reach = 1_024
        let before = max(0, offset - reach)
        let after = min(document.utf16Length, offset + reach)
        var lower = offset
        var upper = offset
        if let text = try? document.text(inUTF16Range: NSRange(location: before, length: offset - before)) {
            let gap = (text as NSString).rangeOfCharacter(from: .whitespacesAndNewlines, options: .backwards)
            if gap.location != NSNotFound { lower = before + NSMaxRange(gap) } else if before == 0 { lower = 0 }
        }
        if let text = try? document.text(inUTF16Range: NSRange(location: offset, length: after - offset)) {
            let gap = (text as NSString).rangeOfCharacter(from: .whitespacesAndNewlines)
            if gap.location != NSNotFound { upper = offset + gap.location } else if after == document.utf16Length { upper = after }
        }
        return lower..<upper
    }

    @objc func undo(_ sender: Any?) { documentUndoManager.undo() }
    @objc func redo(_ sender: Any?) { documentUndoManager.redo() }

    private var vimModeIsEnabled: Bool {
        UserDefaults.standard.bool(forKey: "EditorVimModeEnabled")
            && UserDefaults.standard.bool(forKey: "EditorVimInterceptionEnabled")
    }

    @objc private func updateVimMode(_ notification: Notification) {
        guard notification.object == nil || notification.object as AnyObject? === self else { return }
        isVimInsertMode = notification.userInfo?["insertMode"] as? Bool ?? !vimModeIsEnabled
        clearInlineSuggestion()
    }

    private func postVimModeState() {
        NotificationCenter.default.post(
            name: .vimModeStateDidChange,
            object: self,
            userInfo: ["insertMode": isVimInsertMode]
        )
    }

    @objc private func showInlineSuggestion(_ notification: Notification) {
        guard matchesDocument(notification),
              let suggestion = notification.userInfo?[EditorCommandUserInfo.replacementText] as? String,
              let documentLocation = notification.userInfo?[EditorCommandUserInfo.completionCaretOffset] as? Int,
              !suggestion.isEmpty,
              selection.length == 0,
              absoluteCaret == canvasOffset(forDocumentOffset: documentLocation) else { return }
        let location = absoluteCaret
        let prefix = notification.userInfo?[EditorCommandUserInfo.completionWordPrefix] as? String ?? ""
        let sanitizeRows: ([String]) -> [String] = { rows in
            rows.map(EditorTextSanitizer.sanitize).filter { !$0.isEmpty && !$0.contains(where: \.isNewline) }
        }
        // Text Replacement phrases may span lines; the list previews them on
        // one line and accepting one inserts every line (#994).
        let replacements = prefix.isEmpty ? [] : (
            notification.userInfo?[EditorCommandUserInfo.completionPrefixReplacements] as? [String] ?? []
        ).map(EditorTextSanitizer.sanitize).filter { !$0.isEmpty }
        let suffixes = prefix.isEmpty ? [] : sanitizeRows(
            notification.userInfo?[EditorCommandUserInfo.completionCandidates] as? [String] ?? []
        )
        let candidates = replacements + suffixes
        completionListPrefix = candidates.isEmpty ? "" : prefix
        completionListSuffixes = candidates
        completionListReplacesPrefix = replacements.map { _ in true } + suffixes.map { _ in false }
        completionListSelection = 0
        completionListNavigated = false
        inlineSuggestion = candidates.first ?? EditorTextSanitizer.sanitize(suggestion)
        inlineSuggestionReplacesPrefix = !replacements.isEmpty
        inlineSuggestionSelectsCallArgument = replacements.isEmpty
            && notification.userInfo?[EditorCommandUserInfo.completionSelectsCallArgument] as? Bool == true
        inlineSuggestionLocation = location
        if !candidates.isEmpty { announceCompletionListSelection() }
        updateCompletionListOverlay()
        needsDisplay = true
    }

    private func clearInlineSuggestion() {
        guard inlineSuggestion != nil || inlineSuggestionLocation != nil || !completionListSuffixes.isEmpty else { return }
        inlineSuggestion = nil
        inlineSuggestionLocation = nil
        inlineSuggestionReplacesPrefix = false
        inlineSuggestionSelectsCallArgument = false
        completionListSuffixes = []
        completionListReplacesPrefix = []
        completionListPrefix = ""
        completionListSelection = 0
        completionListNavigated = false
        removeCompletionListOverlay()
        needsDisplay = true
    }

    @discardableResult
    private func acceptInlineSuggestion() -> Bool {
        guard let suggestion = inlineSuggestion,
              inlineSuggestionLocation == absoluteCaret,
              selection.length == 0 else {
            clearInlineSuggestion()
            return false
        }
        let replacedShortcut = inlineSuggestionReplacesPrefix ? completionListPrefix : ""
        let typedPrefix = completionListPrefix
        let selectsCallArgument = inlineSuggestionSelectsCallArgument
        clearInlineSuggestion()
        if !replacedShortcut.isEmpty {
            // Replace the typed Text Replacement shortcut, but only if it is
            // still the text right before the caret.
            let caretSelection = selection
            let range = NSRange(location: absoluteCaret - replacedShortcut.utf16.count, length: replacedShortcut.utf16.count)
            guard range.location >= 0,
                  let document,
                  NSMaxRange(range) <= document.utf16Length,
                  (try? document.text(inUTF16Range: range)) == replacedShortcut else { return false }
            selection = range
            selectionAnchor = nil
            guard replaceSelection(with: suggestion) else {
                selection = caretSelection
                return false
            }
            return true
        }
        let insertionStart = absoluteCaret
        guard replaceSelection(with: suggestion) else { return false }
        if selectsCallArgument {
            selectCallArgument(inCompletion: typedPrefix + suggestion,
                               completionStart: insertionStart - typedPrefix.utf16.count)
        }
        return true
    }

    /// After a function completion such as `print(string)`, selects the first
    /// argument so typing replaces it; a call without arguments leaves the
    /// caret after its closing parenthesis.
    private func selectCallArgument(inCompletion completion: String, completionStart: Int) {
        guard let placeholder = CompletionHeuristics.callArgumentPlaceholderRange(in: completion),
              completionStart >= 0 else { return }
        let location = completionStart + placeholder.location
        guard NSMaxRange(NSRange(location: location, length: placeholder.length)) <= (document?.utf16Length ?? 0) else { return }
        selection = NSRange(location: location, length: placeholder.length)
        absoluteCaret = NSMaxRange(selection)
        selectionAnchor = placeholder.length > 0 ? location : nil
        publishCaret()
        needsDisplay = true
    }

    private func insertConfiguredIndentation() {
        let insertion = EditorCommandSemantics.indentation(style: indentStyle, width: indentWidth)
        replaceSelection(with: insertion)
    }

    func setMarkedText(_ string: Any, selectedRange: NSRange, replacementRange: NSRange) {
        guard !isReadOnly, ensureCurrentViewportForInput(), let document else { return }
        guard let value = (string as? String) ?? (string as? NSAttributedString)?.string else { return }
        if markedReplacementRange == nil {
            let proposed = replacementRange.location == NSNotFound ? selection : replacementRange
            guard let original = validTextInputRange(proposed, length: document.utf16Length) else { return }
            markedReplacementRange = original
            markedText = value
        } else if let original = markedReplacementRange {
            // NSTextInputClient sends the complete marked string; a replacement
            // range is in document coordinates, which include the marked text.
            if replacementRange.location != NSNotFound {
                guard let backing = backingRange(forComposedRange: replacementRange, original: original),
                      let valid = validTextInputRange(backing, length: document.utf16Length) else { return }
                markedReplacementRange = valid
            }
            markedText = value
        }
        guard let original = markedReplacementRange, let markedText else { return }
        markedTextRange = NSRange(location: original.location, length: markedText.utf16.count)
        let location = selectedRange.location == NSNotFound ? markedTextRange.length
            : max(0, min(selectedRange.location, markedTextRange.length))
        markedTextSelectedRange = NSRange(location: original.location + location,
            length: max(0, min(selectedRange.length, markedTextRange.length - location)))
        inputContext?.invalidateCharacterCoordinates()
        needsDisplay = true
    }

    private func validTextInputRange(_ range: NSRange, length: Int) -> NSRange? {
        guard range.location >= 0, range.location != NSNotFound, range.location <= length,
              range.length >= 0, range.length <= length - range.location else { return nil }
        return range
    }

    /// Maps a range of the displayed text, where the marked string stands in
    /// for `original`, back to the document. A range touching the marked text
    /// covers all of `original`.
    private func backingRange(forComposedRange range: NSRange, original: NSRange) -> NSRange? {
        guard range.location >= 0, range.length >= 0, range.length <= Int.max - range.location else { return nil }
        let composedEnd = NSMaxRange(markedTextRange)
        let delta = original.length - markedTextRange.length
        let end = NSMaxRange(range)
        if end <= original.location { return range }
        if range.location >= composedEnd { return NSRange(location: range.location + delta, length: range.length) }
        let start = min(range.location, original.location)
        let backingEnd = end > composedEnd ? end + delta : NSMaxRange(original)
        return NSRange(location: start, length: max(NSMaxRange(original), backingEnd) - start)
    }

    func unmarkText() {
        guard let original = markedReplacementRange, let value = markedText else { return }
        discardMarkedText()
        guard !isReadOnly else { return }
        selection = original
        replaceSelection(with: value)
    }

    private func discardMarkedText() {
        guard markedReplacementRange != nil else { return }
        markedText = nil
        markedReplacementRange = nil
        markedTextRange = NSRange(location: NSNotFound, length: 0)
        needsDisplay = true
    }
    func hasMarkedText() -> Bool { markedText != nil }
    func selectedRange() -> NSRange { hasMarkedText() ? markedTextSelectedRange : selection }
    func markedRange() -> NSRange { markedTextRange }
    func validAttributesForMarkedText() -> [NSAttributedString.Key] {
        [.underlineStyle, .underlineColor, .foregroundColor, .backgroundColor]
    }
    func attributedSubstring(forProposedRange range: NSRange, actualRange: NSRangePointer?) -> NSAttributedString? {
        actualRange?.pointee = NSRange(location: NSNotFound, length: 0)
        guard let viewport, range.location != NSNotFound, range.location >= 0, range.length >= 0,
              installedDocumentID == documentID, installedResourceID == resourceID else { return nil }
        var text = viewport.text as NSString
        let origin = viewport.startUTF16Offset
        if let original = markedReplacementRange, let markedText {
            guard original.location >= origin,
                  let local = validTextInputRange(NSRange(location: original.location - origin,
                    length: original.length), length: text.length) else { return nil }
            text = text.replacingCharacters(in: local, with: markedText) as NSString
        }
        let start = max(origin, range.location)
        let end = min(origin + text.length, range.location + min(range.length, Int.max - range.location))
        guard start <= end else { return nil }
        actualRange?.pointee = NSRange(location: start, length: end - start)
        return NSAttributedString(
            string: text.substring(with: NSRange(location: start - origin, length: end - start)),
            attributes: [.font: editorFont, .foregroundColor: NSColor(currentEditorTheme(colorScheme: scheme).text)]
        )
    }
    func firstRect(forCharacterRange range: NSRange, actualRange: NSRangePointer?) -> NSRect {
        actualRange?.pointee = NSRange(location: NSNotFound, length: 0)
        guard let window, installedDocumentID == documentID, installedResourceID == resourceID else { return .zero }
        let requested = range.location == NSNotFound ? selectedRange().location : range.location
        guard requested >= 0 else { return .zero }
        let origin = viewportLineOriginStartUTF16
        var backingOffset = requested
        var markedOffset: Int?
        if let original = markedReplacementRange, requested >= original.location {
            if requested <= NSMaxRange(markedTextRange) {
                markedOffset = requested - original.location
                backingOffset = original.location
            } else {
                backingOffset = requested - markedTextRange.length + original.length
            }
        }
        guard backingOffset >= origin, backingOffset - origin <= viewportText.utf16.count else { return .zero }
        var point = caretPoint(localLocation: backingOffset - origin)
        if let markedOffset, let markedText {
            let line = CTLineCreateWithAttributedString(NSAttributedString(string: markedText, attributes: [.font: editorFont]))
            point.x += CTLineGetOffsetForStringIndex(line, markedOffset, nil)
        }
        actualRange?.pointee = NSRange(location: requested, length: 0)
        let localRect = NSRect(origin: point, size: NSSize(width: 1, height: lineHeight))
        return window.convertToScreen(convert(localRect, to: nil))
    }
    func characterIndex(for point: NSPoint) -> Int {
        guard let window, installedDocumentID == documentID, installedResourceID == resourceID else { return NSNotFound }
        let local = convert(window.convertPoint(fromScreen: point), from: nil)
        guard visibleRect.contains(local),
              let row = visualRow(closestToBaseline: local.y + lineHeight / 2 - 2, in: visualRows()),
              abs(local.y - (row.baseline - lineHeight / 2 + 2)) <= lineHeight / 2 else { return NSNotFound }
        let horizontalOffset = local.x - gutterWidth - Geometry.gutterTextInset
        if let original = markedReplacementRange, let markedText {
            let anchor = caretPoint(localLocation: original.location - viewportLineOriginStartUTF16)
            if local.y >= anchor.y, local.y < anchor.y + lineHeight, local.x >= anchor.x {
                let line = CTLineCreateWithAttributedString(NSAttributedString(string: markedText, attributes: [.font: editorFont]))
                let width = CTLineGetTypographicBounds(line, nil, nil, nil)
                if local.x - anchor.x < width {
                    let index = CTLineGetStringIndexForPosition(line, CGPoint(x: local.x - anchor.x, y: 0))
                    return index == kCFNotFound ? NSNotFound : original.location + index
                }
            }
        }
        guard horizontalOffset >= 0, horizontalOffset < CTLineGetTypographicBounds(row.fragment.line, nil, nil, nil) else {
            return NSNotFound
        }
        let index = CTLineGetStringIndexForPosition(row.fragment.line, CGPoint(x: horizontalOffset, y: 0))
        guard index != kCFNotFound else { return NSNotFound }
        let offset = viewportLineOriginStartUTF16
            + row.viewportOffset(forCoreTextStringIndex: index, trailingFallback: false)
        guard let original = markedReplacementRange, offset >= NSMaxRange(original) else { return offset }
        return offset - original.length + markedTextRange.length
    }

    private func ensureCurrentViewportForInput() -> Bool {
        // The displayed previous frame is not editable storage for the newly
        // selected resource. Input must use that resource's own coordinates.
        if deferredViewportTask != nil || installedDocumentID != documentID || installedResourceID != resourceID {
            deferredViewportTask?.cancel()
            deferredViewportTask = nil
            activationGeneration &+= 1
            guard let document,
                  let next = try? document.viewport(containingUTF16Offset: absoluteCaret,
                                                    maximumByteCount: editRefreshMaximumByteCount,
                                                    maximumLineCount: 512) else { return false }
            installViewport(next, deferExpensiveWork: true)
        }
        return viewport != nil
    }

    @discardableResult
    private func replaceSelection(with value: String) -> Bool {
        guard let document, let documentID else { return false }
        guard ensureCurrentViewportForInput() else { return false }
        clearInlineSuggestion()
        let selectionEnd = NSMaxRange(selection)
        let viewportContainsSelection = viewport != nil &&
            selection.location >= viewportStartUTF16 &&
            selectionEnd <= viewportStartUTF16 + viewportText.utf16.count
        guard viewportContainsSelection else {
            let location = min(max(0, selection.location), document.utf16Length)
            let length = min(max(0, selection.length), document.utf16Length - location)
            guard let original = try? document.text(inUTF16Range: NSRange(location: location, length: length)) else {
                return false
            }
            guard onTextMutation?(EditorTextMutation(documentID: documentID, range: NSRange(location: location, length: length), replacement: value)) == true else { return false }
            registerUndo(replacement: original, range: NSRange(location: location, length: value.utf16.count), inverseReplacement: value)
            absoluteCaret = location + value.utf16.count
            selection = NSRange(location: absoluteCaret, length: 0)
            selectionAnchor = nil
            reloadViewport(anchorLine: lineForAbsoluteOffset(absoluteCaret), maximumByteCount: editRefreshMaximumByteCount)
            publishCaret()
            publishTextChange()
            return true
        }
        guard let viewport else { return false }
        let local = max(0, min(selection.location - viewportStartUTF16, viewportText.utf16.count))
        let length = min(selection.length, max(0, viewportText.utf16.count - local))
        let range = NSRange(location: local, length: length)
        let original = (viewportText as NSString).substring(with: range)
        let absoluteRange = NSRange(location: selection.location, length: length)
        let anchor = editAnchor(at: absoluteRange.location)
        guard onTextMutation?(EditorTextMutation(documentID: documentID, range: range, replacement: value, viewport: viewport)) == true else {
            reloadViewport(anchorLine: viewportLineOrigin)
            return false
        }
        registerUndo(
            replacement: original,
            range: NSRange(location: absoluteRange.location, length: value.utf16.count),
            inverseReplacement: value
        )
        absoluteCaret = absoluteRange.location + value.utf16.count
        selection = NSRange(location: absoluteCaret, length: 0)
        selectionAnchor = nil
        // The next native key event can arrive before SwiftUI configures again.
        // Refresh byte/UTF-16 coordinates before publishing or accepting input.
        reloadViewport(anchorLine: lineForAbsoluteOffset(absoluteRange.location), maximumByteCount: editRefreshMaximumByteCount)
        settleScrollPositionAfterEdit(anchor)
        publishCaret()
        publishTextChange()
        return true
    }

    private func autoClosingPair(for value: String) -> String? {
        guard autoCloseBracketsEnabled, selection.length == 0, value.utf16.count == 1 else { return nil }
        switch value {
        case "(": return "()"
        case "[": return "[]"
        case "{": return "{}"
        case "\"": return "\"\""
        case "'": return "''"
        default: return nil
        }
    }

    private func shouldSkipClosingDelimiter(_ value: String) -> Bool {
        guard autoCloseBracketsEnabled,
              value.utf16.count == 1,
              [")", "]", "}", "\"", "'"].contains(value),
              absoluteCaret >= viewportStartUTF16,
              absoluteCaret < viewportStartUTF16 + viewportText.utf16.count else { return false }
        return (viewportText as NSString).substring(with: NSRange(location: absoluteCaret - viewportStartUTF16, length: 1)) == value
    }

    private func expandEmmetAtCaret() -> Bool {
        guard !isReadOnly,
              selection.length == 0,
              let viewport,
              absoluteCaret >= viewport.startUTF16Offset,
              absoluteCaret <= viewport.startUTF16Offset + viewportText.utf16.count,
              let expansion = EmmetExpander.expansionIfPossible(
                in: viewportText,
                cursorUTF16Location: absoluteCaret - viewport.startUTF16Offset,
                language: language,
                indentStyle: indentStyle,
                indentWidth: indentWidth
              ) else { return false }

        let previousCaret = absoluteCaret
        let previousSelection = selection
        let absoluteRange = NSRange(
            location: viewport.startUTF16Offset + expansion.range.location,
            length: expansion.range.length
        )
        absoluteCaret = absoluteRange.location
        selection = absoluteRange
        guard replaceSelection(with: expansion.expansion) else {
            absoluteCaret = previousCaret
            selection = previousSelection
            return false
        }

        absoluteCaret = absoluteRange.location + expansion.caretOffset
        selection = NSRange(location: absoluteCaret, length: 0)
        publishCaret()
        needsDisplay = true
        return true
    }

    @objc func inspectWhitespaceScalars(_ notification: Notification) {
        if let targetWindowNumber = notification.userInfo?[EditorCommandUserInfo.windowNumber] as? Int,
           let ownWindowNumber = window?.windowNumber,
           targetWindowNumber != ownWindowNumber { return }
        let localCaret = max(0, min(viewportText.utf16.count, absoluteCaret - viewportLineOriginStartUTF16))
        let source = viewportText as NSString
        let lineRange = source.lineRange(for: NSRange(location: localCaret, length: 0))
        let line = source.substring(with: lineRange)
        var counts: [UInt32: Int] = [:]
        for scalar in line.unicodeScalars {
            let value = scalar.value
            let isWhitespace = scalar.properties.generalCategory == .spaceSeparator || value == 0x20 || value == 0x09
            if isWhitespace || value == 0x0A || value == 0x0D || (0x2400...0x243F).contains(value) || value == 0x2581 {
                counts[value, default: 0] += 1
            }
        }
        let body = counts.isEmpty
            ? "none detected"
            : counts.keys.sorted().map { "\(whitespaceScalarName($0)) x\(counts[$0] ?? 0)" }.joined(separator: ", ")
        NotificationCenter.default.post(
            name: .whitespaceScalarInspectionResult,
            object: nil,
            userInfo: [
                EditorCommandUserInfo.windowNumber: window?.windowNumber ?? -1,
                EditorCommandUserInfo.inspectionMessage:
                    "Line \(documentLine(forCanvasLine: lineForAbsoluteOffset(absoluteCaret)) + 1) at UTF16@\(documentOffset(forCanvasOffset: absoluteCaret)), whitespace scalars:\n\(body)"
            ]
        )
    }

    private func whitespaceScalarName(_ value: UInt32) -> String {
        switch value {
        case 0x20: return "SPACE"
        case 0x09: return "TAB"
        case 0x0A: return "LF"
        case 0x0D: return "CR"
        case 0x2581: return "LOWER_ONE_EIGHTH_BLOCK"
        default: return "U+\(String(format: "%04X", value))"
        }
    }

    private func insertNewline() {
        guard autoIndentEnabled,
              let viewport,
              absoluteCaret >= viewport.startUTF16Offset,
              absoluteCaret <= viewport.startUTF16Offset + viewportText.utf16.count else {
            replaceSelection(with: "\n")
            return
        }
        let localCaret = absoluteCaret - viewport.startUTF16Offset
        let text = viewportText as NSString
        guard let context = autoIndentReturnContext(
            in: text,
            proposedRange: NSRange(location: localCaret, length: selection.length),
            selectedRange: NSRange(location: localCaret, length: selection.length)
        ) else {
            replaceSelection(with: "\n")
            return
        }
        let indentation = context.linePrefix.prefix { $0 == " " || $0 == "\t" }
        let normalizedIndent = String(indentation)
        let listPrefix = continuedMarkdownListPrefix(
            for: context.linePrefix,
            normalizedIndent: normalizedIndent
        )
        let insertion = "\n" + (listPrefix ?? normalizedIndent)
        // A new item in the middle of a numbered list renumbers the items below it.
        if listPrefix != nil, isMarkdownSyntaxLanguage(language), foldModel.isEmpty,
           let renumbered = MarkdownEditing.orderedListReturn(in: text, replacing: context.replacementRange, with: insertion) {
            let viewportStart = viewport.startUTF16Offset
            selection = NSRange(location: viewportStart + renumbered.range.location, length: renumbered.range.length)
            absoluteCaret = NSMaxRange(selection)
            guard replaceSelection(with: renumbered.text) else { return }
            absoluteCaret = viewportStart + renumbered.selection.location
            selection = NSRange(location: absoluteCaret, length: 0)
            selectionAnchor = nil
            ensureCaretVisible()
            publishCaret()
            needsDisplay = true
            return
        }
        replaceSelection(with: insertion)
    }

    private func registerUndo(replacement: String, range: NSRange, inverseReplacement: String) {
        // Undo outlives fold changes, so it keeps document coordinates.
        let undoRange = documentRange(forCanvasRange: range)
        documentUndoManager.registerUndo(withTarget: self) { target in
            target.applyUndoableReplacement(
                replacement,
                range: target.canvasRangeRevealing(undoRange),
                inverseReplacement: inverseReplacement
            )
        }
        documentUndoManager.setActionName("Edit")
    }

    private func applyUndoableReplacement(_ replacement: String, range: NSRange, inverseReplacement: String) {
        guard let document, let documentID else { return }
        let location = max(0, min(document.utf16Length, range.location))
        let length = max(0, min(range.length, document.utf16Length - location))
        let anchor = editAnchor(at: location)
        reloadViewport(anchorLine: lineForAbsoluteOffset(location))
        if let viewport,
           location >= viewport.startUTF16Offset,
           location + length <= viewport.startUTF16Offset + viewport.text.utf16.count {
            let localRange = NSRange(location: location - viewport.startUTF16Offset, length: length)
            guard onTextMutation?(EditorTextMutation(documentID: documentID, range: localRange, replacement: replacement, viewport: viewport)) == true else {
                reloadViewport(anchorLine: viewportLineOrigin)
                return
            }
        } else {
            // An edit larger than one viewport, such as undoing a long paste,
            // is applied to the whole document. Ignoring it left Undo doing
            // nothing after a paste of more than a few hundred lines.
            guard onTextMutation?(EditorTextMutation(documentID: documentID, range: NSRange(location: location, length: length), replacement: replacement)) == true else {
                reloadViewport(anchorLine: viewportLineOrigin)
                return
            }
        }
        registerUndo(
            replacement: inverseReplacement,
            range: NSRange(location: location, length: replacement.utf16.count),
            inverseReplacement: replacement
        )
        absoluteCaret = location + replacement.utf16.count
        selection = NSRange(location: absoluteCaret, length: 0)
        selectionAnchor = nil
        reloadViewport(anchorLine: lineForAbsoluteOffset(location), maximumByteCount: editRefreshMaximumByteCount)
        settleScrollPositionAfterEdit(anchor)
        publishCaret()
        publishTextChange()
    }

    private var viewportStartUTF16: Int { viewport?.startUTF16Offset ?? 0 }

    private func utf16DeletionRange(at location: Int, direction: Int) -> NSRange? {
        guard let document else { return nil }
        let length = document.utf16Length
        guard location >= 0, location <= length, direction != 0 else { return nil }
        let candidate: NSRange
        if direction < 0 {
            guard location > 0 else { return nil }
            candidate = NSRange(location: location - 1, length: 1)
        } else {
            guard location < length else { return nil }
            candidate = NSRange(location: location, length: 1)
        }
        if viewport == nil ||
            candidate.location < viewportStartUTF16 ||
            NSMaxRange(candidate) > viewportStartUTF16 + viewportText.utf16.count {
            reloadViewport(anchorLine: lineForAbsoluteOffset(candidate.location))
        }
        guard let viewport,
              candidate.location >= viewport.startUTF16Offset,
              NSMaxRange(candidate) <= viewport.startUTF16Offset + viewport.text.utf16.count else { return candidate }
        let localLocation = candidate.location - viewport.startUTF16Offset
        let unit = (viewport.text as NSString).character(at: localLocation)
        if direction < 0,
           unit >= 0xDC00, unit <= 0xDFFF,
           localLocation > 0 {
            let previous = (viewport.text as NSString).character(at: localLocation - 1)
            if previous >= 0xD800, previous <= 0xDBFF {
                return NSRange(location: location - 2, length: 2)
            }
        } else if direction > 0,
                  unit >= 0xD800, unit <= 0xDBFF,
                  localLocation + 1 < (viewport.text as NSString).length {
            let next = (viewport.text as NSString).character(at: localLocation + 1)
            if next >= 0xDC00, next <= 0xDFFF {
                return NSRange(location: location, length: 2)
            }
        }
        return candidate
    }

    private func deleteBackward() {
        guard selection.length > 0 || absoluteCaret > 0 else { return }
        if selection.length == 0, let range = utf16DeletionRange(at: absoluteCaret, direction: -1) {
            selection = range
        }
        replaceSelection(with: "")
    }

    private func deleteWordBackward() {
        guard !isReadOnly else { return }
        guard selection.length > 0 || absoluteCaret > 0 else { return }
        if selection.length == 0 {
            let boundary = wordBoundary(from: absoluteCaret, direction: -1)
            guard boundary < absoluteCaret else {
                deleteBackward()
                return
            }
            selection = NSRange(location: boundary, length: absoluteCaret - boundary)
        }
        replaceSelection(with: "")
    }

    private func copySelection() {
        guard selection.length > 0 else { return }
        let local = selection.location - viewportStartUTF16
        // With folds, the viewport lacks hidden lines; the document adapter includes them.
        guard foldModel.isEmpty, local >= 0, NSMaxRange(selection) <= viewportStartUTF16 + viewportText.utf16.count else {
            guard let document else { return }
            let location = min(max(0, selection.location), document.utf16Length)
            let length = min(max(0, selection.length), document.utf16Length - location)
            guard let selectedText = try? document.text(inUTF16Range: NSRange(location: location, length: length)) else { return }
            NSPasteboard.general.clearContents()
            NSPasteboard.general.setString(selectedText, forType: .string)
            return
        }
        NSPasteboard.general.clearContents()
        NSPasteboard.general.setString((viewportText as NSString).substring(with: NSRange(location: local, length: selection.length)), forType: .string)
    }

    private func cutSelection() {
        guard !isReadOnly else { return }
        copySelection()
        replaceSelection(with: "")
    }

    private func deleteForward() {
        guard selection.length > 0 || absoluteCaret < (document?.utf16Length ?? absoluteCaret) else { return }
        if selection.length == 0, let range = utf16DeletionRange(at: absoluteCaret, direction: 1) {
            selection = range
        }
        replaceSelection(with: "")
    }

    func pasteSelection(from pasteboard: NSPasteboard = .general) {
        if publishFileURLs(from: pasteboard) { return }
        // Copied files open as documents; copied text, including a path from
        // Terminal, is always inserted as text. Treating text that names an
        // existing path as a file to open swallowed the paste and could leave
        // the window on a document that failed to load (App Store review).
        let pastedText = plainString(from: pasteboard)
        if pastedText == nil, !isReadOnly, isMarkdownSyntaxLanguage(language),
           let imageData = markdownImageData(from: pasteboard) {
            // A copied screenshot in a Markdown document is saved as an asset.
            publishClipboardNotification(.pastedMarkdownImageData, value: imageData)
            return
        }
        guard let text = pastedText else { return }
        guard !isReadOnly else { return }
        var sanitized = EditorTextSanitizer.sanitize(text)
        if isMarkdownSyntaxLanguage(language), selection.length > 0,
           let selected = selectedEditorText(),
           let link = MarkdownEditing.smartLinkPaste(selectedText: selected, pastedText: sanitized) {
            sanitized = link
        }
        let pastedIntoEmptyDocument = (document?.utf16Length ?? 0) == 0
        guard replaceSelection(with: sanitized) else { return }
        if pastedIntoEmptyDocument {
            // Pasting into a new, empty tab shows the pasted text from its
            // start: the caret and the scroll position go to the top.
            moveCaretToDocumentStart()
        } else {
            revealCaretAfterInsertion()
        }
        publishClipboardNotification(.pastedText, value: sanitized)
    }

    private func moveCaretToDocumentStart() {
        absoluteCaret = 0
        selection = NSRange(location: 0, length: 0)
        selectionAnchor = nil
        revealCaretAfterInsertion()
        publishCaret()
    }

    private func publishClipboardNotification(_ name: Notification.Name, value: Any) {
        guard let window else { return }
        var context: [String: Any] = [EditorCommandUserInfo.windowNumber: window.windowNumber]
        context[EditorCommandUserInfo.documentID] = documentID?.uuidString
        NotificationCenter.default.post(name: name, object: value, userInfo: context)
    }

    /// A paste can add more lines than one bounded viewport holds. Grow the
    /// canvas to the new line count and scroll to the caret, so the visible
    /// region is the loaded viewport around the caret. Otherwise the view stays
    /// at the old scroll offset while the next configure loads the lines around
    /// the caret, and the visible rows draw empty until the user scrolls.
    private func revealCaretAfterInsertion() {
        recalculateVisualMetrics()
        setFrameSize(NSSize(width: contentWidth, height: logicalHeight))
        ensureCaretVisible()
        needsDisplay = true
    }

    @discardableResult
    private func publishFileURLs(from pasteboard: NSPasteboard) -> Bool {
        guard let values = pasteboard.readObjects(
            forClasses: [NSURL.self],
            options: [.urlReadingFileURLsOnly: true]
        ) as? [NSURL], !values.isEmpty else { return false }
        let urls = values.map { $0 as URL }
        publishClipboardNotification(.pastedFileURL, value: urls.count == 1 ? urls[0] : urls)
        return true
    }

    private func plainString(from pasteboard: NSPasteboard) -> String? {
        if let raw = pasteboard.string(forType: .string), !raw.isEmpty { return raw }
        if let strings = pasteboard.readObjects(forClasses: [NSString.self], options: nil) as? [NSString],
           let first = strings.first, first.length > 0 {
            return first as String
        }
        if let rtf = pasteboard.data(forType: .rtf),
           let attributed = try? NSAttributedString(
               data: rtf,
               options: [.documentType: NSAttributedString.DocumentType.rtf],
               documentAttributes: nil
           ), !attributed.string.isEmpty {
            return attributed.string
        }
        return nil
    }

    /// Image data on the pasteboard, such as a copied screenshot. Photos keep
    /// their JPEG data; only TIFF-only images are converted to PNG.
    private func markdownImageData(from pasteboard: NSPasteboard) -> Data? {
        if let png = pasteboard.data(forType: .png) { return png }
        if let jpeg = pasteboard.data(forType: NSPasteboard.PasteboardType("public.jpeg")) { return jpeg }
        guard let tiff = pasteboard.data(forType: .tiff),
              let bitmap = NSBitmapImageRep(data: tiff) else { return nil }
        return bitmap.representation(using: .png, properties: [:])
    }

    private func selectedEditorText() -> String? {
        guard selection.length > 0, selection.length <= 4_096 else { return nil }
        let local = selection.location - viewportStartUTF16
        if foldModel.isEmpty, local >= 0, NSMaxRange(selection) <= viewportStartUTF16 + viewportText.utf16.count {
            return (viewportText as NSString).substring(with: NSRange(location: local, length: selection.length))
        }
        guard let document else { return nil }
        let location = min(max(0, selection.location), document.utf16Length)
        let length = min(max(0, selection.length), document.utf16Length - location)
        return try? document.text(inUTF16Range: NSRange(location: location, length: length))
    }

    /// Tab and Shift-Tab move between Markdown table cells and select the cell.
    private func moveToAdjacentMarkdownTableCell(backwards: Bool) -> Bool {
        guard isMarkdownSyntaxLanguage(language), foldModel.isEmpty else { return false }
        let local = absoluteCaret - viewportStartUTF16
        guard local >= 0, local <= viewportText.utf16.count,
              let cell = MarkdownEditing.adjacentTableCell(in: viewportText, from: local, backwards: backwards) else {
            return false
        }
        clearInlineSuggestion()
        selection = NSRange(location: viewportStartUTF16 + cell.location, length: cell.length)
        selectionAnchor = selection.location
        absoluteCaret = NSMaxRange(selection)
        ensureCaretVisible()
        publishCaret()
        needsDisplay = true
        return true
    }

    private func selectAllContent() {
        let length = document?.utf16Length ?? viewportText.utf16.count
        selection = NSRange(location: 0, length: length)
        absoluteCaret = length
        selectionAnchor = 0
        needsDisplay = true
    }
    private func moveCaret(_ delta: Int, extending: Bool) {
        if !extending, selection.length > 0 {
            absoluteCaret = delta < 0 ? selection.location : NSMaxRange(selection)
            selection = NSRange(location: absoluteCaret, length: 0)
            selectionAnchor = nil
        } else {
            applyCaretLocation(nextCaretLocation(from: absoluteCaret, delta: delta), extending: extending)
        }
        finishCaretMovement()
    }

    private func moveCaret(to location: Int, extending: Bool) {
        applyCaretLocation(location, extending: extending)
        finishCaretMovement()
    }

    private func applyCaretLocation(_ location: Int, extending: Bool) {
        let next = max(0, min(document?.utf16Length ?? location, location))
        if extending {
            let anchor = selectionAnchor ?? absoluteCaret
            selectionAnchor = anchor
            absoluteCaret = next
            selection = NSRange(location: min(anchor, next), length: abs(anchor - next))
        } else {
            absoluteCaret = next
            selection = NSRange(location: absoluteCaret, length: 0)
            selectionAnchor = nil
        }
    }

    private func finishCaretMovement() {
        clearInlineSuggestion()
        ensureCaretVisible()
        publishCaret()
        needsDisplay = true
    }

    private func nextCaretLocation(from location: Int, delta: Int) -> Int {
        guard let document else {
            return location
        }
        guard delta == -1 || delta == 1 else {
            return max(0, min(document.utf16Length, location + delta))
        }
        if viewport == nil ||
            location < viewportStartUTF16 ||
            location > viewportStartUTF16 + viewportText.utf16.count {
            reloadViewport(anchorLine: lineForAbsoluteOffset(location))
        }
        guard let viewport,
              location >= viewport.startUTF16Offset,
              location <= viewport.startUTF16Offset + viewport.text.utf16.count else {
            return max(0, min(document.utf16Length, location + delta))
        }
        let local = location - viewport.startUTF16Offset
        let text = viewport.text as NSString
        if delta < 0, local >= 2 {
            let low = text.character(at: local - 1)
            let high = text.character(at: local - 2)
            if low >= 0xDC00, low <= 0xDFFF, high >= 0xD800, high <= 0xDBFF {
                return location - 2
            }
        } else if delta > 0, local + 1 < text.length {
            let high = text.character(at: local)
            let low = text.character(at: local + 1)
            if high >= 0xD800, high <= 0xDBFF, low >= 0xDC00, low <= 0xDFFF {
                return location + 2
            }
        }
        return max(0, min(document.utf16Length, location + delta))
    }

    private func caretLocation(in row: VisualRow, atX x: CGFloat) -> Int {
        let lineIndex = CTLineGetStringIndexForPosition(
            row.fragment.line,
            CGPoint(x: max(0, x), y: 0)
        )
        let viewportOffset = row.viewportOffset(
            forCoreTextStringIndex: lineIndex,
            trailingFallback: true
        )
        return viewportLineOriginStartUTF16 + viewportOffset
    }

    private func moveCaretVertically(_ direction: Int, extending: Bool) {
        // With wrapping off every line is one row, so the visual walk below
        // already moves by line number.
        if lineWrapEnabled, WrappedLineArrowNavigation.current() == .lineNumber {
            moveCaretByLineNumber(direction, extending: extending)
            return
        }
        logicalVerticalMove = nil
        let local = max(0, absoluteCaret - viewportLineOriginStartUTF16)
        let rows = visualRows()
        let currentRowIndex = visualRowIndex(containing: local, in: rows)
        let preferredX: CGFloat? = currentRowIndex.map { index in
            let row = rows[index]
            return CGFloat(CTLineGetOffsetForStringIndex(
                row.fragment.line,
                row.coreTextStringIndex(forViewportOffset: local),
                nil
            ))
        }
        if let currentRowIndex {
            let targetRowIndex = currentRowIndex + direction
            if rows.indices.contains(targetRowIndex) {
                moveCaret(
                    to: caretLocation(in: rows[targetRowIndex], atX: preferredX ?? 0),
                    extending: extending
                )
                return
            }
        }

        let currentLine = lineForAbsoluteOffset(absoluteCaret)
        let currentLocalLine = min(lineStarts.count - 1, newlineCount(inUTF16PrefixOf: viewportText, length: local))
        let column = local - lineStarts[currentLocalLine]
        let targetLine = currentLine + direction
        guard targetLine >= 0, targetLine < (document?.lineCount ?? 1) else { return }
        reloadViewport(anchorLine: targetLine)

        if let preferredX {
            let targetRows = visualRows().filter { $0.logicalLine == targetLine }
            let targetRow = direction > 0 ? targetRows.first : targetRows.last
            if let targetRow {
                moveCaret(to: caretLocation(in: targetRow, atX: preferredX), extending: extending)
                return
            }
        }

        let localLine = max(0, min(lineStarts.count - 1, targetLine - viewportLineOrigin))
        let targetStart = lineStarts[localLine]
        let targetEnd = localLine + 1 < lineStarts.count ? lineStarts[localLine + 1] : viewportText.utf16.count
        moveCaret(
            to: viewportLineOriginStartUTF16 + targetStart + min(column, max(0, targetEnd - targetStart)),
            extending: extending
        )
    }

    /// Up/Down to the same column of the previous or next numbered line,
    /// skipping the rows a wrapped line takes on screen.
    private func moveCaretByLineNumber(_ direction: Int, extending: Bool) {
        let currentLine = lineForAbsoluteOffset(absoluteCaret)
        let targetLine = currentLine + direction
        guard targetLine >= 0, targetLine < (document?.lineCount ?? 1) else { return }
        // The loaded text holds the caret's line in all but jumps far away;
        // reading it there avoids a document lookup on every key press.
        let local = absoluteCaret - viewportLineOriginStartUTF16
        let column: Int
        if local >= 0, local <= viewportText.utf16.count {
            column = local - (viewportText as NSString).lineRange(for: NSRange(location: local, length: 0)).location
        } else {
            column = (try? document?.position(atUTF16Offset: absoluteCaret).column) ?? 0
        }
        let goal = LogicalLineVerticalMove.goalColumn(after: logicalVerticalMove, caret: absoluteCaret, column: column)
        if !lineStarts.indices.contains(targetLine - viewportLineOrigin) {
            reloadViewport(anchorLine: targetLine)
        }
        let localLine = targetLine - viewportLineOrigin
        guard lineStarts.indices.contains(localLine) else { return }
        let targetStart = lineStarts[localLine]
        let targetEnd = localLine + 1 < lineStarts.count ? lineStarts[localLine + 1] : viewportText.utf16.count
        let lineText = (viewportText as NSString).substring(with: NSRange(location: targetStart, length: max(0, targetEnd - targetStart)))
        let target = viewportLineOriginStartUTF16 + LogicalLineVerticalMove.targetOffset(
            lineStart: targetStart, lineText: lineText, goalColumn: goal
        )
        moveCaret(to: target, extending: extending)
        logicalVerticalMove = LogicalLineVerticalMove(caret: absoluteCaret, goalColumn: goal)
    }

    /// A line and its distance from the top of the visible region.
    private struct EditAnchor {
        let line: Int
        let screenY: CGFloat
    }

    /// The baseline of the first row of a loaded line. Counts the wrapped rows
    /// above it, like `visualRows()`, but without its visible-region bound.
    private func firstBaseline(ofLine line: Int) -> CGFloat? {
        let localLine = line - viewportLineOrigin
        guard viewportLines.indices.contains(localLine) else { return nil }
        let availableWidth = max(1, viewportSize.width - gutterWidth - 16)
        let rowsAbove = viewportLines[..<localLine].reduce(0) { count, line in
            count + cachedVisualFragments(
                for: line.text, localLine: line.localLine,
                absoluteStart: line.startUTF16, width: availableWidth
            ).count
        }
        return VirtualEditorVisualLayout.baseline(
            rowOrigin: visualRowIndex.rowOrigin(forLogicalLine: viewportLineOrigin),
            lineHeight: lineHeight,
            fontAscender: editorFont.ascender
        ) + CGFloat(rowsAbove) * lineHeight
    }

    /// Remembers where the line holding `offset` is on screen. An edit leaves
    /// the start of that line alone, so it is the fixed point of the edit. Nil
    /// when the caret is outside the visible region.
    private func editAnchor(at offset: Int) -> EditAnchor? {
        guard !isRestoringEditAnchor, installedDocumentID == documentID, installedResourceID == resourceID,
              let visible = enclosingScrollView?.contentView.bounds, visible.height > 1 else { return nil }
        let local = offset - viewportLineOriginStartUTF16
        guard local >= 0, local <= viewportText.utf16.count,
              let row = visualRow(containing: local, in: visualRows()),
              row.baseline > visible.minY, row.baseline - lineHeight < visible.maxY,
              let baseline = firstBaseline(ofLine: row.logicalLine) else { return nil }
        return EditAnchor(line: row.logicalLine, screenY: baseline - visible.minY)
    }

    /// Scrolls so the anchored line is back where it was. Reloading the text
    /// window or measuring wrapped lines again changes the estimated height of
    /// everything above the window, which moved the edited text away from the
    /// user's eyes on every keystroke (#1310).
    private func restore(_ anchor: EditAnchor?) {
        guard let anchor, let scrollView = enclosingScrollView,
              let baseline = firstBaseline(ofLine: anchor.line) else { return }
        isRestoringEditAnchor = true
        defer { isRestoringEditAnchor = false }
        setFrameSize(NSSize(width: contentWidth, height: logicalHeight))
        let clipView = scrollView.contentView
        let maximumY = max(0, frame.height - clipView.bounds.height)
        let targetY = min(maximumY, max(0, baseline - anchor.screenY))
        guard abs(targetY - clipView.bounds.minY) >= 0.5 else { return }
        clipView.scroll(to: NSPoint(x: clipView.bounds.minX, y: targetY))
        scrollView.reflectScrolledClipView(clipView)
    }

    /// After typing or deleting, keeps the text where it was and scrolls only
    /// when the caret would otherwise be off screen.
    private func settleScrollPositionAfterEdit(_ anchor: EditAnchor?) {
        restore(anchor)
        if window?.firstResponder === self { ensureCaretVisible() }
    }

    private func ensureCaretVisible() {
        if absoluteCaret < viewportLineOriginStartUTF16 ||
            absoluteCaret > viewportLineOriginStartUTF16 + viewportText.utf16.count {
            if let document, let next = try? document.viewport(
                containingUTF16Offset: absoluteCaret, maximumByteCount: viewportMaximumByteCount, maximumLineCount: 512
            ) {
                installViewport(next, deferExpensiveWork: false)
            }
        }
        let local = absoluteCaret - viewportLineOriginStartUTF16
        guard local >= 0, local <= viewportText.utf16.count else { return }
        // Bounded visual rows follow the visible scroll region. Bring a distant
        // logical line into that region before asking for its exact caret point;
        // caretPoint intentionally falls back to the top for an unrendered row.
        if visualRow(containing: local, in: visualRows()) == nil {
            ensureLineVisible(lineForAbsoluteOffset(absoluteCaret))
            revealRowsUntilCaretIsLaidOut()
        }
        // Scrolling can reload the viewport, so resolve the caret again. A row
        // that is still not laid out would fall back to the top of the canvas,
        // which jumped Command-Down back to the start instead of the end (#1228).
        let laidOutLocal = absoluteCaret - viewportLineOriginStartUTF16
        guard laidOutLocal >= 0, laidOutLocal <= viewportText.utf16.count,
              visualRow(containing: laidOutLocal, in: visualRows()) != nil else { return }
        var caretRect = NSRect(origin: caretPoint(localLocation: laidOutLocal), size: NSSize(width: 4, height: lineHeight))
        // On the first row, reveal the room above it too, so going to the
        // start of the document scrolls all the way to the top.
        if caretRect.minY <= VirtualEditorVisualLayout.textTopInset + lineHeight {
            caretRect.size.height += caretRect.minY
            caretRect.origin.y = 0
        }
        scrollToVisible(caretRect)
    }

    /// The row estimate can place a wrapped line below the rows laid out for
    /// the scrolled-to region. Step down through the real rows until the
    /// caret's row exists, within the reachable scroll extent.
    private func revealRowsUntilCaretIsLaidOut() {
        guard let scrollView = enclosingScrollView else { return }
        let clipView = scrollView.contentView
        for _ in 0..<32 {
            let local = absoluteCaret - viewportLineOriginStartUTF16
            guard local >= 0, local <= viewportText.utf16.count else { return }
            let rows = visualRows()
            guard visualRow(containing: local, in: rows) == nil,
                  let last = rows.last,
                  local >= last.fragment.absoluteStartUTF16 + last.fragment.lengthUTF16 else { return }
            let maximumY = max(0, frame.height - clipView.bounds.height)
            let targetY = min(maximumY, max(0, last.baseline - lineHeight))
            guard targetY - clipView.bounds.minY >= 1 else { return }
            clipView.scroll(to: NSPoint(x: clipView.bounds.minX, y: targetY))
            scrollView.reflectScrolledClipView(clipView)
        }
    }

    private func ensureLineVisible(_ line: Int) {
        guard let scrollView = enclosingScrollView else { return }
        let row = visualRowIndex.rowOrigin(forLogicalLine: line)
        let y = CGFloat(row) * lineHeight + 8
        let visibleHeight = scrollView.contentView.bounds.height
        let maximumY = max(0, frame.height - visibleHeight)
        let targetY = min(max(0, y - visibleHeight * 0.35), maximumY)
        scrollView.contentView.scroll(to: NSPoint(
            x: scrollView.contentView.bounds.minX,
            y: targetY
        ))
        scrollView.reflectScrolledClipView(scrollView.contentView)
    }

    private func restoreScrollPositionForActivatedDocument(at line: Int) {
        ensureLineVisible(line)
        guard let scrollView = enclosingScrollView else { return }
        lastScrollY = scrollView.contentView.bounds.minY
        lastReloadAnchorLine = viewportLineOrigin
    }

    func reloadViewportIfNeeded(scrollY: CGFloat) {
        // The window around the edit is already loaded.
        guard !isRestoringEditAnchor else { return }
        let visibleHeight = enclosingScrollView?.contentView.bounds.height ?? 0
        let maximumY = max(0, logicalHeight - visibleHeight)
        let isAtBottom = scrollY >= maximumY - max(1, lineHeight)
        let target = VirtualEditorScrollAnchorPolicy.anchorLine(
            scrollY: scrollY,
            lineHeight: lineHeight,
            estimatedRowsPerLogicalLine: estimatedRowsPerLogicalLine,
            prefetchLines: 20,
            documentLineCount: document?.lineCount ?? 1,
            isAtBottom: isAtBottom
        )
        guard VirtualEditorScrollAnchorPolicy.shouldReloadViewport(
            targetLine: target,
            viewportLineOrigin: viewportLineOrigin,
            loadedLineCount: lineStarts.count,
            lineHeight: lineHeight,
            estimatedRowsPerLogicalLine: estimatedRowsPerLogicalLine,
            viewportHeight: visibleHeight,
            prefetchLines: 20
        ) else { return }
        reloadViewport(anchorLine: target)
    }

    private func activationLine(in viewport: EditorDocumentViewport, caret: Int) -> Int {
        let length = min(max(0, caret - viewport.startUTF16Offset), viewport.text.utf16.count)
        return viewport.lineRange.lowerBound + viewport.text.utf16.prefix(length).filter { $0 == 10 }.count
    }

    private func cacheCurrentRenderState() {
        guard let viewport, installedDocumentID == documentID,
              installedResourceID == resourceID,
              absoluteCaret >= viewport.startUTF16Offset,
              absoluteCaret <= viewport.startUTF16Offset + viewport.text.utf16.count,
              let revision = configuredContentRevision,
              let externalRevision = configuredExternalContentRevision else { return }
        // A folded window belongs to the fold state; folds are restored with
        // the tab and re-read instead.
        guard foldModel.isEmpty else {
            renderCache.remove { $0.resourceID == resourceID }
            return
        }
        let key = ViewportCacheKey(resourceID: resourceID, documentID: documentID,
                                   contentRevision: revision, externalContentRevision: externalRevision,
                                   caret: absoluteCaret, configuration: lastConfigurationKey, width: viewportSize.width)
        renderCache.remove { $0.resourceID == resourceID }
        // Conservative retention cost, plus a hard eight-entry bound. Core Text
        // allocations vary; retain only bounded viewport lines, never documents.
        let cost = viewport.text.utf16.count * 2 + attributedLineCache.values.reduce(0) { $0 + $1.length * 32 }
        renderCache.store(CachedRenderState(viewport: viewport, layouts: layoutCache,
                                            attributedLines: attributedLineCache, spans: syntaxSpansByLine,
                                            fragments: visualFragmentCache, rows: visualRowsSnapshot,
                                            contentWidth: contentWidth, estimatedRowsPerLogicalLine: estimatedRowsPerLogicalLine,
                                            hasValidVisualMetrics: hasValidVisualMetrics, syntaxComplete: syntaxHighlightingComplete),
                          for: key, cost: cost)
    }

    /// Reads an immutable snapshot off the main actor.
    /// The existing canvas remains visible while the new tab is prepared, and a
    /// stale result is discarded if the user changes tabs again first.
    private func scheduleDeferredViewportLoad(
        cacheKey: ViewportCacheKey,
        generation: UInt64
    ) {
        deferredViewportTask?.cancel()
        guard let document else { return }
        guard let reader = document.makeViewportReader() else {
            // Compatibility backends without snapshot ownership must stay on
            // their owner. Never move the live EditorDocument across actors.
            reloadViewport(anchorLine: lineForAbsoluteOffset(absoluteCaret))
            return
        }
        let byteLimit = viewportMaximumByteCount
        let worker = Task.detached(priority: .userInitiated) {
            try? reader.read(cacheKey.caret, byteLimit, 512)
        }
        deferredViewportTask = Task { @MainActor [weak self] in
            let next = await withTaskCancellationHandler {
                await worker.value
            } onCancel: {
                worker.cancel()
            }
            guard let self,
                  !Task.isCancelled,
                  self.activationGeneration == generation,
                  self.resourceID == cacheKey.resourceID,
                  self.documentID == cacheKey.documentID,
                  self.configuredContentRevision == cacheKey.contentRevision,
                  self.configuredExternalContentRevision == cacheKey.externalContentRevision else { return }
            self.deferredViewportTask = nil
            guard let next else {
                // A failed/conflicting source read must not present another
                // document's frame as the active resource.
                self.viewport = nil
                self.viewportReadFailed = true
                self.viewportText = ""
                self.lineStarts = [0]
                self.needsDisplay = true
                return
            }
            self.installViewport(next, deferExpensiveWork: true)
            self.setFrameSize(NSSize(width: self.contentWidth, height: self.logicalHeight))
            self.restoreScrollPositionForActivatedDocument(at: self.activationLine(in: next, caret: cacheKey.caret))
            self.publishCaret()
            self.needsLayout = true
            self.needsDisplay = true
        }
    }

    private func reloadViewport(anchorLine: Int, maximumByteCount: Int? = nil) {
        guard let document, let next = try? document.viewport(
            aroundLine: max(0, anchorLine),
            maximumByteCount: maximumByteCount ?? viewportMaximumByteCount,
            maximumLineCount: 512
        ) else { return }
        installViewport(next, deferExpensiveWork: false)
    }

    private func installViewport(
        _ next: EditorDocumentViewport,
        deferExpensiveWork: Bool
    ) {
        viewportReadFailed = false
        if deferredViewportTask != nil {
            deferredViewportTask?.cancel()
            deferredViewportTask = nil
            activationGeneration &+= 1
        }
        syntaxHighlightTask?.cancel()
        syntaxHighlightTask = nil
        syntaxHighlightGeneration &+= 1
        syntaxHighlightingComplete = false
        deferredContentWidthGeneration &+= 1
        visualMetricsGeneration &+= 1
        if let documentID {
            EditorPerformanceMonitor.shared.markViewportLoaded(tabID: documentID)
        }
        viewport = next
        viewportText = next.text
        viewportLineOrigin = next.lineRange.lowerBound
        lineStarts = [0]
        attributedLineCache.removeAll(keepingCapacity: true)
        visualFragmentCache.removeAll(keepingCapacity: true)
        foldableLineCache.removeAll(keepingCapacity: true)
        var offset = 0
        for scalar in viewportText.utf16 { offset += 1; if scalar == 10 { lineStarts.append(offset) } }
        let nsViewportText = viewportText as NSString
        viewportLines = lineStarts.indices.map { localLine in
            let start = lineStarts[localLine]
            let end = localLine + 1 < lineStarts.count ? lineStarts[localLine + 1] : nsViewportText.length
            return VirtualEditorViewportLine(
                localLine: localLine,
                startUTF16: start,
                text: nsViewportText
                    .substring(with: NSRange(location: start, length: max(0, end - start)))
                    .trimmingCharacters(in: .newlines)
            )
        }
        installedDocumentID = documentID
        installedResourceID = resourceID
        installedContentRevision = configuredContentRevision
        installedExternalContentRevision = configuredExternalContentRevision
        deferredSyntaxHighlighting = deferExpensiveWork
        if !deferExpensiveWork {
            scheduleSyntaxHighlighting()
        }
        visualRowsSnapshot = nil
        contentWidth = max(viewportSize.width, 1)
        deferredUnwrappedWidth = !lineWrapEnabled && deferExpensiveWork
        if !lineWrapEnabled && !deferExpensiveWork {
            scheduleDeferredUnwrappedContentWidth()
        }
        layoutCache.removeAll(keepingCapacity: true)
        needsDisplay = true
    }

    private func unwrappedContentWidth() -> CGFloat {
        guard !viewportText.isEmpty else { return max(viewportSize.width, 1) }
        var maximum: CGFloat = 0
        for viewportLine in viewportLines {
            let line = CTLineCreateWithAttributedString(attributedLine(
                viewportLine.text,
                localLine: viewportLine.localLine
            ))
            maximum = max(maximum, CGFloat(CTLineGetTypographicBounds(line, nil, nil, nil)))
        }
        return max(viewportSize.width, gutterWidth + 16 + maximum)
    }

    /// Read immutable chunks on the document's owning actor, then scan off actor.
    /// Cached viewport boundaries avoid rescanning a prefix when scrolling back.
    private func htmlContext(before target: EditorDocumentViewport, colors: SyntaxColors) async throws -> HTMLSyntaxState {
        guard let document else { return HTMLSyntaxState() }
        let identity = ObjectIdentifier(document)
        if htmlContextDocument != identity || htmlContextGeneration != target.generation {
            htmlContexts = [0: HTMLSyntaxState()]
            htmlContextDocument = identity
            htmlContextGeneration = target.generation
        }
        let start = htmlContexts.keys.filter { $0 <= target.startByteOffset }.max() ?? 0
        var state = htmlContexts[start] ?? HTMLSyntaxState()
        var offset = start
        var pending = ""
        while offset < target.startByteOffset {
            try Task.checkCancellation()
            let chunk = try document.textChunk(startByteOffset: offset, maximumByteCount: min(64 * 1024, target.startByteOffset - offset))
            guard chunk.byteCount > 0 else { throw FileBackedTextDocument.Error.invalidRange }
            offset += chunk.byteCount
            let source = pending + chunk.text
            let initialState = state
            let isFinal = offset == target.startByteOffset
            let worker = Task.detached(priority: .userInitiated) {
                let text = source as NSString
                let length = isFinal ? text.length : HTMLSyntaxHighlighter.safePrefixLength(text)
                var nextState = initialState
                _ = HTMLSyntaxHighlighter.ranges(in: text, range: NSRange(location: 0, length: length), state: &nextState, colors: colors, emitColors: false)
                return (nextState, text.substring(from: length))
            }
            (state, pending) = await worker.value
            try Task.checkCancellation()
        }
        if htmlContexts.count >= 128 { htmlContexts = [0: HTMLSyntaxState()] }
        htmlContexts[target.startByteOffset] = state
        return state
    }

    /// Returns the string or block comment still open where the viewport
    /// starts, so its continuation lines are colored as such.
    private func literalContext(
        before target: EditorDocumentViewport,
        scanner: SyntaxLiteralScanner
    ) async throws -> SyntaxLiteralScanner.State {
        guard let document, target.startByteOffset > 0 else { return nil }
        let identity = ObjectIdentifier(document)
        if literalContextKey?.document != identity
            || literalContextKey?.generation != target.generation
            || literalContextKey?.scanner != scanner {
            literalContexts = [0: nil]
            literalContextKey = (identity, target.generation, scanner)
        }
        let start = literalContexts.keys.filter { $0 <= target.startByteOffset }.max() ?? 0
        var state = literalContexts[start] ?? nil
        var offset = start
        var pending = ""
        while offset < target.startByteOffset {
            try Task.checkCancellation()
            let chunk = try document.textChunk(startByteOffset: offset, maximumByteCount: min(64 * 1024, target.startByteOffset - offset))
            guard chunk.byteCount > 0 else { throw FileBackedTextDocument.Error.invalidRange }
            offset += chunk.byteCount
            let source = pending + chunk.text
            let initialState = state
            let isFinal = offset == target.startByteOffset
            let worker = Task.detached(priority: .userInitiated) {
                let text = source as NSString
                // Stop at the last line break so a delimiter split across chunks is seen whole.
                var length = text.length
                if !isFinal {
                    let lastBreak = text.rangeOfCharacter(from: .newlines, options: .backwards)
                    length = lastBreak.location == NSNotFound ? 0 : NSMaxRange(lastBreak)
                }
                var nextState = initialState
                _ = scanner.literals(in: text, range: NSRange(location: 0, length: length), state: &nextState)
                return (nextState, text.substring(from: length))
            }
            (state, pending) = await worker.value
            try Task.checkCancellation()
        }
        if literalContexts.count >= 128 { literalContexts = [0: nil] }
        literalContexts[target.startByteOffset] = state
        return state
    }

    private func scheduleSyntaxHighlighting() {
        syntaxHighlightTask?.cancel()
        syntaxHighlightingComplete = false
        syntaxHighlightGeneration &+= 1
        let generation = syntaxHighlightGeneration
        let lines = viewportLines
        let syntaxLanguage = language
        let syntaxTheme = syntaxThemeKey(for: resolvedEditorTheme)
        let colors = resolvedSyntaxColors
        let patterns = getSyntaxPatterns(for: syntaxLanguage, colors: colors)
        let emphasisPatterns = syntaxEmphasisPatterns(for: syntaxLanguage)
        let formattingTheme = resolvedEditorTheme
        let usesMarkdownSourceFonts = isMarkdownSyntaxLanguage(syntaxLanguage)
        let htmlText = viewportText
        let htmlViewport = isHTMLLikeSyntaxLanguage(syntaxLanguage) ? viewport : nil
        let literalScanner = SyntaxLiteralScanner.forLanguage(syntaxLanguage)
        let literalViewport = literalScanner == nil ? nil : viewport
        syntaxHighlightSignposter.emitEvent("queued_macos")
        syntaxHighlightTask = Task { [weak self] in
            let initialHTMLState: HTMLSyntaxState?
            if let htmlViewport {
                do { initialHTMLState = try await self?.htmlContext(before: htmlViewport, colors: colors) }
                catch { return }
            } else { initialHTMLState = nil }
            var initialLiteralState: SyntaxLiteralScanner.State = nil
            if let literalScanner, let literalViewport {
                do { initialLiteralState = try await self?.literalContext(before: literalViewport, scanner: literalScanner) ?? nil }
                catch { return }
            }
            let startingLiteralState = initialLiteralState
            guard !Task.isCancelled else { return }
            let worker = Task.detached(priority: .userInitiated) {
                var result: [Int: [VirtualEditorSyntaxSpan]] = [:]
                result.reserveCapacity(lines.count)
                if var state = initialHTMLState {
                    let text = htmlText as NSString
                    let ranges = HTMLSyntaxHighlighter.ranges(in: text, range: NSRange(location: 0, length: text.length), state: &state, colors: colors)
                    for (range, color) in ranges {
                        guard !Task.isCancelled else { return result }
                        var low = 0
                        var high = lines.count
                        while low < high {
                            let middle = (low + high) / 2
                            if lines[middle].startUTF16 <= range.location { low = middle + 1 }
                            else { high = middle }
                        }
                        var index = max(0, low - 1)
                        while index < lines.count && lines[index].startUTF16 < NSMaxRange(range) {
                            let line = lines[index]
                            let overlap = NSIntersectionRange(range, NSRange(location: line.startUTF16, length: line.text.utf16.count))
                            if overlap.length > 0 {
                                result[line.localLine, default: []].append(VirtualEditorSyntaxSpan(
                                    range: NSRange(location: overlap.location - line.startUTF16, length: overlap.length), color: color))
                            }
                            index += 1
                        }
                    }
                    return result
                }
                var literalState = startingLiteralState
                for line in lines {
                    guard !Task.isCancelled else { return result }
                    let lineStartLiteralState = literalState
                    let literals = literalScanner?.literals(
                        in: line.text as NSString,
                        range: NSRange(location: 0, length: (line.text as NSString).length),
                        state: &literalState
                    ) ?? []
                    // Lines inside or opening a multi-line string or comment depend
                    // on earlier lines, so they skip the per-text cache.
                    let dependsOnEarlierLines = lineStartLiteralState != nil || literalState != nil
                    let cacheKey = VirtualEditorSyntaxLineCacheKey(
                        language: syntaxLanguage,
                        theme: syntaxTheme,
                        text: line.text
                    )
                    if !dependsOnEarlierLines, let cachedSpans = VirtualEditorSyntaxLineCache.spans(for: cacheKey) {
                        if !cachedSpans.isEmpty { result[line.localLine] = cachedSpans }
                        continue
                    }
                    let source = line.text as NSString
                    let range = boundedSyntaxHighlightRange(
                        around: NSRange(location: 0, length: source.length), in: source, padding: 0
                    )
                    guard range.length > 0 else {
                        if !dependsOnEarlierLines { VirtualEditorSyntaxLineCache.store([], for: cacheKey) }
                        continue
                    }
                    var lineSpans: [VirtualEditorSyntaxSpan] = []
                    if syntaxLanguage == "json", let ranges = fastSyntaxColorRanges(
                        language: syntaxLanguage,
                        profile: source.length >= EditorRuntimeLimits.maximumSyntaxPassUTF16Length ? .jsonFast : .full,
                        text: source, in: range, colors: colors
                    ) {
                        lineSpans = ranges.map { VirtualEditorSyntaxSpan(range: $0.0, color: $0.1) }
                    }
                    var fallbackSpans: [(priority: Int, span: VirtualEditorSyntaxSpan)] = []
                    for (pattern, color) in patterns where syntaxLanguage != "json" {
                        guard !Task.isCancelled else { return result }
                        guard let regex = cachedSyntaxRegex(pattern: pattern, options: [.anchorsMatchLines]) else { continue }
                        let matches = regex.matches(in: line.text, range: range).map {
                            VirtualEditorSyntaxSpan(range: $0.range, color: color)
                        }
                        if let priority = syntaxFallbackPriority(for: pattern) {
                            fallbackSpans.append(contentsOf: matches.map { (priority, $0) })
                        } else {
                            lineSpans.append(contentsOf: matches)
                        }
                    }
                    var occupiedRanges = mergedSyntaxRanges(lineSpans.map(\.range))
                    let acceptedTypes = fallbackSpans.lazy
                        .filter { $0.priority == 0 }
                        .map(\.span)
                        .filter { syntaxRangeIsUnoccupied($0.range, occupiedRanges: occupiedRanges) }
                    lineSpans.append(contentsOf: acceptedTypes)
                    occupiedRanges = mergedSyntaxRanges(lineSpans.map(\.range))
                    lineSpans.append(contentsOf: fallbackSpans.lazy
                        .filter { $0.priority == 1 }
                        .map(\.span)
                        .filter { syntaxRangeIsUnoccupied($0.range, occupiedRanges: occupiedRanges) })
                    // Strings and comments the scanner found are colored as such only.
                    if !literals.isEmpty {
                        lineSpans.removeAll { span in
                            literals.contains { NSIntersectionRange($0.range, span.range).length > 0 }
                        }
                        lineSpans.append(contentsOf: literals.map {
                            VirtualEditorSyntaxSpan(range: $0.range, color: $0.isComment ? colors.comment : colors.string)
                        })
                    }
                    if formattingTheme.boldKeywords {
                        for pattern in emphasisPatterns.keyword {
                            guard !Task.isCancelled else { return result }
                            guard let regex = cachedSyntaxRegex(pattern: pattern, options: [.anchorsMatchLines]) else { continue }
                            lineSpans.append(contentsOf: regex.matches(in: line.text, range: range).map {
                                VirtualEditorSyntaxSpan(range: $0.range, bold: true)
                            })
                        }
                    }
                    if formattingTheme.italicComments {
                        for pattern in emphasisPatterns.comment {
                            guard !Task.isCancelled else { return result }
                            guard let regex = cachedSyntaxRegex(pattern: pattern, options: [.anchorsMatchLines]) else { continue }
                            lineSpans.append(contentsOf: regex.matches(in: line.text, range: range).map {
                                VirtualEditorSyntaxSpan(range: $0.range, italic: true)
                            })
                        }
                    }
                    if formattingTheme.underlineLinks {
                        for pattern in emphasisPatterns.link {
                            guard !Task.isCancelled else { return result }
                            guard let regex = cachedSyntaxRegex(pattern: pattern, options: [.anchorsMatchLines]) else { continue }
                            lineSpans.append(contentsOf: regex.matches(in: line.text, range: range).map {
                                VirtualEditorSyntaxSpan(range: $0.range, underline: true)
                            })
                        }
                    }
                    if formattingTheme.boldMarkdownHeadings {
                        for pattern in emphasisPatterns.markdownHeading {
                            guard !Task.isCancelled else { return result }
                            guard let regex = cachedSyntaxRegex(pattern: pattern, options: [.anchorsMatchLines]) else { continue }
                            lineSpans.append(contentsOf: regex.matches(in: line.text, range: range).map {
                                VirtualEditorSyntaxSpan(range: $0.range, bold: true)
                            })
                        }
                    }
                    if usesMarkdownSourceFonts && (line.text.contains("*") || line.text.contains("_")) {
                        lineSpans.append(contentsOf: markdownSourceFontRanges(line.text).map {
                            VirtualEditorSyntaxSpan(range: $0.range, bold: $0.bold, italic: $0.italic)
                        })
                    }
                    if !literals.isEmpty {
                        // No bold keywords inside strings and comments, and no
                        // comment italics that start inside a string. Links stay underlined.
                        lineSpans.removeAll { span in
                            guard span.color == nil, !span.underline else { return false }
                            return literals.contains { literal in
                                span.bold
                                    ? NSIntersectionRange(literal.range, span.range).length > 0
                                    : literal.range.location < span.range.location && span.range.location < NSMaxRange(literal.range)
                            }
                        }
                        if formattingTheme.italicComments {
                            lineSpans.append(contentsOf: literals.lazy.filter(\.isComment).map {
                                VirtualEditorSyntaxSpan(range: $0.range, italic: true)
                            })
                        }
                    }
                    if !dependsOnEarlierLines { VirtualEditorSyntaxLineCache.store(lineSpans, for: cacheKey) }
                    if !lineSpans.isEmpty { result[line.localLine] = lineSpans }
                }
                return result
            }
            let spans = await withTaskCancellationHandler {
                await worker.value
            } onCancel: {
                worker.cancel()
            }
            guard let self, !Task.isCancelled, generation == self.syntaxHighlightGeneration else { return }
            self.syntaxSpansByLine = spans
            self.syntaxHighlightingComplete = true
            syntaxHighlightSignposter.emitEvent("applied_macos")
            self.attributedLineCache.removeAll(keepingCapacity: true)
            self.visualFragmentCache.removeAll(keepingCapacity: true)
            self.visualRowsSnapshot = nil
            self.layoutCache.removeAll(keepingCapacity: true)
            self.needsDisplay = true
        }
    }

    private func caretPoint(localLocation: Int) -> CGPoint {
        let rows = visualRows()
        guard let row = visualRow(containing: localLocation, in: rows) else {
            return CGPoint(x: gutterWidth + Geometry.gutterTextInset, y: 8)
        }
        let x = CGFloat(CTLineGetOffsetForStringIndex(
            row.fragment.line,
            row.coreTextStringIndex(forViewportOffset: localLocation),
            nil
        ))
        return CGPoint(x: gutterWidth + Geometry.gutterTextInset + x, y: row.baseline - lineHeight + 2)
    }

    /// The row drawn at `y`. Rows extend from a line height above their
    /// baseline, so compare row centers: the nearest baseline belongs to the
    /// previous row in the upper half of a line.
    private func visualRow(at y: CGFloat) -> VisualRow? {
        visualRow(closestToBaseline: y + lineHeight / 2 - 2, in: visualRows())
    }

    /// The character under the pointer. `documentOffset(at:)` is the nearest
    /// insertion point, which lies after the character on its right half.
    private func characterOffset(at point: NSPoint) -> Int {
        let offset = documentOffset(at: point)
        guard let row = visualRow(at: point.y) else { return offset }
        let local = offset - viewportLineOriginStartUTF16
        guard local > row.fragment.absoluteStartUTF16, local <= viewportText.utf16.count else { return offset }
        let textX = point.x - gutterWidth - Geometry.gutterTextInset
        let insertionX = CGFloat(CTLineGetOffsetForStringIndex(
            row.fragment.line, row.coreTextStringIndex(forViewportOffset: local), nil
        ))
        guard textX < insertionX else { return offset }
        let previous = (viewportText as NSString).rangeOfComposedCharacterSequence(at: local - 1)
        return viewportLineOriginStartUTF16 + previous.location
    }

    private func documentOffset(at point: NSPoint) -> Int {
        guard let row = visualRow(at: point.y) else {
            return viewportLineOriginStartUTF16
        }
        let index = CTLineGetStringIndexForPosition(
            row.fragment.line,
            CGPoint(x: max(0, point.x - gutterWidth - Geometry.gutterTextInset), y: 0)
        )
        let localOffset = row.viewportOffset(
            forCoreTextStringIndex: index,
            trailingFallback: point.x > gutterWidth + Geometry.gutterTextInset
        )
        return viewportLineOriginStartUTF16 + localOffset
    }

    private func publishTextChange() {
        guard let documentID, selection.length == 0 else { return }
        let localCaret = absoluteCaret - viewportLineOriginStartUTF16
        guard localCaret > 0, localCaret <= viewportText.utf16.count else { return }
        let start = max(0, localCaret - 1_200)
        let nsViewportText = viewportText as NSString
        let context = nsViewportText.substring(with: NSRange(location: start, length: localCaret - start))
        let nextCharacter = localCaret < nsViewportText.length
            ? nsViewportText.substring(with: nsViewportText.rangeOfComposedCharacterSequence(at: localCaret))
            : ""
        NotificationCenter.default.post(
            name: .virtualEditorTextDidChange,
            object: nil,
            userInfo: [
                EditorCommandUserInfo.documentID: documentID.uuidString,
                EditorCommandUserInfo.completionCaretOffset: documentOffset(forCanvasOffset: absoluteCaret),
                EditorCommandUserInfo.completionContext: context,
                EditorCommandUserInfo.completionNextCharacter: nextCharacter
            ]
        )
    }

    private func publishCaret() {
        guard let documentID else { return }
        let localCaret = max(0, min(viewportText.utf16.count, absoluteCaret - viewportLineOriginStartUTF16))
        let localLine = newlineCount(inUTF16PrefixOf: viewportText, length: localCaret)
        let lineStart = lineStarts[min(localLine, max(0, lineStarts.count - 1))]
        let selectedText: String = {
            guard selection.length > 0,
                  selection.location >= viewportLineOriginStartUTF16,
                  NSMaxRange(selection) <= viewportLineOriginStartUTF16 + viewportText.utf16.count else { return "" }
            return (viewportText as NSString).substring(with: NSRange(location: selection.location - viewportLineOriginStartUTF16, length: selection.length))
        }()
        NotificationCenter.default.post(name: .caretPositionDidChange, object: nil, userInfo: [EditorCommandUserInfo.documentID: documentID.uuidString, "location": documentOffset(forCanvasOffset: absoluteCaret), "line": documentLine(forCanvasLine: viewportLineOrigin + localLine) + 1, "column": localCaret - lineStart + 1 + (localLine == 0 ? viewport?.startColumnUTF16 ?? 0 : 0)])
        NotificationCenter.default.post(
            name: .editorSelectionDidChange,
            object: selectedText,
            userInfo: [
                EditorCommandUserInfo.documentID: documentID.uuidString,
                "range": NSValue(range: documentRange(forCanvasRange: selection))
            ]
        )
    }
}

// MARK: - Structure folding

/// Commands for `editorFoldCommandRequested`, posted as the notification object.
enum EditorFoldCommand: String {
    case fold
    case unfold
    case foldAll
    case unfoldAll
}

extension VirtualEditorCanvas {
    /// The view the canvas reads: the folded document while folds exist.
    fileprivate func foldAwareDocument(for base: (any EditorDocument)?) -> (any EditorDocument)? {
        guard let base, !foldModel.isEmpty else {
            foldedDocument = nil
            return base
        }
        if let foldedDocument, foldedDocument.base === base { return foldedDocument }
        let folded = FoldedEditorDocument(base: base, model: foldModel)
        foldedDocument = folded
        return folded
    }

    fileprivate func stashFolds(forResource resource: String) {
        guard !resource.isEmpty else { return }
        guard !foldModel.isEmpty else {
            stashedFoldsByResource.removeValue(forKey: resource)
            return
        }
        if stashedFoldsByResource[resource] == nil, stashedFoldsByResource.count >= 16,
           let evicted = stashedFoldsByResource.keys.first {
            stashedFoldsByResource.removeValue(forKey: evicted)
        }
        stashedFoldsByResource[resource] = StashedFolds(
            contentRevision: configuredContentRevision,
            externalContentRevision: configuredExternalContentRevision,
            folds: foldModel.folds
        )
    }

    /// Folds come back with a tab only when its text is unchanged since.
    fileprivate func restoreFolds(
        forResource resource: String,
        contentRevision: Int,
        externalContentRevision: Int,
        syntax: StructureFoldSyntax?
    ) {
        guard let stashed = stashedFoldsByResource.removeValue(forKey: resource),
              syntax != nil,
              stashed.contentRevision == contentRevision,
              stashed.externalContentRevision == externalContentRevision else { return }
        foldModel.setFolds(stashed.folds)
    }

    // MARK: Coordinates

    func documentOffset(forCanvasOffset offset: Int) -> Int {
        foldModel.isEmpty ? offset : foldModel.documentOffset(forFoldedOffset: offset)
    }

    func canvasOffset(forDocumentOffset offset: Int) -> Int {
        foldModel.isEmpty ? offset : foldModel.foldedOffset(forDocumentOffset: offset)
    }

    func documentRange(forCanvasRange range: NSRange) -> NSRange {
        foldModel.isEmpty ? range : foldModel.documentRange(forFoldedRange: range)
    }

    func documentLine(forCanvasLine line: Int) -> Int {
        foldModel.isEmpty ? line : foldModel.documentLine(forFoldedLine: line)
    }

    /// A document range in canvas coordinates, or nil while it is folded away.
    fileprivate func visibleCanvasRange(forDocumentRange range: NSRange) -> NSRange? {
        guard !foldModel.isEmpty else { return range }
        let mapped = foldModel.foldedRange(forDocumentRange: range)
        return mapped.length == range.length ? mapped : nil
    }

    /// Opens folds that hide `range`, then maps it to canvas coordinates.
    fileprivate func canvasRangeRevealing(_ range: NSRange) -> NSRange {
        guard !foldModel.isEmpty else { return range }
        changeFolds { foldModel.reveal(range) }
        return foldModel.foldedRange(forDocumentRange: range)
    }

    fileprivate func canvasLineRevealing(documentLine line: Int) -> Int {
        guard !foldModel.isEmpty else { return line }
        changeFolds { foldModel.reveal(line: line) }
        return foldModel.foldedLine(forDocumentLine: line)
    }

    /// Maps a canvas edit to the document. An edit that would replace folded
    /// lines it cannot show opens those folds instead and is not applied.
    fileprivate func documentMutationForFolds(
        _ mutation: EditorTextMutation
    ) -> (mutation: EditorTextMutation, edit: (range: NSRange, replacementLength: Int, lineDelta: Int)?)? {
        guard !foldModel.isEmpty else { return (mutation, nil) }
        let canvasRange = mutation.viewport.map {
            NSRange(location: $0.startUTF16Offset + mutation.range.location, length: mutation.range.length)
        } ?? mutation.range
        if foldModel.foldedRangeSpansHiddenText(canvasRange) {
            let start = foldModel.documentOffset(forFoldedOffset: canvasRange.location)
            let end = foldModel.documentOffset(forFoldedOffset: NSMaxRange(canvasRange))
            changeFolds { foldModel.reveal(NSRange(location: start, length: max(0, end - start))) }
            return nil
        }
        let range = foldModel.documentRange(forFoldedRange: canvasRange)
        let lineDelta = baseDocument.flatMap {
            try? FoldedEditorDocument.lineDelta(in: $0, replacing: range, with: mutation.replacement)
        } ?? 0
        return (
            EditorTextMutation(documentID: mutation.documentID, range: range, replacement: mutation.replacement),
            (range, mutation.replacement.utf16.count, lineDelta)
        )
    }

    /// Applies a fold change, keeping the caret, selection, and the first
    /// visible document line where they were.
    fileprivate func changeFolds(_ change: () -> Bool) {
        let caret = documentOffset(forCanvasOffset: absoluteCaret)
        let selectionStart = documentOffset(forCanvasOffset: selection.location)
        let selectionEnd = documentOffset(forCanvasOffset: NSMaxRange(selection))
        let anchor = selectionAnchor.map { documentOffset(forCanvasOffset: $0) }
        let scrollView = enclosingScrollView
        let scrollY = scrollView?.contentView.bounds.minY ?? 0
        let rows = visualRows()
        let topRow = visualRow(closestToBaseline: scrollY + editorFont.ascender + 2, in: rows)
        let topDocumentLine = topRow.map { documentLine(forCanvasLine: $0.logicalLine) }
        let topRowOffsetY = topRow.map { scrollY - ($0.baseline - editorFont.ascender - 2) } ?? 0
        guard change() else { return }
        document = foldAwareDocument(for: baseDocument)
        absoluteCaret = canvasOffset(forDocumentOffset: caret)
        let start = canvasOffset(forDocumentOffset: selectionStart)
        selection = NSRange(location: start, length: max(0, canvasOffset(forDocumentOffset: selectionEnd) - start))
        selectionAnchor = anchor.map { canvasOffset(forDocumentOffset: $0) }
        clearInlineSuggestion()
        foldableLineCache.removeAll()
        let topLine = topDocumentLine.map { foldModel.isEmpty ? $0 : foldModel.foldedLine(forDocumentLine: $0) }
        reloadViewport(anchorLine: topLine ?? lineForAbsoluteOffset(absoluteCaret))
        recalculateVisualMetrics()
        setFrameSize(NSSize(width: contentWidth, height: logicalHeight))
        if let scrollView, let topLine {
            let rowTop = CGFloat(visualRowIndexForFolding.rowOrigin(forLogicalLine: topLine)) * lineHeight
            let maximumY = max(0, frame.height - scrollView.contentView.bounds.height)
            scrollView.contentView.scroll(to: NSPoint(
                x: scrollView.contentView.bounds.minX,
                y: min(max(0, rowTop + topRowOffsetY), maximumY)
            ))
            scrollView.reflectScrolledClipView(scrollView.contentView)
        }
        lastScrollY = scrollView?.contentView.bounds.minY ?? lastScrollY
        lastReloadAnchorLine = viewportLineOrigin
        publishCaret()
        needsLayout = true
        needsDisplay = true
    }

    private var visualRowIndexForFolding: VirtualEditorVisualRowIndex {
        VirtualEditorVisualRowIndex(logicalLineCount: document?.lineCount ?? 1, estimatedRowsPerLogicalLine: estimatedRowsPerLogicalLine)
    }

    // MARK: Commands

    /// True when the canvas line can start a fold or is a folded header.
    fileprivate func canvasLineIsFoldable(_ line: Int) -> Bool {
        guard let syntax = foldSyntax else { return false }
        if !foldModel.isEmpty, foldModel.visibleFold(headerLine: documentLine(forCanvasLine: line)) != nil { return true }
        let localLine = line - viewportLineOrigin
        guard viewportLines.indices.contains(localLine) else { return false }
        if let cached = foldableLineCache[localLine] { return cached }
        let foldable = StructureFoldScanner.lineOpensStructure(viewportLines[localLine].text, syntax: syntax)
        foldableLineCache[localLine] = foldable
        return foldable
    }

    fileprivate func canvasLineIsFolded(_ line: Int) -> Bool {
        !foldModel.isEmpty && foldModel.visibleFold(headerLine: documentLine(forCanvasLine: line)) != nil
    }

    /// Folds or unfolds the structure that starts on `line` (canvas line).
    @discardableResult
    func toggleFold(atCanvasLine line: Int) -> Bool {
        let header = documentLine(forCanvasLine: line)
        if canvasLineIsFolded(line) {
            changeFolds { foldModel.removeFold(headerLine: header) }
            return true
        }
        guard let syntax = foldSyntax, let baseDocument,
              let region = try? StructureFoldScanner.region(startingAt: header, in: baseDocument, syntax: syntax) else {
            return false
        }
        changeFolds {
            foldModel.add(region.fold)
            return true
        }
        return true
    }

    /// Folds the innermost structure around the caret: the caret line's own
    /// structure, or the nearest enclosing one above it in the loaded lines.
    func foldAtCaret() {
        guard let syntax = foldSyntax, let baseDocument else { return }
        let caretLine = lineForAbsoluteOffset(absoluteCaret)
        let caretDocumentLine = documentLine(forCanvasLine: caretLine)
        var line = caretLine
        while line >= viewportLineOrigin, caretLine - line <= 2_000 {
            if canvasLineIsFoldable(line), !canvasLineIsFolded(line) {
                let header = documentLine(forCanvasLine: line)
                if let region = try? StructureFoldScanner.region(startingAt: header, in: baseDocument, syntax: syntax),
                   region.endLine >= caretDocumentLine {
                    changeFolds {
                        foldModel.add(region.fold)
                        return true
                    }
                    return
                }
            }
            line -= 1
        }
        NSSound.beep()
    }

    func unfoldAtCaret() {
        let caretLine = lineForAbsoluteOffset(absoluteCaret)
        if canvasLineIsFolded(caretLine) {
            toggleFold(atCanvasLine: caretLine)
        } else {
            NSSound.beep()
        }
    }

    /// Folds every structure below the outermost one, so the top level reads
    /// as a list; opening a fold shows its children folded in turn.
    func foldAll() {
        guard let syntax = foldSyntax, let baseDocument,
              let regions = try? StructureFoldScanner.allRegions(in: baseDocument, syntax: syntax),
              !regions.isEmpty else { return }
        let nested = regions.filter { $0.depth > 0 }
        let folds = (nested.isEmpty ? regions : nested).map(\.fold)
        changeFolds {
            foldModel.setFolds(folds)
            return true
        }
    }

    func unfoldAll() {
        changeFolds {
            guard !foldModel.isEmpty else { return false }
            foldModel.removeAll()
            return true
        }
    }

    @objc fileprivate func handleFoldCommand(_ notification: Notification) {
        guard matchesFoldCommandTarget(notification),
              let rawValue = notification.object as? String,
              let command = EditorFoldCommand(rawValue: rawValue),
              foldSyntax != nil,
              ensureCurrentViewportForInput() else { return }
        switch command {
        case .fold: foldAtCaret()
        case .unfold: unfoldAtCaret()
        case .foldAll: foldAll()
        case .unfoldAll: unfoldAll()
        }
    }

    @objc fileprivate func performFoldMenuCommand(_ sender: NSMenuItem) {
        guard let rawValue = sender.representedObject as? String,
              let command = EditorFoldCommand(rawValue: rawValue) else { return }
        switch command {
        case .fold: foldAtCaret()
        case .unfold: unfoldAtCaret()
        case .foldAll: foldAll()
        case .unfoldAll: unfoldAll()
        }
    }

    fileprivate func addFoldMenuItems(to menu: NSMenu) {
        guard foldSyntax != nil else { return }
        menu.addItem(.separator())
        let items: [(String, EditorFoldCommand)] = [
            (NSLocalizedString("Fold", comment: "Editor fold command"), .fold),
            (NSLocalizedString("Unfold", comment: "Editor unfold command"), .unfold),
            (NSLocalizedString("Fold All", comment: "Editor fold all command"), .foldAll),
            (NSLocalizedString("Unfold All", comment: "Editor unfold all command"), .unfoldAll)
        ]
        for (title, command) in items {
            let item = NSMenuItem(title: title, action: #selector(performFoldMenuCommand(_:)), keyEquivalent: "")
            item.representedObject = command.rawValue
            item.target = self
            menu.addItem(item)
        }
    }

    // MARK: Gutter and placeholder

    private var foldControlRange: ClosedRange<CGFloat> {
        (gutterWidth - foldControlAllowance - 2)...(gutterWidth + 2)
    }

    /// Clicking a fold control or a folded placeholder toggles that fold.
    fileprivate func handleFoldClick(at point: NSPoint) -> Bool {
        guard foldSyntax != nil else { return false }
        let rows = visualRows()
        if let placeholder = foldPlaceholderRects(rows: rows[...]).first(where: { $0.rect.insetBy(dx: -2, dy: -2).contains(point) }) {
            return toggleFold(atCanvasLine: placeholder.line)
        }
        guard foldControlRange.contains(point.x),
              let row = visualRow(closestToBaseline: point.y + editorFont.ascender - lineHeight / 2, in: rows),
              canvasLineIsFoldable(row.logicalLine) else { return false }
        toggleFold(atCanvasLine: row.logicalLine)
        // A control that turned out to have nothing to hide still takes the click.
        return true
    }

    private func foldPlaceholderRects(rows: ArraySlice<VisualRow>) -> [(line: Int, rect: NSRect)] {
        guard !foldModel.isEmpty else { return [] }
        var result: [(line: Int, rect: NSRect)] = []
        var index = rows.startIndex
        while index < rows.endIndex {
            let row = rows[index]
            let next = rows.index(after: index)
            let isLastFragment = next == rows.endIndex || rows[next].logicalLine != row.logicalLine
            if isLastFragment, canvasLineIsFolded(row.logicalLine) {
                let width = CGFloat(CTLineGetTypographicBounds(row.fragment.line, nil, nil, nil))
                let height = max(8, lineHeight - 6)
                result.append((row.logicalLine, NSRect(
                    x: gutterWidth + Geometry.gutterTextInset + width + 6,
                    y: row.baseline - lineHeight + 4,
                    width: max(22, editorFont.pointSize * 1.8),
                    height: height
                )))
            }
            index = next
        }
        return result
    }

    fileprivate func drawFoldDecorations(rows: ArraySlice<VisualRow>, dark: Bool) {
        guard foldSyntax != nil else { return }
        let textColor = NSColor(resolvedEditorTheme.text)
        let size = min(9, max(6, editorFont.pointSize * 0.6))
        let centerX = gutterWidth - foldControlAllowance / 2 - 1
        for row in rows where row.isFirstFragment && canvasLineIsFoldable(row.logicalLine) {
            let folded = canvasLineIsFolded(row.logicalLine)
            let centerY = row.baseline - editorFont.ascender + lineHeight / 2 - 2
            let path = NSBezierPath()
            if folded {
                path.move(to: NSPoint(x: centerX - size * 0.35, y: centerY - size / 2))
                path.line(to: NSPoint(x: centerX + size * 0.45, y: centerY))
                path.line(to: NSPoint(x: centerX - size * 0.35, y: centerY + size / 2))
            } else {
                path.move(to: NSPoint(x: centerX - size / 2, y: centerY - size * 0.35))
                path.line(to: NSPoint(x: centerX + size / 2, y: centerY - size * 0.35))
                path.line(to: NSPoint(x: centerX, y: centerY + size * 0.45))
            }
            path.close()
            textColor.withAlphaComponent(folded ? 0.8 : 0.35).setFill()
            path.fill()
        }
        for placeholder in foldPlaceholderRects(rows: rows) {
            let pill = NSBezierPath(roundedRect: placeholder.rect, xRadius: 4, yRadius: 4)
            textColor.withAlphaComponent(dark ? 0.16 : 0.1).setFill()
            pill.fill()
            textColor.withAlphaComponent(0.3).setStroke()
            pill.lineWidth = 0.75
            pill.stroke()
            let label = "⋯" as NSString
            let attributes: [NSAttributedString.Key: Any] = [
                .font: editorFont,
                .foregroundColor: textColor.withAlphaComponent(0.75)
            ]
            let labelSize = label.size(withAttributes: attributes)
            label.draw(at: NSPoint(
                x: placeholder.rect.midX - labelSize.width / 2,
                y: placeholder.rect.midY - labelSize.height / 2
            ), withAttributes: attributes)
        }
    }

    private func matchesFoldCommandTarget(_ notification: Notification) -> Bool {
        if let requestedWindow = notification.userInfo?[EditorCommandUserInfo.windowNumber] as? Int,
           window?.windowNumber != requestedWindow {
            return false
        }
        if let requestedID = notification.userInfo?[EditorCommandUserInfo.documentID] as? String {
            return requestedID == documentIdentifier
        }
        return Self.activeCanvas(in: window).map { $0 === self } ?? true
    }
}

/// One spell checker tag per open document, so a word ignored in one tab is
/// still reported in the others. Only the most recent tags are kept.
@MainActor
enum SpellDocumentTags {
    private static var tags: [(documentID: UUID, tag: Int)] = []

    static func tag(for documentID: UUID) -> Int {
        if let known = tags.first(where: { $0.documentID == documentID }) { return known.tag }
        if tags.count >= 64 {
            NSSpellChecker.shared.closeSpellDocument(withTag: tags.removeFirst().tag)
        }
        let tag = NSSpellChecker.uniqueSpellDocumentTag()
        tags.append((documentID, tag))
        return tag
    }
}
#endif
