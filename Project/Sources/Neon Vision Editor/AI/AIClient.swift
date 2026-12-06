import Foundation

enum AIClientNetwork {
    nonisolated static func configure(_ request: inout URLRequest) {
        request.timeoutInterval = 45
        request.httpShouldHandleCookies = false
        request.cachePolicy = .reloadIgnoringLocalCacheData
    }

    nonisolated static func makeSession(resourceTimeout: TimeInterval? = nil) -> URLSession {
        let configuration = URLSessionConfiguration.ephemeral
        if let resourceTimeout { configuration.timeoutIntervalForResource = resourceTimeout }
        return URLSession(configuration: configuration, delegate: SameHostRedirectDelegate(), delegateQueue: nil)
    }
}

private final class SameHostRedirectDelegate: NSObject, URLSessionTaskDelegate {
    func urlSession(
        _ session: URLSession,
        task: URLSessionTask,
        willPerformHTTPRedirection response: HTTPURLResponse,
        newRequest request: URLRequest,
        completionHandler: @escaping (URLRequest?) -> Void
    ) {
        guard let source = task.currentRequest?.url ?? task.originalRequest?.url,
              let destination = request.url,
              source.scheme?.lowercased() == destination.scheme?.lowercased(),
              source.host?.caseInsensitiveCompare(destination.host ?? "") == .orderedSame else {
            completionHandler(nil)
            return
        }
        completionHandler(request)
    }
}

private enum AIClientError: LocalizedError {
    case httpStatus(Int)
    case emptyResponse

    var errorDescription: String? {
        switch self {
        case .httpStatus(let status): "Provider returned HTTP status \(status)."
        case .emptyResponse: "Provider returned an empty response."
        }
    }
}

#if false
// This enum is defined in ContentView.swift; this is here to avoid redefinition errors.

public enum AIModel {
    case appleIntelligence
    case grok
    // New cases (non-compiling stub for reference)
    case openAI
    case gemini
}
#endif

// MARK: - Types

public protocol AIClient {
    var usesEditorAgentPrompt: Bool { get }
    func streamSuggestions(prompt: String) -> AsyncStream<String>
    func lastErrorMessage() async -> String?
    func latestAgentResult() async -> EditorAgentRunResult?
}

public extension AIClient {
    var usesEditorAgentPrompt: Bool { false }
    func lastErrorMessage() async -> String? { nil }
    func latestAgentResult() async -> EditorAgentRunResult? { nil }
}

public final class AppleIntelligenceAIClient: AIClient {
    private let session = AppleFM.ChatSession()

    public init() {}

    public func streamSuggestions(prompt: String) -> AsyncStream<String> {
        AsyncStream { continuation in
            let task = Task { @MainActor in
                defer { continuation.finish() }
                let stream = session.stream(prompt: prompt)
                for await chunk in stream {
                    guard !Task.isCancelled else { return }
                    continuation.yield(chunk)
                }
            }
            continuation.onTermination = { _ in task.cancel() }
        }
    }

    public func lastErrorMessage() async -> String? {
        await MainActor.run { session.lastErrorMessage }
    }
}

final class OpenAIAIClient: AIClient {
    private let apiKey: String
    private let model: String

    init(apiKey: String, model: String = "gpt-4o-mini") {
        self.apiKey = apiKey
        self.model = model
    }

