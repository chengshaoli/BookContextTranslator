import Foundation

public enum TranslationError: LocalizedError {
    case missingConfiguration(String)
    case invalidURL(String)
    case httpError(statusCode: Int, message: String)
    case networkError(String)
    case emptyResponse

    public var errorDescription: String? {
        switch self {
        case .missingConfiguration(let detail):
            return detail
        case .invalidURL(let url):
            return "接口地址无效：\(url)"
        case .httpError(let statusCode, let message):
            return "请求失败（HTTP \(statusCode)）：\(message)"
        case .networkError(let detail):
            return "网络错误：\(detail)"
        case .emptyResponse:
            return "模型未返回有效内容，请检查模型名称或 API 配置。"
        }
    }
}

public final class LLMTranslationClient {
    public static let shared = LLMTranslationClient()

    private let session: URLSession

    private init() {
        let config = URLSessionConfiguration.default
        config.timeoutIntervalForRequest = 45
        config.timeoutIntervalForResource = 120
        self.session = URLSession(configuration: config)
    }

    public func streamContextualTranslation(
        text: String,
        bookTitle: String?,
        bookContextHint: String?,
        provider: ProviderPreset,
        baseURL: String,
        apiKey: String,
        model: String,
        onChunk: @escaping @MainActor (String) -> Void
    ) async throws -> String {
        let endpoint = try buildChatCompletionsURL(baseURL: baseURL)
        let trimmedModel = model.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !trimmedModel.isEmpty else {
            throw TranslationError.missingConfiguration("请先在设置中填写模型名称。")
        }

        let trimmedKey = apiKey.trimmingCharacters(in: .whitespacesAndNewlines)
        if provider.requiresAPIKey && trimmedKey.isEmpty {
            throw TranslationError.missingConfiguration("请先点击右上角齿轮图标，填写 \(provider.displayName) 的 API Key。")
        }

        var request = URLRequest(url: endpoint)
        request.httpMethod = "POST"
        request.setValue("application/json", forHTTPHeaderField: "Content-Type")
        request.setValue("text/event-stream", forHTTPHeaderField: "Accept")
        if !trimmedKey.isEmpty {
            request.setValue("Bearer \(trimmedKey)", forHTTPHeaderField: "Authorization")
        }

        let userPrompt = buildUserPrompt(text: text, bookTitle: bookTitle, bookContextHint: bookContextHint)
        let payload: [String: Any] = [
            "model": trimmedModel,
            "temperature": 0.3,
            "stream": true,
            "messages": [
                ["role": "system", "content": Self.systemPrompt],
                ["role": "user", "content": userPrompt]
            ]
        ]

        request.httpBody = try JSONSerialization.data(withJSONObject: payload)

        let bytes: URLSession.AsyncBytes
        let response: URLResponse
        do {
            (bytes, response) = try await session.bytes(for: request)
        } catch let urlError as URLError {
            if urlError.code == .cancelled {
                throw CancellationError()
            }
            if provider == .ollama && (urlError.code == .cannotConnectToHost || urlError.code == .networkConnectionLost) {
                throw TranslationError.networkError("无法连接到本地 Ollama（\(baseURL)），请确认 Ollama 已启动。")
            }
            throw TranslationError.networkError(urlError.localizedDescription)
        }

        guard let httpResponse = response as? HTTPURLResponse else {
            throw TranslationError.networkError("收到未知响应格式。")
        }

        guard (200...299).contains(httpResponse.statusCode) else {
            var errorBody = ""
            for try await line in bytes.lines {
                errorBody += line
                if errorBody.count > 1000 { break }
            }
            let readable = extractAPIErrorMessage(from: errorBody) ?? (errorBody.isEmpty ? HTTPURLResponse.localizedString(forStatusCode: httpResponse.statusCode) : errorBody)
            throw TranslationError.httpError(statusCode: httpResponse.statusCode, message: readable)
        }

        var fullText = ""
        var rawLinesFallback: [String] = []

        for try await line in bytes.lines {
            try Task.checkCancellation()
            let trimmed = line.trimmingCharacters(in: .whitespacesAndNewlines)
            guard !trimmed.isEmpty else { continue }

            if trimmed.hasPrefix("data:") {
                let dataPart = trimmed.dropFirst(5).trimmingCharacters(in: .whitespaces)
                if dataPart == "[DONE]" {
                    break
                }
                if let delta = extractStreamDelta(from: dataPart), !delta.isEmpty {
                    fullText += delta
                    await onChunk(delta)
                }
            } else {
                rawLinesFallback.append(trimmed)
            }
        }

        // Fallback in case a custom OpenAI-compatible server ignored stream=true and returned a single JSON object
        if fullText.isEmpty, !rawLinesFallback.isEmpty {
            let joined = rawLinesFallback.joined(separator: "\n")
            if let content = extractNonStreamContent(from: joined), !content.isEmpty {
                fullText = content
                await onChunk(content)
            }
        }

        if fullText.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty {
            throw TranslationError.emptyResponse
        }

        return fullText
    }

