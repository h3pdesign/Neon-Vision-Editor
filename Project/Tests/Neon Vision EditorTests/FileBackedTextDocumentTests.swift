import XCTest
@testable import Neon_Vision_Editor

@MainActor
final class FileBackedTextDocumentTests: XCTestCase {
    func testViewportSnapshotIsIndependentOfLiveEditsAndConcurrentReads() async throws {
        let document = FileBackedTextDocument(content: "old 😀\nsecond line\n")
        let reader = try XCTUnwrap(document.makeViewportReader())
        try document.replaceAll(with: "new live document")
        let worker = Task.detached { try? reader.read(0, 64_000, 512) }
        let secondWorker = Task.detached { try? reader.read(0, 64_000, 512) }
        let first = await worker.value
        let second = await secondWorker.value
        XCTAssertEqual(first?.text, "old 😀\nsecond line\n")
        XCTAssertEqual(first, second)
        XCTAssertEqual(document.string(), "new live document")
    }

    func testLazyViewportSnapshotReadsIndependentHandleAndPreservesEncoding() async throws {
        for encoding in [TextEncodingDescriptor.utf8, TextEncodingDescriptor(identifier: .utf16LittleEndianWithBOM)] {
            let source = String(repeating: "é😀\n", count: 20_000)
            let url = directory.appendingPathComponent(UUID().uuidString)
            try XCTUnwrap(encoding.encodedData(for: source)).write(to: url)
            let document = try FileBackedTextDocument(url: url, knownEncoding: encoding)
            let reader = try XCTUnwrap(document.makeViewportReader())
            let worker = Task.detached { try? reader.read(source.utf16.count, 64_000, 512) }
            // Read the live seekable handle while the snapshot opens its own.
            let live = try document.viewport(aroundLine: 0, maximumByteCount: 64_000, maximumLineCount: 512)
            let received = await worker.value
            let result = try XCTUnwrap(received)
            XCTAssertTrue(live.text.hasPrefix("é😀\n"))
            XCTAssertEqual(result.startUTF16Offset + result.text.utf16.count, source.utf16.count)
            XCTAssertLessThanOrEqual(result.text.utf8.count, 64_000)
            XCTAssertNil(document.viewportIndexPreparedOnMainThread)
        }
    }

    func testViewportSnapshotRejectsExternalChangesAndCancellation() async throws {
        let url = directory.appendingPathComponent("snapshot-conflict.txt")
        try Data("original".utf8).write(to: url)
        let document = try FileBackedTextDocument(url: url, knownEncoding: .utf8)
        let reader = try XCTUnwrap(document.makeViewportReader())
        try Data("external replacement".utf8).write(to: url)
        XCTAssertThrowsError(try reader.read(0, 64_000, 512)) { error in
            XCTAssertEqual(error as? FileBackedTextDocument.Error, .externalConflict)
        }
        let started = expectation(description: "worker entered")
        let gate = NVELock<CheckedContinuation<Void, Never>?>(nil)
        let worker = Task.detached {
            await withCheckedContinuation { continuation in
                gate.withLock { $0 = continuation }
                started.fulfill()
            }
            do { _ = try reader.read(0, 64_000, 512); return false }
            catch { return error is CancellationError }
        }
        await fulfillment(of: [started], timeout: 3)
        worker.cancel()
        gate.withLock { continuation in continuation?.resume(); continuation = nil }
        let cancelled = await worker.value
        XCTAssertTrue(cancelled)
    }

    func testViewportSnapshotRejectsSameSizeRewriteWithPreservedTimestamp() throws {
        for prepared in [false, true] {
            for atomic in [false, true] {
                let url = directory.appendingPathComponent(UUID().uuidString)
                let source = Data((String(repeating: "é😀\n", count: 50_000) + "TAIL").utf8)
                try source.write(to: url)
                // Use an exactly representable timestamp; filesystem setters can
                // round a newly created file's subsecond modification date.
                let timestamp = Date(timeIntervalSince1970: 1_700_000_000)
                try FileManager.default.setAttributes([.modificationDate: timestamp], ofItemAtPath: url.path)
                let document = try FileBackedTextDocument(url: url, knownEncoding: .utf8)
                if prepared { try document.prepareViewportIndex() }
                let reader = try XCTUnwrap(document.makeViewportReader())
                XCTAssertNoThrow(try reader.read(0, 64_000, 512))
                var replacement = source
                // Prepared indexes must reject changes beyond the opening prefix,
                // including changed newline/Unicode boundaries of equal byte size.
                let offset = prepared ? 280_000 : 0
                replacement.replaceSubrange(offset..<(offset + 7), with: Data("abcdef\n".utf8))
                try replacement.write(to: url, options: atomic ? .atomic : [])
                try FileManager.default.setAttributes([.modificationDate: timestamp], ofItemAtPath: url.path)
                var freshURL = url
                freshURL.removeAllCachedResourceValues()
                XCTAssertEqual(try freshURL.resourceValues(forKeys: [.contentModificationDateKey]).contentModificationDate, timestamp)
                XCTAssertThrowsError(try reader.read(prepared ? 170_000 : 0, 64_000, 512)) { error in
                    XCTAssertEqual(error as? FileBackedTextDocument.Error, .externalConflict)
                }
            }
        }
    }

    func testViewportFingerprintFallbackValidatesPreparedUnicodeAndEmptySources() throws {
        for identifier in [TextEncodingDescriptor.Identifier.utf8, .utf8WithBOM,
                           .utf16LittleEndianWithBOM, .utf16BigEndianWithBOM, .isoLatin1] {
            let encoding = TextEncodingDescriptor(identifier: identifier)
            for source in ["", String(repeating: identifier == .isoLatin1 ? "é\n" : "é😀\n", count: 150_000)] {
                let url = directory.appendingPathComponent(UUID().uuidString)
                let data = try XCTUnwrap(encoding.encodedData(for: source))
                try data.write(to: url)
                let timestamp = Date(timeIntervalSince1970: 1_700_000_000)
                try FileManager.default.setAttributes([.modificationDate: timestamp], ofItemAtPath: url.path)
                let document = try FileBackedTextDocument(url: url, knownEncoding: encoding)
                try document.prepareViewportIndex()
                let expectedHash = data.reduce(UInt64(0xcbf29ce484222325)) {
                    ($0 ^ UInt64($1)) &* 0x100000001b3
                }
                XCTAssertEqual(document.lazyIndexedFingerprint, expectedHash, identifier.rawValue)
                // Nil version emulates a provider without Foundation identifiers.
                let metadata = FileBackedTextDocument.FileMetadata(
                    byteCount: data.count, modificationDate: timestamp, fingerprint: expectedHash
                )
                XCTAssertNoThrow(try FileBackedTextDocument.validateViewportSource(
                    at: url, metadata: metadata, indexedByteCount: data.count,
                    indexedFingerprint: document.lazyIndexedFingerprint
                ))
                if data.count > 256 * 1024 {
                    var replacement = data
                    replacement[replacement.count - 1] ^= 1
                    try replacement.write(to: url)
                    try FileManager.default.setAttributes([.modificationDate: timestamp], ofItemAtPath: url.path)
                    XCTAssertThrowsError(try FileBackedTextDocument.validateViewportSource(
                        at: url, metadata: metadata, indexedByteCount: data.count,
                        indexedFingerprint: document.lazyIndexedFingerprint
                    )) { error in
                        XCTAssertEqual(error as? FileBackedTextDocument.Error, .externalConflict)
                    }
                }
            }
        }
    }