    func streamSuggestions(prompt: String) -> AsyncStream<String> {
        // For simplicity, use non-streaming completion and yield once. You can upgrade to SSE later.
        return AsyncStream { continuation in
            let apiKey = self.apiKey
            let model = self.model
            let task = Task {
                do {
                    guard let url = URL(string: "https://api.openai.com/v1/chat/completions") else {
                        continuation.finish()
                        return
                    }
                    var request = URLRequest(url: url)
                    request.httpMethod = "POST"
                    AIClientNetwork.configure(&request)
                    request.setValue("Bearer \(apiKey)", forHTTPHeaderField: "Authorization")
                    request.setValue("application/json", forHTTPHeaderField: "Content-Type")
                    let body: [String: Any] = [
                        "model": model,
                        "messages": [["role": "user", "content": prompt]],
                        "max_tokens": 512
                    ]
                    request.httpBody = try JSONSerialization.data(withJSONObject: body)
                    let session = AIClientNetwork.makeSession()
                    let (data, response) = try await session.data(for: request)
                    guard let http = response as? HTTPURLResponse, (200...299).contains(http.statusCode) else {
                        throw AIClientError.httpStatus((response as? HTTPURLResponse)?.statusCode ?? -1)
                    }
                    if let text = try? JSONSerialization.jsonObject(with: data) as? [String: Any],
                       let choices = text["choices"] as? [[String: Any]],
                       let first = choices.first,
                       let msg = first["message"] as? [String: Any],
                       let content = msg["content"] as? String {
                        continuation.yield(content)
                    } else {
                        throw AIClientError.emptyResponse
                    }
                } catch {
                    AIActivityLog.record("OpenAI request failed: \(error.localizedDescription)", level: .error, source: "Completion")
                }
                continuation.finish()
            }
            continuation.onTermination = { _ in task.cancel() }
        }
    }
}

final class GeminiAIClient: AIClient {
    private let apiKey: String
    private let model: String

    init(apiKey: String, model: String = "gemini-2.5-flash-lite") {
        self.apiKey = apiKey
        self.model = model
    }

    func streamSuggestions(prompt: String) -> AsyncStream<String> {
        // Use text generation via non-streaming and yield once.
        return AsyncStream { continuation in
            let apiKey = self.apiKey
            let model = self.model
            let task = Task {
                do {
                    guard let url = URL(string: "https://generativelanguage.googleapis.com/v1beta/models/\(model):generateContent") else {
                        continuation.finish()
                        return
                    }
                    var request = URLRequest(url: url)
                    request.httpMethod = "POST"
                    AIClientNetwork.configure(&request)
                    request.setValue(apiKey, forHTTPHeaderField: "x-goog-api-key")
                    request.setValue("application/json", forHTTPHeaderField: "Content-Type")
                    let body: [String: Any] = [
                        "contents": [[
                            "parts": [["text": prompt]]
                        ]],
                        "generationConfig": ["maxOutputTokens": 512]
                    ]
                    request.httpBody = try JSONSerialization.data(withJSONObject: body)
                    let (data, response) = try await AIClientNetwork.makeSession().data(for: request)
                    guard let http = response as? HTTPURLResponse, (200...299).contains(http.statusCode) else {
                        throw AIClientError.httpStatus((response as? HTTPURLResponse)?.statusCode ?? -1)
                    }
                    if let json = try? JSONSerialization.jsonObject(with: data) as? [String: Any],
                       let candidates = json["candidates"] as? [[String: Any]],
                       let first = candidates.first,
                       let content = first["content"] as? [String: Any],
                       let parts = content["parts"] as? [[String: Any]],
                       let text = parts.first?["text"] as? String {
                        continuation.yield(text)
                    } else {
                        throw AIClientError.emptyResponse
                    }
                } catch {
                    AIActivityLog.record("Gemini request failed: \(error.localizedDescription)", level: .error, source: "Completion")
                }
                continuation.finish()
            }
            continuation.onTermination = { _ in task.cancel() }
        }
    }
}

final class AnthropicAIClient: AIClient {
    private let apiKey: String
    private let model: String

    init(apiKey: String, model: String = "claude-3-5-haiku-latest") {
        self.apiKey = apiKey
        self.model = model
    }