    public func testConnection(
        provider: ProviderPreset,
        baseURL: String,
        apiKey: String,
        model: String
    ) async throws -> TimeInterval {
        let start = Date()
        _ = try await streamContextualTranslation(
            text: "Hello, world.",
            bookTitle: nil,
            bookContextHint: nil,
            provider: provider,
            baseURL: baseURL,
            apiKey: apiKey,
            model: model,
            onChunk: { _ in }
        )
        return Date().timeIntervalSince(start)
    }

    private func buildChatCompletionsURL(baseURL: String) throws -> URL {
        let trimmed = baseURL.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !trimmed.isEmpty else {
            throw TranslationError.missingConfiguration("请先在设置中填写 API Base URL。")
        }

        var normalized = trimmed
        while normalized.hasSuffix("/") {
            normalized.removeLast()
        }

        let endpointString: String
        if normalized.hasSuffix("/chat/completions") {
            endpointString = normalized
        } else if normalized.hasSuffix("/v1") || normalized.hasSuffix("/openai") {
            endpointString = normalized + "/chat/completions"
        } else {
            endpointString = normalized + "/v1/chat/completions"
        }

        guard let url = URL(string: endpointString), url.scheme != nil, url.host != nil else {
            throw TranslationError.invalidURL(endpointString)
        }
        return url
    }

    private func buildUserPrompt(text: String, bookTitle: String?, bookContextHint: String?) -> String {
        var contextParts: [String] = []
        if let bookTitle, !bookTitle.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty {
            contextParts.append("摘录来源书籍：\(bookTitle)")
        }
        if let bookContextHint, !bookContextHint.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty {
            contextParts.append("读者补充背景：\(bookContextHint)")
        }

        let contextBlock = contextParts.isEmpty
            ? ""
            : "【阅读背景】\n" + contextParts.joined(separator: "\n") + "\n\n"

        return """
        \(contextBlock)【原文】
        \(text)
        """
    }

    private func extractStreamDelta(from jsonString: String) -> String? {
        guard let data = jsonString.data(using: .utf8),
              let obj = try? JSONSerialization.jsonObject(with: data) as? [String: Any],
              let choices = obj["choices"] as? [[String: Any]],
              let first = choices.first else {
            return nil
        }

        if let delta = first["delta"] as? [String: Any],
           let content = delta["content"] as? String {
            return content
        }
        if let message = first["message"] as? [String: Any],
           let content = message["content"] as? String {
            return content
        }
        return nil
    }

    private func extractNonStreamContent(from jsonString: String) -> String? {
        guard let data = jsonString.data(using: .utf8),
              let obj = try? JSONSerialization.jsonObject(with: data) as? [String: Any],
              let choices = obj["choices"] as? [[String: Any]],
              let first = choices.first,
              let message = first["message"] as? [String: Any],
              let content = message["content"] as? String else {
            return nil
        }
        return content
    }

    private func extractAPIErrorMessage(from body: String) -> String? {
        guard let data = body.data(using: .utf8),
              let obj = try? JSONSerialization.jsonObject(with: data) as? [String: Any] else {
            return nil
        }
        if let err = obj["error"] as? [String: Any], let msg = err["message"] as? String {
            return msg
        }
        if let msg = obj["message"] as? String {
            return msg
        }
        return nil
    }

    private static let systemPrompt = """
    你是一位精通中英文原版书阅读的资深翻译与阅读教练。读者正在 Mac 的 Apple Books 上阅读英文书籍，会划选看不懂的单词、短语、整句或短段落发给你。

    请严格按以下简洁、清晰的 Markdown 结构回复（不要寒暄，不要废话）：

    ### 语境译文
    给出忠实、地道、流畅的中文译文，准确传达原文的语气、逻辑关系和学科语境（如果有提供书籍背景，优先贴合该书领域术语）。如果读者只发了单个词或短语，给出其最核心的中文释义及常见语境含义。

    ### 难词与熟词僻义
    挑出原文中最容易让中文读者卡壳的 2～6 个核心生词、短语搭配或「熟词僻义」（若输入本身就是单个词/短语，则深入讲解该词）。每条使用无序列表：
    - **原词/短语**（词性，简明音标）：**在本句中的精确含义** —— 用一两句话说明为什么在这里这样理解，以及它和常见字面义的区别或实用搭配。

    ### 句式与逻辑点拨
    仅当原文存在长难句结构、倒装/省略、隐喻、反讽或重要逻辑/文化背景时，用 1～3 句话一针见血地拆解；如果句子结构本身很简单，请直接省略这一节。
    """
}
