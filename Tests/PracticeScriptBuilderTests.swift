import Testing
@testable import EnglishCoach

struct PracticeScriptBuilderTests {
    @Test func independentReading() {
        let unclear = PracticeScriptBuilder(card: .init(word: "cat", kind: .unclear))
        let weak = PracticeScriptBuilder(card: .init(word: "cat", kind: .weak))
        let chunk = PracticeScriptBuilder(card: nil)
        #expect(chunk.childTask.contains("慢速"))
        #expect(weak.childTask.contains("放慢"))
        #expect(unclear.parentScript.contains("本次未评"))
        for script in [unclear, weak, chunk] {
            let copy = script.childTask + script.parentScript
            #expect(!copy.contains("读错"))
            #expect(!copy.contains("家长确认"))
        }
    }
}
