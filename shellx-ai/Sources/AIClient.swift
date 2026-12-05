import Foundation

// MARK: - 增量

struct AIDelta {
    enum Kind {
        case content
        case thinking
    }
    let kind: Kind
    let text: String
}

// MARK: - 错误（文案对齐 SHELLX）

enum AIError: LocalizedError {
    case noKey
    case noModel
    case noBaseURL
    case http(Int, String)
    case badBody

    var errorDescription: String? {
        switch self {
        case .noKey:
            return "还没有填写 API Key。请到「设置」给当前引擎粘贴密钥。"
        case .noModel:
            return "还没有选择模型。请到「设置」填写，或点「抓取模型」。"
        case .noBaseURL:
            return "自定义接口还没有填 Base URL。"
        case .badBody:
            return "返回内容无法解析。"
        case .http(let code, let body):
            let detail = AIError.extractMessage(body)
            let suffix = detail.isEmpty ? "" : " \(detail)"
            let lower = body.lowercased()
            if lower.contains("has not activated")
                || lower.contains("activate the model")
                || lower.contains("modelnotopen")
                || lower.contains("not activated") {
                return "这个模型还没在你的账号里开通。请到方舟控制台「开通管理」开通它，或改填已开通的模型 / 接入点 ID（ep-…）。\n\n\(detail)"
            }
            switch code {
            case 401, 403:
                return "密钥无效或无权限（HTTP \(code)）。\(suffix)"
            case 402:
                return "余额或额度不足，请到对应平台检查账单。\(suffix)"
            case 404:
                return "模型名不对、没开通，或接口地址不对（HTTP 404）。豆包/方舟要先在控制台开通模型，或填接入点 ID（ep-…）。\(suffix)"
            case 429:
                return "当前访问量过大或被限流，请稍后再试。\(suffix)"
            case 400:
                return "请求被拒绝（HTTP 400）。\(suffix)"
            default:
                return "接口错误：HTTP \(code)。\(suffix)"
            }
        }
    }

    static func extractMessage(_ body: String) -> String {
        guard let d = body.data(using: .utf8),
              let obj = try? JSONSerialization.jsonObject(with: d) else {
            return String(body.prefix(180))
        }
        if let dict = obj as? [String: Any] {
            if let e = dict["error"] as? [String: Any] {
                if let m = e["message"] as? String { return m }
                if let c = e["code"] as? String { return c }
            }
            if let m = dict["message"] as? String { return m }
            if let m = dict["error"] as? String { return m }
        }
        return String(body.prefix(180))
    }
}

// MARK: - 客户端

final class AIClient {
    static let shared = AIClient()

    private let session: URLSession

    private init() {
        let cfg = URLSessionConfiguration.default
        cfg.timeoutIntervalForRequest = 120
        cfg.timeoutIntervalForResource = 300
        cfg.waitsForConnectivity = false
        session = URLSession(configuration: cfg)
    }

    // MARK: 流式对话

    func stream(provider: Provider,
                baseURL: String,
                apiKey: String,
                model: String,
                system: String,
                history: [ChatMessage],
                imageBase64: String?) -> AsyncThrowingStream<AIDelta, Error> {

        AsyncThrowingStream { continuation in
            let task = Task {
                do {
                    if provider.kind == .gemini {
                        try await self.geminiStream(continuation: continuation,
                                                    baseURL: baseURL,
                                                    apiKey: apiKey,
                                                    model: model,
                                                    system: system,
                                                    history: history,
                                                    imageBase64: imageBase64)
                    } else {
                        try await self.openAIStream(continuation: continuation,
                                                    baseURL: baseURL,
                                                    apiKey: apiKey,
                                                    model: model,
                                                    system: system,
                                                    history: history,
                                                    imageBase64: imageBase64)
                    }
                    continuation.finish()
                } catch is CancellationError {
                    continuation.finish()
                } catch {
                    continuation.finish(throwing: error)
                }
            }
            continuation.onTermination = { _ in task.cancel() }
        }
    }

    // MARK: OpenAI 兼容族

