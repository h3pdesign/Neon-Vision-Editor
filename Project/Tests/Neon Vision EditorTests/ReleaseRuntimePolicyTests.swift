import XCTest
import SwiftUI
#if os(macOS)
import AppKit
#endif
@testable import Neon_Vision_Editor



/// MARK: - Tests

@MainActor
final class ReleaseRuntimePolicyTests: XCTestCase {
    func testEditingXMLAfterSearchRefreshesMatchesWithoutMovingCaret() {
        let documentID = UUID()
        let query = "item"
        var session = EditorFindSessionState()
        func refresh(_ source: String, revision: Int, caret: Int) -> Bool {
            session.updateMatches(
                ReleaseRuntimePolicy.findMatches(in: source, query: query, useRegex: false, caseSensitive: true),
                documentID: documentID, fingerprint: query, sourceRevision: revision, caretLocation: caret
            )
        }
        XCTAssertTrue(refresh("<item/>\n<item/>", revision: 0, caret: 0))
        XCTAssertEqual(session.ranges.count, 2)
        // Typing before a match moves its UTF-16 range; refreshing must not
        // replace the insertion point with the next match or recenter the editor.
        XCTAssertFalse(refresh("<!-- 😀 -->\n<item/>\n<item/>", revision: 1, caret: 12))
        XCTAssertEqual(session.sourceRevision, 1)
        XCTAssertEqual(session.selectedRange, session.ranges.first)
        XCTAssertFalse(refresh("<edited/>\n<item/>", revision: 2, caret: 3))
        XCTAssertEqual(session.ranges.count, 1)
        XCTAssertFalse(refresh("<edited/>", revision: 3, caret: 4))
        XCTAssertNil(session.selectedRange)
        XCTAssertFalse(refresh("<item/>", revision: 4, caret: 7))
        XCTAssertEqual(session.ranges.count, 1)
        XCTAssertFalse(refresh("<item/>", revision: 4, caret: 0))
        // Explicit Next/Previous remains available after passive refreshes.
        XCTAssertEqual(ReleaseRuntimePolicy.movedFindMatchIndex(currentIndex: session.selectedIndex, matchCount: session.ranges.count, delta: 1), 0)
        XCTAssertTrue(session.updateMatches(
            .init(ranges: [NSRange(location: 1, length: 6)], errorMessage: nil),
            documentID: documentID, fingerprint: "edited", sourceRevision: 4, caretLocation: 0
        ))
        XCTAssertTrue(session.updateMatches(
            .init(ranges: [NSRange(location: 1, length: 4)], errorMessage: nil),
            documentID: UUID(), fingerprint: "edited", sourceRevision: 0, caretLocation: 0
        ))
        XCTAssertFalse(session.updateMatches(
            .init(ranges: [], errorMessage: "Invalid regular expression"),
            documentID: documentID, fingerprint: "[", sourceRevision: 4, caretLocation: 0
        ))
        XCTAssertEqual(session.errorMessage, "Invalid regular expression")
        XCTAssertNil(session.selectedRange)
        XCTAssertFalse(session.isSearching)
    }

    func testSettingsTabFallsBackToGeneral() {
        XCTAssertEqual(ReleaseRuntimePolicy.settingsTab(from: nil), "general")
        XCTAssertEqual(ReleaseRuntimePolicy.settingsTab(from: ""), "general")
        XCTAssertEqual(ReleaseRuntimePolicy.settingsTab(from: "   "), "general")
        XCTAssertEqual(ReleaseRuntimePolicy.settingsTab(from: "ai"), "ai")
    }