    func testViewportSnapshotPreservesDirtyEditsAndRejectsRewrittenSource() throws {
        let url = directory.appendingPathComponent("dirty-snapshot.txt")
        let timestamp = Date(timeIntervalSince1970: 1_700_000_000)
        try Data("original\n".utf8).write(to: url)
        try FileManager.default.setAttributes([.modificationDate: timestamp], ofItemAtPath: url.path)
        let document = try FileBackedTextDocument(url: url, knownEncoding: .utf8)
        try document.replace(utf16Range: NSRange(location: 0, length: 0), with: "local ")
        let reader = try XCTUnwrap(document.makeViewportReader())
        XCTAssertEqual(try reader.read(0, 64_000, 512).text, "local original\n")
        try Data("external\n".utf8).write(to: url)
        try FileManager.default.setAttributes([.modificationDate: timestamp], ofItemAtPath: url.path)
        XCTAssertThrowsError(try reader.read(0, 64_000, 512)) { error in
            XCTAssertEqual(error as? FileBackedTextDocument.Error, .externalConflict)
        }
        XCTAssertEqual(document.string(), "local original\n")
        XCTAssertTrue(document.isDirty)
    }

    func testViewportFingerprintFallbackValidatesIndexedPrefixAndRangeBoundaries() throws {
        let url = directory.appendingPathComponent("prefix-snapshot.txt")
        var data = Data(String(repeating: "prefix line\n", count: 50_000).utf8)
        try data.write(to: url)
        let timestamp = Date(timeIntervalSince1970: 1_700_000_000)
        try FileManager.default.setAttributes([.modificationDate: timestamp], ofItemAtPath: url.path)
        let document = try FileBackedTextDocument(url: url, knownEncoding: .utf8)
        let prefixCount = try XCTUnwrap(data.prefix(256 * 1024).lastIndex(of: 0x0A)) + 1
        let metadata = FileBackedTextDocument.FileMetadata(
            byteCount: data.count, modificationDate: timestamp, fingerprint: 0
        )
        // Unprepared snapshots have no captured tail indexes. Their fingerprint
        // must validate the prefix, not compare against the legacy unknown zero.
        data[data.count - 2] = 0x58
        try data.write(to: url)
        try FileManager.default.setAttributes([.modificationDate: timestamp], ofItemAtPath: url.path)
        XCTAssertNoThrow(try FileBackedTextDocument.validateViewportSource(
            at: url, metadata: metadata, indexedByteCount: prefixCount,
            indexedFingerprint: document.lazyIndexedFingerprint
        ))
        for invalidCount in [-1, data.count + 1] {
            XCTAssertThrowsError(try FileBackedTextDocument.validateViewportSource(
                at: url, metadata: metadata, indexedByteCount: invalidCount,
                indexedFingerprint: document.lazyIndexedFingerprint
            )) { error in
                XCTAssertEqual(error as? FileBackedTextDocument.Error, .invalidRange)
            }
        }
        data[0] = 0x58
        try data.write(to: url)
        try FileManager.default.setAttributes([.modificationDate: timestamp], ofItemAtPath: url.path)
        XCTAssertThrowsError(try FileBackedTextDocument.validateViewportSource(
            at: url, metadata: metadata, indexedByteCount: prefixCount,
            indexedFingerprint: document.lazyIndexedFingerprint
        )) { error in
            XCTAssertEqual(error as? FileBackedTextDocument.Error, .externalConflict)
        }
    }

    func testOffsetViewportContainsOversizedLineTailAcrossStorageAndEncodings() throws {
        let source = String(repeating: "é😀", count: 100_001) + "TAIL"
        for identifier in [TextEncodingDescriptor.Identifier.utf8, .utf8WithBOM,
                           .utf16LittleEndianWithBOM, .utf16BigEndianWithBOM] {
            let encoding = TextEncodingDescriptor(identifier: identifier)
            let url = directory.appendingPathComponent(identifier.rawValue + ".txt")
            try XCTUnwrap(encoding.encodedData(for: source)).write(to: url)
            let lazy = try FileBackedTextDocument(url: url, knownEncoding: encoding)
            try lazy.prepareViewportIndex()
            for document in [FileBackedTextDocument(content: source, encoding: encoding), lazy] {
                let viewport = try document.viewport(containingUTF16Offset: document.utf16Length,
                                                     maximumByteCount: 256_000, maximumLineCount: 1)
                XCTAssertGreaterThan(viewport.startUTF16Offset, 0)
                XCTAssertEqual(viewport.startUTF16Offset + viewport.text.utf16.count, document.utf16Length)
                XCTAssertTrue(viewport.text.hasSuffix("TAIL"))
                XCTAssertLessThanOrEqual(try XCTUnwrap(encoding.encodedData(for: viewport.text)).count, 256_000)
                XCTAssertEqual(viewport.startColumnUTF16, viewport.startUTF16Offset)
                XCTAssertEqual(viewport.lineRange, 0...0)
                XCTAssertEqual(viewport.text, (source as NSString).substring(from: viewport.startUTF16Offset))
                XCTAssertThrowsError(try document.viewport(containingUTF16Offset: -1, maximumByteCount: 256_000, maximumLineCount: 1))
                XCTAssertThrowsError(try document.viewport(containingUTF16Offset: document.utf16Length + 1, maximumByteCount: 256_000, maximumLineCount: 1))
                XCTAssertThrowsError(try document.viewport(containingUTF16Offset: 0, maximumByteCount: 0, maximumLineCount: 1))
            }
            let editable = FileBackedTextDocument(content: source, encoding: encoding)
            let viewport = try editable.viewport(containingUTF16Offset: editable.utf16Length,
                                                 maximumByteCount: 256_000, maximumLineCount: 1)
            try editable.replace(in: viewport, utf16Range: NSRange(location: viewport.text.utf16.count - 4, length: 4), with: "EDIT")
            XCTAssertTrue(editable.string().hasSuffix("EDIT"))
            XCTAssertEqual(editable.string().utf16.count, source.utf16.count)
            XCTAssertThrowsError(try editable.replace(in: viewport, utf16Range: NSRange(location: 0, length: 1), with: "X"))
        }
    }

    func testRepeatedEditsAtPieceBoundariesPreserveEncodingAndCachedText() throws {
        let identifiers: [TextEncodingDescriptor.Identifier] = [
            .utf8, .utf8WithBOM, .utf16LittleEndian, .utf16LittleEndianWithBOM,
            .utf16BigEndian, .utf16BigEndianWithBOM
        ]
        for identifier in identifiers {
            let prefix = String(repeating: "é😀\r\n", count: 100)
            let document = FileBackedTextDocument(
                content: prefix + "Xsuffix", encoding: TextEncodingDescriptor(identifier: identifier)
            )
            let location = prefix.utf16.count
            for replacement in ["Y", "😀", "é", "Z"] {
                let previousLength = document.utf16Length - location - "suffix".utf16.count
                try document.replace(utf16Range: NSRange(location: location, length: previousLength), with: replacement)
                XCTAssertEqual(document.string(), prefix + replacement + "suffix", identifier.rawValue)
                XCTAssertEqual(try document.text(inUTF16Range: NSRange(location: location, length: replacement.utf16.count)), replacement)
            }
            try document.replace(utf16Range: NSRange(location: document.utf16Length, length: 0), with: "\nend")
            XCTAssertEqual(document.string(), prefix + "Zsuffix\r\nend")
            try document.replace(utf16Range: NSRange(location: 0, length: 1), with: "E")
            XCTAssertTrue(document.string().hasPrefix("E😀\r\n"))
        }
    }

    func testCompatibilityProjectionIsInvalidatedByEveryEditPath() throws {
        let document = FileBackedTextDocument(content: "{\"value\":\"😀\"}\n")
        let original = document.string()
        XCTAssertEqual(document.string(), original)
        try document.replace(utf16Range: NSRange(location: 2, length: 5), with: "name")
        XCTAssertEqual(document.string(), "{\"name\":\"😀\"}\n")
        let viewport = try document.viewport(aroundLine: 0, maximumByteCount: 64_000)
        try document.replace(in: viewport, utf16Range: NSRange(location: 2, length: 4), with: "title")
        XCTAssertEqual(document.string(), "{\"title\":\"😀\"}\n")
        try document.replaceAll(with: "replacement")
        XCTAssertEqual(document.string(), "replacement")
    }

