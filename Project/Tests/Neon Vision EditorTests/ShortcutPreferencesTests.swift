import XCTest
@testable import Neon_Vision_Editor

@MainActor
final class ShortcutPreferencesTests: XCTestCase {
    func testTextToolShortcutsHaveDistinctDefaultsAndAcceptCustomization() {
        XCTAssertEqual(EditorShortcutAction.joinLines.defaultShortcut.normalizedStorageValue, "cmd+j")
        XCTAssertEqual(EditorShortcutAction.formatJSON.defaultShortcut.normalizedStorageValue, "cmd+alt+j")
        let suite = "ShortcutPreferencesTests.TextTools"
        let defaults = UserDefaults(suiteName: suite)!
        defer { defaults.removePersistentDomain(forName: suite) }
        for action in [EditorShortcutAction.joinLines, .formatJSON] {
            ShortcutPreferences.setRawShortcut("cmd+ctrl+k", for: action, defaults: defaults)
            XCTAssertEqual(ShortcutPreferences.shortcut(for: action, defaults: defaults).normalizedStorageValue, "cmd+ctrl+k")
            defaults.set("invalid", forKey: ShortcutPreferences.storageKey(for: action))
            XCTAssertEqual(ShortcutPreferences.shortcut(for: action, defaults: defaults), action.defaultShortcut)
        }
    }
    func testParseShortcutAcceptsCommonFormat() {
        let parsed = ShortcutPreferences.parseShortcut("cmd+shift+f")
        XCTAssertEqual(parsed?.key, "f")
        XCTAssertTrue(parsed?.modifiers.contains(.command) == true)
        XCTAssertTrue(parsed?.modifiers.contains(.shift) == true)
    }

    func testParseShortcutRequiresCommandModifier() {
        XCTAssertNil(ShortcutPreferences.parseShortcut("shift+f"))
        XCTAssertNil(ShortcutPreferences.parseShortcut("alt+p"))
    }

    func testParseShortcutNormalizesCaseAndWhitespace() {
        let parsed = ShortcutPreferences.parseShortcut(" Cmd + Alt + P ")
        XCTAssertEqual(parsed?.normalizedStorageValue, "cmd+alt+p")
    }

    func testDefaultShortcutExistsForEveryAction() {
        var shortcuts: Set<EditorShortcutDescriptor> = []
        for action in EditorShortcutAction.allCases {
            let shortcut = action.defaultShortcut
            XCTAssertFalse(shortcut.key.isEmpty)
            XCTAssertTrue(shortcut.modifiers.contains(.command))
            XCTAssertTrue(shortcuts.insert(shortcut).inserted, "Duplicate default shortcut: \(action.title)")
        }
    }

    func testNonConflictingActionsKeepsFirstActionForDuplicateShortcut() {
        let defaults = UserDefaults(suiteName: "ShortcutPreferencesTests")!
        defer { defaults.removePersistentDomain(forName: "ShortcutPreferencesTests") }
        defaults.set("cmd+f", forKey: ShortcutPreferences.storageKey(for: .find))
        defaults.set("cmd+f", forKey: ShortcutPreferences.storageKey(for: .findInFiles))

        XCTAssertEqual(
            ShortcutPreferences.nonConflictingActions(
                [.find, .findInFiles],
                defaults: defaults
            ),
            [.find]
        )
    }

    func testNonConflictingActionsExcludesReservedCommandMenuShortcut() {
        let defaults = UserDefaults(suiteName: "ShortcutPreferencesTests")!
        defer { defaults.removePersistentDomain(forName: "ShortcutPreferencesTests") }
        defaults.set("cmd+z", forKey: ShortcutPreferences.storageKey(for: .save))

        XCTAssertTrue(
            ShortcutPreferences.nonConflictingActions(
                [.save],
                reservedShortcuts: ShortcutPreferences.reservedMobileCommandShortcuts,
                defaults: defaults
            ).isEmpty
        )
    }

    func testMobileEditorEditingShortcutsStayReserved() {
        let editingKeys = ["a", "c", "x", "v", "z", "b", "i", "k"]
        for key in editingKeys {
            let descriptor = EditorShortcutDescriptor(key: key, modifiers: [.command])
            XCTAssertTrue(
                ShortcutPreferences.reservedMobileCommandShortcuts.contains(descriptor),
                "Editor-owned Cmd+\(key.uppercased()) must not be assigned to an app action"
            )
        }
        XCTAssertTrue(ShortcutPreferences.reservedMobileCommandShortcuts.contains(
            .init(key: "z", modifiers: [.command, .shift])
        ))
        // Toggle Comment and Delete Line belong to the editor's line commands.
        XCTAssertTrue(ShortcutPreferences.reservedMobileCommandShortcuts.contains(.init(key: "/", modifiers: [.command])))
        XCTAssertTrue(ShortcutPreferences.reservedMobileCommandShortcuts.contains(.init(key: "k", modifiers: [.command, .shift])))
    }

    func testKeyboardAccessoryActionsUseDefaultsAndIgnoreUnknownValues() {
        XCTAssertEqual(KeyboardAccessoryAction.configuredActions(rawValue: nil), KeyboardAccessoryAction.defaultActions)
        XCTAssertEqual(
            KeyboardAccessoryAction.configuredActions(rawValue: "find,unknown,save,find"),
            [.save, .find]
        )
    }
}

@MainActor
final class MacMenuShortcutPreferencesTests: XCTestCase {
    func testMacMenuDefaultsMatchTheFormerFixedShortcuts() {
        XCTAssertEqual(EditorShortcutAction.toggleComment.defaultShortcut.normalizedStorageValue, "cmd+/")
        XCTAssertEqual(EditorShortcutAction.toggleSplitEditor.defaultShortcut.normalizedStorageValue, "cmd+alt+\\")
        XCTAssertEqual(EditorShortcutAction.deleteLine.defaultShortcut.normalizedStorageValue, "cmd+shift+k")
        XCTAssertEqual(EditorShortcutAction.newWindow.defaultShortcut.normalizedStorageValue, "cmd+n")
    }

    func testPunctuationKeysParse() {
        XCTAssertEqual(ShortcutPreferences.parseShortcut("cmd+/")?.key, "/")
        XCTAssertEqual(ShortcutPreferences.parseShortcut("cmd+alt+\\")?.key, "\\")
        XCTAssertEqual(ShortcutPreferences.parseShortcut("cmd+shift+]")?.key, "]")
        XCTAssertNil(ShortcutPreferences.parseShortcut("cmd+§"))
    }

    func testDefaultsDoNotCollideOnThisPlatform() {
        var seen: [EditorShortcutDescriptor: EditorShortcutAction] = [:]
        for action in EditorShortcutAction.configurableCases {
            if let other = seen[action.defaultShortcut] {
                XCTFail("\(action) and \(other) share \(action.defaultShortcut.normalizedStorageValue)")
            }
            seen[action.defaultShortcut] = action
        }
    }

    func testMacOnlyCommandsStayOffOtherPlatforms() {
        #if os(macOS)
        XCTAssertEqual(EditorShortcutAction.configurableCases.count, EditorShortcutAction.allCases.count)
        #else
        XCTAssertTrue(EditorShortcutAction.configurableCases.allSatisfy { !EditorShortcutAction.macOnlyCases.contains($0) })
        #endif
    }
}