    func streamSuggestions(prompt: String) -> AsyncStream<String> {
        return AsyncStream { continuation in
            let apiKey = self.apiKey
            let model = self.model
            let task = Task {
                do {
                    guard let url = URL(string: "https://api.anthropic.com/v1/messages") else {
                        continuation.finish()
                        return
                    }
                    var request = URLRequest(url: url)
                    request.httpMethod = "POST"
                    AIClientNetwork.configure(&request)
                    request.setValue(apiKey, forHTTPHeaderField: "x-api-key")
                    request.setValue("2023-06-01", forHTTPHeaderField: "anthropic-version")
                    request.setValue("application/json", forHTTPHeaderField: "Content-Type")
                    let body: [String: Any] = [
                        "model": model,
                        "max_tokens": 512,
                        "messages": [
                            ["role": "user", "content": prompt]
                        ]
                    ]
                    request.httpBody = try JSONSerialization.data(withJSONObject: body)
                    let (data, response) = try await AIClientNetwork.makeSession().data(for: request)
                    guard let http = response as? HTTPURLResponse, (200...299).contains(http.statusCode) else {
                        throw AIClientError.httpStatus((response as? HTTPURLResponse)?.statusCode ?? -1)
                    }
                    if let json = try JSONSerialization.jsonObject(with: data) as? [String: Any],
                       let content = json["content"] as? [[String: Any]],
                       let first = content.first,
                       let text = first["text"] as? String {
                        continuation.yield(text)
                    } else if let json = try JSONSerialization.jsonObject(with: data) as? [String: Any],
                              let message = json["message"] as? [String: Any],
                              let content = message["content"] as? [[String: Any]],
                              let first = content.first,
                              let text = first["text"] as? String {
                        continuation.yield(text)
                    } else {
                        throw AIClientError.emptyResponse
                    }
                } catch {
                    AIActivityLog.record("Anthropic request failed: \(error.localizedDescription)", level: .error, source: "Completion")
                }
                continuation.finish()
            }
            continuation.onTermination = { _ in task.cancel() }
        }
    }
}

// Streaming Grok AIClient using xAI API Server-Sent Events
final class GrokAIClientStreaming: AIClient {
    private let apiKey: String
    private let model: String

    init(apiKey: String, model: String = "grok-3-beta") {
        self.apiKey = apiKey
        self.model = model
    }

    func streamSuggestions(prompt: String) -> AsyncStream<String> {
        return AsyncStream { continuation in
            let apiKey = self.apiKey
            let model = self.model
            // Build streaming request
            guard let url = URL(string: "https://api.x.ai/v1/chat/completions") else {
                continuation.finish()
                return
            }
            var request = URLRequest(url: url)
            request.httpMethod = "POST"
            AIClientNetwork.configure(&request)
            request.setValue("Bearer \(apiKey)", forHTTPHeaderField: "Authorization")
            request.setValue("application/json", forHTTPHeaderField: "Content-Type")
            let body: [String: Any] = [
                "model": model,
                "messages": [["role": "user", "content": prompt]],
                "stream": true,
                "max_tokens": 512
            ]
            request.httpBody = try? JSONSerialization.data(withJSONObject: body)

            let task = AIClientNetwork.makeSession().dataTask(with: request) { data, response, error in
                // Non-streaming fallback: yield once if server doesn't stream
                if let data, let http = response as? HTTPURLResponse, (200...299).contains(http.statusCode) {
                    if let content = GrokAIClientStreaming.extractContent(from: data), !content.isEmpty {
                        continuation.yield(content)
                    }
                }
                continuation.finish()
            }

            // Prefer streaming via bytes task when available
            if #available(macOS 12.0, *) {
                let session = AIClientNetwork.makeSession()
                let streamingTask = Task {
                    do {
                        let (bytes, response) = try await session.bytes(for: request)
                        guard let http = response as? HTTPURLResponse, (200...299).contains(http.statusCode) else {
                            continuation.finish(); return
                        }
                        for try await line in bytes.lines {
                            // xAI SSE format: lines starting with "data: {json}"
                            guard line.hasPrefix("data:") else { continue }
                            let jsonPart = line.dropFirst(5).trimmingCharacters(in: .whitespaces)
                            if jsonPart == "[DONE]" { break }
                            if let data = jsonPart.data(using: .utf8),
                               let chunk = GrokAIClientStreaming.extractDelta(from: data), !chunk.isEmpty {
                                continuation.yield(chunk)
                            }
                        }
                    } catch where !Task.isCancelled {
                        // Fall back to non-streaming task
                        task.resume()
                    }
                    continuation.finish()
                }
                continuation.onTermination = { _ in
                    streamingTask.cancel()
                    task.cancel()
                }
            } else {
                // Fallback for older macOS
                task.resume()
                continuation.onTermination = { _ in task.cancel() }
            }
        }
    }

    nonisolated private static func extractContent(from data: Data) -> String? {
        guard let obj = try? JSONSerialization.jsonObject(with: data) as? [String: Any],
              let choices = obj["choices"] as? [[String: Any]],
              let first = choices.first,
              let message = first["message"] as? [String: Any],
              let content = message["content"] as? String else { return nil }
        return content
    }

    nonisolated private static func extractDelta(from data: Data) -> String? {
        guard let obj = try? JSONSerialization.jsonObject(with: data) as? [String: Any] else { return nil }
        if let choices = obj["choices"] as? [[String: Any]],
           let first = choices.first,
           let delta = first["delta"] as? [String: Any],
           let content = delta["content"] as? String {
            return content
        }
        // some providers may stream as { "choices": [{"message": {"content": "..."}}] }
        if let choices = obj["choices"] as? [[String: Any]],
           let first = choices.first,
           let message = first["message"] as? [String: Any],
           let content = message["content"] as? String {
            return content
        }
        return nil
    }
}