    func testUTF16RangeReadsStayBoundedAcrossLazyAndEditedDocuments() throws {
        let prefix = String(repeating: "prefix line\n", count: 30_000)
        let selected = "selected 😀 text"
        let source = prefix + selected + String(repeating: "\nsuffix line", count: 30_000)
        let range = NSRange(location: (prefix as NSString).length, length: (selected as NSString).length)

        let url = directory.appendingPathComponent("bounded-range.txt")
        try source.write(to: url, atomically: true, encoding: .utf8)
        let lazyDocument = try FileBackedTextDocument(url: url, knownEncoding: .utf8)
        try lazyDocument.prepareViewportIndex()
        XCTAssertEqual(try lazyDocument.text(inUTF16Range: range), selected)

        let editedDocument = FileBackedTextDocument(content: source)
        try editedDocument.replace(utf16Range: NSRange(location: range.location, length: 0), with: "new ")
        XCTAssertEqual(
            try editedDocument.text(inUTF16Range: NSRange(location: range.location, length: range.length + 4)),
            "new " + selected
        )
        XCTAssertThrowsError(try lazyDocument.text(inUTF16Range: NSRange(location: -1, length: 1)))
        XCTAssertThrowsError(try lazyDocument.text(inUTF16Range: NSRange(location: lazyDocument.utf16Length, length: 1)))
    }

    func testBoundedTextChunksPreserveUnicodeAndBOMAcrossLazyReadsAndEdits() throws {
        let source = String(repeating: "é😀<style>/* x */</style>\n", count: 120)
        for identifier in [TextEncodingDescriptor.Identifier.utf8, .utf8WithBOM, .utf16LittleEndianWithBOM, .utf16BigEndian] {
            let encoding = TextEncodingDescriptor(identifier: identifier)
            let url = directory.appendingPathComponent("chunk-test.html")
            try XCTUnwrap(encoding.encodedData(for: source)).write(to: url)
            let document = try FileBackedTextDocument(url: url, knownEncoding: encoding)
            for edited in [false, true] {
                if edited { try document.replace(utf16Range: NSRange(location: 0, length: 0), with: "😀") }
                var offset = 0
                var result = ""
                while offset < document.byteCount {
                    let chunk = try document.textChunk(startByteOffset: offset, maximumByteCount: 67)
                    XCTAssertGreaterThan(chunk.byteCount, 0)
                    XCTAssertLessThanOrEqual(chunk.byteCount, 67)
                    guard chunk.byteCount > 0 else { break }
                    result += chunk.text
                    offset += chunk.byteCount
                }
                XCTAssertEqual(result, (edited ? "😀" : "") + source)
                XCTAssertEqual(try document.textChunk(startByteOffset: offset, maximumByteCount: 64).byteCount, 0)
                XCTAssertThrowsError(try document.textChunk(startByteOffset: -1, maximumByteCount: 64))
                XCTAssertThrowsError(try document.textChunk(startByteOffset: 0, maximumByteCount: 0))
            }
        }
    }

    func testByteScansPreserveUnicodeEncodingsAndLineEndings() throws {
        let encodings: [TextEncodingDescriptor.Identifier] = [
            .utf8, .utf8WithBOM,
            .utf16LittleEndian, .utf16LittleEndianWithBOM,
            .utf16BigEndian, .utf16BigEndianWithBOM
        ]
        let lineEndings: [(separator: String, expected: FileBackedTextDocument.LineEnding)] = [
            ("\n", .lf), ("\r\n", .crlf), ("\r", .cr)
        ]

        for identifier in encodings {
            let encoding = TextEncodingDescriptor(identifier: identifier)
            for lineEnding in lineEndings {
                let source = ["alpha", "βeta 😀", "tail", ""].joined(separator: lineEnding.separator)
                let url = directory.appendingPathComponent("scan-\(identifier.rawValue)-\(lineEnding.expected.rawValue).txt")
                try XCTUnwrap(encoding.encodedData(for: source)).write(to: url)

                let document = try FileBackedTextDocument(url: url, knownEncoding: encoding)

                XCTAssertEqual(document.string(), source, identifier.rawValue)
                XCTAssertEqual(document.restoreRecord.lineEnding, lineEnding.expected, identifier.rawValue)
                XCTAssertEqual(document.lineCount, lineEnding.expected == .cr ? 1 : 4, identifier.rawValue)
            }
        }
    }

    func testLogicalPositionsAreExactAcrossUnicodeStorageAndEdits() throws {
        for identifier in [TextEncodingDescriptor.Identifier.utf8, .utf8WithBOM, .utf16LittleEndianWithBOM, .utf16BigEndian] {
            let encoding = TextEncodingDescriptor(identifier: identifier)
            let text = String(repeating: "é😀", count: 1_000) + "\ntarget\n"
            let url = directory.appendingPathComponent("positions.md")
            try XCTUnwrap(encoding.encodedData(for: text)).write(to: url)
            let document = try FileBackedTextDocument(url: url, knownEncoding: encoding)
            for edited in [false, true] {
                if edited { try document.replace(utf16Range: NSRange(location: 0, length: 0), with: "x") }
                let lineStart = 3_001 + (edited ? 1 : 0)
                let position = try document.position(atUTF16Offset: lineStart + 2)
                XCTAssertEqual(position.line, 1)
                XCTAssertEqual(position.column, 2)
                XCTAssertEqual(try document.position(atUTF16Offset: 0).line, 0)
                let end = try document.position(atUTF16Offset: document.utf16Length)
                XCTAssertEqual(end.line, 2)
                XCTAssertEqual(end.column, 0)
                XCTAssertThrowsError(try document.position(atUTF16Offset: -1))
                XCTAssertThrowsError(try document.position(atUTF16Offset: document.utf16Length + 1))
            }
        }
        let empty = FileBackedTextDocument(content: "")
        XCTAssertEqual(try empty.position(atUTF16Offset: 0).column, 0)
    }

    func testViewportReadsDoNotInvalidateOtherEditorsButMutationsDo() throws {
        for lazy in [false, true] {
            let source = "first 😀\nsecond é\nthird\n"
            let url = directory.appendingPathComponent("shared-viewport.md")
            try source.write(to: url, atomically: true, encoding: .utf8)
            let document = try lazy
                ? FileBackedTextDocument(url: url, knownEncoding: .utf8)
                : FileBackedTextDocument(content: source)
            try document.prepareViewportIndex()
            let first = try document.viewport(aroundLine: 0, maximumByteCount: 64)
            let other = try document.viewport(aroundLine: 2, maximumByteCount: 32)
            XCTAssertEqual(first.generation, other.generation)
            try document.replace(in: first, utf16Range: NSRange(location: 0, length: 5), with: "updated")
            XCTAssertEqual(document.string(), "updated 😀\nsecond é\nthird\n")
            XCTAssertThrowsError(try document.replace(in: other, utf16Range: NSRange(location: 0, length: 0), with: "stale"))
            let refreshed = try document.viewport(aroundLine: 0, maximumByteCount: 64)
            XCTAssertNotEqual(refreshed.generation, first.generation)
            try document.replace(in: refreshed, utf16Range: NSRange(location: 0, length: 7), with: "current")
            XCTAssertEqual(document.string(), "current 😀\nsecond é\nthird\n")
        }
    }

    nonisolated(unsafe) private var directory: URL!

    override func setUpWithError() throws {
        directory = FileManager.default.temporaryDirectory
            .appendingPathComponent(UUID().uuidString, isDirectory: true)
        try FileManager.default.createDirectory(at: directory, withIntermediateDirectories: true)
    }

    override func tearDownWithError() throws {
        try? FileManager.default.removeItem(at: directory)
    }

    func testBoundedEncodingProbeAcceptsOnlyValidTruncatedUTF8() {
        for scalar in ["é", "ह", "😀"] {
            let bytes = Array(scalar.utf8)
            for length in 1..<bytes.count {
                let prefix = Data("Markdown ".utf8) + Data(bytes.prefix(length))
                XCTAssertEqual(FileBackedTextDocument.boundedEncoding(from: prefix,
                    allowsIncompleteUTF8Sequence: true), .utf8)
                XCTAssertNotEqual(FileBackedTextDocument.boundedEncoding(from: prefix), .utf8)
            }
        }
        for tail in [[UInt8(0xFF)], [0x80], [0xE0, 0x80], [0xED, 0xA0], [0xF4, 0x90], [0xF0, 0x28]] {
            XCTAssertNotEqual(FileBackedTextDocument.boundedEncoding(from: Data("abc".utf8) + Data(tail),
                allowsIncompleteUTF8Sequence: true), .utf8)
        }
    }

