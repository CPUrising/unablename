import Foundation
import Security

enum ModelService: String, CaseIterable {
    case chat = "对话模型"
    case audio = "音频转写"
}

struct ModelProfile: Codable, Equatable {
    let address: URL
    let model: String
    let key: String

    init(address: String, model: String, newKey: String, saved: Self? = nil) throws {
        let raw = address.trimmingCharacters(in: .whitespacesAndNewlines)
        guard let url = URL(string: raw, encodingInvalidCharacters: false),
              url.scheme?.lowercased() == "https", url.host?.isEmpty == false,
              url.user == nil, url.password == nil, url.query == nil, url.fragment == nil,
              (1...65535).contains(url.port ?? 443) else { throw SettingsFailure.address }
        let replacement = newKey.trimmingCharacters(in: .whitespacesAndNewlines)
        let token = replacement.isEmpty && saved?.address == url ? saved?.key ?? "" : replacement
        guard !token.isEmpty, token.allSatisfy({ $0.isASCII && !$0.isWhitespace && !$0.isNewline }),
              !token.unicodeScalars.contains(where: CharacterSet.controlCharacters.contains) else {
            throw SettingsFailure.key
        }
        guard let config = try? LLMConfiguration(infoDictionary: [
            "LLMBaseURL": raw, "LLMModel": model, "LLMAPIKey": token
        ]) else { throw SettingsFailure.model }
        self.address = url
        self.model = config.model
        self.key = token
    }

    var chat: LLMConfiguration { .init(baseURL: address, model: model, apiKey: key) }
    var audio: AudioTranscriptionConfiguration {
        .init(baseURL: address, apiKey: key, model: model, endpoint: address)
    }
}

enum SettingsFailure: LocalizedError {
    case address, key, model, storage
    var errorDescription: String? {
        switch self {
        case .address: "请输入有效的 HTTPS 地址，不要包含账号、参数或片段。"
        case .key: "请输入有效密钥。更换地址后需要重新填写。"
        case .model: "请填写有效的模型名称。"
        case .storage: "无法访问系统钥匙串，请解锁设备后重试。"
        }
    }
}

struct ModelSettings {
    static let shared = ModelSettings(namespace: {
        let defaults = UserDefaults.standard
        let name = "modelSettingsNamespace"
        if let existing = defaults.string(forKey: name) { return existing }
        let id = UUID().uuidString
        defaults.set(id, forKey: name)
        return id
    }())
    let namespace: String

    private func query(_ service: ModelService) -> [String: Any] {
        [kSecClass as String: kSecClassGenericPassword,
         kSecAttrService as String: "EnglishCoach.models." + namespace,
         kSecAttrAccount as String: service == .chat ? "chat" : "audio"]
    }

    func load(_ service: ModelService) throws -> ModelProfile? {
        var request = query(service)
        request[kSecReturnData as String] = true
        var value: CFTypeRef?
        let status = SecItemCopyMatching(request as CFDictionary, &value)
        if status == errSecItemNotFound { return nil }
        guard status == errSecSuccess, let data = value as? Data else { throw SettingsFailure.storage }
        return try JSONDecoder().decode(ModelProfile.self, from: data)
    }

    func save(_ profile: ModelProfile, for service: ModelService) throws {
        let request = query(service)
        let fields: [String: Any] = [
            kSecValueData as String: try JSONEncoder().encode(profile),
            kSecAttrAccessible as String: kSecAttrAccessibleWhenUnlockedThisDeviceOnly
        ]
        var status = SecItemUpdate(request as CFDictionary, fields as CFDictionary)
        if status == errSecItemNotFound {
            status = SecItemAdd(request.merging(fields) { _, new in new } as CFDictionary, nil)
        }
        guard status == errSecSuccess else { throw SettingsFailure.storage }
    }

    func clear(_ service: ModelService) throws {
        let status = SecItemDelete(query(service) as CFDictionary)
        guard status == errSecSuccess || status == errSecItemNotFound else { throw SettingsFailure.storage }
    }

    func chatConfiguration() throws -> LLMConfiguration {
        guard let profile = try load(.chat) else { throw LLMError.missingConfiguration }
        return profile.chat
    }
}

final class RejectModelRedirects: NSObject, URLSessionTaskDelegate {
    func urlSession(_ session: URLSession, task: URLSessionTask,
                    willPerformHTTPRedirection response: HTTPURLResponse, newRequest request: URLRequest,
                    completionHandler: @escaping (URLRequest?) -> Void) {
        completionHandler(nil)
    }
}

extension LLMChatStreaming {
    func testConnection() async throws {
        try Task.checkCancellation()
        let messages = [LLMMessage(role: .user, content: "你好，请回复 OK。")]
        for try await text in streamChat(messages: messages) {
            try Task.checkCancellation()
            if !text.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty { return }
        }
        try Task.checkCancellation()
        throw LLMError.invalidResponse
    }
}