    private func openAIStream(continuation: AsyncThrowingStream<AIDelta, Error>.Continuation,
                              baseURL: String,
                              apiKey: String,
                              model: String,
                              system: String,
                              history: [ChatMessage],
                              imageBase64: String?) async throws {

        guard !apiKey.isEmpty else { throw AIError.noKey }
        guard !model.isEmpty else { throw AIError.noModel }
        guard let url = AIClient.chatURL(baseURL) else { throw AIError.noBaseURL }

        var messages: [[String: Any]] = []
        if !system.isEmpty {
            messages.append(["role": "system", "content": system])
        }

        for (index, msg) in history.enumerated() {
            let isLast = (index == history.count - 1) && msg.role == .user
            if isLast, let b64 = imageBase64 {
                messages.append([
                    "role": "user",
                    "content": [
                        ["type": "text", "text": msg.text.isEmpty ? "请看这张图片。" : msg.text],
                        ["type": "image_url",
                         "image_url": ["url": "data:image/jpeg;base64,\(b64)"]]
                    ]
                ])
            } else {
                messages.append([
                    "role": msg.role == .user ? "user" : "assistant",
                    "content": msg.text
                ])
            }
        }

        let body: [String: Any] = [
            "model": model,
            "messages": messages,
            "stream": true
        ]

        var request = URLRequest(url: url)
        request.httpMethod = "POST"
        request.setValue("application/json", forHTTPHeaderField: "Content-Type")
        request.setValue("Bearer \(apiKey)", forHTTPHeaderField: "Authorization")
        request.setValue("ShellXAI/1.0 (iOS)", forHTTPHeaderField: "User-Agent")
        request.httpBody = try JSONSerialization.data(withJSONObject: body)

        let (bytes, response) = try await session.bytes(for: request)
        try await AIClient.ensureOK(response, bytes: bytes)

        for try await line in bytes.lines {
            if Task.isCancelled { throw CancellationError() }
            guard line.hasPrefix("data:") else { continue }
            let payload = String(line.dropFirst(5)).trimmingCharacters(in: .whitespaces)
            if payload.isEmpty { continue }
            if payload == "[DONE]" { break }

            guard let data = payload.data(using: .utf8),
                  let obj = try? JSONSerialization.jsonObject(with: data) as? [String: Any] else {
                continue
            }
            if let err = obj["error"] as? [String: Any], let m = err["message"] as? String {
                throw AIError.http(200, m)
            }
            guard let choices = obj["choices"] as? [[String: Any]],
                  let delta = choices.first?["delta"] as? [String: Any] else {
                continue
            }
            if let text = delta["content"] as? String, !text.isEmpty {
                continuation.yield(AIDelta(kind: .content, text: text))
            }
            if let reason = delta["reasoning_content"] as? String, !reason.isEmpty {
                continuation.yield(AIDelta(kind: .thinking, text: reason))
            }
        }
    }

    // MARK: Gemini 原生协议

    private func geminiStream(continuation: AsyncThrowingStream<AIDelta, Error>.Continuation,
                              baseURL: String,
                              apiKey: String,
                              model: String,
                              system: String,
                              history: [ChatMessage],
                              imageBase64: String?) async throws {

        guard !apiKey.isEmpty else { throw AIError.noKey }
        guard !model.isEmpty else { throw AIError.noModel }

        var base = baseURL.trimmingCharacters(in: .whitespacesAndNewlines)
        while base.hasSuffix("/") { base.removeLast() }
        guard !base.isEmpty else { throw AIError.noBaseURL }

        let cleanModel = model.hasPrefix("models/") ? String(model.dropFirst(7)) : model
        guard var comps = URLComponents(string: "\(base)/models/\(cleanModel):streamGenerateContent") else {
            throw AIError.noBaseURL
        }
        comps.queryItems = [
            URLQueryItem(name: "alt", value: "sse"),
            URLQueryItem(name: "key", value: apiKey)
        ]
        guard let url = comps.url else { throw AIError.noBaseURL }

        var contents: [[String: Any]] = []
        for (index, msg) in history.enumerated() {
            var parts: [[String: Any]] = [["text": msg.text]]
            if index == history.count - 1, msg.role == .user, let b64 = imageBase64 {
                parts.append(["inline_data": ["mime_type": "image/jpeg", "data": b64]])
            }
            contents.append(["role": msg.role == .user ? "user" : "model", "parts": parts])
        }

        var body: [String: Any] = [
            "contents": contents,
            "generationConfig": ["temperature": 0.7, "maxOutputTokens": 4096]
        ]
        if !system.isEmpty {
            body["system_instruction"] = ["parts": [["text": system]]]
        }

        var request = URLRequest(url: url)
        request.httpMethod = "POST"
        request.setValue("application/json", forHTTPHeaderField: "Content-Type")
        request.setValue(apiKey, forHTTPHeaderField: "x-goog-api-key")
        request.setValue("ShellXAI/1.0 (iOS)", forHTTPHeaderField: "User-Agent")
        request.httpBody = try JSONSerialization.data(withJSONObject: body)

        let (bytes, response) = try await session.bytes(for: request)
        try await AIClient.ensureOK(response, bytes: bytes)

        for try await line in bytes.lines {
            if Task.isCancelled { throw CancellationError() }
            guard line.hasPrefix("data:") else { continue }
            let payload = String(line.dropFirst(5)).trimmingCharacters(in: .whitespaces)
            if payload.isEmpty { continue }

            guard let data = payload.data(using: .utf8),
                  let obj = try? JSONSerialization.jsonObject(with: data) as? [String: Any] else {
                continue
            }
            if let err = obj["error"] as? [String: Any], let m = err["message"] as? String {
                throw AIError.http(200, m)
            }
            guard let candidates = obj["candidates"] as? [[String: Any]],
                  let first = candidates.first,
                  let content = first["content"] as? [String: Any],
                  let parts = content["parts"] as? [[String: Any]] else {
                continue
            }
            for part in parts {
                guard let text = part["text"] as? String, !text.isEmpty else { continue }
                let isThought = (part["thought"] as? Bool) ?? false
                continuation.yield(AIDelta(kind: isThought ? .thinking : .content, text: text))
            }
        }
    }