    func testViewportByteBoundariesAndUTF16EditsPreserveUnicode() throws {
        let source = "abc😀हé" + String(repeating: "x", count: 100) + "\nnext"
        for identifier in [TextEncodingDescriptor.Identifier.utf8, .utf8WithBOM,
                           .utf16LittleEndianWithBOM, .utf16BigEndianWithBOM] {
            let encoding = TextEncodingDescriptor(identifier: identifier)
            let url = directory.appendingPathComponent("boundary-\(identifier).md")
            try XCTUnwrap(encoding.encodedData(for: source)).write(to: url)
            for lazy in [true, false] {
                let document = try lazy ? FileBackedTextDocument(url: url, knownEncoding: encoding)
                    : FileBackedTextDocument(content: source, encoding: encoding)
                try document.prepareViewportIndex()
                for budget in 8...24 {
                    let viewport = try document.viewport(aroundLine: 0, maximumByteCount: budget)
                    XCTAssertTrue(source.hasPrefix(viewport.text))
                    XCTAssertLessThanOrEqual(try XCTUnwrap(encoding.encodedData(for: viewport.text)).count, budget)
                }
                try document.replace(utf16Range: NSRange(location: 5, length: 1), with: "Y")
                XCTAssertEqual(document.string(), source.replacingOccurrences(of: "ह", with: "Y"))
                XCTAssertEqual(document.utf16Length, source.utf16.count)
                try document.replace(utf16Range: NSRange(location: 6, length: 1), with: "Z")
                XCTAssertEqual(document.string(), source.replacingOccurrences(of: "हé", with: "YZ"))
            }
        }
    }

    func testPreparedDenseMarkdownIndexAndLineBoundedViewportsRemainExactAfterEditing() throws {
        let source = String(repeating: "# x\n", count: 220_000)
        let url = directory.appendingPathComponent("dense.md")
        try source.write(to: url, atomically: true, encoding: .utf8)
        let document = try FileBackedTextDocument(url: url, knownEncoding: .utf8)
        try document.prepareViewportIndex()
        XCTAssertEqual(document.lineCount, 220_001)
        for edited in [false, true] {
            if edited { try document.replace(utf16Range: NSRange(location: 440_002, length: 1), with: "Y") }
            for anchor in [0, 110_000, 219_999, 220_000, 0] {
                let viewport = try document.viewport(aroundLine: anchor, maximumByteCount: 256_000, maximumLineCount: 512)
                XCTAssertTrue(viewport.lineRange.contains(anchor))
                XCTAssertLessThanOrEqual(viewport.lineRange.count, 512)
                XCTAssertLessThanOrEqual(viewport.text.utf8.count, 2048)
                XCTAssertEqual(viewport.startUTF16Offset, viewport.startByteOffset)
            }
        }
        XCTAssertTrue(try document.viewport(aroundLine: 110_000, maximumByteCount: 64).text.contains("Y"))
        XCTAssertThrowsError(try document.viewport(aroundLine: 0, maximumByteCount: 10, maximumLineCount: 0))
    }

    func testFailedSaveAsPreservesOriginalAndUnsavedEdits() throws {
        let url = directory.appendingPathComponent("source.md")
        try "original\n".write(to: url, atomically: true, encoding: .utf8)
        let document = try FileBackedTextDocument(url: url)
        try document.replace(utf16Range: NSRange(location: 0, length: 8), with: "edited")
        let unavailable = directory.appendingPathComponent("missing/target.md")
        XCTAssertThrowsError(try document.saveAtomically(to: unavailable))
        XCTAssertTrue(document.isDirty)
        XCTAssertEqual(document.string(), "edited\n")
        XCTAssertEqual(try String(contentsOf: url, encoding: .utf8), "original\n")
        try document.saveAtomically()
        XCTAssertFalse(document.isDirty)
        XCTAssertEqual(try String(contentsOf: url, encoding: .utf8), "edited\n")
    }

    func testIndexesAndReadsOnlyRequestedLinesFromUTF8File() throws {
        let url = directory.appendingPathComponent("large.txt")
        try "zero\none\ntwo\nthree\n".write(to: url, atomically: true, encoding: .utf8)

        let document = try FileBackedTextDocument(url: url)

        let lineCount = document.lineCount
        let middleLines = try document.text(inLines: 1...2)
        let finalLine = try document.text(inLines: 3...3)
        let byteCount = document.byteCount
        XCTAssertEqual(lineCount, 5)
        XCTAssertEqual(middleLines, "one\ntwo\n")
        XCTAssertEqual(finalLine, "three\n")
        XCTAssertEqual(byteCount, 19)
    }

    func testLineWindowIsBoundedAndCarriesAbsoluteByteOffset() throws {
        let url = directory.appendingPathComponent("windowed.txt")
        let source = (0..<2_000).map { "line-\($0)\n" }.joined()
        try source.write(to: url, atomically: true, encoding: .utf8)
        let document = try FileBackedTextDocument(url: url)

        let window = try document.window(aroundLine: 1_000, maximumByteCount: 256)

        XCTAssertLessThanOrEqual(window.text.utf8.count, 256)
        XCTAssertGreaterThan(window.startByteOffset, 0)
        XCTAssertTrue(window.text.contains("line-1000"))
        XCTAssertGreaterThan(window.lineRange.lowerBound, 0)
    }

    func testTwoHundredKilobyteMarkdownSupportsEditsAcrossTheDocument() throws {
        let line = "The editor must keep a large Markdown document responsive while the user edits it.\n"
        let source = String(repeating: line, count: 3_000)
        XCTAssertGreaterThan(source.utf8.count, 200_000)

        let url = directory.appendingPathComponent("large-markdown.md")
        try source.write(to: url, atomically: true, encoding: .utf8)
        let document = try FileBackedTextDocument(url: url, knownUTF8Encoding: .utf8)
        try document.prepareViewportIndex()

        var viewport = try document.viewport(aroundLine: 0, maximumByteCount: 128_000)
        try document.replace(in: viewport, utf16Range: NSRange(location: 0, length: 0), with: "# Edited at the beginning\n")

        viewport = try document.viewport(aroundLine: document.lineCount / 2, maximumByteCount: 128_000)
        try document.replace(in: viewport, utf16Range: NSRange(location: 0, length: 0), with: "edited ")

        let finalViewport = try document.viewport(aroundLine: document.lineCount - 1, maximumByteCount: 128_000)
        XCTAssertLessThanOrEqual(finalViewport.text.utf8.count, 128_000)
        XCTAssertTrue(finalViewport.text.contains("The editor must keep"))
    }

    func testViewportCarriesAbsoluteUTF16OffsetForVirtualRendererEdits() throws {
        let document = FileBackedTextDocument(content: "zero\n😀 one\ntwo\nthree\n")

        let viewport = try document.viewport(aroundLine: 2, maximumByteCount: 8)

        XCTAssertEqual(viewport.lineRange.lowerBound, 2)
        XCTAssertEqual(viewport.startUTF16Offset, "zero\n😀 one\n".utf16.count)
    }

    func testViewportGenerationRejectsEditsAgainstAnOlderWindow() throws {
        let url = directory.appendingPathComponent("viewport-generation.txt")
        try (0..<100).map { "line-\($0)\n" }.joined().write(to: url, atomically: true, encoding: .utf8)
        let document = try FileBackedTextDocument(url: url)

        let first = try document.viewport(aroundLine: 10, maximumByteCount: 64)
        let second = try document.viewport(aroundLine: 80, maximumByteCount: 64)
        try document.replace(in: second, utf16Range: NSRange(location: 0, length: 1), with: "Y")

        XCTAssertThrowsError(try document.replace(in: first, utf16Range: NSRange(location: 0, length: 1), with: "X"))
    }

