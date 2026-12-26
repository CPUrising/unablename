import Foundation

struct LLMConfiguration: Equatable {
    let baseURL: URL
    let model: String
    let apiKey: String

    private static let placeholderValues: Set<String> = [
        "your_api_key_here",
        "your_api_key",
        "sk-xxx",
    ]

    init(baseURL: URL, model: String, apiKey: String) {
        self.baseURL = baseURL
        self.model = model
        self.apiKey = apiKey
    }

    init(infoDictionary: [String: Any]) throws {
        let baseURLString = (infoDictionary["LLMBaseURL"] as? String ?? "")
            .trimmingCharacters(in: .whitespacesAndNewlines)
        let model = (infoDictionary["LLMModel"] as? String ?? "")
            .trimmingCharacters(in: .whitespacesAndNewlines)
        let apiKey = (infoDictionary["LLMAPIKey"] as? String ?? "")
            .trimmingCharacters(in: .whitespacesAndNewlines)

        guard let url = URL(string: baseURLString),
              let scheme = url.scheme?.lowercased(),
              ["http", "https"].contains(scheme),
              url.host != nil,
              !model.isEmpty, !Self.isPlaceholder(model),
              !apiKey.isEmpty, !Self.isPlaceholder(apiKey) else {
            throw LLMError.missingConfiguration
        }

        self.init(baseURL: url, model: model, apiKey: apiKey)
    }

    static func loadFromBundle(_ bundle: Bundle = .main) throws -> LLMConfiguration {
        try LLMConfiguration(infoDictionary: bundle.infoDictionary ?? [:])
    }

    private static func isPlaceholder(_ value: String) -> Bool {
        placeholderValues.contains { $0.caseInsensitiveCompare(value) == .orderedSame }
    }
}
