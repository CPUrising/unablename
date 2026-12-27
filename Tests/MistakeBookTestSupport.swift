import Foundation
@testable import EnglishCoach

@MainActor
final class MockMistakeBookSaver: MistakeBookSaving {
    var savedSpeakingResults: [SpeakingAssessmentResult] = []
    var savedHomework: [(question: String, explanation: String)] = []
    var savedSampleID: String?
    var savedEntryID: UUID?
    var error: Error?
    private(set) var callCount = 0

    func saveSpeakingResult(_ result: SpeakingAssessmentResult, sample: SpeakingSample? = nil) throws {
        callCount += 1
        if let error { throw error }
        savedSampleID = sample?.id
        savedSpeakingResults.append(result)
    }

    func saveHomeworkResult(question: String, explanation: String, entryID: UUID? = nil) throws {
        callCount += 1
        if let error { throw error }
        savedEntryID = entryID
        savedHomework.append((question, explanation))
    }
}
