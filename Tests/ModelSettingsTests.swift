import Foundation
import Testing
@testable import EnglishCoach

struct ModelSettingsTests {
    @Test func isolatedCredentialsAndInvalidReplacement() throws {
        let store = ModelSettings(namespace: UUID().uuidString)
        defer { for service in ModelService.allCases { try? store.clear(service) } }
        let address = "https://example.org/v1"
        let profile = try ModelProfile(address: address, model: "demo", newKey: "test-value")
        try store.save(profile, for: .chat)
        #expect(try store.load(.audio) == nil)
        for url in ["http://example.org", "https://a:b@example.org", "https://example.org?key=1", "bad"] {
            #expect(throws: SettingsFailure.self) { try ModelProfile(address: url, model: "a", newKey: "test") }
        }
        #expect(throws: SettingsFailure.self) {
            try ModelProfile(address: "https://other.example", model: "demo", newKey: "", saved: profile)
        }
        #expect(try store.chatConfiguration().model == "demo")
        let update = try ModelProfile(address: address, model: "changed", newKey: "", saved: profile)
        try store.save(update, for: .chat)
        #expect(try store.chatConfiguration().model == "changed")
        try store.save(profile, for: .audio)
        try store.clear(.chat)
        #expect(throws: LLMError.self) { try store.chatConfiguration() }
        #expect(try store.load(.audio)?.audio.endpoint.absoluteString == address)
    }
}

private struct ConnectionStub: LLMChatStreaming {
    let response: String
    func streamChat(messages: [LLMMessage]) -> AsyncThrowingStream<String, Error> {
        #expect(messages.count == 1)
        #expect(messages.first?.content == "你好，请回复 OK。")
        #expect(messages.first?.jpeg == nil)
        return AsyncThrowingStream {
            $0.yield(response)
            $0.finish()
        }
    }
}

extension ModelSettingsTests {
    @Test func connectionUsesFixedTextAndRejectsEmptyResponses() async throws {
        try await ConnectionStub(response: "OK").testConnection()
        await #expect(throws: LLMError.invalidResponse) {
            try await ConnectionStub(response: " ").testConnection()
        }
        let attempt = Task {
            withUnsafeCurrentTask { $0?.cancel() }
            try await ConnectionStub(response: "OK").testConnection()
        }
        await #expect(throws: CancellationError.self) { try await attempt.value }
    }

    @Test func installedBundleHasNoCredentials() {
        for key in ["LLMAPIKey", "LLMAudioAPIKey"] {
            #expect(Bundle.main.object(forInfoDictionaryKey: key) == nil)
        }
        #expect(OpenAICompatibleLLMClient.makeDefaultSession().delegate is RejectModelRedirects)
        #expect(OpenAICompatibleAudioTranscriber.makeDefaultSession().delegate is RejectModelRedirects)
    }
}
