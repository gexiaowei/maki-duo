import Foundation

public struct AIEndpoint: Sendable {
    public let url: URL
    public let model: String
    public init(base: String, model: String) throws {
        let address = base.trimmingCharacters(in: .whitespacesAndNewlines)
        guard let url = URL(string: address, encodingInvalidCharacters: false),
              let host = url.host, !host.isEmpty, url.user == nil, url.password == nil,
              url.query == nil, url.fragment == nil,
              url.scheme == "https" || (url.scheme == "http" && ["localhost","127.0.0.1","[::1]"].contains(host))
        else { throw AIError("请填写 HTTPS 接口地址。本机服务也可使用 http://localhost 或 127.0.0.1。") }
        self.model = model.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !self.model.isEmpty else { throw AIError("请填写模型名称。") }
        self.url = url.path.hasSuffix("/chat/completions") ? url : url.appending(path: "chat/completions")
    }

    public func request(key: String, system: String, user: String) throws -> URLRequest {
        var request = URLRequest(url: url, timeoutInterval: 120)
        request.httpMethod = "POST"
        request.setValue("application/json", forHTTPHeaderField: "Content-Type")
        if !key.isEmpty { request.setValue("Bearer \(key)", forHTTPHeaderField: "Authorization") }
        request.httpBody = try JSONSerialization.data(withJSONObject: [
            "model": model, "stream": true,
            "messages": [["role":"system", "content":system], ["role":"user", "content":user]]
        ])
        return request
    }

    public func generate(key: String, system: String, user: String,
                         onUpdate: @MainActor (String) -> Void) async throws -> String {
        let session = URLSession(configuration: .ephemeral, delegate: NoRedirect(), delegateQueue: nil)
        defer { session.invalidateAndCancel() }
        let (bytes, response) = try await session.bytes(for: request(key: key, system: system, user: user))
        guard let http = response as? HTTPURLResponse else { throw AIError("服务未返回 HTTP 响应。") }
        switch http.statusCode {
        case 200..<300: break
        case 401, 403: throw AIError("未获授权，请检查 API Key 和模型权限。")
        case 429: throw AIError("请求过于频繁或额度不足。")
        default: throw AIError("模型服务返回 HTTP \(http.statusCode)，请检查接口地址和模型名称。")
        }
        var result = AIStream()
        var last = ContinuousClock.now
        if http.mimeType == "application/json" {
            var data = Data()
            for try await byte in bytes {
                guard data.count < 4_000_000 else { throw AIError("模型响应过长。") }
                data.append(byte)
            }
            try result.append(data, streaming: false)
        } else {
            for try await line in bytes.lines {
                try Task.checkCancellation()
                if line.hasPrefix(":") || line.hasPrefix("event:") { continue }
                let payload = (line.hasPrefix("data:") ? String(line.dropFirst(5)) : line).trimmingCharacters(in: .whitespaces)
                if payload == "[DONE]" { result.finished = true; break }
                if !payload.hasPrefix("{") { continue }
                try result.append(Data(payload.utf8), streaming: line.hasPrefix("data:"))
                if last.duration(to: .now) > .milliseconds(60) {
                    await onUpdate(result.text)
                    last = .now
                }
            }
        }
        try Task.checkCancellation()
        return try result.complete()
    }
}

private final class NoRedirect: NSObject, URLSessionTaskDelegate {
    func urlSession(_ session: URLSession, task: URLSessionTask, willPerformHTTPRedirection response: HTTPURLResponse,
                    newRequest request: URLRequest, completionHandler: @escaping (URLRequest?) -> Void) {
        completionHandler(nil)
    }
}

struct AIStream {
    var text = ""
    var finished = false
    private struct Response: Decodable {
        struct Choice: Decodable {
            struct Message: Decodable { let content: String? }
            let delta: Message?
            let message: Message?
            let finish_reason: String?
        }
        let choices: [Choice]
    }

    mutating func append(_ data: Data, streaming: Bool) throws {
        guard let response = try? JSONDecoder().decode(Response.self, from: data) else {
            throw AIError("无法读取模型响应，请检查服务是否兼容 Chat Completions。")
        }
        guard let choice = response.choices.first else { return }
        if let reason = choice.finish_reason {
            guard reason == "stop" else { throw AIError("模型未完整生成内容，请缩短输入后重试。") }
            finished = true
        }
        text += choice.delta?.content ?? choice.message?.content ?? ""
        if !streaming { finished = true }
        guard text.utf8.count < 1_000_000 else { throw AIError("生成内容过长。") }
    }

    func complete() throws -> String {
        guard finished, !text.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty else {
            throw AIError("模型返回空内容或连接中断，请重试。")
        }
        return text
    }
}
