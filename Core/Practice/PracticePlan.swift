struct PracticeChunk {
    let index: Int
    let text: String
}

struct PracticeWordCard {
    enum Kind { case weak, unclear }
    let word: String
    let kind: Kind
    var note: String { kind == .weak ? "读错或漏读的词" : "没听清（本次未评）" }
}

struct PracticePlan {
    let sentence: String
    let chunks: [PracticeChunk]
    let wordCards: [PracticeWordCard]
}

struct PracticeSummary {
    let practicedCardCount: Int
    let totalCardCount: Int
    let practicedChunkCount: Int
    let totalChunkCount: Int
}
