import Foundation

enum AudioTranscriptionError: LocalizedError, Equatable {
    case notConfigured
    case invalidAudioFile
    case emptyResult

    var errorDescription: String? {
        switch self {
        case .notConfigured:
            "尚未配置大模型语音识别，请在 Config/Secrets.xcconfig 中填写 LLM_AUDIO_MODEL 后重试。"
        case .invalidAudioFile:
            "无法读取要识别的音频文件，请重新选择。"
        case .emptyResult:
            "没有识别到有效的英语内容，请检查音频或重新选择。"
        }
    }
}

struct AudioTranscriptionConfiguration: Equatable {
    let baseURL: URL
    let apiKey: String
    let model: String
    let endpoint: URL

    private static let placeholderValues: Set<String> = [
        "your_api_key_here",
        "your_api_key",
        "sk-xxx",
    ]

    init(baseURL: URL, apiKey: String, model: String, endpoint: URL? = nil) {
        self.baseURL = baseURL
        self.apiKey = apiKey
        self.model = model
        self.endpoint = endpoint ?? baseURL.appendingPathComponent("audio/transcriptions")
    }

    init(infoDictionary: [String: Any]) throws {
        let baseURLString = Self.value(forKey: "LLMBaseURL", in: infoDictionary)
        let apiKey = Self.value(forKey: "LLMAudioAPIKey", in: infoDictionary)
        let model = Self.value(forKey: "LLMAudioModel", in: infoDictionary)

        guard let url = URL(string: baseURLString),
              let scheme = url.scheme?.lowercased(),
              ["http", "https"].contains(scheme),
              url.host != nil,
              !model.isEmpty, !Self.isPlaceholder(model),
              !apiKey.isEmpty, !Self.isPlaceholder(apiKey) else {
            throw AudioTranscriptionError.notConfigured
        }

        let endpointString = Self.value(forKey: "LLMAudioEndpoint", in: infoDictionary)
        let endpoint: URL?
        if !endpointString.isEmpty,
           !endpointString.contains("$("),
           let endpointURL = URL(string: endpointString),
           let endpointScheme = endpointURL.scheme?.lowercased(),
           ["http", "https"].contains(endpointScheme),
           endpointURL.host != nil {
            endpoint = endpointURL
        } else {
            endpoint = nil
        }

        self.init(baseURL: url, apiKey: apiKey, model: model, endpoint: endpoint)
    }

    static func loadFromBundle(_ bundle: Bundle = .main) throws -> AudioTranscriptionConfiguration {
        try AudioTranscriptionConfiguration(infoDictionary: bundle.infoDictionary ?? [:])
    }

    private static func value(forKey key: String, in infoDictionary: [String: Any]) -> String {
        (infoDictionary[key] as? String ?? "").trimmingCharacters(in: .whitespacesAndNewlines)
    }

    private static func isPlaceholder(_ value: String) -> Bool {
        if value.hasPrefix("$(") && value.hasSuffix(")") {
            return true
        }
        return placeholderValues.contains { $0.caseInsensitiveCompare(value) == .orderedSame }
    }
}

protocol AudioTranscribing {
    func transcribe(audioURL: URL) async throws -> String
}

struct OpenAICompatibleAudioTranscriber: AudioTranscribing {
    let configuration: AudioTranscriptionConfiguration
    let session: URLSession

    init(
        configuration: AudioTranscriptionConfiguration,
        session: URLSession = OpenAICompatibleAudioTranscriber.makeDefaultSession()
    ) {
        self.configuration = configuration
        self.session = session
    }

    /// 沿用大模型客户端的模拟器直连配置，避免本机系统代理导致网关拒绝请求
    static func makeDefaultSession() -> URLSession {
        URLSession(configuration: OpenAICompatibleLLMClient.makeDefaultConfiguration())
    }

    func transcribe(audioURL: URL) async throws -> String {
        guard let audioData = try? Data(contentsOf: audioURL) else {
            throw AudioTranscriptionError.invalidAudioFile
        }
        guard let request = Self.makeRequest(
            configuration: configuration,
            audioData: audioData,
            fileName: audioURL.lastPathComponent
        ) else {
            throw LLMError.invalidResponse
        }

        let data: Data
        let response: URLResponse
        do {
            (data, response) = try await session.data(for: request)
        } catch is CancellationError {
            throw CancellationError()
        } catch {
            if Task.isCancelled { throw CancellationError() }
            let message = (error as? URLError)?.localizedDescription ?? error.localizedDescription
            throw LLMError.network(message)
        }

        guard let httpResponse = response as? HTTPURLResponse else {
            throw LLMError.invalidResponse
        }
        guard (200..<300).contains(httpResponse.statusCode) else {
            let body = String(data: data.prefix(300), encoding: .utf8)?
                .trimmingCharacters(in: .whitespacesAndNewlines) ?? ""
            throw LLMError.httpStatus(httpResponse.statusCode, body)
        }

        let decoded: TranscriptionResponse
        do {
            decoded = try JSONDecoder().decode(TranscriptionResponse.self, from: data)
        } catch {
            throw LLMError.decoding("无法解析语音识别结果")
        }

        let text = decoded.text.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !text.isEmpty else {
            throw AudioTranscriptionError.emptyResult
        }
        return text
    }

    static func makeRequest(
        configuration: AudioTranscriptionConfiguration,
        audioData: Data,
        fileName: String
    ) -> URLRequest? {
        var request = URLRequest(url: configuration.endpoint, timeoutInterval: 120)
        request.httpMethod = "POST"
        let boundary = "Boundary-\(UUID().uuidString)"
        request.setValue("Bearer \(configuration.apiKey)", forHTTPHeaderField: "Authorization")
        request.setValue("multipart/form-data; boundary=\(boundary)", forHTTPHeaderField: "Content-Type")
        request.setValue("application/json", forHTTPHeaderField: "Accept")
        request.httpBody = makeMultipartBody(
            boundary: boundary,
            model: configuration.model,
            audioData: audioData,
            fileName: fileName
        )
        return request
    }

    static func makeMultipartBody(
        boundary: String,
        model: String,
        audioData: Data,
        fileName: String
    ) -> Data {
        var body = Data()

        func append(_ string: String) {
            body.append(Data(string.utf8))
        }

        func appendField(name: String, value: String) {
            append("--\(boundary)\r\n")
            append("Content-Disposition: form-data; name=\"\(name)\"\r\n\r\n")
            append("\(value)\r\n")
        }

        appendField(name: "model", value: model)
        appendField(name: "language", value: "en")
        appendField(name: "response_format", value: "json")
        append("--\(boundary)\r\n")
        append("Content-Disposition: form-data; name=\"file\"; filename=\"\(fileName)\"\r\n")
        append("Content-Type: \(mimeType(for: fileName))\r\n\r\n")
        body.append(audioData)
        append("\r\n--\(boundary)--\r\n")
        return body
    }

    static func mimeType(for fileName: String) -> String {
        switch (fileName as NSString).pathExtension.lowercased() {
        case "m4a":
            "audio/mp4"
        case "mp3":
            "audio/mpeg"
        case "wav":
            "audio/wav"
        case "aac":
            "audio/aac"
        default:
            "application/octet-stream"
        }
    }

    private struct TranscriptionResponse: Decodable {
        let text: String
    }
}