// OpenAI-compatible client for endpoints that speak the v1 chat-completions
// API (POST /v1/chat/completions, Bearer auth, choices[].message.content).
// Used for OpenCode Go, Cheaper Inference, API Route and user-configured custom providers. The base URL and
// model are supplied per provider; an empty key sends no Authorization header
// so local/keyless servers work.
final class OpenAICompatibleAIClient: AIClient {
    private let apiKey: String
    private let baseURL: String
    let model: String
    private let requestTimeout: TimeInterval
    let extraHeaders: [String: String]
    // The id of the latest request and its error. A request only writes its
    // error while it is still the latest one, so a cancelled request that
    // finishes late cannot overwrite the result of a retry.
    private let errorState = NVELock<(requestID: UUID?, message: String?)>((nil, nil))

    init(
        apiKey: String,
        baseURL: String,
        model: String,
        requestTimeout: TimeInterval = 45,
        extraHeaders: [String: String] = [:]
    ) {
        self.apiKey = apiKey
        self.baseURL = baseURL
        self.model = model
        self.requestTimeout = Self.clampedTimeout(requestTimeout)
        self.extraHeaders = extraHeaders
    }

    func lastErrorMessage() async -> String? {
        errorState.withLock { $0.message }
    }

    func streamSuggestions(prompt: String) -> AsyncStream<String> {
        return AsyncStream { continuation in
            let apiKey = self.apiKey
            let model = self.model
            let requestTimeout = self.requestTimeout
            let extraHeaders = self.extraHeaders
            let errorState = self.errorState
            let requestID = UUID()
            errorState.withLock { $0 = (requestID, nil) }
            let recordError: @Sendable (String) -> Void = { message in
                errorState.withLock { state in
                    if state.requestID == requestID { state.message = message }
                }
            }
            let endpoint = OpenAICompatibleAIClient.chatCompletionsURL(from: self.baseURL)
            let task = Task {
                do {
                    guard let url = endpoint else {
                        AIActivityLog.record("OpenAI-compatible: invalid base URL", level: .error, source: "Completion")
                        continuation.finish()
                        return
                    }
                    let request = try OpenAICompatibleAIClient.makeChatRequest(
                        url: url,
                        apiKey: apiKey,
                        model: model,
                        prompt: prompt,
                        timeout: requestTimeout,
                        extraHeaders: extraHeaders
                    )
                    let session = AIClientNetwork.makeSession()
                    let (data, response) = try await session.data(for: request)
                    guard let http = response as? HTTPURLResponse, (200...299).contains(http.statusCode) else {
                        let status = (response as? HTTPURLResponse)?.statusCode ?? -1
                        let apiMessage = OpenAICompatibleAIClient.apiErrorMessage(from: data)
                        let detail = apiMessage.map { ": \($0)" } ?? ""
                        AIActivityLog.record("OpenAI-compatible request failed: HTTP \(status) (model \(model))\(detail)", level: .error, source: "Completion")
                        if !Task.isCancelled {
                            recordError(apiMessage.map { "The provider returned HTTP \(status): \($0)" }
                                ?? "The provider returned HTTP \(status).")
                        }
                        continuation.finish()
                        return
                    }
                    if let text = try? JSONSerialization.jsonObject(with: data) as? [String: Any],
                       let choices = text["choices"] as? [[String: Any]],
                       let first = choices.first,
                       let msg = first["message"] as? [String: Any],
                       let content = msg["content"] as? String, !content.isEmpty {
                        continuation.yield(content)
                    } else {
                        // Empty content usually means the token budget was consumed by
                        // reasoning before any answer was produced (finish_reason "length").
                        let finishReason = ((try? JSONSerialization.jsonObject(with: data) as? [String: Any])?["choices"] as? [[String: Any]])?.first?["finish_reason"] as? String ?? "unknown"
                        AIActivityLog.record("OpenAI-compatible: empty content (model \(model), finish_reason \(finishReason)); raise max_tokens or use a non-reasoning model", level: .warning, source: "Completion")
                    }
                } catch {
                    AIActivityLog.record("OpenAI-compatible request error: \(error.localizedDescription)", level: .error, source: "Completion")
                    if !Task.isCancelled {
                        recordError(error.localizedDescription)
                    }
                }
                continuation.finish()
            }
            continuation.onTermination = { _ in task.cancel() }
        }
    }

