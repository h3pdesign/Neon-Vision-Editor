import Foundation

/// A place in a text such as "12" or "12:5", counted from 1.
nonisolated struct EditorLineReference: Equatable, Sendable {
    let line: Int
    var column: Int? = nil

    init(line: Int, column: Int? = nil) {
        self.line = line
        self.column = column
    }

    /// Accepts "12", "12:5", ":12" and ":12:5".
    init?(_ text: String) {
        var value = Substring(text.trimmingCharacters(in: .whitespacesAndNewlines))
        if value.hasPrefix(":") { value.removeFirst() }
        let parts = value.split(separator: ":", omittingEmptySubsequences: false)
        guard (1...2).contains(parts.count), let line = Int(parts[0]), line > 0 else { return nil }
        // "12:" is a reference whose column isn't typed yet.
        guard parts.count == 2, !parts[1].isEmpty else {
            self.init(line: line)
            return
        }
        guard let column = Int(parts[1]), column > 0 else { return nil }
        self.init(line: line, column: column)
    }

    /// Splits "Name.swift:12:5" into the file query and the place in the file.
    static func split(query: String) -> (query: String, reference: EditorLineReference?) {
        let trimmed = query.trimmingCharacters(in: .whitespacesAndNewlines)
        for (index, character) in zip(trimmed.indices, trimmed) where character == ":" {
            if let reference = EditorLineReference(String(trimmed[index...])) {
                return (String(trimmed[..<index]), reference)
            }
        }
        return (trimmed, nil)
    }

    /// Offset of the column in a line, at most the line's length.
    func offset(inLineOfLength length: Int) -> Int {
        min(max(0, (column ?? 1) - 1), max(0, length))
    }
}

/// Backend-neutral semantics shared by native editor surfaces.
enum EditorCommandSemantics {
    /// Untargeted legacy events retain their existing routing. A targeted event
    /// belongs only to the model containing that document, never its neighbours.
    static func acceptsDocumentEvent(documentID: String?, openDocumentIDs: [UUID]) -> Bool {
        guard let documentID else { return true }
        guard let id = UUID(uuidString: documentID) else { return false }
        return openDocumentIDs.contains(id)
    }

    static func indentation(style: String, width: Int) -> String {
        style == "tabs" ? "\t" : String(repeating: " ", count: max(1, width))
    }

    /// Markdown commands bound to Shift-Command.
    static func markdownShiftCommand(for input: String?) -> String? {
        switch input?.lowercased() {
        case "x": "toggleTask"
        default: nil
        }
    }

    static func markdownCommand(for input: String?) -> String? {
        switch input?.lowercased() {
        case "b": "bold"
        case "i": "italic"
        case "k": "link"
        default: nil
        }
    }
}
