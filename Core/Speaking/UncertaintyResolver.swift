import Foundation

struct ResolvedWordAlignment: Equatable {
    let words: [WordAssessment]
    let extraWords: [String]
    let referenceWordCount: Int
    let recognizedWordCount: Int
}

/// 把语音识别的歧义从"读错"降级为"没听清（本次未评）"：
/// 任一候选在该参考词位置命中目标词，或替换词与目标词发音近似，则标为 `.unclear`；
/// 否则保留为 `.substituted`。漏读与多读不降级，也不依赖识别置信度。
enum UncertaintyResolver {
    static func resolve(
        reference: String,
        recognized: String,
        alternativeTexts: [String] = []
    ) -> ResolvedWordAlignment {
        let base = WordAligner.align(reference: reference, recognized: recognized)
        let referenceWords = base.referenceWords
        let candidateMatches: [Set<Int>] = alternativeTexts
            .map { WordAligner.align(referenceWords: referenceWords, recognizedWords: WordAligner.normalizeWords($0)) }
            .map { matchedReferenceIndices(in: $0) }

        var words: [WordAssessment] = []
        var extraWords: [String] = []
        var referenceIndex = 0

        for operation in base.operations {
            switch operation {
            case .match(let referenceWord, _):
                words.append(WordAssessment(id: words.count, referenceWord: referenceWord, status: .correct))
                referenceIndex += 1
            case .deletion(let referenceWord):
                words.append(WordAssessment(id: words.count, referenceWord: referenceWord, status: .missing))
                referenceIndex += 1
            case .insertion(let recognizedWord):
                extraWords.append(recognizedWord)
            case .substitution(let referenceWord, let recognizedWord):
                let hitByCandidate = candidateMatches.contains { $0.contains(referenceIndex) }
                let similar = PronunciationSimilarity.isSimilar(referenceWord, recognizedWord)
                let status: WordAssessment.Status
                if hitByCandidate || similar {
                    status = .unclear(heard: recognizedWord)
                } else {
                    status = .substituted(heard: recognizedWord)
                }
                words.append(WordAssessment(id: words.count, referenceWord: referenceWord, status: status))
                referenceIndex += 1
            }
        }

        return ResolvedWordAlignment(
            words: words,
            extraWords: extraWords,
            referenceWordCount: referenceWords.count,
            recognizedWordCount: base.recognizedWords.count
        )
    }

    private static func matchedReferenceIndices(in alignment: WordAlignment) -> Set<Int> {
        var indices = Set<Int>()
        var referenceIndex = 0
        for operation in alignment.operations {
            switch operation {
            case .match:
                indices.insert(referenceIndex)
                referenceIndex += 1
            case .substitution, .deletion:
                referenceIndex += 1
            case .insertion:
                break
            }
        }
        return indices
    }
}
