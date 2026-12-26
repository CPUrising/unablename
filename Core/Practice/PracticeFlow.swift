struct PracticeFlow {
    enum Step: Hashable {
        case wordCard(Int), chunk(Int), finished
    }

    private let plan: PracticePlan
    private(set) var step: Step
    private(set) var visited: Set<Step>
    private var cards = Set<Int>()
    private var chunks = Set<Int>()

    init(plan: PracticePlan) {
        self.plan = plan
        step = plan.wordCards.isEmpty ? .chunk(0) : .wordCard(0)
        visited = [step]
    }

    var summary: PracticeSummary {
        .init(practicedCardCount: cards.count, totalCardCount: plan.wordCards.count,
              practicedChunkCount: chunks.count, totalChunkCount: plan.chunks.count)
    }

    private mutating func move(_ next: Step) {
        step = next
        visited.insert(next)
    }

    mutating func completeCurrent() {
        switch step {
        case .wordCard(let i): cards.insert(i)
        case .chunk(let i): chunks.insert(i)
        case .finished: return
        }
        skipCurrent()
    }

    mutating func skipCurrent() {
        switch step {
        case .wordCard(let i): move(i + 1 < plan.wordCards.count ? .wordCard(i + 1) : .chunk(0))
        case .chunk(let i): move(i + 1 < plan.chunks.count ? .chunk(i + 1) : .finished)
        case .finished: break
        }
    }

    mutating func moveToChunk(_ i: Int) {
        if plan.chunks.indices.contains(i) { move(.chunk(i)) }
    }

    mutating func moveToCard(_ i: Int) {
        if plan.wordCards.indices.contains(i) { move(.wordCard(i)) }
    }

    mutating func backToPreviousChunk() {
        if case .chunk(let i) = step { moveToChunk(i - 1) }
    }
}
