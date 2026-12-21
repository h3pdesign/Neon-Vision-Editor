import XCTest
@testable import Neon_Vision_Editor

final class EditorAppIntentsTests: XCTestCase {
    func testFormatJSONIntentPrettyPrintsAndMinifies() async throws {
        var intent = FormatJSONIntent()
        intent.text = #"{"b":[1,2],"a":true}"#
        intent.minify = false
        let pretty = try await intent.perform().value
        XCTAssertEqual(pretty, try JSONPreviewDocument.formattedText(intent.text, prettyPrinted: true))
        XCTAssertTrue(pretty?.contains("\n") == true)

        intent.minify = true
        let oneLine = try await intent.perform().value
        XCTAssertEqual(oneLine?.contains("\n"), false)
    }

    func testFormatJSONIntentRejectsInvalidJSON() async {
        var intent = FormatJSONIntent()
        intent.text = "{nope"
        intent.minify = false
        do {
            _ = try await intent.perform()
            XCTFail("Invalid JSON must throw")
        } catch let error as EditorIntentError {
            guard case .invalidJSON = error else { return XCTFail("Unexpected error \(error)") }
        } catch {
            XCTFail("Unexpected error \(error)")
        }
    }

    func testShortcutPhrasesAreLocalizedInEveryLanguage() throws {
        let bundle = Bundle(for: EditorViewModel.self)
        for language in ["en", "de", "da", "es", "fr", "ja", "zh-Hans"] {
            let url = try XCTUnwrap(bundle.url(forResource: "AppShortcuts", withExtension: "strings", subdirectory: nil, localization: language), language)
            let phrases = try XCTUnwrap(NSDictionary(contentsOf: url) as? [String: String], language)
            XCTAssertEqual(phrases.count, 4, language)
            for phrase in phrases.values {
                XCTAssertTrue(phrase.contains("${applicationName}"), "\(language): \(phrase)")
            }
        }
    }
}