    // MARK: 模型抓取

    func fetchModels(provider: Provider, baseURL: String, apiKey: String) async throws -> [String] {
        guard !apiKey.isEmpty else { throw AIError.noKey }

        var base = baseURL.trimmingCharacters(in: .whitespacesAndNewlines)
        while base.hasSuffix("/") { base.removeLast() }
        guard !base.isEmpty else { throw AIError.noBaseURL }

        if provider.kind == .gemini {
            guard var comps = URLComponents(string: "\(base)/models") else { throw AIError.noBaseURL }
            comps.queryItems = [
                URLQueryItem(name: "pageSize", value: "100"),
                URLQueryItem(name: "key", value: apiKey)
            ]
            guard let url = comps.url else { throw AIError.noBaseURL }
            let (data, response) = try await session.data(from: url)
            try AIClient.checkStatus(response, data: data)
            guard let obj = try? JSONSerialization.jsonObject(with: data) as? [String: Any],
                  let list = obj["models"] as? [[String: Any]] else {
                throw AIError.badBody
            }
            return list.compactMap { item -> String? in
                guard let name = item["name"] as? String else { return nil }
                let clean = name.hasPrefix("models/") ? String(name.dropFirst(7)) : name
                return AIClient.isChatModel(clean) ? clean : nil
            }
        }

        var path = "/models"
        if provider.id == "siliconflow" { path = "/models?sub_type=chat" }
        guard let url = URL(string: base + path) else { throw AIError.noBaseURL }

        var request = URLRequest(url: url)
        request.setValue("Bearer \(apiKey)", forHTTPHeaderField: "Authorization")
        request.setValue("ShellXAI/1.0 (iOS)", forHTTPHeaderField: "User-Agent")

        let (data, response) = try await session.data(for: request)
        try AIClient.checkStatus(response, data: data)

        guard let obj = try? JSONSerialization.jsonObject(with: data) as? [String: Any],
              let list = obj["data"] as? [[String: Any]] else {
            throw AIError.badBody
        }
        return list.compactMap { $0["id"] as? String }
            .filter { AIClient.isChatModel($0) }
    }

    /// 过滤掉语音 / 向量 / 重排 / 绘图等非对话模型，避免在列表里误选
    static func isChatModel(_ id: String) -> Bool {
        let lower = id.lowercased()
        let blocked = ["audio", "tts", "asr", "speech", "embed", "rerank",
                       "seedream", "seededit", "whisper", "aqa"]
        for word in blocked where lower.contains(word) { return false }
        return true
    }

    // MARK: 工具

    private static func chatURL(_ base: String) -> URL? {
        var b = base.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !b.isEmpty else { return nil }
        while b.hasSuffix("/") { b.removeLast() }
        if b.hasSuffix("/chat/completions") { return URL(string: b) }
        return URL(string: b + "/chat/completions")
    }

    private static func ensureOK(_ response: URLResponse,
                                 bytes: URLSession.AsyncBytes) async throws {
        guard let http = response as? HTTPURLResponse else { throw AIError.badBody }
        guard (200..<300).contains(http.statusCode) else {
            var data = Data()
            do {
                for try await byte in bytes { data.append(byte) }
            } catch {
                // 错误体读取失败可忽略
            }
            throw AIError.http(http.statusCode, String(data: data, encoding: .utf8) ?? "")
        }
    }

    private static func checkStatus(_ response: URLResponse, data: Data) throws {
        guard let http = response as? HTTPURLResponse else { throw AIError.badBody }
        guard (200..<300).contains(http.statusCode) else {
            throw AIError.http(http.statusCode, String(data: data, encoding: .utf8) ?? "")
        }
    }
}
