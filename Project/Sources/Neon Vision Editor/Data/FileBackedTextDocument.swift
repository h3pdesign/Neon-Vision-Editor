import Foundation

/// An encoding-aware text document whose unchanged source stays range-backed on disk.
///
/// Edits are represented as small replacement pieces. The original file is never
/// copied into a `String`, and saving streams source and edit pieces to the system
/// replacement directory before atomically replacing the source file.
/// The loader owns this mutable storage exclusively until its prepared index is
/// transferred to the main actor; it must never be accessed concurrently.
nonisolated final class FileBackedTextDocument: EditorDocument, @unchecked Sendable {
    enum Error: Swift.Error, Equatable {
        case unsupportedEncoding
        case invalidRange
        case externalConflict
    }

    private struct Piece: Sendable {
        let sourceOffset: Int?
        let data: Data
        let utf16Length: Int
        let newlineOffsets: [Int]
        /// UTF-16 offsets at scalar boundaries in large UTF-8 pieces, so offset
        /// conversion scans one stride instead of the whole piece prefix.
        var checkpoints = UTF16Checkpoints()

        var length: Int { data.count }

        static func source(_ data: Data, offset: Int, encoding: TextEncodingDescriptor) -> Piece {
            make(data, sourceOffset: offset, encoding: encoding, includesByteOrderMark: offset == 0)
        }

        static func inserted(_ data: Data, encoding: TextEncodingDescriptor) -> Piece {
            make(data, sourceOffset: nil, encoding: encoding, includesByteOrderMark: false)
        }

        private static func make(
            _ data: Data,
            sourceOffset: Int?,
            encoding: TextEncodingDescriptor,
            includesByteOrderMark: Bool
        ) -> Piece {
            return Piece(
                sourceOffset: sourceOffset,
                data: data,
                utf16Length: FileBackedTextDocument.utf16Length(
                    in: data,
                    encoding: encoding,
                    includesByteOrderMark: includesByteOrderMark
                ),
                newlineOffsets: FileBackedTextDocument.newlineOffsets(
                    in: data,
                    encoding: encoding,
                    startingAt: 0,
                    includesByteOrderMark: includesByteOrderMark
                ),
                checkpoints: FileBackedTextDocument.utf16Checkpoints(
                    in: data,
                    encoding: encoding,
                    includesByteOrderMark: includesByteOrderMark
                )
            )
        }
    }

    struct UTF16Checkpoints: Sendable, Equatable {
        var bytes: [Int] = []
        var units: [Int] = []

        var isEmpty: Bool { bytes.isEmpty }
    }

    nonisolated static let utf16CheckpointStride = 64 * 1024

    struct Window: Equatable {
        let text: String
        let startByteOffset: Int
        let lineRange: ClosedRange<Int>
    }

    enum LineEnding: String, Codable, Equatable {
        case lf
        case crlf
        case cr
    }

    /// Codable local-only state for session restoration. Remote documents retain
    /// the existing revision-token transport because this core has no range RPC.
    struct RestoreRecord: Codable, Equatable {
        let fileURL: URL
        let encodingIdentifier: TextEncodingDescriptor.Identifier
        let lineEnding: LineEnding
        let byteCount: Int
        let modificationDate: Date?
        let isRemoteEligible: Bool
    }

    struct SessionState: Codable, Equatable {
        struct Edit: Codable, Equatable {
            let location: Int
            let length: Int
            let replacement: String
        }

        let restoreRecord: RestoreRecord
        let sourceFingerprint: UInt64
        let edits: [Edit]
    }

    let url: URL?
    private var originalData: Data
    private var pieces: [Piece]
    private var lineStarts: [Int]
    private var cachedUTF16Length: Int
    // SwiftUI may read the active text binding several times in one render pass.
    // Keep ordinary in-memory documents materialized so those reads do not
    // repeatedly rebuild and decode the complete piece table. URL-backed
    // excessive files intentionally remain uncached and viewport-bounded.
    private var cachedWholeText: String? = nil
    private var lazyFileHandle: FileHandle?
    private var lazyFileByteCount: Int = 0
    private var lazyIndexedByteOffset: Int = 0
    private(set) var lazyIndexedFingerprint = UInt64(0xcbf29ce484222325)
    private var lazyIndexedUTF16Length: Int = 0
    private var lazyLineStarts: [Int] = [0]
    private var lazyLineUTF16Starts: [Int] = [0]
    private var lazyOffsetCheckpoints: [(byte: Int, utf16: Int)] = [(0, 0)]
    private var lazyEstimatedLineCount = 1
    private var lazyIndexComplete = false

    private var savedFileMetadata: FileMetadata?
    let encodingDescriptor: TextEncodingDescriptor
    private var edits: [SessionState.Edit] = []
    private var dirty = false
    var isDirty: Bool { dirty }
    private var viewportGeneration: UInt64 = 0
    private struct ViewportCacheKey: Equatable {
        let line: Int
        let maximumByteCount: Int
        let maximumLineCount: Int
        let generation: UInt64
    }
    private var cachedViewport: (key: ViewportCacheKey, value: EditorDocumentViewport)?
    private(set) var viewportIndexPreparedOnMainThread: Bool?

    /// The worker owns this copy exclusively. Arrays/Data use value semantics;
    /// the live document and its seekable file handle never cross actors.
    struct SaveSnapshot: Sendable {
        fileprivate let copy: FileBackedTextDocument
        fileprivate let needsSourceRead: Bool
        fileprivate let generation: UInt64
        fileprivate let editCount: Int

        func previewText(maximumByteCount: Int) throws -> String? {
            let sourceByteCount = needsSourceRead ? copy.lazyFileByteCount : copy.byteCount
            guard maximumByteCount > 0, sourceByteCount <= maximumByteCount else { return nil }
            try prepareSourceReadIfNeeded()
            return try copy.text(inByteRange: NSRange(location: 0, length: copy.byteCount))
        }

        func write(to destination: URL? = nil, allowExternalOverwrite: Bool = false) throws -> SaveReceipt {
            try prepareSourceReadIfNeeded()
            if let destination {
                try copy.saveAtomically(to: destination)
                let replacement = try CoordinatedDocumentAccess.read(at: destination) { url in
                    let document = try FileBackedTextDocument(url: url, knownUTF8Encoding: copy.encodingDescriptor)
                    try document.prepareViewportIndex()
                    return document
                }
                guard let metadata = replacement.savedFileMetadata else { throw Error.externalConflict }
                return SaveReceipt(metadata: metadata, generation: generation,
                                   editCount: editCount, replacement: replacement)
            }
            try copy.saveAtomically(allowExternalOverwrite: allowExternalOverwrite)
            guard let metadata = copy.savedFileMetadata else { throw Error.externalConflict }
            return SaveReceipt(metadata: metadata, generation: generation, editCount: editCount, replacement: nil)
        }

        func writeCopy(to destination: URL) throws {
            try prepareSourceReadIfNeeded()
            try copy.saveAtomically(to: destination)
        }

        private func prepareSourceReadIfNeeded() throws {
            if needsSourceRead, let source = copy.url {
                try CoordinatedDocumentAccess.read(at: source) { coordinatedURL in
                    let current = try coordinatedURL.resourceValues(forKeys: [.fileSizeKey, .contentModificationDateKey])
                    guard let expected = copy.savedFileMetadata,
                          current.fileSize == expected.byteCount,
                          current.contentModificationDate == expected.modificationDate else { throw Error.externalConflict }
                    copy.lazyFileHandle = try FileHandle(forReadingFrom: coordinatedURL)
                    try copy.materializeLazyStorageIfNeeded()
                }
            }
        }

    }

    struct SaveReceipt: Sendable {
        fileprivate let metadata: FileMetadata
        fileprivate let generation: UInt64
        fileprivate let editCount: Int
        let replacement: FileBackedTextDocument?
        var modificationDate: Date? { metadata.modificationDate }
        var byteCount: Int { metadata.byteCount }
    }

    private init(saveCopy source: FileBackedTextDocument) {
        url = source.url
        originalData = source.originalData
        pieces = source.pieces
        lineStarts = source.lineStarts
        cachedUTF16Length = source.cachedUTF16Length
        cachedWholeText = source.cachedWholeText
        encodingDescriptor = source.encodingDescriptor
        savedFileMetadata = source.savedFileMetadata
        dirty = source.dirty
        lazyFileByteCount = source.lazyFileByteCount
    }

    func makeSaveSnapshot() -> SaveSnapshot {
        SaveSnapshot(copy: FileBackedTextDocument(saveCopy: self), needsSourceRead: lazyFileHandle != nil,
                     generation: viewportGeneration, editCount: edits.count)
    }

    /// Frozen value-semantic state; every read creates a worker-owned backend
    /// and opens its own handle inside file coordination. No live storage is
    /// accessed from the worker, even if typing/save overlaps this request.
    private struct ViewportSnapshot: Sendable {
        let url: URL?
        let originalData: Data
        let pieces: [Piece]
        let lineStarts: [Int]
        let utf16Length: Int
        let encoding: TextEncodingDescriptor
        let metadata: FileMetadata?
        let generation: UInt64
        let isLazy: Bool
        let byteCount: Int
        let indexedByteOffset: Int
        let indexedFingerprint: UInt64
        let indexedUTF16Length: Int
        let lazyLineStarts: [Int]
        let lazyLineUTF16Starts: [Int]
        let checkpoints: [(byte: Int, utf16: Int)]
        let estimatedLineCount: Int
        let indexComplete: Bool
    }

    private init(viewportSnapshot state: ViewportSnapshot) {
        url = state.url
        originalData = state.originalData
        pieces = state.pieces
        lineStarts = state.lineStarts
        cachedUTF16Length = state.utf16Length
        encodingDescriptor = state.encoding
        savedFileMetadata = state.metadata
        viewportGeneration = state.generation
        lazyFileByteCount = state.byteCount
        lazyIndexedByteOffset = state.indexedByteOffset
        lazyIndexedFingerprint = state.indexedFingerprint
        lazyIndexedUTF16Length = state.indexedUTF16Length
        lazyLineStarts = state.lazyLineStarts
        lazyLineUTF16Starts = state.lazyLineUTF16Starts
        lazyOffsetCheckpoints = state.checkpoints
        lazyEstimatedLineCount = state.estimatedLineCount
        lazyIndexComplete = state.indexComplete
    }

    func makeViewportReader() -> EditorDocumentViewportReader? {
        let state = ViewportSnapshot(
            url: url, originalData: originalData, pieces: pieces, lineStarts: lineStarts,
            utf16Length: cachedUTF16Length, encoding: encodingDescriptor,
            metadata: savedFileMetadata, generation: viewportGeneration,
            isLazy: lazyFileHandle != nil, byteCount: lazyFileByteCount,
            indexedByteOffset: lazyIndexedByteOffset, indexedFingerprint: lazyIndexedFingerprint,
            indexedUTF16Length: lazyIndexedUTF16Length,
            lazyLineStarts: lazyLineStarts, lazyLineUTF16Starts: lazyLineUTF16Starts,
            checkpoints: lazyOffsetCheckpoints, estimatedLineCount: lazyEstimatedLineCount,
            indexComplete: lazyIndexComplete
        )
        return EditorDocumentViewportReader { offset, bytes, lines in
            try Task.checkCancellation()
            let copy = FileBackedTextDocument(viewportSnapshot: state)
            func read() throws -> EditorDocumentViewport {
                try Task.checkCancellation()
                let result = try offset == 0
                    ? copy.viewport(aroundLine: 0, maximumByteCount: bytes, maximumLineCount: lines)
                    : copy.viewport(containingUTF16Offset: offset, maximumByteCount: bytes, maximumLineCount: lines)
                try Task.checkCancellation()
                return result
            }
            guard let url = state.url else { return try read() }
            return try CoordinatedDocumentAccess.read(at: url) { coordinatedURL in
                guard let expected = state.metadata else { throw Error.externalConflict }
                let current = try Self.validateViewportSource(
                    at: coordinatedURL, metadata: expected,
                    indexedByteCount: state.isLazy ? state.indexedByteOffset : expected.byteCount,
                    indexedFingerprint: state.isLazy ? state.indexedFingerprint : expected.fingerprint
                )
                if state.isLazy { copy.lazyFileHandle = try FileHandle(forReadingFrom: coordinatedURL) }
                defer { try? copy.lazyFileHandle?.close() }
                // Preserve lazyWindow's prepared-index invariant. A backend
                // not yet prepared by the loader is indexed only on this
                // worker-owned copy, never on the live main-actor storage.
                if state.isLazy && !state.indexComplete { try copy.prepareViewportIndex() }
                let result = try read()
                // Catch a non-coordinating local writer changing the version
                // during the read/index pass, before installing its result.
                guard try Self.fileMetadata(at: coordinatedURL, fingerprint: 0) == current else {
                    throw Error.externalConflict
                }
                return result
            }
        }
    }

    /// Called on the live document's owner after the worker completes. Newer
    /// edits remain dirty and their recovery log is relative to the saved copy.
    func acceptSave(_ receipt: SaveReceipt) {
        savedFileMetadata = receipt.metadata
        edits.removeFirst(min(receipt.editCount, edits.count))
        dirty = viewportGeneration != receipt.generation
    }

    convenience init(url: URL) throws {
        let prefix = try Self.readPrefix(from: url, maximumByteCount: 64 * 1024)
        let byteCount = try url.resourceValues(forKeys: [.fileSizeKey]).fileSize ?? prefix.count
        let prefixDescriptor = Self.boundedEncoding(from: prefix, allowsIncompleteUTF8Sequence: byteCount > prefix.count)
        if let prefixDescriptor {
            if !prefixDescriptor.supportsBoundedStorage {
                // The byte-indexed editor supports UTF-8, UTF-16 and the
                // established single-byte encodings, not arbitrary native
                // multibyte/stateful codecs. The regular editor handles these.
                throw Error.unsupportedEncoding
            }
            let values = try url.resourceValues(forKeys: [.fileSizeKey])
            guard let byteCount = values.fileSize, byteCount >= 0 else { throw Error.invalidRange }
            try self.init(lazyURL: url, encoding: prefixDescriptor, byteCount: byteCount)
            return
        }
        try self.init(eagerURL: url)
    }

    private init(eagerURL url: URL) throws {
        let data = try Data(contentsOf: url, options: [.alwaysMapped])
        let descriptor = Self.detectEncoding(in: data)
        guard descriptor.decode(data) != nil else {
            throw Error.unsupportedEncoding
        }
        self.url = url
        self.originalData = data
        self.pieces = [.source(data, offset: 0, encoding: descriptor)]
        self.lineStarts = Self.lineStarts(in: data, encoding: descriptor)
        self.cachedUTF16Length = descriptor.decode(data)?.utf16.count ?? 0
        self.lazyFileHandle = nil

        self.savedFileMetadata = try Self.fileMetadata(at: url, fingerprint: Self.fingerprint(of: data))
        self.encodingDescriptor = descriptor
    }

    /// Opens a UTF-8 local source without producing a whole-document `String`.
    /// Callers may use this only after bounded encoding detection selected UTF-8.
    convenience init(url: URL, knownUTF8Encoding encoding: TextEncodingDescriptor) throws {
        guard encoding.identifier == .utf8 || encoding.identifier == .utf8WithBOM else {
            throw Error.unsupportedEncoding
        }
        let values = try url.resourceValues(forKeys: [.fileSizeKey])
        guard let byteCount = values.fileSize, byteCount >= 0 else { throw Error.invalidRange }
        try self.init(lazyURL: url, encoding: encoding, byteCount: byteCount)
    }

    convenience init(url: URL, knownEncoding encoding: TextEncodingDescriptor) throws {
        let values = try url.resourceValues(forKeys: [.fileSizeKey])
        guard let byteCount = values.fileSize, byteCount >= 0 else { throw Error.invalidRange }
        try self.init(lazyURL: url, encoding: encoding, byteCount: byteCount)
    }


    private init(lazyURL url: URL, encoding: TextEncodingDescriptor, byteCount: Int) throws {
        guard encoding.supportsBoundedStorage else { throw Error.unsupportedEncoding }
        let handle = try FileHandle(forReadingFrom: url)
        let prefixByteCount = min(byteCount, 256 * 1024)
        let rawPrefix = try handle.read(upToCount: prefixByteCount) ?? Data()
        try? handle.close()
        let prefixEnd = Self.completeSegmentLength(in: rawPrefix, encoding: encoding, isFinal: rawPrefix.count >= byteCount)
        guard prefixEnd > 0 || byteCount == 0 else { throw Error.unsupportedEncoding }
        let prefixData = Data(rawPrefix.prefix(prefixEnd))
        let prefixIndex = try Self.indexSegment(in: prefixData, baseByteOffset: 0, encoding: encoding, atDocumentStart: true)
        self.url = url
        self.originalData = Data()
        self.pieces = []
        self.lineStarts = prefixIndex.lineStarts
        self.cachedUTF16Length = prefixIndex.utf16Length
        self.lazyFileHandle = try FileHandle(forReadingFrom: url)
        self.lazyFileByteCount = byteCount
        self.lazyIndexedByteOffset = prefixData.count
        self.lazyIndexedFingerprint = prefixIndex.fingerprint
        self.lazyIndexedUTF16Length = prefixIndex.utf16Length
        self.lazyOffsetCheckpoints.append((prefixData.count, prefixIndex.utf16Length))
        self.lazyLineStarts = prefixIndex.lineStarts
        self.lazyLineUTF16Starts = prefixIndex.lineUTF16Starts
        self.lazyEstimatedLineCount = max(1, Int(Double(prefixIndex.lineStarts.count) * Double(byteCount) / Double(max(1, prefixData.count))))
        self.lazyIndexComplete = prefixData.count >= byteCount
        self.encodingDescriptor = encoding
        self.savedFileMetadata = try? Self.fileMetadata(at: url, fingerprint: 0)
    }

    private init(
        url: URL,
        mappedData: Data,
        encoding: TextEncodingDescriptor,
        utf16Length: Int,
        lineStarts: [Int],
        newlineOffsets: [Int],
        fingerprint: UInt64
    ) {
        self.url = url
        self.originalData = mappedData
        self.pieces = [Piece(
            sourceOffset: 0,
            data: mappedData,
            utf16Length: utf16Length,
            newlineOffsets: newlineOffsets,
            checkpoints: Self.utf16Checkpoints(in: mappedData, encoding: encoding, includesByteOrderMark: true)
        )]
        self.lineStarts = lineStarts
        self.cachedUTF16Length = utf16Length
        self.lazyFileHandle = nil

        self.savedFileMetadata = try? Self.fileMetadata(at: url, fingerprint: fingerprint)
        self.encodingDescriptor = encoding
    }

    init(content: String, encoding: TextEncodingDescriptor = .utf8) {
        // Editing coordinates use our supported byte-indexed representation;
        // TabData retains the original native encoding separately for saving.
        let encoding = encoding.supportsBoundedStorage ? encoding : .utf8
        let data = encoding.encodedData(for: content) ?? Data(content.utf8)
        self.url = nil
        self.originalData = data
        self.pieces = [.source(data, offset: 0, encoding: encoding)]
        self.lineStarts = Self.lineStarts(in: data, encoding: encoding)
        self.cachedUTF16Length = content.utf16.count
        self.cachedWholeText = content
        self.lazyFileHandle = nil

        self.savedFileMetadata = nil
        self.encodingDescriptor = encoding
    }

    convenience init(restoring state: SessionState) throws {
        try self.init(url: state.restoreRecord.fileURL)
        try materializeLazyStorageIfNeeded()
        guard let savedFileMetadata,
              savedFileMetadata.byteCount == state.restoreRecord.byteCount,
              savedFileMetadata.modificationDate == state.restoreRecord.modificationDate,
              savedFileMetadata.fingerprint == state.sourceFingerprint else {
            throw Error.externalConflict
        }
        for edit in state.edits {
            try replace(byteRange: NSRange(location: edit.location, length: edit.length), with: edit.replacement)
        }
    }

    var byteCount: Int { lazyFileHandle == nil ? pieces.reduce(0) { $0 + $1.length } : lazyFileByteCount }
    var utf16Length: Int { lazyFileHandle == nil ? cachedUTF16Length : max(cachedUTF16Length, lazyIndexedUTF16Length) }
    var lineCount: Int { lazyFileHandle == nil ? lineStarts.count : (lazyIndexComplete ? lazyLineStarts.count : max(lazyEstimatedLineCount, lazyLineStarts.count)) }
    var storageKind: EditorDocumentStorageKind { .fileBacked }
    var supportsBoundedWindows: Bool { true }
    var isViewportIndexReady: Bool { lazyFileHandle == nil || lazyIndexComplete }

    func position(atUTF16Offset offset: Int) throws -> (line: Int, column: Int) {
        if lazyFileHandle != nil {
            if !lazyIndexComplete { try prepareViewportIndex() }
            guard offset >= 0, offset <= utf16Length else { throw Error.invalidRange }
            var low = 0
            var high = lazyLineUTF16Starts.count
            while low < high {
                let middle = (low + high) / 2
                if lazyLineUTF16Starts[middle] <= offset { low = middle + 1 } else { high = middle }
            }
            let line = max(0, low - 1)
            return (line, offset - lazyLineUTF16Starts[line])
        }
        guard offset >= 0, offset <= utf16Length,
              let byte = byteOffset(forUTF16Offset: offset) else { throw Error.invalidRange }
        let line = max(0, firstLineStart(after: byte) - 1)
        return (line, offset - utf16Offset(atByteOffset: lineStarts[line]))
    }


    func viewport(aroundLine line: Int, maximumByteCount: Int, maximumLineCount: Int = .max) throws -> EditorDocumentViewport {
        let key = ViewportCacheKey(
            line: line,
            maximumByteCount: maximumByteCount,
            maximumLineCount: maximumLineCount,
            generation: viewportGeneration
        )
        if let cachedViewport, cachedViewport.key == key {
            return cachedViewport.value
        }
        let result: EditorDocumentViewport
        if lazyFileHandle != nil {
            let window = try lazyWindow(aroundLine: line, maximumByteCount: maximumByteCount, maximumLineCount: maximumLineCount)
            result = EditorDocumentViewport(text: window.text, startByteOffset: window.startByteOffset, startUTF16Offset: window.startUTF16Offset, lineRange: window.lineRange, generation: viewportGeneration)
        } else {
            let window = try self.window(aroundLine: line, maximumByteCount: maximumByteCount, maximumLineCount: maximumLineCount)
            result = EditorDocumentViewport(
                text: window.text,
                startByteOffset: window.startByteOffset,
                startUTF16Offset: utf16Offset(atByteOffset: window.startByteOffset),
                lineRange: window.lineRange,
                generation: viewportGeneration
            )
        }
        cachedViewport = (key, result)
        return result
    }

    /// Retains line-based windows normally, but includes offsets inside lines
    /// larger than the byte budget without materializing the complete line.
    func viewport(containingUTF16Offset offset: Int, maximumByteCount: Int, maximumLineCount: Int) throws -> EditorDocumentViewport {
        guard maximumByteCount >= 8, maximumLineCount > 0 else { throw Error.invalidRange }
        let position = try position(atUTF16Offset: offset)
        let normal = try viewport(aroundLine: position.line, maximumByteCount: maximumByteCount, maximumLineCount: maximumLineCount)
        if offset >= normal.startUTF16Offset && offset <= normal.startUTF16Offset + normal.text.utf16.count {
            return normal
        }
        // Four bytes per UTF-16 unit is a conservative bound for every
        // supported storage encoding. Offsets are rounded to scalar boundaries.
        let units = maximumByteCount / 4
        let requestedStart = max(offset - position.column, offset - units / 2)
        let requestedEnd = min(utf16Length, requestedStart + units)
        func byteOffset(_ target: Int) throws -> Int {
            if lazyFileHandle != nil { return try lazyByteOffset(forUTF16Offset: target) }
            guard let byte = self.byteOffset(forUTF16Offset: target) else { throw Error.invalidRange }
            return byte
        }
        let start = try byteOffset(requestedStart)
        let starts = lazyFileHandle == nil ? lineStarts : lazyLineStarts
        let lineEnd = position.line + 1 < starts.count ? starts[position.line + 1] : byteCount
        let end = min(try byteOffset(requestedEnd), lineEnd)
        // A split surrogate maps to the same byte as its preceding UTF-16
        // unit. Correct that one-unit rounding without decoding the long prefix.
        let splitsSurrogate = try requestedStart > 0 && byteOffset(requestedStart - 1) == start
        let startUTF16 = requestedStart - (splitsSurrogate ? 1 : 0)
        let raw = try lazyFileHandle == nil
            ? data(inByteRange: NSRange(location: start, length: end - start))
            : lazyRead(NSRange(location: start, length: end - start))
        guard let text = decode(raw, beginsAtDocumentStart: start == 0),
              offset >= startUTF16, offset <= startUTF16 + text.utf16.count else { throw Error.invalidRange }
        let firstColumn = position.column - (offset - startUTF16)
        return EditorDocumentViewport(text: text, startByteOffset: start, startUTF16Offset: startUTF16,
                                      lineRange: position.line...position.line, generation: viewportGeneration,
                                      startColumnUTF16: firstColumn)
    }

    /// Completes the lazy line index before this document reaches the editor.
    /// Viewport reloads then only perform their bounded read/decode work.
    func prepareViewportIndex() throws {
        guard lazyFileHandle != nil else { return }
        viewportIndexPreparedOnMainThread = Thread.isMainThread
        while !lazyIndexComplete {
            try Task.checkCancellation()
            try extendLazyIndex(throughByte: min(lazyFileByteCount, lazyIndexedByteOffset + 256 * 1024))
        }
    }

    func replace(
        in viewport: EditorDocumentViewport,
        utf16Range: NSRange,
        with replacement: String
    ) throws {
        guard viewport.generation == viewportGeneration else { throw Error.invalidRange }
        try replace(
            in: Window(
                text: viewport.text,
                startByteOffset: viewport.startByteOffset,
                lineRange: viewport.lineRange
            ),
            utf16Range: utf16Range,
            with: replacement
        )
    }


    func string() -> String {
        if url == nil, let cachedWholeText {
            return cachedWholeText
        }
        try? materializeLazyStorageIfNeeded()
        let materialized = (try? text(inByteRange: NSRange(location: 0, length: byteCount))) ?? ""
        if url == nil {
            cachedWholeText = materialized
        }
        return materialized
    }

    func text(inUTF16Range range: NSRange) throws -> String {
        guard range.location >= 0, range.length >= 0,
              range.location <= utf16Length,
              range.location + range.length <= utf16Length else {
            throw Error.invalidRange
        }
        guard range.length > 0 else { return "" }

        if lazyFileHandle != nil {
            guard lazyIndexComplete else { throw Error.invalidRange }
            let startLine = lazyLineIndex(forUTF16Offset: range.location)
            let endLine = lazyLineIndex(forUTF16Offset: range.location + range.length)
            let startByte = lazyLineStarts[startLine]
            let endByte = endLine + 1 < lazyLineStarts.count
                ? lazyLineStarts[endLine + 1]
                : lazyFileByteCount
            let raw = try lazyRead(NSRange(location: startByte, length: max(0, endByte - startByte)))
            guard let decoded = decode(raw, beginsAtDocumentStart: startByte == 0) else {
                throw Error.unsupportedEncoding
            }
            let localLocation = range.location - lazyLineUTF16Starts[startLine]
            let source = decoded as NSString
            guard localLocation >= 0, localLocation + range.length <= source.length else {
                throw Error.invalidRange
            }
            return source.substring(with: NSRange(location: localLocation, length: range.length))
        }

        guard let start = byteOffset(forUTF16Offset: range.location),
              let end = byteOffset(forUTF16Offset: range.location + range.length),
              end >= start else {
            throw Error.invalidRange
        }
        return try text(inByteRange: NSRange(location: start, length: end - start))
    }

    func replace(range: NSRange, with replacement: String) throws {
        try replace(utf16Range: range, with: replacement)
    }

    func replace(utf16Range range: NSRange, with replacement: String) throws {
        try materializeLazyStorageIfNeeded()
        let cachedSource = cachedWholeText
        let normalizedReplacement = Self.normalizedLineEndings(in: replacement, to: lineEnding)
        guard let start = byteOffset(forUTF16Offset: range.location),
              let end = byteOffset(forUTF16Offset: range.location + range.length),
              end >= start else { throw Error.invalidRange }
        try replace(byteRange: NSRange(location: start, length: end - start), with: replacement)
        if let cachedSource,
           range.location >= 0,
           range.length >= 0,
           NSMaxRange(range) <= (cachedSource as NSString).length {
            cachedWholeText = (cachedSource as NSString).replacingCharacters(
                in: range,
                with: normalizedReplacement
            )
        }
    }

    func replaceAll(with text: String) throws {
        try materializeLazyStorageIfNeeded()
        let normalizedText = Self.normalizedLineEndings(in: text, to: lineEnding)
        let bomLength = Self.byteOrderMarkLength(for: encodingDescriptor)
        try replace(
            byteRange: NSRange(location: bomLength, length: max(0, byteCount - bomLength)),
            with: text
        )
        if url == nil {
            cachedWholeText = normalizedText
        }
    }

    func markClean() { dirty = false }
    var restoreRecord: RestoreRecord {
        try? materializeLazyStorageIfNeeded()
        return RestoreRecord(
            fileURL: url!,
            encodingIdentifier: encodingDescriptor.identifier,
            lineEnding: lineEnding,
            byteCount: savedFileMetadata!.byteCount,
            modificationDate: savedFileMetadata!.modificationDate,
            isRemoteEligible: false
        )
    }

    var sessionState: SessionState {
        try? materializeLazyStorageIfNeeded()
        return SessionState(
            restoreRecord: restoreRecord,
            sourceFingerprint: savedFileMetadata!.fingerprint,
            edits: edits
        )
    }

    private var lineEnding: LineEnding {
        try? materializeLazyStorageIfNeeded()
        return Self.lineEnding(in: originalData, encoding: encodingDescriptor)
    }

    func text(inLines lines: ClosedRange<Int>) throws -> String {
        if lazyFileHandle != nil {
            try extendLazyIndex(throughLine: max(0, lines.upperBound))
            guard lines.lowerBound >= 0, lines.upperBound < lazyLineStarts.count else {
                throw Error.invalidRange
            }
            let start = lazyLineStarts[lines.lowerBound]
            let end = lines.upperBound + 1 < lazyLineStarts.count
                ? lazyLineStarts[lines.upperBound + 1]
                : lazyFileByteCount
            return try text(inByteRange: NSRange(location: start, length: end - start))
        }
        guard lines.lowerBound >= 0, lines.upperBound < lineStarts.count else {
            throw Error.invalidRange
        }
        let start = lineStarts[lines.lowerBound]
        let end = lines.upperBound + 1 < lineStarts.count
            ? lineStarts[lines.upperBound + 1]
            : byteCount
        return try text(inByteRange: NSRange(location: start, length: end - start))
    }

    func text(inByteRange range: NSRange) throws -> String {
        if lazyFileHandle != nil {
            let data = try lazyRead(range)
            guard let text = decode(data, beginsAtDocumentStart: range.location == 0) else { throw Error.unsupportedEncoding }
            return text
        }
        let data = try data(inByteRange: range)
        guard let text = decode(data, beginsAtDocumentStart: range.location == 0) else {
            throw Error.unsupportedEncoding
        }
        return text
    }

    func textChunk(startByteOffset: Int, maximumByteCount: Int) throws -> (text: String, byteCount: Int) {
        let total = lazyFileHandle != nil ? lazyFileByteCount : byteCount
        guard startByteOffset >= 0, startByteOffset <= total, maximumByteCount > 0 else { throw Error.invalidRange }
        let length = min(maximumByteCount, total - startByteOffset)
        let range = NSRange(location: startByteOffset, length: length)
        let raw = try lazyFileHandle != nil ? lazyRead(range) : data(inByteRange: range)
        let completeLength = Self.completeSegmentLength(in: raw, encoding: encodingDescriptor,
            isFinal: startByteOffset + length == total, atDocumentStart: startByteOffset == 0, prefersLineBoundary: false)
        guard let text = decode(Data(raw.prefix(completeLength)), beginsAtDocumentStart: startByteOffset == 0) else {
            throw Error.unsupportedEncoding
        }
        return (text, completeLength)
    }

    func window(aroundLine requestedLine: Int, maximumByteCount: Int, maximumLineCount: Int = .max) throws -> Window {
        if lazyFileHandle != nil {
            let result = try lazyWindow(aroundLine: requestedLine, maximumByteCount: maximumByteCount, maximumLineCount: maximumLineCount)
            return Window(text: result.text, startByteOffset: result.startByteOffset, lineRange: result.lineRange)
        }
        guard maximumByteCount > 0, maximumLineCount > 0, !lineStarts.isEmpty else { throw Error.invalidRange }
        let centerLine = min(max(0, requestedLine), lineStarts.count - 1)
        var firstLine = centerLine
        var lastLine = centerLine
        var start = lineStarts[centerLine]
        var end = centerLine + 1 < lineStarts.count
            ? lineStarts[centerLine + 1]
            : byteCount

        end = min(end, start + maximumByteCount)

        // Reserve forward context for the visible rows after the scroll anchor.
        // Consuming the entire budget on preceding lines leaves prefetched
        // anchors above the viewport with nothing available to draw below them.
        while firstLine > 0 && lastLine - firstLine + 1 < max(1, maximumLineCount / 2) {
            let candidateStart = lineStarts[firstLine - 1]
            guard end - candidateStart <= maximumByteCount / 2 else { break }
            firstLine -= 1
            start = candidateStart
        }
        while lastLine + 1 < lineStarts.count && lastLine - firstLine + 1 < maximumLineCount {
            let candidateEnd = lastLine + 2 < lineStarts.count
                ? lineStarts[lastLine + 2]
                : byteCount
            guard candidateEnd - start <= maximumByteCount else { break }
            lastLine += 1
            end = candidateEnd
        }
        let rawData = try data(inByteRange: NSRange(location: start, length: end - start))
        let length = Self.completeSegmentLength(in: rawData, encoding: encodingDescriptor,
            isFinal: end == byteCount, atDocumentStart: start == 0, prefersLineBoundary: false)
        guard let text = decode(Data(rawData.prefix(length)), beginsAtDocumentStart: start == 0) else { throw Error.unsupportedEncoding }
        return Window(text: text, startByteOffset: start, lineRange: firstLine...lastLine)
    }

    private func lazyWindow(aroundLine requestedLine: Int, maximumByteCount: Int, maximumLineCount: Int) throws -> (text: String, startByteOffset: Int, startUTF16Offset: Int, lineRange: ClosedRange<Int>) {
        guard maximumByteCount > 0, maximumLineCount > 0 else { throw Error.invalidRange }
        // Activation completes this index before the document can reach the
        // virtual editor. Never revive the former on-scroll indexing fallback.
        guard lazyIndexComplete else { throw Error.invalidRange }
        let center = min(max(0, requestedLine), max(0, lazyLineStarts.count - 1))
        var first = center
        var last = center
        var start = lazyLineStarts[center]
        let lineLimit = center + min(maximumLineCount, lazyLineStarts.count - center)
        var end = min(lineLimit < lazyLineStarts.count ? lazyLineStarts[lineLimit] : lazyFileByteCount, start + maximumByteCount)
        while last + 1 < lazyLineStarts.count && lazyLineStarts[last + 1] < end { last += 1 }
        while first > 0 && last - first + 1 < maximumLineCount && end - lazyLineStarts[first - 1] <= maximumByteCount { first -= 1; start = lazyLineStarts[first] }
        let rawData = try lazyRead(NSRange(location: start, length: end - start))
        let length = Self.completeSegmentLength(in: rawData, encoding: encodingDescriptor,
            isFinal: end == lazyFileByteCount, atDocumentStart: start == 0, prefersLineBoundary: false)
        end = start + length
        last = center
        while last + 1 < lazyLineStarts.count && lazyLineStarts[last + 1] < end { last += 1 }
        guard let text = decode(Data(rawData.prefix(length)), beginsAtDocumentStart: start == 0) else { throw Error.unsupportedEncoding }
        return (text, start, lazyUTF16Offset(atByteOffset: start), first...max(first, last))
    }

    private func extendLazyIndex(throughLine targetLine: Int) throws {
        while !lazyIndexComplete && lazyLineStarts.count <= targetLine {
            try extendLazyIndex(throughByte: min(lazyFileByteCount, lazyIndexedByteOffset + 256 * 1024))
        }
    }

    private func extendLazyIndex(throughByte targetByte: Int) throws {
        guard !lazyIndexComplete, let handle = lazyFileHandle else { return }
        let end = min(lazyFileByteCount, max(targetByte, lazyIndexedByteOffset))
        guard end > lazyIndexedByteOffset else { lazyIndexComplete = end >= lazyFileByteCount; return }
        try handle.seek(toOffset: UInt64(lazyIndexedByteOffset))
        let data = try handle.read(upToCount: min(end - lazyIndexedByteOffset + 4, lazyFileByteCount - lazyIndexedByteOffset)) ?? Data()
        let base = lazyIndexedByteOffset
        let validLength = Self.completeSegmentLength(
            in: data,
            encoding: encodingDescriptor,
            isFinal: lazyIndexedByteOffset + data.count >= lazyFileByteCount,
            atDocumentStart: base == 0
        )
        guard validLength > 0 else { throw Error.unsupportedEncoding }
        let validData = Data(data.prefix(validLength))
        let index = try Self.indexSegment(in: validData, baseByteOffset: base, encoding: encodingDescriptor,
                                         atDocumentStart: base == 0, fingerprintSeed: lazyIndexedFingerprint)
        for offset in index.lineStarts.dropFirst() { lazyLineStarts.append(offset) }
        for offset in index.lineUTF16Starts.dropFirst() { lazyLineUTF16Starts.append(lazyIndexedUTF16Length + offset) }
        lazyIndexedUTF16Length += index.utf16Length
        lazyIndexedByteOffset = base + validData.count
        lazyIndexedFingerprint = index.fingerprint
        lazyOffsetCheckpoints.append((lazyIndexedByteOffset, lazyIndexedUTF16Length))
        lazyIndexComplete = lazyIndexedByteOffset >= lazyFileByteCount
        if lazyIndexComplete { cachedUTF16Length = lazyIndexedUTF16Length }
    }

    private func lazyRead(_ range: NSRange) throws -> Data {
        guard range.location >= 0, range.length >= 0, range.location + range.length <= lazyFileByteCount,
              let handle = lazyFileHandle else { throw Error.invalidRange }
        try handle.seek(toOffset: UInt64(range.location))
        return try handle.read(upToCount: range.length) ?? Data()
    }

    private func lazyUTF16Offset(atByteOffset target: Int) -> Int {
        if target <= 0 { return 0 }
        let checkpoint = lazyCheckpoint { $0.byte <= target }
        guard target > checkpoint.byte else { return checkpoint.utf16 }
        guard let data = try? lazyRead(NSRange(location: checkpoint.byte, length: target - checkpoint.byte)),
              let text = decode(data, beginsAtDocumentStart: checkpoint.byte == 0) else { return checkpoint.utf16 }
        return checkpoint.utf16 + text.utf16.count
    }

    private func lazyCheckpoint(_ precedes: ((byte: Int, utf16: Int)) -> Bool) -> (byte: Int, utf16: Int) {
        var low = 0
        var high = lazyOffsetCheckpoints.count
        while low < high {
            let middle = (low + high) / 2
            if precedes(lazyOffsetCheckpoints[middle]) { low = middle + 1 } else { high = middle }
        }
        return lazyOffsetCheckpoints[max(0, low - 1)]
    }

    private func lazyByteOffset(forUTF16Offset target: Int) throws -> Int {
        guard lazyIndexComplete, target >= 0, target <= lazyIndexedUTF16Length else { throw Error.invalidRange }
        let checkpoint = lazyCheckpoint { $0.utf16 <= target }
        if target == checkpoint.utf16 { return checkpoint.byte }
        let nextByte = lazyOffsetCheckpoints.first { $0.byte > checkpoint.byte }?.byte ?? lazyFileByteCount
        let data = try lazyRead(NSRange(location: checkpoint.byte, length: nextByte - checkpoint.byte))
        return checkpoint.byte + Self.byteOffset(forUTF16Offset: target - checkpoint.utf16, in: data,
                                                 encoding: encodingDescriptor, includesByteOrderMark: checkpoint.byte == 0)
    }

    private func lazyLineIndex(forUTF16Offset target: Int) -> Int {
        var low = 0
        var high = lazyLineUTF16Starts.count
        while low < high {
            let middle = (low + high) / 2
            if lazyLineUTF16Starts[middle] <= target {
                low = middle + 1
            } else {
                high = middle
            }
        }
        return min(max(0, low - 1), max(0, lazyLineUTF16Starts.count - 1))
    }

    func replace(in window: Window, utf16Range range: NSRange, with replacement: String) throws {
        try materializeLazyStorageIfNeeded()
        let windowUTF16Length = (window.text as NSString).length
        guard range.location >= 0, range.length >= 0,
              range.location + range.length <= windowUTF16Length else {
            throw Error.invalidRange
        }
        let prefix = (window.text as NSString).substring(to: range.location)
        let selected = (window.text as NSString).substring(with: range)
        guard let prefixData = data(for: prefix, includesByteOrderMark: false),
              let selectedData = data(for: selected, includesByteOrderMark: false) else {
            throw Error.unsupportedEncoding
        }
        let documentStartAdjustment = window.startByteOffset == 0
            ? Self.byteOrderMarkLength(for: encodingDescriptor)
            : 0
        try replace(
            byteRange: NSRange(
                location: window.startByteOffset + documentStartAdjustment + prefixData.count,
                length: selectedData.count
            ),
            with: replacement
        )
    }

    func replace(byteRange rawRange: NSRange, with replacement: String) throws {
        try materializeLazyStorageIfNeeded()
        let total = byteCount
        guard rawRange.location >= 0, rawRange.length >= 0,
              rawRange.location <= total, rawRange.location + rawRange.length <= total else {
            throw Error.invalidRange
        }
        let normalizedReplacement = Self.normalizedLineEndings(in: replacement, to: lineEnding)
        guard let replacementData = data(for: normalizedReplacement, includesByteOrderMark: false) else {
            throw Error.unsupportedEncoding
        }
        let removedUTF16Length = (try? text(inByteRange: rawRange).utf16.count) ?? 0
        var result: [Piece] = []
        var cursor = 0
        let replacementStart = rawRange.location
        let replacementEnd = rawRange.location + rawRange.length
        var inserted = false

        for piece in pieces {
            let pieceStart = cursor
            let pieceEnd = cursor + piece.length
            defer { cursor = pieceEnd }
            if pieceEnd <= replacementStart || pieceStart >= replacementEnd {
                if !inserted, pieceStart >= replacementEnd {
                    if !replacementData.isEmpty { result.append(.inserted(replacementData, encoding: encodingDescriptor)) }
                    inserted = true
                }
                result.append(piece)
                continue
            }
            if replacementStart > pieceStart {
                result.append(slice(piece, 0..<(replacementStart - pieceStart)))
            }
            if !inserted {
                if !replacementData.isEmpty { result.append(.inserted(replacementData, encoding: encodingDescriptor)) }
                inserted = true
            }
            if replacementEnd < pieceEnd {
                result.append(slice(piece, (replacementEnd - pieceStart)..<piece.length))
            }
        }
        if !inserted, !replacementData.isEmpty {
            result.append(.inserted(replacementData, encoding: encodingDescriptor))
        }
        pieces = result
        let insertedUTF16Length = normalizedReplacement.utf16.count
        cachedUTF16Length += insertedUTF16Length - removedUTF16Length
        updateLineStarts(replacingByteRange: rawRange, with: replacementData)
        edits.append(.init(location: rawRange.location, length: rawRange.length, replacement: replacement))
        dirty = true
        viewportGeneration &+= 1
        cachedWholeText = nil
    }

    func saveAtomically(allowExternalOverwrite: Bool = false) throws {
        guard dirty else { return }
        guard let url, savedFileMetadata != nil else { throw Error.externalConflict }
        try CoordinatedDocumentAccess.write(at: url) { coordinatedURL in
            try saveCoordinated(at: coordinatedURL, allowExternalOverwrite: allowExternalOverwrite)
        }
    }

    private func saveCoordinated(at url: URL, allowExternalOverwrite: Bool) throws {
        let didAccess = url.startAccessingSecurityScopedResource()
        defer { if didAccess { url.stopAccessingSecurityScopedResource() } }
        try materializeLazyStorageIfNeeded()
        guard allowExternalOverwrite || !hasExternalConflict(at: url) else { throw Error.externalConflict }
        let replacementDirectory = try FileManager.default.url(
            for: .itemReplacementDirectory, in: .userDomainMask, appropriateFor: url, create: true)
        defer { try? FileManager.default.removeItem(at: replacementDirectory) }
        let temporaryURL = replacementDirectory.appendingPathComponent(url.lastPathComponent)
        try Data().write(to: temporaryURL, options: .withoutOverwriting)
        let output = try FileHandle(forWritingTo: temporaryURL)
        do {
            for piece in pieces {
                try output.write(contentsOf: piece.data)
            }
            try output.synchronize()
            try output.close()
            try CoordinatedDocumentAccess.preserveRecovery(from: temporaryURL, for: url)
            _ = try FileManager.default.replaceItemAt(url, withItemAt: temporaryURL)
            lineStarts = lineStartsFromPieceMetadata()
            let savedData = try Data(contentsOf: url, options: [.alwaysMapped])
            self.savedFileMetadata = try Self.fileMetadata(at: url, fingerprint: Self.fingerprint(of: savedData))
            dirty = false
            edits.removeAll(keepingCapacity: true)
        } catch {
            try? output.close()
            try? FileManager.default.removeItem(at: temporaryURL)
            throw error
        }
    }

    /// Streams the existing piece table to a new destination without creating
    /// a whole-document string. Transcoding and normalization are intentionally
    /// unavailable on this virtual-document path.
    func saveAtomically(to destinationURL: URL) throws {
        try CoordinatedDocumentAccess.write(at: destinationURL) { coordinatedURL in
            try saveCoordinated(to: coordinatedURL)
        }
    }

    private func saveCoordinated(to destinationURL: URL) throws {
        let didAccess = destinationURL.startAccessingSecurityScopedResource()
        defer { if didAccess { destinationURL.stopAccessingSecurityScopedResource() } }
        try materializeLazyStorageIfNeeded()
        let replacementDirectory = try FileManager.default.url(
            for: .itemReplacementDirectory, in: .userDomainMask, appropriateFor: destinationURL, create: true)
        defer { try? FileManager.default.removeItem(at: replacementDirectory) }
        let temporaryURL = replacementDirectory.appendingPathComponent(destinationURL.lastPathComponent)
        try Data().write(to: temporaryURL, options: .withoutOverwriting)
        let output = try FileHandle(forWritingTo: temporaryURL)
        do {
            for piece in pieces {
                try output.write(contentsOf: piece.data)
            }
            try output.synchronize()
            try output.close()
            try CoordinatedDocumentAccess.preserveRecovery(from: temporaryURL, for: destinationURL)
            if FileManager.default.fileExists(atPath: destinationURL.path) {
                _ = try FileManager.default.replaceItemAt(destinationURL, withItemAt: temporaryURL)
            } else {
                try FileManager.default.moveItem(at: temporaryURL, to: destinationURL)
            }
        } catch {
            try? output.close()
            try? FileManager.default.removeItem(at: temporaryURL)
            throw error
        }
    }

    private enum UTF16Endianness {
        case littleEndian
        case bigEndian
    }

    private func decode(_ data: Data, beginsAtDocumentStart: Bool) -> String? {
        if !beginsAtDocumentStart,
           let endianness = Self.utf16Endianness(for: encodingDescriptor) {
            let encoding: String.Encoding = endianness == .littleEndian ? .utf16LittleEndian : .utf16BigEndian
            return String(data: data, encoding: encoding)
        }
        if encodingDescriptor.identifier == .utf8WithBOM, !beginsAtDocumentStart {
            return String(data: data, encoding: .utf8)
        }
        return encodingDescriptor.decode(data)
    }

    private func data(for text: String, includesByteOrderMark: Bool) -> Data? {
        guard includesByteOrderMark else {
            return text.data(using: encodingDescriptor.encoding, allowLossyConversion: false)
        }
        return encodingDescriptor.encodedData(for: text)
    }


    private static func detectEncoding(in data: Data) -> TextEncodingDescriptor {
        if data.starts(with: [0xFF, 0xFE, 0x00, 0x00]) || data.starts(with: [0x00, 0x00, 0xFE, 0xFF]) {
            return TextEncodingDescriptor.detected(in: data) ?? .utf8
        }
        if data.starts(with: [0xFF, 0xFE]) {
            return TextEncodingDescriptor(identifier: .utf16LittleEndianWithBOM)
        }
        if data.starts(with: [0xFE, 0xFF]) {
            return TextEncodingDescriptor(identifier: .utf16BigEndianWithBOM)
        }

        let utf8 = data.starts(with: [0xEF, 0xBB, 0xBF])
            ? TextEncodingDescriptor(identifier: .utf8WithBOM)
            : .utf8
        if utf8.decode(data) != nil { return utf8 }

        let utf16Candidates: [TextEncodingDescriptor] = [
            TextEncodingDescriptor(identifier: .utf16LittleEndianWithBOM),
            TextEncodingDescriptor(identifier: .utf16BigEndianWithBOM),
            TextEncodingDescriptor(identifier: .utf16LittleEndian),
            TextEncodingDescriptor(identifier: .utf16BigEndian)
        ]
        if data.starts(with: [0xFF, 0xFE]) || data.starts(with: [0xFE, 0xFF]) {
            for descriptor in utf16Candidates where descriptor.decode(data) != nil {
                return descriptor
            }
        }

        return TextEncodingDescriptor.detected(in: data) ?? .utf8
    }

    /// Performs encoding detection using only a bounded prefix. UTF-8 and
    /// UTF-16 BOM encodings are eligible for the bounded editor path.
    nonisolated static func boundedEncoding(from prefix: Data, allowsIncompleteUTF8Sequence: Bool = false) -> TextEncodingDescriptor? {
        if prefix.starts(with: [0xFF, 0xFE, 0x00, 0x00]) || prefix.starts(with: [0x00, 0x00, 0xFE, 0xFF]) {
            return TextEncodingDescriptor.detected(in: prefix)
        }
        if prefix.starts(with: [0xEF, 0xBB, 0xBF]) {
            return TextEncodingDescriptor(identifier: .utf8WithBOM)
        }
        if prefix.starts(with: [0xFF, 0xFE]) {
            return TextEncodingDescriptor(identifier: .utf16LittleEndianWithBOM)
        }
        if prefix.starts(with: [0xFE, 0xFF]) {
            return TextEncodingDescriptor(identifier: .utf16BigEndianWithBOM)
        }
        if !prefix.isEmpty,
           (String(data: prefix, encoding: .utf8) != nil ||
            (allowsIncompleteUTF8Sequence && hasIncompleteUTF8Suffix(prefix))) {
            return .utf8
        }
        if allowsIncompleteUTF8Sequence, let lastByte = prefix.last,
           (0x81...0x9F).contains(lastByte) || (0xE0...0xFC).contains(lastByte),
           let complete = TextEncodingDescriptor.detected(in: Data(prefix.dropLast())),
           complete.encoding == .shiftJIS {
            return complete
        }
        return TextEncodingDescriptor.detected(in: prefix)
    }

    private static func validUTF8UTF16Length(in data: Data, skipsBOM: Bool) -> Int? {
        var index = skipsBOM ? 3 : 0
        guard index <= data.count else { return nil }
        var utf16Length = 0
        while index < data.count {
            let first = data[index]
            if first < 0x80 {
                utf16Length += 1
                index += 1
                continue
            }
            let continuationCount: Int
            let minimumScalar: UInt32
            var scalar: UInt32
            switch first {
            case 0xC2...0xDF:
                continuationCount = 1; minimumScalar = 0x80; scalar = UInt32(first & 0x1F)
            case 0xE0...0xEF:
                continuationCount = 2; minimumScalar = 0x800; scalar = UInt32(first & 0x0F)
            case 0xF0...0xF4:
                continuationCount = 3; minimumScalar = 0x10000; scalar = UInt32(first & 0x07)
            default:
                return nil
            }
            guard index + continuationCount < data.count else { return nil }
            for offset in 1...continuationCount {
                let byte = data[index + offset]
                guard byte & 0xC0 == 0x80 else { return nil }
                scalar = (scalar << 6) | UInt32(byte & 0x3F)
            }
            guard scalar >= minimumScalar,
                  scalar <= 0x10FFFF,
                  !(0xD800...0xDFFF).contains(scalar) else { return nil }
            utf16Length += scalar >= 0x10000 ? 2 : 1
            index += continuationCount + 1
        }
        return utf16Length
    }

    private struct UTF8Index {
        let utf16Length: Int
        let lineStarts: [Int]
        let lineUTF16Starts: [Int]
        let newlineOffsets: [Int]
        let fingerprint: UInt64
    }

    private static func indexUTF8(in data: Data, skipsBOM: Bool, fingerprintSeed: UInt64 = 0xcbf29ce484222325) throws -> UTF8Index {
        let start = skipsBOM ? 3 : 0
        guard start <= data.count else { throw Error.unsupportedEncoding }
        return try data.withUnsafeBytes { rawBuffer in
            guard let bytes = rawBuffer.bindMemory(to: UInt8.self).baseAddress else {
                return UTF8Index(utf16Length: 0, lineStarts: [0], lineUTF16Starts: [0], newlineOffsets: [], fingerprint: Self.fingerprint(of: data, seed: fingerprintSeed))
            }
            var index = start
            var utf16Length = 0
            var lineStarts = [0]
            var lineUTF16Starts = [0]
            var newlineOffsets: [Int] = []
            var fingerprint = fingerprintSeed
            for offset in 0..<start {
                fingerprint = (fingerprint ^ UInt64(bytes[offset])) &* 0x100000001b3
            }
            while index < data.count {
                let first = bytes[index]
                if first < 0x80 {
                    utf16Length += 1
                    index += 1
                    if first == 0x0A {
                        lineStarts.append(index)
                        lineUTF16Starts.append(utf16Length)
                        newlineOffsets.append(index)
                    }
                    fingerprint = (fingerprint ^ UInt64(first)) &* 0x100000001b3
                    continue
                }
                let continuationCount: Int
                let minimumScalar: UInt32
                var scalar: UInt32
                switch first {
                case 0xC2...0xDF: continuationCount = 1; minimumScalar = 0x80; scalar = UInt32(first & 0x1F)
                case 0xE0...0xEF: continuationCount = 2; minimumScalar = 0x800; scalar = UInt32(first & 0x0F)
                case 0xF0...0xF4: continuationCount = 3; minimumScalar = 0x10000; scalar = UInt32(first & 0x07)
                default: throw Error.unsupportedEncoding
                }
                guard index + continuationCount < data.count else { throw Error.unsupportedEncoding }
                for offset in 1...continuationCount {
                    let byte = bytes[index + offset]
                    guard byte & 0xC0 == 0x80 else { throw Error.unsupportedEncoding }
                    scalar = (scalar << 6) | UInt32(byte & 0x3F)
                }
                guard scalar >= minimumScalar, scalar <= 0x10FFFF, !(0xD800...0xDFFF).contains(scalar) else {
                    throw Error.unsupportedEncoding
                }
                for offset in 0...continuationCount {
                    fingerprint = (fingerprint ^ UInt64(bytes[index + offset])) &* 0x100000001b3
                }
                utf16Length += scalar >= 0x10000 ? 2 : 1
                index += continuationCount + 1
            }
            return UTF8Index(utf16Length: utf16Length, lineStarts: lineStarts, lineUTF16Starts: lineUTF16Starts, newlineOffsets: newlineOffsets, fingerprint: fingerprint)
        }
    }

    private static func hasIncompleteUTF8Suffix(_ data: Data) -> Bool {
        guard !data.isEmpty else { return false }
        var start = data.count - 1
        while start > 0 && data[start] & 0xC0 == 0x80 { start -= 1 }
        let lead = data[start]
        let width: Int
        switch lead {
        case 0xC2...0xDF: width = 2
        case 0xE0...0xEF: width = 3
        case 0xF0...0xF4: width = 4
        default: return false
        }
        guard data.count - start < width,
              String(data: data.prefix(start), encoding: .utf8) != nil else { return false }
        if start + 1 < data.count {
            let second = data[start + 1]
            if lead == 0xE0 && second < 0xA0 { return false }
            if lead == 0xED && second > 0x9F { return false }
            if lead == 0xF0 && second < 0x90 { return false }
            if lead == 0xF4 && second > 0x8F { return false }
        }
        return true
    }

    private nonisolated static func completeUTF8PrefixLength(in data: Data, maximumLength: Int) -> Int? {
        let limit = min(maximumLength, data.count)
        guard limit > 0 else { return 0 }
        if String(data: data.prefix(limit), encoding: .utf8) != nil { return limit }
        let prefix = Data(data.prefix(limit))
        if hasIncompleteUTF8Suffix(prefix) {
            var start = limit - 1
            while start > 0 && prefix[start] & 0xC0 == 0x80 { start -= 1 }
            return start
        }
        return nil
    }



    private static func completeSegmentLength(in data: Data, encoding: TextEncodingDescriptor, isFinal: Bool, atDocumentStart: Bool = true, prefersLineBoundary: Bool = true) -> Int {
        if isFinal { return data.count }
        if atDocumentStart && data.count < byteOrderMarkLength(for: encoding) { return 0 }
        if let endianness = utf16Endianness(for: encoding) {
            let bom = atDocumentStart ? byteOrderMarkLength(for: encoding) : 0
            var length = bom + max(0, data.count - bom) / 2 * 2
            if !isFinal, length >= bom + 2 {
                let unitOffset = length - 2
                let first = data[unitOffset]
                let second = data[unitOffset + 1]
                let unit = endianness == .littleEndian
                    ? UInt16(first) | (UInt16(second) << 8)
                    : (UInt16(first) << 8) | UInt16(second)
                if (0xD800...0xDBFF).contains(unit) {
                    length -= 2
                }
            }
            return length
        }
        if encoding.identifier == .utf8 || encoding.identifier == .utf8WithBOM {
            let newlineEnd = (prefersLineBoundary ? data.lastIndex(of: 0x0A) : nil).map { data.distance(from: data.startIndex, to: $0) + 1 } ?? data.count
            return completeUTF8PrefixLength(in: data, maximumLength: newlineEnd) ?? 0
        }
        return (prefersLineBoundary ? data.lastIndex(of: 0x0A) : nil).map { data.distance(from: data.startIndex, to: $0) + 1 } ?? data.count
    }

    private static func indexSegment(in data: Data, baseByteOffset: Int, encoding: TextEncodingDescriptor,
                                     atDocumentStart: Bool, fingerprintSeed: UInt64 = 0xcbf29ce484222325) throws -> UTF8Index {
        if encoding.identifier == .utf8 || encoding.identifier == .utf8WithBOM {
            let index = try indexUTF8(in: data, skipsBOM: atDocumentStart && encoding.identifier == .utf8WithBOM,
                                      fingerprintSeed: fingerprintSeed)
            return UTF8Index(utf16Length: index.utf16Length, lineStarts: index.lineStarts.map { baseByteOffset + $0 }, lineUTF16Starts: index.lineUTF16Starts, newlineOffsets: index.newlineOffsets.map { baseByteOffset + $0 }, fingerprint: index.fingerprint)
        }
        let bom = atDocumentStart ? byteOrderMarkLength(for: encoding) : 0
        let payload = Data(data.dropFirst(min(bom, data.count)))
        guard let text = String(data: payload, encoding: encoding.encoding) else { throw Error.unsupportedEncoding }
        // The remaining supported encodings use either two bytes per UTF-16
        // unit or one byte per character. Decode once for validation, then index
        // the original units instead of allocating and re-encoding each scalar.
        return data.withUnsafeBytes { rawBuffer in
            let bytes = rawBuffer.bindMemory(to: UInt8.self)
            let endianness = utf16Endianness(for: encoding)
            let unitWidth = endianness == nil ? 1 : 2
            var starts = [baseByteOffset]
            var utf16Starts = [0]
            var newlines: [Int] = []
            var byteOffset = bom
            while byteOffset + unitWidth <= bytes.count {
                let isNewline: Bool
                if let endianness {
                    isNewline = endianness == .littleEndian
                        ? bytes[byteOffset] == 0x0A && bytes[byteOffset + 1] == 0
                        : bytes[byteOffset] == 0 && bytes[byteOffset + 1] == 0x0A
                } else {
                    isNewline = bytes[byteOffset] == 0x0A
                }
                byteOffset += unitWidth
                if isNewline {
                    let absolute = baseByteOffset + byteOffset
                    starts.append(absolute)
                    utf16Starts.append((byteOffset - bom) / unitWidth)
                    newlines.append(absolute)
                }
            }
            return UTF8Index(utf16Length: text.utf16.count, lineStarts: starts, lineUTF16Starts: utf16Starts, newlineOffsets: newlines, fingerprint: fingerprint(of: data, seed: fingerprintSeed))
        }
    }

    private static func readPrefix(from url: URL, maximumByteCount: Int) throws -> Data {
        guard let input = InputStream(url: url) else { throw Error.invalidRange }
        input.open()
        defer { input.close() }
        var result = Data()
        var buffer = [UInt8](repeating: 0, count: min(64 * 1024, maximumByteCount))
        while result.count < maximumByteCount {
            let amount = input.read(&buffer, maxLength: min(buffer.count, maximumByteCount - result.count))
            if amount < 0 { throw input.streamError ?? Error.invalidRange }
            if amount == 0 { break }
            result.append(buffer, count: amount)
        }
        return result
    }

    private func data(inByteRange range: NSRange) throws -> Data {
        guard range.location >= 0, range.length >= 0,
              range.location + range.length <= byteCount else { throw Error.invalidRange }
        var result = Data()
        result.reserveCapacity(range.length)
        var cursor = 0
        let requestedStart = range.location
        let requestedEnd = range.location + range.length
        for piece in pieces {
            let pieceEnd = cursor + piece.length
            let overlapStart = max(cursor, requestedStart)
            let overlapEnd = min(pieceEnd, requestedEnd)
            if overlapStart < overlapEnd {
                result.append(piece.data.subdata(in: (overlapStart - cursor)..<(overlapEnd - cursor)))
            }
            cursor = pieceEnd
            if cursor >= requestedEnd { break }
        }
        return result
    }

    private func slice(_ piece: Piece, _ range: Range<Int>) -> Piece {
        let data = Data(piece.data[range])
        let sourceOffset = piece.sourceOffset.map { $0 + range.lowerBound }
        // Newline offsets are sorted: find the slice's run instead of testing
        // every newline of a large piece.
        let firstNewline = Self.firstIndex(in: piece.newlineOffsets) { $0 > range.lowerBound }
        let endNewline = Self.firstIndex(in: piece.newlineOffsets) { $0 > range.upperBound }
        let newlineOffsets = piece.newlineOffsets[firstNewline..<max(firstNewline, endNewline)].map { $0 - range.lowerBound }
        guard !piece.checkpoints.isEmpty else {
            return Piece(sourceOffset: sourceOffset, data: data,
                utf16Length: Self.utf16Length(in: data, encoding: encodingDescriptor,
                    includesByteOrderMark: sourceOffset == 0),
                newlineOffsets: newlineOffsets)
        }
        // Derive the slice's length and checkpoints from the parent's, so
        // splitting a large piece for an edit does not decode either half.
        let includesByteOrderMark = piece.sourceOffset == 0
        let lowerUnits = Self.utf16Count(in: piece, throughByte: range.lowerBound, encoding: encodingDescriptor,
                                         includesByteOrderMark: includesByteOrderMark)
        let upperUnits = Self.utf16Count(in: piece, throughByte: range.upperBound, encoding: encodingDescriptor,
                                         includesByteOrderMark: includesByteOrderMark)
        let firstCheckpoint = Self.firstIndex(in: piece.checkpoints.bytes) { $0 > range.lowerBound }
        let endCheckpoint = Self.firstIndex(in: piece.checkpoints.bytes) { $0 >= range.upperBound }
        var checkpoints = UTF16Checkpoints()
        if firstCheckpoint < endCheckpoint {
            checkpoints.bytes = piece.checkpoints.bytes[firstCheckpoint..<endCheckpoint].map { $0 - range.lowerBound }
            checkpoints.units = piece.checkpoints.units[firstCheckpoint..<endCheckpoint].map { $0 - lowerUnits }
        }
        return Piece(sourceOffset: sourceOffset, data: data, utf16Length: upperUnits - lowerUnits,
                     newlineOffsets: newlineOffsets, checkpoints: checkpoints)
    }

    private static func firstIndex(in sorted: [Int], where isAfter: (Int) -> Bool) -> Int {
        var low = 0
        var high = sorted.count
        while low < high {
            let middle = (low + high) / 2
            if isAfter(sorted[middle]) { high = middle } else { low = middle + 1 }
        }
        return low
    }

    /// Checkpoints for UTF-8 pieces larger than one stride; other encodings
    /// and small pieces keep the direct conversion.
    static func utf16Checkpoints(
        in data: Data,
        encoding: TextEncodingDescriptor,
        includesByteOrderMark: Bool
    ) -> UTF16Checkpoints {
        guard encoding.identifier == .utf8 || encoding.identifier == .utf8WithBOM,
              data.count > utf16CheckpointStride else { return UTF16Checkpoints() }
        let start = includesByteOrderMark ? byteOrderMarkLength(for: encoding) : 0
        var result = UTF16Checkpoints()
        data.withUnsafeBytes { bytes in
            var units = 0
            var offset = start
            var next = start + utf16CheckpointStride
            while offset < bytes.count {
                if offset >= next {
                    result.bytes.append(offset)
                    result.units.append(units)
                    next = offset + utf16CheckpointStride
                }
                let width = utf8ScalarWidth(bytes[offset])
                units += width == 4 ? 2 : 1
                offset += min(width, bytes.count - offset)
            }
        }
        return result
    }

    private static func utf8ScalarWidth(_ first: UInt8) -> Int {
        first < 0x80 ? 1 : (first < 0xE0 ? 2 : (first < 0xF0 ? 3 : 4))
    }

    /// UTF-16 length of `piece.data[..<target]`, scanning from the nearest
    /// checkpoint. Matches the decoded length for the valid UTF-8 pieces hold.
    private static func utf16Count(
        in piece: Piece,
        throughByte target: Int,
        encoding: TextEncodingDescriptor,
        includesByteOrderMark: Bool
    ) -> Int {
        let start = includesByteOrderMark ? byteOrderMarkLength(for: encoding) : 0
        guard target > start else { return 0 }
        let index = firstIndex(in: piece.checkpoints.bytes) { $0 > target } - 1
        var offset = index >= 0 ? piece.checkpoints.bytes[index] : start
        var units = index >= 0 ? piece.checkpoints.units[index] : 0
        let end = min(target, piece.data.count)
        piece.data.withUnsafeBytes { bytes in
            while offset < end {
                let width = utf8ScalarWidth(bytes[offset])
                units += width == 4 ? 2 : 1
                offset += min(width, bytes.count - offset)
            }
        }
        return units
    }

    /// Byte offset of UTF-16 offset `target` in `piece`, with the same
    /// rounding as the direct scan, starting from the nearest checkpoint.
    private static func byteOffset(
        forUTF16Offset target: Int,
        in piece: Piece,
        encoding: TextEncodingDescriptor,
        includesByteOrderMark: Bool
    ) -> Int {
        let start = includesByteOrderMark ? byteOrderMarkLength(for: encoding) : 0
        guard target > 0 else { return start }
        let index = firstIndex(in: piece.checkpoints.units) { $0 > target } - 1
        var offset = index >= 0 ? piece.checkpoints.bytes[index] : start
        var units = index >= 0 ? piece.checkpoints.units[index] : 0
        if units == target { return offset }
        return piece.data.withUnsafeBytes { bytes in
            while offset < bytes.count {
                let width = utf8ScalarWidth(bytes[offset])
                let unitWidth = width == 4 ? 2 : 1
                if units + unitWidth > target { return offset }
                units += unitWidth
                offset += min(width, bytes.count - offset)
                if units == target { return offset }
            }
            return bytes.count
        }
    }

    func hasExternalConflict(at coordinatedURL: URL? = nil) -> Bool {
        try? materializeLazyStorageIfNeeded()
        guard let url = coordinatedURL ?? url,
              let currentValues = try? url.resourceValues(forKeys: [.fileSizeKey, .contentModificationDateKey]),
              let savedFileMetadata else { return true }
        guard (currentValues.fileSize ?? 0) == savedFileMetadata.byteCount,
              currentValues.contentModificationDate == savedFileMetadata.modificationDate else {
            return true
        }
        guard let currentData = try? Data(contentsOf: url, options: [.alwaysMapped]) else { return true }
        return Self.fingerprint(of: currentData) != savedFileMetadata.fingerprint
    }

    /// Global operations require the piece-table representation. Opening and
    /// viewport rendering never call this method; they stay range-backed for all
    /// supported encodings. Promotion is deliberately explicit for mutation,
    /// save, conflict, and session operations.
    private func materializeLazyStorageIfNeeded() throws {
        guard let handle = lazyFileHandle else { return }
        do {
            try handle.seek(toOffset: 0)
            let data = try handle.readToEnd() ?? Data()
            let index = try Self.indexSegment(in: data, baseByteOffset: 0, encoding: encodingDescriptor, atDocumentStart: true)
            originalData = data
            pieces = [Piece(
                sourceOffset: 0, data: data, utf16Length: index.utf16Length, newlineOffsets: index.newlineOffsets,
                checkpoints: Self.utf16Checkpoints(in: data, encoding: encodingDescriptor, includesByteOrderMark: true)
            )]
            lineStarts = index.lineStarts
            cachedUTF16Length = index.utf16Length
            if savedFileMetadata?.fingerprint == 0 {
                savedFileMetadata = try? Self.fileMetadata(at: url!, fingerprint: index.fingerprint)
            }
        } catch {
            throw error
        }
        try handle.close()
        lazyFileHandle = nil
        lazyFileByteCount = 0
        lazyIndexedByteOffset = 0
        lazyIndexedUTF16Length = 0
        lazyLineStarts = [0]
        lazyLineUTF16Starts = [0]
        lazyOffsetCheckpoints = [(0, 0)]
        lazyEstimatedLineCount = 1
        lazyIndexComplete = true
    }

    private func lineStartsAcrossPieces() -> [Int] {
        guard let endianness = Self.utf16Endianness(for: encodingDescriptor) else {
            var starts = [0]
            var absoluteOffset = 0
            for piece in pieces {
                for (relativeOffset, byte) in piece.data.enumerated() where byte == 0x0A {
                    starts.append(absoluteOffset + relativeOffset + 1)
                }
                absoluteOffset += piece.length
            }
            return starts
        }

        var starts = [0]
        var absoluteOffset = 0
        var pendingByte: UInt8?
        for piece in pieces {
            for byte in piece.data {
                if let firstByte = pendingByte {
                    let unit = endianness == .littleEndian
                        ? UInt16(firstByte) | (UInt16(byte) << 8)
                        : (UInt16(firstByte) << 8) | UInt16(byte)
                    if unit == 0x000A { starts.append(absoluteOffset + 1) }
                    pendingByte = nil
                } else {
                    pendingByte = byte
                }
                absoluteOffset += 1
            }
        }
        return starts
    }

    private func lineStartsFromPieceMetadata() -> [Int] {
        var starts = [0]
        var absoluteOffset = 0
        for piece in pieces {
            starts.append(contentsOf: piece.newlineOffsets.map { absoluteOffset + $0 })
            absoluteOffset += piece.length
        }
        return starts
    }

    /// Updates only the line-index segment touched by an edit. Unchanged suffix
    /// offsets are shifted by the byte delta instead of rescanning all pieces.
    private func updateLineStarts(replacingByteRange range: NSRange, with replacement: Data) {
        let oldEnd = range.location + range.length
        let delta = replacement.count - range.length
        let prefixEnd = firstLineStart(after: range.location)
        let suffixStart = firstLineStart(after: oldEnd)
        var updated = Array(lineStarts[..<prefixEnd])
        updated.append(contentsOf: Self.newlineOffsets(in: replacement, encoding: encodingDescriptor, startingAt: range.location))
        updated.append(contentsOf: lineStarts[suffixStart...].map { $0 + delta })
        lineStarts = updated.isEmpty ? [0] : updated
    }

    private func byteOffset(forUTF16Offset target: Int) -> Int? {
        guard target >= 0 else { return nil }
        var utf16 = 0
        var byteOffset = 0
        for piece in pieces {
            let length = piece.utf16Length
            if target <= utf16 + length {
                let local = target - utf16
                // Repeated edits land at piece boundaries. Their byte offsets are
                // already known; decoding the unchanged prefix makes typing linear.
                if local == length, local > 0 { return byteOffset + piece.length }
                if !piece.checkpoints.isEmpty {
                    return byteOffset + Self.byteOffset(forUTF16Offset: local, in: piece, encoding: encodingDescriptor, includesByteOrderMark: byteOffset == 0)
                }
                return byteOffset + Self.byteOffset(forUTF16Offset: local, in: piece.data, encoding: encodingDescriptor, includesByteOrderMark: byteOffset == 0)
            }
            utf16 += length
            byteOffset += piece.length
        }
        return target == utf16 ? byteOffset : nil
    }

    private func utf16Offset(atByteOffset target: Int) -> Int {
        guard target > 0 else { return 0 }
        var remaining = target
        var offset = 0
        for piece in pieces {
            if remaining >= piece.length {
                remaining -= piece.length
                offset += piece.utf16Length
            } else {
                guard remaining > 0 else { return offset }
                if !piece.checkpoints.isEmpty {
                    return offset + Self.utf16Count(in: piece, throughByte: remaining, encoding: encodingDescriptor,
                                                    includesByteOrderMark: offset == 0)
                }
                return offset + Self.utf16Length(in: piece.data.prefix(remaining), encoding: encodingDescriptor, includesByteOrderMark: offset == 0)
            }
        }
        return offset
    }

    private static func newlineOffsets(
        in data: Data,
        encoding: TextEncodingDescriptor,
        startingAt start: Int,
        includesByteOrderMark: Bool = false
    ) -> [Int] {
        if let endian = utf16Endianness(for: encoding) {
            return data.withUnsafeBytes { bytes in
                var result: [Int] = []
                var offset = includesByteOrderMark ? utf16BOMLength(for: encoding, data: data) : 0
                while offset + 1 < bytes.count {
                    let unit = endian == .littleEndian
                        ? UInt16(bytes[offset]) | (UInt16(bytes[offset + 1]) << 8)
                        : (UInt16(bytes[offset]) << 8) | UInt16(bytes[offset + 1])
                    if unit == 0x000A { result.append(start + offset + 2) }
                    offset += 2
                }
                return result
            }
        }
        return data.withUnsafeBytes { bytes in
            bytes.enumerated().compactMap { offset, byte in
                byte == 0x0A ? start + offset + 1 : nil
            }
        }
    }

    private static func utf16Length(
        in data: Data,
        encoding: TextEncodingDescriptor,
        includesByteOrderMark: Bool
    ) -> Int {
        if utf16Endianness(for: encoding) != nil {
            let bomLength = includesByteOrderMark ? utf16BOMLength(for: encoding, data: data) : 0
            return max(0, data.count - bomLength) / 2
        }
        if encoding.identifier == .utf8WithBOM, !includesByteOrderMark {
            return String(decoding: data, as: UTF8.self).utf16.count
        }
        return encoding.decode(data)?.utf16.count ?? String(decoding: data, as: UTF8.self).utf16.count
    }

    private static func byteOffset(
        forUTF16Offset target: Int,
        in data: Data,
        encoding: TextEncodingDescriptor,
        includesByteOrderMark: Bool
    ) -> Int {
        let bom = includesByteOrderMark ? byteOrderMarkLength(for: encoding) : 0
        guard target > 0 else { return bom }
        if let endian = utf16Endianness(for: encoding) {
            return data.withUnsafeBytes { bytes in
                var units = 0
                var offset = bom
                while offset + 1 < bytes.count {
                    let unit = endian == .littleEndian
                        ? UInt16(bytes[offset]) | (UInt16(bytes[offset + 1]) << 8)
                        : (UInt16(bytes[offset]) << 8) | UInt16(bytes[offset + 1])
                    let width = (unit >= 0xD800 && unit <= 0xDBFF && offset + 3 < bytes.count) ? 2 : 1
                    if units + width > target { return offset }
                    units += width
                    offset += width * 2
                    if units == target { return offset }
                }
                return bytes.count
            }
        }
        guard encoding.identifier == .utf8 || encoding.identifier == .utf8WithBOM else {
            return min(data.count, bom + target)
        }
        return data.withUnsafeBytes { bytes in
            var units = 0
            var offset = bom
            while offset < bytes.count {
                let first = bytes[offset]
                let width = first < 0x80 ? 1 : (first < 0xE0 ? 2 : (first < 0xF0 ? 3 : 4))
                let unitWidth = width == 4 ? 2 : 1
                if units + unitWidth > target { return offset }
                units += unitWidth
                offset += min(width, bytes.count - offset)
                if units == target { return offset }
            }
            return bytes.count
        }
    }

    private func firstLineStart(after offset: Int) -> Int {
        var low = 0
        var high = lineStarts.count
        while low < high {
            let middle = (low + high) / 2
            if lineStarts[middle] <= offset {
                low = middle + 1
            } else {
                high = middle
            }
        }
        return low
    }

    private static func lineStarts(in data: Data, encoding: TextEncodingDescriptor) -> [Int] {
        guard let utf16Endianness = utf16Endianness(for: encoding) else {
            return byteLineStarts(in: data)
        }
        let bomLength = utf16BOMLength(for: encoding, data: data)
        return data.withUnsafeBytes { bytes in
            var starts = [0]
            var offset = bomLength
            while offset + 1 < bytes.count {
                let unit: UInt16
                if utf16Endianness == .littleEndian {
                    unit = UInt16(bytes[offset]) | (UInt16(bytes[offset + 1]) << 8)
                } else {
                    unit = (UInt16(bytes[offset]) << 8) | UInt16(bytes[offset + 1])
                }
                if unit == 0x000A { starts.append(offset + 2) }
                offset += 2
            }
            return starts
        }
    }

    private static func byteLineStarts(in data: Data) -> [Int] {
        data.withUnsafeBytes { bytes in
            var starts = [0]
            for (offset, byte) in bytes.enumerated() where byte == 0x0A {
                starts.append(offset + 1)
            }
            return starts
        }
    }

    private static func byteOrderMarkLength(for descriptor: TextEncodingDescriptor) -> Int {
        switch descriptor.identifier {
        case .utf8WithBOM: return 3
        case .utf16LittleEndianWithBOM, .utf16BigEndianWithBOM: return 2
        default: return 0
        }
    }

    private static func utf16Endianness(for descriptor: TextEncodingDescriptor) -> UTF16Endianness? {
        switch descriptor.identifier {
        case .utf16LittleEndian, .utf16LittleEndianWithBOM:
            return .littleEndian
        case .utf16BigEndian, .utf16BigEndianWithBOM:
            return .bigEndian
        default:
            return nil
        }
    }

    private static func utf16BOMLength(for descriptor: TextEncodingDescriptor, data: Data) -> Int {
        switch descriptor.identifier {
        case .utf16LittleEndianWithBOM where data.starts(with: [0xFF, 0xFE]),
             .utf16BigEndianWithBOM where data.starts(with: [0xFE, 0xFF]):
            return 2
        default:
            return 0
        }
    }

    private static func lineEnding(in data: Data, encoding: TextEncodingDescriptor) -> LineEnding {
        guard let endianness = utf16Endianness(for: encoding) else {
            return data.withUnsafeBytes { bytes in
                for index in bytes.indices where bytes[index] == 0x0A {
                    if index > bytes.startIndex, bytes[bytes.index(before: index)] == 0x0D {
                        return .crlf
                    }
                    return .lf
                }
                return bytes.contains(0x0D) ? .cr : .lf
            }
        }

        return data.withUnsafeBytes { bytes in
            var sawCarriageReturn = false
            var offset = utf16BOMLength(for: encoding, data: data)
            while offset + 1 < bytes.count {
                let unit = endianness == .littleEndian
                    ? UInt16(bytes[offset]) | (UInt16(bytes[offset + 1]) << 8)
                    : (UInt16(bytes[offset]) << 8) | UInt16(bytes[offset + 1])
                if unit == 0x000A { return sawCarriageReturn ? .crlf : .lf }
                sawCarriageReturn = unit == 0x000D
                offset += 2
            }
            return sawCarriageReturn ? .cr : .lf
        }
    }

    private static func normalizedLineEndings(in text: String, to lineEnding: LineEnding) -> String {
        let lfText = text.replacingOccurrences(of: "\r\n", with: "\n").replacingOccurrences(of: "\r", with: "\n")
        switch lineEnding {
        case .lf: return lfText
        case .crlf: return lfText.replacingOccurrences(of: "\n", with: "\r\n")
        case .cr: return lfText.replacingOccurrences(of: "\n", with: "\r")
        }
    }

    struct FileSourceVersion: Equatable, Sendable {
        let identity: Data
        let generation: Data
    }

    struct FileMetadata: Equatable, Sendable {
        let byteCount: Int
        let modificationDate: Date?
        let fingerprint: UInt64
        var sourceVersion: FileSourceVersion? = nil
    }

    private static func fileMetadata(at url: URL, fingerprint: UInt64) throws -> FileMetadata {
        var url = url
        url.removeAllCachedResourceValues()
        let values = try url.resourceValues(forKeys: [.fileSizeKey, .contentModificationDateKey,
                                                     .fileResourceIdentifierKey, .generationIdentifierKey])
        // Capture immutable values, never transfer Foundation's opaque objects
        // across actors. Unknown identifier representations use the hash path.
        let version: FileSourceVersion?
        if let identity = values.fileResourceIdentifier as? Data,
           let generation = values.generationIdentifier as? Data {
            version = FileSourceVersion(identity: identity, generation: generation)
        } else {
            version = nil
        }
        return FileMetadata(
            byteCount: values.fileSize ?? 0,
            modificationDate: values.contentModificationDate,
            fingerprint: fingerprint, sourceVersion: version
        )
    }

    /// Validate the bytes underlying captured indexes. Lazy fingerprints cover
    /// exactly the already indexed prefix; the remaining bytes are indexed on
    /// the worker after validation. Prepared indexes cover the complete source.
    static func validateViewportSource(at url: URL, metadata: FileMetadata,
                                       indexedByteCount: Int, indexedFingerprint: UInt64) throws -> FileMetadata {
        try Task.checkCancellation()
        let current = try fileMetadata(at: url, fingerprint: 0)
        guard current.byteCount == metadata.byteCount,
              current.modificationDate == metadata.modificationDate else { throw Error.externalConflict }
        if let expectedVersion = metadata.sourceVersion, let currentVersion = current.sourceVersion {
            guard currentVersion == expectedVersion else { throw Error.externalConflict }
        } else {
            guard indexedByteCount >= 0, indexedByteCount <= metadata.byteCount else { throw Error.invalidRange }
            let handle = try FileHandle(forReadingFrom: url)
            defer { try? handle.close() }
            var remaining = indexedByteCount
            var hash = UInt64(0xcbf29ce484222325)
            while remaining > 0 {
                try Task.checkCancellation()
                let chunk = try handle.read(upToCount: min(remaining, 256 * 1024)) ?? Data()
                guard !chunk.isEmpty else { throw Error.externalConflict }
                hash = fingerprint(of: chunk, seed: hash)
                remaining -= chunk.count
            }
            guard hash == indexedFingerprint else { throw Error.externalConflict }
        }
        try Task.checkCancellation()
        return current
    }

    private static func fingerprint(of data: Data, seed: UInt64 = 0xcbf29ce484222325) -> UInt64 {
        data.withUnsafeBytes { (bytes: UnsafeRawBufferPointer) in
            bytes.reduce(seed) { hash, byte in
                (hash ^ UInt64(byte)) &* 0x100000001b3
            }
        }
    }
}