    func testPreferredColorSchemeMapping() {
        XCTAssertEqual(ReleaseRuntimePolicy.preferredColorScheme(for: "light"), .light)
        XCTAssertEqual(ReleaseRuntimePolicy.preferredColorScheme(for: "dark"), .dark)
        XCTAssertNil(ReleaseRuntimePolicy.preferredColorScheme(for: "system"))
        XCTAssertNil(ReleaseRuntimePolicy.preferredColorScheme(for: "unknown"))
    }

#if os(macOS)
    func testMacAppearanceMappingAndSystemInheritance() {
        XCTAssertEqual(ReleaseRuntimePolicy.appKitAppearance(for: "light")?.name, .aqua)
        XCTAssertEqual(ReleaseRuntimePolicy.appKitAppearance(for: "dark")?.name, .darkAqua)
        XCTAssertNil(ReleaseRuntimePolicy.appKitAppearance(for: "system"))

        let originalApplicationAppearance = NSApp.appearance
        let originalWindowAppearances = NSApp.windows.map {
            ($0, $0.appearance, $0.contentView?.appearance)
        }
        defer {
            NSApp.appearance = originalApplicationAppearance
            for (window, windowAppearance, contentAppearance) in originalWindowAppearances {
                window.appearance = windowAppearance
                window.contentView?.appearance = contentAppearance
            }
        }

        ReleaseRuntimePolicy.applyMacApplicationAppearance("light")
        XCTAssertEqual(NSApp.appearance?.name, .aqua)
        ReleaseRuntimePolicy.applyMacApplicationAppearance("dark")
        XCTAssertEqual(NSApp.appearance?.name, .darkAqua)
        ReleaseRuntimePolicy.applyMacApplicationAppearance("system")
        XCTAssertNil(NSApp.appearance)

        let window = NSWindow(
            contentRect: NSRect(x: 0, y: 0, width: 320, height: 240),
            styleMask: [.titled],
            backing: .buffered,
            defer: false
        )
        window.contentView = NSView(frame: window.contentLayoutRect)
        window.appearance = NSAppearance(named: .darkAqua)
        window.contentView?.appearance = NSAppearance(named: .darkAqua)

        ReleaseRuntimePolicy.clearMacWindowAppearanceOverrides([window])

        XCTAssertNil(window.appearance)
        XCTAssertNil(window.contentView?.appearance)
    }
#endif

    func testFindNextMovesCursorForwardAndWraps() {
        let text = "alpha beta alpha"
        let first = ReleaseRuntimePolicy.nextFindMatch(
            in: text,
            query: "alpha",
            useRegex: false,
            caseSensitive: true,
            cursorLocation: 0
        )
        XCTAssertEqual(first?.range.location, 0)
        XCTAssertEqual(first?.nextCursorLocation, 5)

        let second = ReleaseRuntimePolicy.nextFindMatch(
            in: text,
            query: "alpha",
            useRegex: false,
            caseSensitive: true,
            cursorLocation: first?.nextCursorLocation ?? 0
        )
        XCTAssertEqual(second?.range.location, 11)
        XCTAssertEqual(second?.nextCursorLocation, 16)

        let wrapped = ReleaseRuntimePolicy.nextFindMatch(
            in: text,
            query: "alpha",
            useRegex: false,
            caseSensitive: true,
            cursorLocation: second?.nextCursorLocation ?? 0
        )
        XCTAssertEqual(wrapped?.range.location, 0)
    }

    func testFindNextRegexSearch() {
        let text = "id-12 id-345"
        let match = ReleaseRuntimePolicy.nextFindMatch(
            in: text,
            query: "id-[0-9]+",
            useRegex: true,
            caseSensitive: true,
            cursorLocation: 0
        )
        XCTAssertEqual(match?.range.location, 0)
        XCTAssertEqual(match?.range.length, 5)
    }

    func testFindSessionReturnsAllMatchesAndStartsAtCaret() {
        let result = ReleaseRuntimePolicy.findMatches(
            in: "alpha beta alpha alpha",
            query: "alpha",
            useRegex: false,
            caseSensitive: true
        )

        XCTAssertEqual(result.ranges.map(\.location), [0, 11, 17])
        XCTAssertEqual(
            ReleaseRuntimePolicy.initialFindMatchIndex(in: result.ranges, caretLocation: 7),
            1
        )
        XCTAssertEqual(
            ReleaseRuntimePolicy.movedFindMatchIndex(currentIndex: 2, matchCount: 3, delta: 1),
            0
        )
        XCTAssertEqual(
            ReleaseRuntimePolicy.movedFindMatchIndex(currentIndex: 0, matchCount: 3, delta: -1),
            2
        )
        XCTAssertEqual(
            ReleaseRuntimePolicy.movedFindMatchIndex(currentIndex: nil, matchCount: 3, delta: 1),
            0
        )
        XCTAssertEqual(
            ReleaseRuntimePolicy.movedFindMatchIndex(currentIndex: nil, matchCount: 3, delta: -1),
            2
        )
    }

