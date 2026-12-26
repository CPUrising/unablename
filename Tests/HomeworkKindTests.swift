import Testing
@testable import EnglishCoach

struct HomeworkKindTests {
    @Test func suggestions() {
        #expect(HomeworkSamples.all.map { HomeworkKind.suggest($0.title) } == [.fill, .reading, .order])
        #expect(HomeworkKind.suggest("She ___ to school. A. go B. goes") == .choice)
        #expect(HomeworkKind.suggest("READ the passage. Who is Tom? A. Boy B. Girl") == .reading)
        #expect(HomeworkKind.suggest("Tom is nine. He likes cats. What does he like?") == .reading)
        #expect(HomeworkKind.suggest("填空：She ___ (go) home.") == .fill)
        #expect(HomeworkKind.suggest("Put the words in order. 1. is / this / my / new / book / . 2. like / I / apples / very / much / . 3. does / he / what / like / ?") == .order)
        #expect(HomeworkKind.suggest("Read and answer the question. Tom is a pupil. When does Tom go to school? ____") == .reading)
        #expect(HomeworkKind.suggest("Fill in the blanks with the correct form of the verbs. She ___ (go) to school.") == .fill)
        #expect(HomeworkKind.suggest("Translate into Chinese.") == .translation)
        #expect(HomeworkKind.suggest("Write about your family.") == .writing)
        #expect(HomeworkKind.suggest("阅读理解\n二、翻译题") == .unknown)
        #expect(HomeworkKind.suggest("Where   are you?") == .unknown)
    }
}