    // Builds the chat-completions request, including any provider headers such
    // as OpenCode Go's x-opencode-session.
    nonisolated static func makeChatRequest(
        url: URL,
        apiKey: String,
        model: String,
        prompt: String,
        timeout: TimeInterval,
        extraHeaders: [String: String]
    ) throws -> URLRequest {
        var request = URLRequest(url: url)
        request.httpMethod = "POST"
        AIClientNetwork.configure(&request)
        request.timeoutInterval = timeout
        if !apiKey.isEmpty {
            request.setValue("Bearer \(apiKey)", forHTTPHeaderField: "Authorization")
        }
        request.setValue("application/json", forHTTPHeaderField: "Content-Type")
        for (field, value) in extraHeaders {
            request.setValue(value, forHTTPHeaderField: field)
        }
        // OpenCode Zen models are reasoning models: they spend tokens
        // on reasoning_content before writing the answer to content.
        // The budget must cover reasoning AND the completion, or content
        // comes back empty with finish_reason "length".
        let body: [String: Any] = [
            "model": model,
            "messages": [["role": "user", "content": prompt]],
            "max_tokens": 1024
        ]
        request.httpBody = try JSONSerialization.data(withJSONObject: body)
        return request
    }

    // Builds the chat request this client would send, for tests.
    func makeChatRequest(prompt: String) throws -> URLRequest? {
        guard let url = Self.chatCompletionsURL(from: baseURL) else { return nil }
        return try Self.makeChatRequest(
            url: url,
            apiKey: apiKey,
            model: model,
            prompt: prompt,
            timeout: requestTimeout,
            extraHeaders: extraHeaders
        )
    }