    func testWholeWordFindDoesNotMatchIdentifierFragments() {
        let result = ReleaseRuntimePolicy.findMatches(
            in: "cat concatenate cat_2 cat",
            query: "cat",
            useRegex: false,
            caseSensitive: true,
            wholeWord: true
        )

        XCTAssertEqual(result.ranges.map(\.location), [0, 22])
    }

    func testInvalidRegexReturnsAnErrorWithoutMatches() {
        let result = ReleaseRuntimePolicy.findMatches(
            in: "alpha",
            query: "[",
            useRegex: true,
            caseSensitive: true
        )

        XCTAssertFalse(result.isValid)
        XCTAssertTrue(result.ranges.isEmpty)
        XCTAssertEqual(result.errorMessage, "Invalid regular expression")
    }

    func testSingleFindReplacementOnlyTransformsSelectedMatch() {
        let source = "alpha beta alpha"
        let replacement = ReleaseRuntimePolicy.replacementForFindMatch(
            in: source,
            range: NSRange(location: 11, length: 5),
            query: "alpha",
            replacement: "omega",
            useRegex: false,
            caseSensitive: true
        )

        XCTAssertEqual(replacement, "omega")
        XCTAssertEqual(
            (source as NSString).replacingCharacters(in: NSRange(location: 11, length: 5), with: replacement ?? ""),
            "alpha beta omega"
        )
    }

    func testRegexReplacementUsesCaptureGroupsForSelectedMatch() {
        let replacement = ReleaseRuntimePolicy.replacementForFindMatch(
            in: "id-12 id-345",
            range: NSRange(location: 6, length: 6),
            query: "id-([0-9]+)",
            replacement: "value-$1",
            useRegex: true,
            caseSensitive: true
        )

        XCTAssertEqual(replacement, "value-345")
    }

    func testSubscriptionButtonEnablement() {
        XCTAssertTrue(
            ReleaseRuntimePolicy.subscriptionButtonsEnabled(
                canUseInAppPurchases: true,
                isPurchasing: false,
                isLoadingProducts: false
            )
        )
        XCTAssertFalse(
            ReleaseRuntimePolicy.subscriptionButtonsEnabled(
                canUseInAppPurchases: false,
                isPurchasing: false,
                isLoadingProducts: false
            )
        )
        XCTAssertFalse(
            ReleaseRuntimePolicy.subscriptionButtonsEnabled(
                canUseInAppPurchases: true,
                isPurchasing: true,
                isLoadingProducts: false
            )
        )
        XCTAssertFalse(
            ReleaseRuntimePolicy.subscriptionButtonsEnabled(
                canUseInAppPurchases: true,
                isPurchasing: false,
                isLoadingProducts: true
            )
        )
    }

    func testSafeModeStartupDecision() {
        XCTAssertFalse(
            ReleaseRuntimePolicy.shouldEnterSafeMode(
                consecutiveFailedLaunches: 0,
                requestedManually: false
            )
        )
        XCTAssertFalse(
            ReleaseRuntimePolicy.shouldEnterSafeMode(
                consecutiveFailedLaunches: 1,
                requestedManually: false
            )
        )
        XCTAssertTrue(
            ReleaseRuntimePolicy.shouldEnterSafeMode(
                consecutiveFailedLaunches: ReleaseRuntimePolicy.safeModeFailureThreshold,
                requestedManually: false
            )
        )
        XCTAssertTrue(
            ReleaseRuntimePolicy.shouldEnterSafeMode(
                consecutiveFailedLaunches: 0,
                requestedManually: true
            )
        )
    }

