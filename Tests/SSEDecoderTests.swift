import Testing
@testable import EnglishCoach

struct SSEDecoderTests {
    private func deltaLine(_ content: String) -> String {
        "data: {\"choices\":[{\"delta\":{\"content\":\"\(content)\"}}]}"
    }

    @Test("逐行解析增量内容并支持无空格格式")
    func decodesDeltas() throws {
        var decoder = SSEDecoder()

        let first = try decoder.decode(line: deltaLine("第一"))
        #expect(first == [.delta("第一")])

        let second = try decoder.decode(line: "data:{\"choices\":[{\"delta\":{\"content\":\"步\"}}]}")
        #expect(second == [.delta("步")])
    }

    @Test("忽略空行、注释与无内容增量")
    func ignoresNonContentLines() throws {
        var decoder = SSEDecoder()

        #expect(try decoder.decode(line: "") == [])
        #expect(try decoder.decode(line: "   ") == [])
        #expect(try decoder.decode(line: ": keep-alive") == [])
        #expect(try decoder.decode(line: "event: message") == [])
        #expect(try decoder.decode(line: "data: {\"choices\":[{\"delta\":{}}]}") == [])
        #expect(try decoder.decode(line: "data: {\"choices\":[]}") == [])
    }

    @Test("识别结束标记 [DONE]")
    func decodesDoneMarker() throws {
        var decoder = SSEDecoder()
        #expect(try decoder.decode(line: "data: [DONE]") == [.done])
        #expect(try decoder.decode(line: "data:[DONE]") == [.done])
    }

    @Test("损坏的 JSON 抛出解码错误")
    func rejectsMalformedJSON() {
        var decoder = SSEDecoder()
        #expect(throws: LLMError.self) {
            _ = try decoder.decode(line: "data: {not json}")
        }
    }
}
