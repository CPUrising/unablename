import Foundation

enum LLMError: LocalizedError, Equatable {
    case missingConfiguration
    case emptyQuestion
    case invalidResponse
    case httpStatus(Int, String)
    case network(String)
    case decoding(String)

    var errorDescription: String? {
        switch self {
        case .missingConfiguration:
            "尚未配置大模型接口，请参考 Config/Secrets.example.xcconfig 填写接口地址、模型与 API 密钥。"
        case .emptyQuestion:
            "题目文本为空，无法生成讲解。"
        case .invalidResponse:
            "大模型返回了无法识别的响应。"
        case .httpStatus(let statusCode, let body):
            body.isEmpty ? "大模型服务返回错误（HTTP \(statusCode)）。" : "大模型服务返回错误（HTTP \(statusCode)）：\(body)"
        case .network(let message):
            "网络请求失败：\(message)"
        case .decoding(let message):
            "解析大模型响应失败：\(message)"
        }
    }
}