    func testSafeModeStartupMessageExplainsTrigger() {
        XCTAssertNil(
            ReleaseRuntimePolicy.safeModeStartupMessage(
                consecutiveFailedLaunches: 0,
                requestedManually: false
            )
        )

        let automatic = ReleaseRuntimePolicy.safeModeStartupMessage(
            consecutiveFailedLaunches: 2,
            requestedManually: false
        )
        XCTAssertEqual(
            automatic,
            "Safe Mode is active because the last 2 launch attempts did not finish cleanly. Session restore, startup diagnostics, Markdown preview, and code minimap are paused."
        )

        let manual = ReleaseRuntimePolicy.safeModeStartupMessage(
            consecutiveFailedLaunches: 0,
            requestedManually: true
        )
        XCTAssertEqual(
            manual,
            "Safe Mode is active for this launch. Session restore, startup diagnostics, Markdown preview, and code minimap are paused."
        )
    }

    func testRegexReplacementSeesTextAroundTheMatch() {
        func replacement(_ query: String, in source: String, at range: NSRange) -> String? {
            ReleaseRuntimePolicy.replacementForFindMatch(
                in: source, range: range, query: query, replacement: "[$0]", useRegex: true, caseSensitive: true
            )
        }
        XCTAssertEqual(replacement("(?<=a)b(?=c)", in: "xabc", at: NSRange(location: 2, length: 1)), "[b]")
        XCTAssertNil(replacement("(?<=a)b", in: "xbbc", at: NSRange(location: 2, length: 1)))
        XCTAssertNil(replacement("^b", in: "ab", at: NSRange(location: 1, length: 1)))
    }

    func testLineReferenceParsing() {
        XCTAssertEqual(EditorLineReference("12"), EditorLineReference(line: 12))
        XCTAssertEqual(EditorLineReference(" :12:5 "), EditorLineReference(line: 12, column: 5))
        XCTAssertEqual(EditorLineReference("12:"), EditorLineReference(line: 12))
        for invalid in ["", "0", "a", "1:0", "1:x", "1:2:3", "-4"] {
            XCTAssertNil(EditorLineReference(invalid), invalid)
        }
        let split = EditorLineReference.split(query: "Editor.swift:12:5")
        XCTAssertEqual(split.query, "Editor.swift")
        XCTAssertEqual(split.reference, EditorLineReference(line: 12, column: 5))
        XCTAssertNil(EditorLineReference.split(query: "a:b").reference)
        XCTAssertEqual(EditorLineReference(line: 1, column: 9).offset(inLineOfLength: 4), 4)
        XCTAssertEqual(EditorLineReference(line: 1).offset(inLineOfLength: 4), 0)
    }

    @MainActor
    func testLowPowerModeUsesTheBatteryPreset() {
        func preset(_ raw: String, follows: Bool, lowPower: Bool) -> ContentView.PerformancePreset {
            .effective(rawValue: raw, followsLowPowerMode: follows, lowPowerModeEnabled: lowPower)
        }
        XCTAssertEqual(preset("largeFiles", follows: true, lowPower: true), .battery)
        XCTAssertEqual(preset("largeFiles", follows: true, lowPower: false), .largeFiles)
        XCTAssertEqual(preset("balanced", follows: false, lowPower: true), .balanced)
        XCTAssertEqual(preset("unknown", follows: true, lowPower: false), .balanced)
    }

    func testQuickOpenByteCheckNeverRulesOutAMatch() {
        XCTAssertTrue(ContentView.mayFuzzyMatch("cvs", "ContentView+Search.swift"))
        XCTAssertFalse(ContentView.mayFuzzyMatch("svc", "Content"))
        XCTAssertTrue(ContentView.mayFuzzyMatch("", "a"))
        XCTAssertTrue(ContentView.mayFuzzyMatch("e\u{301}", "a"))
        XCTAssertTrue(ContentView.mayFuzzyMatch("x", "é"))
    }

    @MainActor
    func testMinimapFindsTheFirstVisibleMarker() {
        let markers = [2, 5, 9].map {
            CodeMinimapMarker(id: $0, line: $0, startFraction: 0, widthFraction: 1, kind: .code)
        }
        XCTAssertEqual(codeMinimapFirstMarkerIndex(in: markers, fromLine: -1), 0)
        XCTAssertEqual(codeMinimapFirstMarkerIndex(in: markers, fromLine: 5), 1)
        XCTAssertEqual(codeMinimapFirstMarkerIndex(in: markers, fromLine: 10), 3)
    }
}
