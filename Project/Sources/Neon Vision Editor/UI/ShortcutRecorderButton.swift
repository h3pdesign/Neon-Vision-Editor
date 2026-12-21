#if os(macOS)
import AppKit
import SwiftUI

/// Records the next key combination pressed, for a shortcut row in Settings.
/// Escape cancels; a combination without Command is ignored, like the
/// text field's format rule.
struct ShortcutRecorderButton: View {
    let onRecord: (String) -> Void

    @State private var isRecording = false
    @State private var monitor: Any?

    var body: some View {
        Button(isRecording ? "Press Keys…" : "Record") {
            isRecording ? stop() : start()
        }
        .help(isRecording ? "Press the new shortcut, or Escape to cancel." : "Record a new shortcut")
        .accessibilityHint("Press, then type the new shortcut.")
        .onDisappear { stop() }
    }

    private func start() {
        stop()
        isRecording = true
        monitor = NSEvent.addLocalMonitorForEvents(matching: .keyDown) { event in
            if event.keyCode == 53 { // Escape
                stop()
                return nil
            }
            guard let raw = Self.rawShortcut(for: event) else {
                NSSound.beep()
                return nil
            }
            onRecord(raw)
            stop()
            return nil
        }
    }

    private func stop() {
        if let monitor { NSEvent.removeMonitor(monitor) }
        monitor = nil
        isRecording = false
    }

    /// "cmd+shift+k" for the event, or nil when it can't be a shortcut.
    static func rawShortcut(for event: NSEvent) -> String? {
        let flags = event.modifierFlags.intersection(.deviceIndependentFlagsMask)
        guard flags.contains(.command) else { return nil }
        let key: String
        switch event.keyCode {
        case 126: key = "up"
        case 125: key = "down"
        case 123: key = "left"
        case 124: key = "right"
        default:
            // The unshifted key, so cmd+shift+/ records "/" rather than "?".
            guard let characters = event.characters(byApplyingModifiers: [])?.lowercased(),
                  characters.count == 1 else { return nil }
            key = characters
        }
        var parts = ["cmd"]
        if flags.contains(.shift) { parts.append("shift") }
        if flags.contains(.option) { parts.append("alt") }
        if flags.contains(.control) { parts.append("ctrl") }
        parts.append(key)
        let raw = parts.joined(separator: "+")
        return ShortcutPreferences.parseShortcut(raw) == nil ? nil : raw
    }
}
#endif
