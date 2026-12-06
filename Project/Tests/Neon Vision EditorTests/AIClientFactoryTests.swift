import XCTest
@testable import Neon_Vision_Editor

@MainActor
final class AIClientFactoryTests: XCTestCase {
    func testOpenCodeGoProviderUsesConfiguredTokenAndModel() {
        let client = AIClientFactory.makeClient(
            for: .openCodeGo,
            openCodeGoKeyProvider: { "test-token" },
            openCodeGoModelProvider: { "kimi-k2.7-code" }
        )

        XCTAssertTrue(client is OpenAICompatibleAIClient)
    }

    func testCheaperInferenceProviderUsesConfiguredTokenAndModel() {
        let client = AIClientFactory.makeClient(
            for: .cheaperInference,
            cheaperInferenceKeyProvider: { "test-token" },
            cheaperInferenceModelProvider: { "gpt-5.4-mini" }
        )

        XCTAssertTrue(client is OpenAICompatibleAIClient)
    }

    func testAPIRouteProviderUsesConfiguredTokenAndModel() {
        let client = AIClientFactory.makeClient(
            for: .apiRoute,
            apiRouteKeyProvider: { "test-token" },
            apiRouteModelProvider: { "claude-haiku-4-5" }
        )

        XCTAssertTrue(client is OpenAICompatibleAIClient)
    }

    func testAPIRouteProviderFallsBackToAppleWithoutToken() {
        let client = AIClientFactory.makeClient(for: .apiRoute, apiRouteKeyProvider: { "  " })

        XCTAssertTrue(client is AppleIntelligenceAIClient)
    }

    func testCustomProviderAllowsHTTPSAndLoopbackHTTPBaseURLs() {
        let localClient = AIClientFactory.makeClient(
            for: .customProvider,
            customBaseURLProvider: { "http://127.0.0.1:11434/v1" },
            customModelProvider: { "local-model" }
        )
        let localhostClient = AIClientFactory.makeClient(
            for: .customProvider,
            customBaseURLProvider: { "http://localhost:11434/v1" },
            customModelProvider: { "local-model" }
        )
        let secureClient = AIClientFactory.makeClient(
            for: .customProvider,
            customBaseURLProvider: { "https://example.com/v1" },
            customModelProvider: { "remote-model" }
        )

        XCTAssertTrue(localClient is OpenAICompatibleAIClient)
        XCTAssertTrue(localhostClient is OpenAICompatibleAIClient)
        XCTAssertTrue(secureClient is OpenAICompatibleAIClient)
    }

    func testCustomProviderRejectsExternalHTTPBaseURL() {
        let externalHTTPClient = AIClientFactory.makeClient(
            for: .customProvider,
            customBaseURLProvider: { "http://example.com/v1" },
            customModelProvider: { "remote-model" }
        )

        XCTAssertFalse(externalHTTPClient is OpenAICompatibleAIClient)
    }

    func testCustomProviderHealthCheckUsesModelsEndpoint() {
        XCTAssertEqual(
            OpenAICompatibleAIClient.modelsURL(from: "http://localhost:11434/v1")?.absoluteString,
            "http://localhost:11434/v1/models"
        )
        XCTAssertEqual(
            OpenAICompatibleAIClient.modelsURL(from: "http://localhost:11434/v1/chat/completions")?.absoluteString,
            "http://localhost:11434/v1/models"
        )
    }

    func testCustomProviderTimeoutIsBounded() {
        XCTAssertEqual(OpenAICompatibleAIClient.clampedTimeout(0), 15)
        XCTAssertEqual(OpenAICompatibleAIClient.clampedTimeout(120), 120)
        XCTAssertEqual(OpenAICompatibleAIClient.clampedTimeout(900), 600)
    }

    func testCustomProviderTimeoutOptionsAreBoundedAndOrdered() {
        XCTAssertEqual(CustomProviderConfig.supportedTimeouts, [30, 45, 90, 120, 180, 300])
        XCTAssertTrue(CustomProviderConfig.supportedTimeouts.allSatisfy {
            OpenAICompatibleAIClient.clampedTimeout($0) == $0
        })
    }

    func testOpenCodeGoClientSendsSessionHeader() throws {
        let first = try XCTUnwrap(AIClientFactory.makeClient(
            for: .openCodeGo,
            openCodeGoKeyProvider: { "test-token" }
        ) as? OpenAICompatibleAIClient)
        let second = OpenCodeGoConfig.makeClient(apiKey: "test-token", configuredModel: nil)

        let firstRequest = try XCTUnwrap(first.makeChatRequest(prompt: "hi"))
        let secondRequest = try XCTUnwrap(second.makeChatRequest(prompt: "hi"))

        XCTAssertEqual(firstRequest.url?.absoluteString, "https://opencode.ai/zen/go/v1/chat/completions")
        XCTAssertEqual(firstRequest.value(forHTTPHeaderField: "Authorization"), "Bearer test-token")
        let sessionID = try XCTUnwrap(firstRequest.value(forHTTPHeaderField: OpenCodeGoConfig.sessionHeaderField))
        XCTAssertNotNil(UUID(uuidString: sessionID))
        XCTAssertEqual(secondRequest.value(forHTTPHeaderField: OpenCodeGoConfig.sessionHeaderField), sessionID)
    }

    func testOtherOpenAICompatibleProvidersSendNoSessionHeader() throws {
        let client = try XCTUnwrap(AIClientFactory.makeClient(
            for: .cheaperInference,
            cheaperInferenceKeyProvider: { "test-token" }
        ) as? OpenAICompatibleAIClient)

        let request = try XCTUnwrap(client.makeChatRequest(prompt: "hi"))
        XCTAssertNil(request.value(forHTTPHeaderField: OpenCodeGoConfig.sessionHeaderField))
    }

    func testOpenCodeGoReplacesEmptyAndRetiredModels() {
        XCTAssertEqual(OpenCodeGoConfig.defaultModel, "deepseek-v4.1-flash")
        XCTAssertEqual(OpenCodeGoConfig.resolvedModel(nil), "deepseek-v4.1-flash")
        XCTAssertEqual(OpenCodeGoConfig.resolvedModel("  "), "deepseek-v4.1-flash")
        XCTAssertEqual(OpenCodeGoConfig.resolvedModel("deepseek-v4-flash"), "deepseek-v4.1-flash")
        XCTAssertEqual(OpenCodeGoConfig.resolvedModel(" kimi-k3 "), "kimi-k3")
        XCTAssertEqual(
            OpenCodeGoConfig.makeClient(apiKey: "test-token", configuredModel: "deepseek-v4-flash").model,
            "deepseek-v4.1-flash"
        )
    }

    func testAPIErrorMessageReadsProviderErrorBodies() {
        let openCode = Data(#"{"type":"error","error":{"type":"MissingSessionID","message":"Request is missing x-opencode-session."}}"#.utf8)
        XCTAssertEqual(
            OpenAICompatibleAIClient.apiErrorMessage(from: openCode),
            "Request is missing x-opencode-session."
        )
        XCTAssertEqual(
            OpenAICompatibleAIClient.apiErrorMessage(from: Data(#"{"message":"Model not found"}"#.utf8)),
            "Model not found"
        )
        XCTAssertNil(OpenAICompatibleAIClient.apiErrorMessage(from: Data("Bad Gateway".utf8)))
        XCTAssertNil(OpenAICompatibleAIClient.apiErrorMessage(from: Data(#"{"error":{"message":" "}}"#.utf8)))
    }
}