    // Reads the human-readable message from an error body, either
    // {"error":{"message":…}} (OpenAI and OpenCode) or {"message":…}.
    nonisolated static func apiErrorMessage(from data: Data) -> String? {
        guard let object = try? JSONSerialization.jsonObject(with: data) as? [String: Any] else {
            return nil
        }
        let nested = (object["error"] as? [String: Any])?["message"] as? String
        let message = (nested ?? object["message"] as? String)?
            .trimmingCharacters(in: .whitespacesAndNewlines)
        guard let message, !message.isEmpty else { return nil }
        return String(message.prefix(300))
    }

    // Accepts either a full chat-completions URL or a base URL and normalizes to
    // the v1 chat-completions endpoint.
    nonisolated static func chatCompletionsURL(from raw: String) -> URL? {
        let trimmed = raw.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !trimmed.isEmpty else { return nil }
        if trimmed.hasSuffix("/chat/completions") {
            return URL(string: trimmed)
        }
        let base = trimmed.hasSuffix("/") ? String(trimmed.dropLast()) : trimmed
        return URL(string: base + "/chat/completions")
    }

    // A lightweight endpoint probe used by the Custom Provider diagnostics action.
    nonisolated static func modelsURL(from raw: String) -> URL? {
        let trimmed = raw.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !trimmed.isEmpty else { return nil }
        let suffix = "/chat/completions"
        let base = trimmed.hasSuffix(suffix)
            ? String(trimmed.dropLast(suffix.count))
            : (trimmed.hasSuffix("/") ? String(trimmed.dropLast()) : trimmed)
        return URL(string: base + "/models")
    }

    nonisolated static func healthCheck(
        baseURL: String,
        apiKey: String,
        timeoutInterval: TimeInterval = 10
    ) async throws -> TimeInterval {
        guard let url = modelsURL(from: baseURL) else {
            throw URLError(.badURL)
        }

        var request = URLRequest(url: url)
        request.httpMethod = "GET"
        AIClientNetwork.configure(&request)
        request.timeoutInterval = clampedTimeout(timeoutInterval)
        if !apiKey.isEmpty {
            request.setValue("Bearer \(apiKey)", forHTTPHeaderField: "Authorization")
        }

        let start = Date()
        let session = AIClientNetwork.makeSession()
        let (_, response) = try await session.data(for: request)
        guard let http = response as? HTTPURLResponse else {
            throw URLError(.badServerResponse)
        }
        guard (200...299).contains(http.statusCode) else {
            throw NSError(
                domain: "OpenAICompatibleAIClient",
                code: http.statusCode,
                userInfo: [NSLocalizedDescriptionKey: "Custom provider returned HTTP \(http.statusCode)."]
            )
        }
        return Date().timeIntervalSince(start) * 1000.0
    }

    nonisolated static func clampedTimeout(_ timeout: TimeInterval) -> TimeInterval {
        min(max(timeout, 15), 600)
    }
}

nonisolated func isSecureOpenAICompatibleBaseURL(_ raw: String) -> Bool {
    guard let url = OpenAICompatibleAIClient.chatCompletionsURL(from: raw),
          let scheme = url.scheme?.lowercased(),
          url.host?.isEmpty == false else {
        return false
    }
    if scheme == "https" {
        return true
    }
    if scheme == "http", let host = url.host?.lowercased() {
        return isLoopbackOpenAICompatibleHost(host)
    }
    return false
}

private nonisolated func isLoopbackOpenAICompatibleHost(_ host: String) -> Bool {
    host == "localhost" || host == "::1" || host.hasPrefix("127.")
}

