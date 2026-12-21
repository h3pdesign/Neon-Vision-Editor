import XCTest
@testable import Neon_Vision_Editor

#if os(macOS)
import AppKit

@MainActor
final class MacServicesTests: XCTestCase {
    func testOpenUntitledTabReusesBlankDocumentAndKeepsText() throws {
        let model = EditorViewModel()
        XCTAssertEqual(model.tabs.count, 1)

        let tabID = try XCTUnwrap(model.openUntitledTab(content: "{\"a\": 1}"))

        XCTAssertEqual(model.tabs.count, 1, "A clean untitled tab is replaced, not left behind")
        XCTAssertEqual(model.selectedTabID, tabID)
        XCTAssertEqual(model.selectedTab?.document.string(), "{\"a\": 1}")
        XCTAssertNil(model.selectedTab?.fileURL)
        XCTAssertEqual(model.selectedTab?.isDirty, true)
    }

    func testOpenUntitledTabAddsTabNextToEditedDocument() throws {
        let model = EditorViewModel()
        let firstID = try XCTUnwrap(model.selectedTabID)
        model.updateTabContent(tabID: firstID, content: "draft")

        _ = model.openUntitledTab(content: "selection")

        XCTAssertEqual(model.tabs.count, 2)
        XCTAssertEqual(model.tabs.first?.document.string(), "draft")
        XCTAssertEqual(model.selectedTab?.document.string(), "selection")
    }

    func testNewTabServiceRejectsEmptyPasteboard() {
        let delegate = AppDelegate()
        delegate.editorWindows = { [] }
        let pasteboard = NSPasteboard(name: NSPasteboard.Name("NVE-Services-\(UUID().uuidString)"))
        defer { pasteboard.releaseGlobally() }
        pasteboard.clearContents()
        var message: NSString?
        delegate.newTabWithSelection(pasteboard, userData: nil, error: &message)
        XCTAssertNotNil(message)
    }

    func testServicesAreDeclaredForTheMacApp() throws {
        let services = try XCTUnwrap(Bundle.main.object(forInfoDictionaryKey: "NSServices") as? [[String: Any]])
        let messages = Set(services.compactMap { $0["NSMessage"] as? String })
        XCTAssertEqual(messages, ["newTabWithSelection", "openFilesInEditor"])
        for message in messages {
            XCTAssertTrue(AppDelegate.instancesRespond(to: NSSelectorFromString("\(message):userData:error:")))
        }
    }
}
#endif