    func testUTF16LengthAndLineIndexStayCorrectAfterIncrementalEdits() throws {
        let document = FileBackedTextDocument(content: "alpha\nbeta\ngamma")
        XCTAssertEqual(document.utf16Length, "alpha\nbeta\ngamma".utf16.count)
        try document.replace(byteRange: NSRange(location: 5, length: 1), with: "\ninserted\n")
        XCTAssertEqual(document.utf16Length, "alpha\ninserted\nbeta\ngamma".utf16.count)
        XCTAssertEqual(document.lineCount, 4)
        XCTAssertEqual(try document.text(inLines: 1...2), "inserted\nbeta\n")
        try document.replace(byteRange: NSRange(location: 6, length: 9), with: "")
        XCTAssertEqual(document.utf16Length, "alpha\nbeta\ngamma".utf16.count)
        XCTAssertEqual(document.lineCount, 3)
    }

    func testUTF16EditSurfacesUnsupportedEncodingWithoutMutatingDocument() throws {
        let encoding = TextEncodingDescriptor(identifier: .windowsCP1252)
        let document = FileBackedTextDocument(content: "plain", encoding: encoding)

        XCTAssertThrowsError(
            try document.replace(
                utf16Range: NSRange(location: 0, length: 0),
                with: "😀"
            )
        ) { error in
            XCTAssertEqual(error as? FileBackedTextDocument.Error, .unsupportedEncoding)
        }
        XCTAssertEqual(document.string(), "plain")
        XCTAssertFalse(document.isDirty)
    }

    func testUTF16EditUsesDocumentCoordinatesWithoutWholeStringProjection() throws {
        let document = FileBackedTextDocument(content: String(repeating: "x\n", count: 20_000))
        let location = "x\n".utf16.count * 15_000

        try document.replace(utf16Range: NSRange(location: location, length: 1), with: "Y")

        XCTAssertEqual(document.utf16Length, 40_000)
        let viewport = try document.viewport(aroundLine: 15_000, maximumByteCount: 128)
        XCTAssertTrue(viewport.text.contains("Y"))
    }

    func testKnownUTF8LazyViewportHandlesMultibyteDataAcrossIndexSegments() throws {
        let url = directory.appendingPathComponent("segmented-emoji.txt")
        let line = String(repeating: "prefix 😀 café ", count: 128) + "\n"
        try String(repeating: line, count: 30_000).write(to: url, atomically: true, encoding: .utf8)

        let document = try FileBackedTextDocument(url: url, knownUTF8Encoding: .utf8)
        XCTAssertFalse(document.isViewportIndexReady)
        XCTAssertThrowsError(try document.viewport(aroundLine: 20_000, maximumByteCount: 64 * 1024))
        try document.prepareViewportIndex()
        XCTAssertTrue(document.isViewportIndexReady)
        let viewport = try document.viewport(aroundLine: 20_000, maximumByteCount: 64 * 1024)

        XCTAssertTrue(viewport.text.contains("😀"))
        XCTAssertTrue(viewport.text.contains("café"))
        XCTAssertGreaterThan(viewport.startUTF16Offset, 0)
        XCTAssertLessThanOrEqual(viewport.text.utf8.count, 64 * 1024)
    }

    func testKnownUTF8LazyDocumentPromotesOnlyForMutationAndKeepsAbsoluteCoordinates() throws {
        let url = directory.appendingPathComponent("lazy-edit.txt")
        let source = (0..<40_000).map { "line-\($0) 😀\n" }.joined()
        try source.write(to: url, atomically: true, encoding: .utf8)

        let document = try FileBackedTextDocument(url: url, knownUTF8Encoding: .utf8)
        try document.prepareViewportIndex()
        let viewport = try document.viewport(aroundLine: 32_000, maximumByteCount: 4096)
        let localEmoji = (viewport.text as NSString).range(of: "😀")
        XCTAssertNotEqual(localEmoji.location, NSNotFound)

        try document.replace(
            in: viewport,
            utf16Range: localEmoji,
            with: "🚀"
        )

        let edited = try document.viewport(aroundLine: 32_000, maximumByteCount: 4096)
        XCTAssertTrue(edited.text.contains("🚀"))
        XCTAssertTrue(document.isDirty)
    }

    func testKnownUTF16LazyViewportPreservesAbsoluteCoordinatesAndDecodesWindows() throws {
        let url = directory.appendingPathComponent("segmented-utf16le.txt")
        let encoding = TextEncodingDescriptor(identifier: .utf16LittleEndianWithBOM)
        let source = (0..<40_000).map { "line-\($0) 😀\n" }.joined()
        try XCTUnwrap(encoding.encodedData(for: source)).write(to: url)

        let document = try FileBackedTextDocument(url: url, knownEncoding: encoding)
        try document.prepareViewportIndex()
        let viewport = try document.viewport(aroundLine: 32_000, maximumByteCount: 4096)

        XCTAssertTrue(viewport.text.contains("line-32000"))
        XCTAssertTrue(viewport.text.contains("😀"))
        XCTAssertGreaterThan(viewport.startUTF16Offset, 0)
        XCTAssertLessThanOrEqual(viewport.text.utf8.count, 4096)
    }


    func testAutomaticUTF16AndLegacyOpenUseBoundedWindows() throws {
        let utf16URL = directory.appendingPathComponent("automatic-utf16.txt")
        let utf16 = TextEncodingDescriptor(identifier: .utf16BigEndianWithBOM)
        let utf16Source = (0..<40_000).map { "utf16-\($0) 😀\n" }.joined()
        try XCTUnwrap(utf16.encodedData(for: utf16Source)).write(to: utf16URL)

        let utf16Document = try FileBackedTextDocument(url: utf16URL)
        try utf16Document.prepareViewportIndex()
        let utf16Viewport = try utf16Document.viewport(aroundLine: 32_000, maximumByteCount: 4096)
        XCTAssertEqual(utf16Document.encodingDescriptor.identifier, .utf16BigEndianWithBOM)
        XCTAssertTrue(utf16Viewport.text.contains("utf16-32000"))


    }

    func testLazyUTF16MutationSavesBOMAndRejectsExternalConflict() throws {
        let url = directory.appendingPathComponent("lazy-utf16-save.txt")
        let encoding = TextEncodingDescriptor(identifier: .utf16LittleEndianWithBOM)
        let source = (0..<30_000).map { "utf16-\($0) 😀\n" }.joined()
        try XCTUnwrap(encoding.encodedData(for: source)).write(to: url)

        let document = try FileBackedTextDocument(url: url, knownEncoding: encoding)
        try document.prepareViewportIndex()
        let viewport = try document.viewport(aroundLine: 20_000, maximumByteCount: 4096)
        let range = (viewport.text as NSString).range(of: "😀")
        XCTAssertNotEqual(range.location, NSNotFound)
        try document.replace(in: viewport, utf16Range: range, with: "🚀")

        try source.replacingOccurrences(of: "utf16-20000 😀", with: "utf16-20000 🚀").write(to: url, atomically: true, encoding: .utf8)
        XCTAssertThrowsError(try document.saveAtomically()) { error in
            XCTAssertEqual(error as? FileBackedTextDocument.Error, .externalConflict)
        }

        // Restoring bytes does not restore the original modification date.
        // Overwriting a file changed externally must remain an explicit choice.
        try document.saveAtomically(allowExternalOverwrite: true)
        let saved = try Data(contentsOf: url)
        XCTAssertEqual(Array(saved.prefix(2)), [0xFF, 0xFE])
        XCTAssertTrue(encoding.decode(saved)?.contains("utf16-20000 🚀") == true)
    }