// Fixed configuration for the hosted OpenCode Go (OpenCode Zen) endpoint. Like
// the other providers, the model is fixed in code rather than user-selectable.
// deepseek-v4.1-flash is chosen for the highest rate limits among the supported
// models (deepseek-v4-flash was removed from OpenCode Go, #1146). Note: only the
// OpenAI-compatible models (GLM, DeepSeek, Kimi) work via this /chat/completions client; MiniMax and Qwen use OpenCode's Anthropic-style
// /v1/messages endpoint, so the default must stay an OpenAI-compatible model.
// These are reasoning models (they spend a large token budget on reasoning before
// the answer), so completion latency is high — best used on demand, not inline.
// Available models: https://opencode.ai/zen/go/v1/models
enum OpenCodeGoConfig {
    static let baseURL = "https://opencode.ai/zen/go/v1"
    nonisolated static let defaultModel = "deepseek-v4.1-flash"
    // Model ids OpenCode Go no longer serves; a saved one falls back to the default.
    nonisolated static let retiredModels: Set<String> = ["deepseek-v4-flash"]
    // The gateway rejects chat requests without this header (MissingSessionID, #1146).
    nonisolated static let sessionHeaderField = "x-opencode-session"
    // One session id per app run, so the gateway can route requests consistently.
    nonisolated static let sessionID = UUID().uuidString.lowercased()

    nonisolated static func resolvedModel(_ configured: String?) -> String {
        let model = configured?.trimmingCharacters(in: .whitespacesAndNewlines) ?? ""
        return model.isEmpty || retiredModels.contains(model) ? defaultModel : model
    }

    static func makeClient(apiKey: String, configuredModel: String?) -> OpenAICompatibleAIClient {
        OpenAICompatibleAIClient(
            apiKey: apiKey,
            baseURL: baseURL,
            model: resolvedModel(configuredModel),
            extraHeaders: [sessionHeaderField: sessionID]
        )
    }
}

// Fixed configuration for the hosted Cheaper Inference endpoint, an
// OpenAI-compatible gateway (POST /v1/chat/completions, Bearer auth).
// gpt-5.4-mini is the default; the model id can be changed in Settings.
// Available models: https://api.cheaperinference.com/public/models
enum CheaperInferenceConfig {
    static let baseURL = "https://api.cheaperinference.com/v1"
    static let defaultModel = "gpt-5.4-mini"
}

// Fixed configuration for the hosted API Route endpoint, an OpenAI-compatible
// gateway (POST /v1/chat/completions, Bearer auth) (#957). The model id can be
// changed in Settings; a key can be limited to some models.
// Available models: https://www.api-route.com/pricing
enum APIRouteConfig {
    static let baseURL = "https://global.api-route.com/v1"
    static let defaultModel = "claude-haiku-4-5"
    static let modelDefaultsKey = "APIRouteModelID"
}

// UserDefaults keys for the user-configured custom OpenAI-compatible provider.
enum CustomProviderConfig {
    static let baseURLDefaultsKey = "CustomProviderBaseURL"
    static let modelDefaultsKey = "CustomProviderModel"
    static let timeoutDefaultsKey = "CustomProviderTimeoutSeconds"
    static let defaultTimeout: TimeInterval = 90
    static let supportedTimeouts: [TimeInterval] = [30, 45, 90, 120, 180, 300]

    static var requestTimeout: TimeInterval {
        let stored = UserDefaults.standard.double(forKey: timeoutDefaultsKey)
        let timeout = stored > 0 ? stored : defaultTimeout
        return OpenAICompatibleAIClient.clampedTimeout(timeout)
    }
}

