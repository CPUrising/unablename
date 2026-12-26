import Foundation
import Testing
@testable import EnglishCoach

struct LLMConfigurationTests {
    private let validDictionary: [String: Any] = [
        "LLMBaseURL": "https://api.example.com/v1",
        "LLMModel": "demo-model",
        "LLMAPIKey": "sk-test-123",
    ]

    @Test("有效配置解析成功")
    func parsesValidConfiguration() throws {
        let configuration = try LLMConfiguration(infoDictionary: validDictionary)

        #expect(configuration.baseURL.absoluteString == "https://api.example.com/v1")
        #expect(configuration.model == "demo-model")
        #expect(configuration.apiKey == "sk-test-123")
    }

    @Test("缺少或空白 API Key 视为未配置")
    func rejectsMissingKey() {
        var dictionary = validDictionary
        dictionary["LLMAPIKey"] = "   "
        #expect(throws: LLMError.missingConfiguration) {
            try LLMConfiguration(infoDictionary: dictionary)
        }

        dictionary["LLMAPIKey"] = ""
        #expect(throws: LLMError.missingConfiguration) {
            try LLMConfiguration(infoDictionary: dictionary)
        }

        dictionary.removeValue(forKey: "LLMAPIKey")
        #expect(throws: LLMError.missingConfiguration) {
            try LLMConfiguration(infoDictionary: dictionary)
        }
    }

    @Test("占位值视为未配置")
    func rejectsPlaceholderValues() {
        var dictionary = validDictionary
        dictionary["LLMAPIKey"] = "your_api_key_here"
        #expect(throws: LLMError.missingConfiguration) {
            try LLMConfiguration(infoDictionary: dictionary)
        }
    }

    @Test("接口地址非法或缺少模型视为未配置")
    func rejectsInvalidBaseURLOrModel() {
        var dictionary = validDictionary
        dictionary["LLMBaseURL"] = "not a url"
        #expect(throws: LLMError.missingConfiguration) {
            try LLMConfiguration(infoDictionary: dictionary)
        }

        dictionary = validDictionary
        dictionary["LLMBaseURL"] = "ftp://api.example.com/v1"
        #expect(throws: LLMError.missingConfiguration) {
            try LLMConfiguration(infoDictionary: dictionary)
        }

        dictionary = validDictionary
        dictionary["LLMModel"] = "  "
        #expect(throws: LLMError.missingConfiguration) {
            try LLMConfiguration(infoDictionary: dictionary)
        }
    }
}