    func testEightMegabyteUTF8DocumentOpensAndReadsBoundedViewport() throws {
        let url = directory.appendingPathComponent("eight-megabytes.txt")
        let line = String(repeating: "0123456789abcdef", count: 32) + "\n"
        try String(repeating: line, count: 128_000).write(to: url, atomically: true, encoding: .utf8)

        measure(metrics: [XCTClockMetric()]) {
            let document = try? FileBackedTextDocument(url: url, knownUTF8Encoding: .utf8)
            XCTAssertNotNil(document)
            try? document?.prepareViewportIndex()
            XCTAssertEqual(document?.byteCount, line.utf8.count * 128_000)
            XCTAssertLessThanOrEqual(
                (try? document?.viewport(aroundLine: 64_000, maximumByteCount: 64 * 1024).text.utf8.count) ?? 0,
                64 * 1024
            )
        }
    }

    func testRepresentativeEncodingsOpenAndReadBoundedViewportsWithoutWholeStringProjection() throws {
        let cases: [(String, TextEncodingDescriptor)] = [
            ("utf8-performance.txt", .utf8),
            ("utf16-performance.txt", TextEncodingDescriptor(identifier: .utf16LittleEndianWithBOM))
        ]
        for (name, encoding) in cases {
            let url = directory.appendingPathComponent(name)
            let source = (0..<160_000).map { "line-\($0) 😀 привет\n" }.joined()
            try XCTUnwrap(encoding.encodedData(for: source)).write(to: url)

            let document = try XCTUnwrap(try? FileBackedTextDocument(url: url, knownEncoding: encoding), encoding.identifier.rawValue)
            try document.prepareViewportIndex()
            XCTAssertEqual(document.encodingDescriptor.identifier, encoding.identifier, encoding.identifier.rawValue)
            do {
                let viewport = try document.viewport(aroundLine: 120_000, maximumByteCount: 64 * 1024)
                XCTAssertTrue(viewport.text.contains("line-120000"), encoding.identifier.rawValue)
                XCTAssertLessThanOrEqual(
                    document.encodingDescriptor.identifier == .utf8 || document.encodingDescriptor.identifier == .utf8WithBOM
                        ? viewport.text.utf8.count
                        : viewport.text.utf16.count * (document.encodingDescriptor.identifier == .utf16LittleEndian || document.encodingDescriptor.identifier == .utf16LittleEndianWithBOM || document.encodingDescriptor.identifier == .utf16BigEndian || document.encodingDescriptor.identifier == .utf16BigEndianWithBOM ? 2 : 1),
                    64 * 1024,
                    encoding.identifier.rawValue
                )
            } catch {
                XCTFail("bounded viewport failed for \(encoding.identifier.rawValue): \(error)")
            }
        }
    }

    func testSegmentedIndexPreservesCoordinatesAcrossSupportedEncodings() throws {
        for identifier in TextEncodingDescriptor.Identifier.allCases {
            let encoding = TextEncodingDescriptor(identifier: identifier)
            guard encoding.supportsBoundedStorage else { continue }
            let isUnicode = identifier.rawValue.hasPrefix("utf")
            // Both halves of a UTF-16 unit can contain 0x0A without being LF.
            let suffix = isUnicode ? "😀 ਁ䄊" : (identifier == .ascii ? "ASCII" : "é")
            let line = "## Markdown **bold** `code` \(suffix)\r\n"
            // CP1251 has Cyrillic rather than Latin accented letters.
            let encodedLine = identifier == .windowsCP1251
                ? line.replacingOccurrences(of: "é", with: "я") : line
            let source = String(repeating: encodedLine, count: 20_000) + "tail"
            let url = directory.appendingPathComponent("index-\(identifier.rawValue).md")
            try XCTUnwrap(encoding.encodedData(for: source)).write(to: url)
            let document = try FileBackedTextDocument(url: url, knownEncoding: encoding)
            XCTAssertFalse(document.isViewportIndexReady, identifier.rawValue)
            try document.prepareViewportIndex()
            XCTAssertEqual(document.utf16Length, source.utf16.count, identifier.rawValue)
            let bomBytes = try XCTUnwrap(encoding.encodedData(for: "")).count
            let lineBytes = try XCTUnwrap(encoding.encodedData(for: encodedLine)).count - bomBytes
            for anchor in [0, 8_000, 19_999, 20_000] {
                let viewport = try document.viewport(aroundLine: anchor, maximumByteCount: lineBytes * 10 + (anchor == 0 ? bomBytes : 0))
                let expectedOffset = encodedLine.utf16.count * viewport.lineRange.lowerBound
                XCTAssertEqual(viewport.startUTF16Offset, expectedOffset, identifier.rawValue)
                XCTAssertEqual(viewport.text, (source as NSString).substring(with: NSRange(location: expectedOffset, length: viewport.text.utf16.count)), identifier.rawValue)
                let expectedPrefix = String(repeating: encodedLine, count: viewport.lineRange.lowerBound)
                let expectedBytes = try XCTUnwrap(encoding.encodedData(for: expectedPrefix)).count
                XCTAssertEqual(viewport.startByteOffset, expectedOffset == 0 ? 0 : expectedBytes, identifier.rawValue)
            }
        }
    }

    func testWindowReflectsEditsBeforeSave() throws {
        let url = directory.appendingPathComponent("edited-window.txt")
        try "zero\none\ntwo\nthree\n".write(to: url, atomically: true, encoding: .utf8)
        let document = try FileBackedTextDocument(url: url)

        try document.replace(byteRange: NSRange(location: 5, length: 3), with: "ONE\nINSERTED")
        let window = try document.window(aroundLine: 2, maximumByteCount: 64)

        XCTAssertEqual(window.text, "zero\nONE\nINSERTED\ntwo\nthree\n")
        // The editor retains the terminal empty line after a trailing newline.
        XCTAssertEqual(window.lineRange, 0...5)
    }

    func testEditsAreAppliedWithoutMutatingSourceUntilStreamingSave() throws {
        let url = directory.appendingPathComponent("editable.txt")
        try "alpha\nbeta\ngamma\n".write(to: url, atomically: true, encoding: .utf8)
        let document = try FileBackedTextDocument(url: url)

        try document.replace(byteRange: NSRange(location: 6, length: 4), with: "BETA")

        let isDirtyAfterEdit = document.isDirty
        let editedByteCount = document.byteCount
        let editedText = try document.text(inByteRange: NSRange(location: 0, length: editedByteCount))
        let sourceBeforeSave = try String(contentsOf: url, encoding: .utf8)
        XCTAssertTrue(isDirtyAfterEdit)
        XCTAssertEqual(editedText, "alpha\nBETA\ngamma\n")
        XCTAssertEqual(sourceBeforeSave, "alpha\nbeta\ngamma\n")

        try document.saveAtomically()

        let isDirtyAfterSave = document.isDirty
        let sourceAfterSave = try String(contentsOf: url, encoding: .utf8)
        XCTAssertFalse(isDirtyAfterSave)
        XCTAssertEqual(sourceAfterSave, "alpha\nBETA\ngamma\n")
    }

    func testKnownUTF8OpenAndSaveAsStreamPiecesWithoutStringProjection() throws {
        let sourceURL = directory.appendingPathComponent("source.txt")
        let destinationURL = directory.appendingPathComponent("destination.txt")
        try "alpha\nbeta\ngamma\n".write(to: sourceURL, atomically: true, encoding: .utf8)

        let document = try FileBackedTextDocument(url: sourceURL, knownUTF8Encoding: .utf8)
        try document.replace(byteRange: NSRange(location: 6, length: 4), with: "BETA")
        try document.saveAtomically(to: destinationURL)

        XCTAssertEqual(try String(contentsOf: sourceURL, encoding: .utf8), "alpha\nbeta\ngamma\n")
        XCTAssertEqual(try String(contentsOf: destinationURL, encoding: .utf8), "alpha\nBETA\ngamma\n")
    }

    func testLifecycleMetadataSupportsSessionRestoreAndDetectsExternalChanges() throws {
        let url = directory.appendingPathComponent("metadata.txt")
        try "first\n".write(to: url, atomically: true, encoding: .utf8)
        let document = try FileBackedTextDocument(url: url)

        let record = document.restoreRecord
        let roundTripped = try JSONDecoder().decode(
            FileBackedTextDocument.RestoreRecord.self,
            from: JSONEncoder().encode(record)
        )
        XCTAssertEqual(roundTripped, record)
        XCTAssertEqual(roundTripped.encodingIdentifier, .utf8)
        XCTAssertEqual(roundTripped.lineEnding, .lf)
        XCTAssertFalse(roundTripped.isRemoteEligible)
        XCTAssertFalse(document.hasExternalConflict())

        try "second\n".write(to: url, atomically: true, encoding: .utf8)
        XCTAssertTrue(document.hasExternalConflict())
    }

