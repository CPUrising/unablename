import Foundation

struct WordAssessment: Identifiable, Equatable {
    enum Status: Equatable {
        case correct
        case substituted(heard: String)
        case missing
    }

    let id: Int
    let referenceWord: String
    let status: Status
}

struct SpeakingAssessmentResult: Equatable {
    let referenceText: String
    let recognizedText: String
    let referenceWordCount: Int
    let recognizedWordCount: Int
    let duration: TimeInterval
    let averagePauseDuration: TimeInterval?
    let completeness: Double
    let accuracy: Double
    let fluency: Double
    let totalScore: Int
    let words: [WordAssessment]
    let extraWords: [String]
    let substitutions: Int
    let deletions: Int
    let insertions: Int
    let wordsPerMinute: Double

    var completenessPercent: Int { Int((completeness * 100).rounded()) }
    var accuracyPercent: Int { Int((accuracy * 100).rounded()) }
    var fluencyPercent: Int { Int((fluency * 100).rounded()) }
}

enum SpeakingScorer {
    static let minIdealWordsPerMinute: Double = 80
    static let maxIdealWordsPerMinute: Double = 140
    static let maxPauseDuration: TimeInterval = 2.0
    static let minimumDuration: TimeInterval = 0.5

    static func score(
        reference: String,
        recognized: String,
        duration: TimeInterval,
        averagePauseDuration: TimeInterval? = nil
    ) -> SpeakingAssessmentResult {
        let alignment = WordAligner.align(reference: reference, recognized: recognized)
        let referenceWordCount = alignment.referenceWords.count
        let recognizedWordCount = alignment.recognizedWords.count

        let completeness: Double
        let accuracy: Double
        if referenceWordCount > 0 {
            completeness = Double(referenceWordCount - alignment.deletions) / Double(referenceWordCount)
            let errorRate = Double(alignment.editDistance) / Double(referenceWordCount)
            accuracy = max(0, 1 - errorRate)
        } else {
            completeness = 0
            accuracy = 0
        }

        let wordsPerMinute: Double
        if recognizedWordCount > 0 {
            wordsPerMinute = Double(recognizedWordCount) / max(duration, minimumDuration) * 60
        } else {
            wordsPerMinute = 0
        }

        let fluency: Double
        if recognizedWordCount == 0 || referenceWordCount == 0 {
            fluency = 0
        } else {
            let rate = rateScore(forWordsPerMinute: wordsPerMinute)
            if let averagePauseDuration {
                let pause = max(0, 1 - max(0, averagePauseDuration) / maxPauseDuration)
                fluency = 0.7 * rate + 0.3 * pause
            } else {
                fluency = rate
            }
        }

        let weighted = 0.4 * completeness + 0.4 * accuracy + 0.2 * fluency
        let totalScore = min(100, max(0, Int((weighted * 100).rounded())))

        var words: [WordAssessment] = []
        var extraWords: [String] = []
        for operation in alignment.operations {
            switch operation {
            case .match(let referenceWord, _):
                words.append(WordAssessment(id: words.count, referenceWord: referenceWord, status: .correct))
            case .substitution(let referenceWord, let recognizedWord):
                words.append(
                    WordAssessment(
                        id: words.count,
                        referenceWord: referenceWord,
                        status: .substituted(heard: recognizedWord)
                    )
                )
            case .deletion(let referenceWord):
                words.append(WordAssessment(id: words.count, referenceWord: referenceWord, status: .missing))
            case .insertion(let recognizedWord):
                extraWords.append(recognizedWord)
            }
        }

        return SpeakingAssessmentResult(
            referenceText: reference,
            recognizedText: recognized,
            referenceWordCount: referenceWordCount,
            recognizedWordCount: recognizedWordCount,
            duration: duration,
            averagePauseDuration: averagePauseDuration,
            completeness: completeness,
            accuracy: accuracy,
            fluency: fluency,
            totalScore: totalScore,
            words: words,
            extraWords: extraWords,
            substitutions: alignment.substitutions,
            deletions: alignment.deletions,
            insertions: alignment.insertions,
            wordsPerMinute: wordsPerMinute
        )
    }

    static func rateScore(forWordsPerMinute wordsPerMinute: Double) -> Double {
        if wordsPerMinute >= minIdealWordsPerMinute && wordsPerMinute <= maxIdealWordsPerMinute {
            return 1
        }
        if wordsPerMinute < minIdealWordsPerMinute {
            return max(0, wordsPerMinute / minIdealWordsPerMinute)
        }
        return max(0, 1 - (wordsPerMinute - maxIdealWordsPerMinute) / 160)
    }
}
