import Foundation

enum SSEEvent: Equatable {
    case delta(String)
    case done
}

struct SSEDecoder {
    private static let doneMarker = "[DONE]"

    mutating func decode(line: String) throws -> [SSEEvent] {
        let trimmed = line.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !trimmed.isEmpty, !trimmed.hasPrefix(":"), trimmed.hasPrefix("data:") else {
            return []
        }

        var payload = String(trimmed.dropFirst("data:".count))
        if payload.hasPrefix(" ") {
            payload.removeFirst()
        }
        payload = payload.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !payload.isEmpty else { return [] }
        if payload == Self.doneMarker {
            return [.done]
        }

        let chunk: StreamChunk
        do {
            chunk = try JSONDecoder().decode(StreamChunk.self, from: Data(payload.utf8))
        } catch {
            throw LLMError.decoding(error.localizedDescription)
        }

        guard let content = chunk.choices.first?.delta.content, !content.isEmpty else {
            return []
        }
        return [.delta(content)]
    }

    private struct StreamChunk: Decodable {
        struct Choice: Decodable {
            let delta: Delta
        }

        struct Delta: Decodable {
            let content: String?
        }

        let choices: [Choice]
    }
}