    func testStreamingSavePreservesSourceCRLFLineEndings() throws {
        let url = directory.appendingPathComponent("crlf.txt")
        try Data("first\r\nsecond\r\n".utf8).write(to: url)
        let document = try FileBackedTextDocument(url: url)

        try document.replace(byteRange: NSRange(location: 7, length: 6), with: "SECOND\nTHIRD")
        try document.saveAtomically()

        XCTAssertEqual(document.restoreRecord.lineEnding, .crlf)
        XCTAssertEqual(try Data(contentsOf: url), Data("first\r\nSECOND\r\nTHIRD\r\n".utf8))
    }

    func testViewportAdapterTranslatesUTF16WindowEditToDocumentBytes() throws {
        let url = directory.appendingPathComponent("adapter.txt")
        try "before\nvisible line\nafter\n".write(to: url, atomically: true, encoding: .utf8)
        let document = try FileBackedTextDocument(url: url)
        let adapter = FileBackedTextViewportAdapter(document: document, maximumByteCount: 128)

        let window = try adapter.window(aroundLine: 1)
        try adapter.replace(in: window, utf16Range: NSRange(location: 7, length: 7), with: "updated")

        XCTAssertEqual(try document.text(inByteRange: NSRange(location: 0, length: document.byteCount)), "before\nupdated line\nafter\n")
    }

    func testDirtySessionStateRestoresEditsOnlyWhenSourceRevisionMatches() throws {
        let url = directory.appendingPathComponent("session.txt")
        try "zero\none\ntwo\n".write(to: url, atomically: true, encoding: .utf8)
        let document = try FileBackedTextDocument(url: url)
        try document.replace(byteRange: NSRange(location: 5, length: 3), with: "ONE\nINSERTED")

        let state = document.sessionState
        let restored = try FileBackedTextDocument(restoring: state)
        XCTAssertEqual(try restored.text(inByteRange: NSRange(location: 0, length: restored.byteCount)), "zero\nONE\nINSERTED\ntwo\n")

        try "zero\nchanged\ntwo\n".write(to: url, atomically: true, encoding: .utf8)
        XCTAssertThrowsError(try FileBackedTextDocument(restoring: state)) { error in
            XCTAssertEqual(error as? FileBackedTextDocument.Error, .externalConflict)
        }
    }

    func testMissingSourceIsAnExternalConflict() throws {
        let url = FileManager.default.temporaryDirectory.appendingPathComponent(UUID().uuidString + ".txt")
        defer { try? FileManager.default.removeItem(at: url) }
        try Data("original\n".utf8).write(to: url)
        let document = try FileBackedTextDocument(url: url)
        try FileManager.default.removeItem(at: url)
        XCTAssertTrue(document.hasExternalConflict())
    }

    func testBackgroundSaveSnapshotPreservesLaterEditsAndRecoveryLog() async throws {
        let url = directory.appendingPathComponent("snapshot.txt")
        try Data("original\n".utf8).write(to: url)
        let document = try FileBackedTextDocument(url: url)
        try document.replace(utf16Range: NSRange(location: 0, length: 8), with: "first")
        let snapshot = document.makeSaveSnapshot()
        try document.replace(utf16Range: NSRange(location: 0, length: 5), with: "newest")
        let receipt = try await Task.detached { try snapshot.write() }.value
        document.acceptSave(receipt)
        XCTAssertEqual(try String(contentsOf: url, encoding: .utf8), "first\n")
        XCTAssertTrue(document.isDirty)
        let restored = try FileBackedTextDocument(restoring: document.sessionState)
        XCTAssertEqual(try restored.text(inByteRange: NSRange(location: 0, length: restored.byteCount)), "newest\n")
        let newest = document.makeSaveSnapshot()
        let finalReceipt = try await Task.detached { try newest.write() }.value
        document.acceptSave(finalReceipt)
        XCTAssertFalse(document.isDirty)
        XCTAssertEqual(try String(contentsOf: url, encoding: .utf8), "newest\n")
    }

    func testLazySaveAsSnapshotLeavesOriginalAndLiveEditsUntouched() async throws {
        let url = directory.appendingPathComponent("source.txt")
        let destination = directory.appendingPathComponent("copy.txt")
        try Data("original\n".utf8).write(to: url)
        let document = try FileBackedTextDocument(url: url, knownUTF8Encoding: .utf8)
        let snapshot = document.makeSaveSnapshot()
        try document.replace(utf16Range: NSRange(location: 0, length: 8), with: "newest")
        let receipt = try await Task.detached { try snapshot.write(to: destination) }.value
        XCTAssertNotNil(receipt.replacement)
        XCTAssertTrue(document.isDirty)
        XCTAssertEqual(try String(contentsOf: url, encoding: .utf8), "original\n")
        XCTAssertEqual(try String(contentsOf: destination, encoding: .utf8), "original\n")
    }

    func testLazySaveAsSnapshotRefusesChangedSource() async throws {
        let url = directory.appendingPathComponent("changed-source.txt")
        let destination = directory.appendingPathComponent("not-created.txt")
        try Data("original\n".utf8).write(to: url)
        let document = try FileBackedTextDocument(url: url, knownUTF8Encoding: .utf8)
        let snapshot = document.makeSaveSnapshot()
        try Data("different source\n".utf8).write(to: url, options: .atomic)
        do {
            _ = try await Task.detached { try snapshot.write(to: destination) }.value
            XCTFail("Must not copy a different source revision")
        } catch {
            XCTAssertEqual(error as? FileBackedTextDocument.Error, .externalConflict)
        }
        XCTAssertFalse(FileManager.default.fileExists(atPath: destination.path))
    }

    func testLazyMarkdownPreviewSnapshotIncludesEntireFileAndPreservesLiveEdits() async throws {
        let url = directory.appendingPathComponent("large-preview.md")
        let source = String(repeating: "- [link](https://example.com) with **formatting**\n", count: 50_000)
            + "## Last heading\n"
        try source.write(to: url, atomically: true, encoding: .utf8)
        let document = try FileBackedTextDocument(url: url, knownUTF8Encoding: .utf8)
        let snapshot = document.makeSaveSnapshot()
        try document.replace(utf16Range: NSRange(location: 0, length: 0), with: "New edit\n")

        let preview = try await Task.detached {
            try snapshot.previewText(maximumByteCount: 8_000_000)
        }.value
        XCTAssertEqual(preview, source)
        let body = await Task.detached {
            ContentView.markdownPreviewBodyHTML(from: preview ?? "", useRenderLimits: true)
        }.value
        XCTAssertTrue(body.contains("<h2 id=\"last-heading\">Last heading</h2>"))
        XCTAssertFalse(body.contains("truncated preview"))
        XCTAssertEqual(try document.text(inByteRange: NSRange(location: 0, length: 9)), "New edit\n")
        XCTAssertNil(try document.makeSaveSnapshot().previewText(maximumByteCount: 1_000_000))
    }

    func testLazyMarkdownPreviewSnapshotRefusesChangedSource() async throws {
        let url = directory.appendingPathComponent("changed-preview.md")
        try "# Original\n".write(to: url, atomically: true, encoding: .utf8)
        let document = try FileBackedTextDocument(url: url, knownUTF8Encoding: .utf8)
        let snapshot = document.makeSaveSnapshot()
        try "# Changed externally\n".write(to: url, atomically: true, encoding: .utf8)

        do {
            _ = try await Task.detached { try snapshot.previewText(maximumByteCount: 8_000_000) }.value
            XCTFail("Must not preview a different source revision")
        } catch {
            XCTAssertEqual(error as? FileBackedTextDocument.Error, .externalConflict)
        }
    }

