import Foundation
@testable import EnglishCoach

@MainActor
final class MockMistakeBookSaver: MistakeBookSaving {
    var savedSpeakingResults: [SpeakingAssessmentResult] = []
    var savedHomework: [(question: String, explanation: String)] = []
    var error: Error?
    private(set) var callCount = 0

    func saveSpeakingResult(_ result: SpeakingAssessmentResult) throws {
        callCount += 1
        if let error { throw error }
        savedSpeakingResults.append(result)
    }

    func saveHomeworkResult(question: String, explanation: String) throws {
        callCount += 1
        if let error { throw error }
        savedHomework.append((question, explanation))
    }
}