struct AIClientFactory {
    static func makeClient(for model: AIModel,
                           grokAPITokenProvider: () -> String? = { nil },
                           openAIKeyProvider: () -> String? = { nil },
                           geminiKeyProvider: () -> String? = { nil },
                           anthropicKeyProvider: () -> String? = { nil },
                           openCodeGoKeyProvider: () -> String? = { nil },
                           openCodeGoModelProvider: () -> String? = { nil },
                           cheaperInferenceKeyProvider: () -> String? = { nil },
                           cheaperInferenceModelProvider: () -> String? = { nil },
                           apiRouteKeyProvider: () -> String? = { nil },
                           apiRouteModelProvider: () -> String? = { nil },
                           customKeyProvider: () -> String? = { nil },
                           customBaseURLProvider: () -> String? = { nil },
                           customModelProvider: () -> String? = { nil },
                           customTimeoutProvider: () -> TimeInterval = { CustomProviderConfig.requestTimeout }) -> AIClient? {
        switch model {
        case .appleIntelligence:
            // Default to Apple Intelligence client
            return AppleIntelligenceAIClient()
        case .grok:
            if let token = grokAPITokenProvider()?.trimmingCharacters(in: .whitespacesAndNewlines), !token.isEmpty {
                return GrokAIClientStreaming(apiKey: token)
            }
            // Fallback to Apple Intelligence when no Grok key
            return AppleIntelligenceAIClient()
        case .openAI:
            if let key = openAIKeyProvider()?.trimmingCharacters(in: .whitespacesAndNewlines), !key.isEmpty {
                return OpenAIAIClient(apiKey: key)
            }
            // Fallback to Apple Intelligence when no OpenAI key
            return AppleIntelligenceAIClient()
        case .gemini:
            if let key = geminiKeyProvider()?.trimmingCharacters(in: .whitespacesAndNewlines), !key.isEmpty {
                return GeminiAIClient(apiKey: key)
            }
            // Fallback to Apple Intelligence when no Gemini key
            return AppleIntelligenceAIClient()
        case .anthropic:
            if let key = anthropicKeyProvider()?.trimmingCharacters(in: .whitespacesAndNewlines), !key.isEmpty {
                return AnthropicAIClient(apiKey: key)
            }
            return AppleIntelligenceAIClient()
        case .openCodeGo:
            if let key = openCodeGoKeyProvider()?.trimmingCharacters(in: .whitespacesAndNewlines), !key.isEmpty {
                return OpenCodeGoConfig.makeClient(apiKey: key, configuredModel: openCodeGoModelProvider())
            }
            // Fallback to Apple Intelligence when no OpenCode Go key.
            return AppleIntelligenceAIClient()
        case .cheaperInference:
            if let key = cheaperInferenceKeyProvider()?.trimmingCharacters(in: .whitespacesAndNewlines), !key.isEmpty {
                let configuredModel = cheaperInferenceModelProvider()?.trimmingCharacters(in: .whitespacesAndNewlines) ?? ""
                let model = configuredModel.isEmpty ? CheaperInferenceConfig.defaultModel : configuredModel
                return OpenAICompatibleAIClient(apiKey: key, baseURL: CheaperInferenceConfig.baseURL, model: model)
            }
            // Fallback to Apple Intelligence when no Cheaper Inference key.
            return AppleIntelligenceAIClient()
        case .apiRoute:
            if let key = apiRouteKeyProvider()?.trimmingCharacters(in: .whitespacesAndNewlines), !key.isEmpty {
                let configuredModel = apiRouteModelProvider()?.trimmingCharacters(in: .whitespacesAndNewlines) ?? ""
                let model = configuredModel.isEmpty ? APIRouteConfig.defaultModel : configuredModel
                return OpenAICompatibleAIClient(apiKey: key, baseURL: APIRouteConfig.baseURL, model: model)
            }
            // Fallback to Apple Intelligence when no API Route key.
            return AppleIntelligenceAIClient()
        case .customProvider:
            let key = customKeyProvider()?.trimmingCharacters(in: .whitespacesAndNewlines) ?? ""
            let baseURL = customBaseURLProvider()?.trimmingCharacters(in: .whitespacesAndNewlines) ?? ""
            let model = customModelProvider()?.trimmingCharacters(in: .whitespacesAndNewlines) ?? ""
            if isSecureOpenAICompatibleBaseURL(baseURL), !model.isEmpty {
                return OpenAICompatibleAIClient(
                    apiKey: key,
                    baseURL: baseURL,
                    model: model,
                    requestTimeout: customTimeoutProvider()
                )
            }
            // Fallback to Apple Intelligence until a base URL and model are configured.
            return AppleIntelligenceAIClient()
        }
    }
}