    func testAtomicSaveRefusesAnExternalChangeAfterOpening() throws {
        let url = directory.appendingPathComponent("save-conflict.txt")
        try "local\n".write(to: url, atomically: true, encoding: .utf8)
        let document = try FileBackedTextDocument(url: url)
        try document.replace(byteRange: NSRange(location: 0, length: 5), with: "edited")
        try "other\n".write(to: url, atomically: true, encoding: .utf8)

        XCTAssertThrowsError(try document.saveAtomically()) { error in
            XCTAssertEqual(error as? FileBackedTextDocument.Error, .externalConflict)
        }
        XCTAssertEqual(try String(contentsOf: url, encoding: .utf8), "other\n")
    }

    func testUTF8BOMDocumentPreservesDescriptorAndBOMWhenSaving() throws {
        let url = directory.appendingPathComponent("bom.txt")
        try Data([0xEF, 0xBB, 0xBF] + Array("alpha\n".utf8)).write(to: url)

        let document = try FileBackedTextDocument(url: url)
        try document.replace(byteRange: NSRange(location: 3, length: 5), with: "BETA")
        try document.saveAtomically()

        XCTAssertEqual(document.encodingDescriptor.identifier, .utf8WithBOM)
        XCTAssertEqual(
            try Data(contentsOf: url),
            Data([0xEF, 0xBB, 0xBF] + Array("BETA\n".utf8))
        )
    }

    func testReplaceAllPreservesUTF8BOMForEditorContentRefresh() throws {
        let url = directory.appendingPathComponent("replace-all-bom.txt")
        try Data([0xEF, 0xBB, 0xBF] + Array("before\n".utf8)).write(to: url)

        let document = try FileBackedTextDocument(url: url)
        try document.replaceAll(with: "after\n")
        try document.saveAtomically()

        let saved = try Data(contentsOf: url)
        XCTAssertEqual(Array(saved.prefix(3)), [0xEF, 0xBB, 0xBF])
        XCTAssertEqual(String(data: saved.dropFirst(3), encoding: .utf8), "after\n")
    }

    func testWindowsCP1251DocumentPreservesEncodingWhenSaving() throws {
        let url = directory.appendingPathComponent("cp1251.txt")
        let encoding = TextEncodingDescriptor(identifier: .windowsCP1251)
        try XCTUnwrap(encoding.encodedData(for: "Привет\n")).write(to: url)

        let document = try FileBackedTextDocument(url: url)
        try document.replace(byteRange: NSRange(location: 0, length: 6), with: "Мир")
        try document.saveAtomically()

        XCTAssertEqual(document.encodingDescriptor.identifier, .windowsCP1251)
        XCTAssertEqual(try String(contentsOf: url, encoding: .windowsCP1251), "Мир\n")
    }

    func testUTF16LEBOMDocumentIndexesLinesAndPreservesEncodingWhenSaving() throws {
        let url = directory.appendingPathComponent("utf16le.txt")
        let encoding = TextEncodingDescriptor(identifier: .utf16LittleEndianWithBOM)
        try XCTUnwrap(encoding.encodedData(for: "alpha\nbeta\n")).write(to: url)

        let document = try FileBackedTextDocument(url: url)
        XCTAssertEqual(document.lineCount, 3)
        XCTAssertEqual(try document.text(inLines: 1...1), "beta\n")

        // 2-byte BOM + UTF-16LE "alpha\n" (12 bytes).
        try document.replace(byteRange: NSRange(location: 14, length: 8), with: "BETA")
        try document.saveAtomically()

        XCTAssertEqual(document.encodingDescriptor.identifier, .utf16LittleEndianWithBOM)
        XCTAssertEqual(encoding.decode(try Data(contentsOf: url)), "alpha\nBETA\n")
    }

    func testUTF16LEBOMDocumentPreservesCRLFLineEndingsWhenEditing() throws {
        let url = directory.appendingPathComponent("utf16le-crlf.txt")
        let encoding = TextEncodingDescriptor(identifier: .utf16LittleEndianWithBOM)
        try XCTUnwrap(encoding.encodedData(for: "first\r\nsecond\r\n")).write(to: url)
        let document = try FileBackedTextDocument(url: url)

        try document.replace(byteRange: NSRange(location: 16, length: 12), with: "SECOND\nTHIRD")
        try document.saveAtomically()

        XCTAssertEqual(document.restoreRecord.lineEnding, .crlf)
        XCTAssertEqual(encoding.decode(try Data(contentsOf: url)), "first\r\nSECOND\r\nTHIRD\r\n")
    }

    func testUTF16BEBOMDocumentIndexesAndSavesEdits() throws {
        let url = directory.appendingPathComponent("utf16be.txt")
        let encoding = TextEncodingDescriptor(identifier: .utf16BigEndianWithBOM)
        try XCTUnwrap(encoding.encodedData(for: "one\ntwo\n")).write(to: url)
        let document = try FileBackedTextDocument(url: url)

        XCTAssertEqual(try document.text(inLines: 1...1), "two\n")
        try document.replace(byteRange: NSRange(location: 10, length: 6), with: "TWO")
        try document.saveAtomically()

        XCTAssertEqual(document.encodingDescriptor.identifier, .utf16BigEndianWithBOM)
        XCTAssertEqual(encoding.decode(try Data(contentsOf: url)), "one\nTWO\n")
    }

    func testUTF16CoordinateEditMapsOnlyTheRequestedWindow() throws {
        let url = directory.appendingPathComponent("coordinates.txt")
        try "alpha\nβeta\ngamma\n".write(to: url, atomically: true, encoding: .utf8)
        let document = try FileBackedTextDocument(url: url)

        let window = try document.window(aroundLine: 1, maximumByteCount: 64)
        // The virtual editor reports a UTF-16 selection relative to its loaded window.
        try document.replace(in: window, utf16Range: NSRange(location: 6, length: 1), with: "B")

        XCTAssertEqual(
            try document.text(inByteRange: NSRange(location: 0, length: document.byteCount)),
            "alpha\nBeta\ngamma\n"
        )
    }

    func testRecognizesUTF16SourceWithoutTreatingItAsUTF8() throws {
        let url = directory.appendingPathComponent("utf16.txt")
        try Data([0xFF, 0xFE, 0x61, 0x00]).write(to: url)

        let document = try FileBackedTextDocument(url: url)
        XCTAssertEqual(document.encodingDescriptor.identifier, .utf16LittleEndianWithBOM)
        XCTAssertEqual(try document.text(inByteRange: NSRange(location: 0, length: document.byteCount)), "a")
    }

    func testRepeatedLargeInMemoryDocumentProjectionStaysWithinRenderBudget() {
        let row = "<article data-id=\"42\"><a href=\"https://example.com/path\">Large HTML row</a></article>\n"
        let source = String(repeating: row, count: 180_000)
        let document = FileBackedTextDocument(content: source)
        let started = ContinuousClock.now
        var projectedUTF16Length = 0

        for _ in 0..<20 {
            projectedUTF16Length = document.string().utf16.count
        }

        let elapsed = started.duration(to: .now)
        XCTAssertEqual(projectedUTF16Length, source.utf16.count)
        XCTAssertLessThan(
            elapsed,
            .milliseconds(80),
            "Repeated SwiftUI binding reads must reuse the materialized document instead of decoding the complete file every time (elapsed: \(elapsed))."
        )
    }

    func testMaterializedInMemoryProjectionTracksUTF16EditsAndReplaceAll() throws {
        let document = FileBackedTextDocument(content: "alpha 😀\r\nbeta\r\n")
        XCTAssertEqual(document.string(), "alpha 😀\r\nbeta\r\n")
        XCTAssertEqual(document.string(), "alpha 😀\r\nbeta\r\n")

        try document.replace(
            utf16Range: NSRange(location: 6, length: 2),
            with: "value"
        )
        XCTAssertEqual(document.string(), "alpha value\r\nbeta\r\n")

        try document.replaceAll(with: "first\nsecond\n")
        XCTAssertEqual(document.string(), "first\r\nsecond\r\n")
    }
}
