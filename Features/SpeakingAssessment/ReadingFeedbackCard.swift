import SwiftUI

struct ReadingFeedbackCard: View {
    let result: SpeakingAssessmentResult
    let override: (Int, WordOverride.Decision) -> Void

    var body: some View {
        let ranges = ReadingFeedback.ranges(in: result.referenceText, words: result.words)
        CoachCard {
            Text("逐词反馈").font(CoachTheme.action)
            Text(annotatedSentence(ranges))
                .font(.title2.weight(.semibold))
                .lineSpacing(6)
                .fixedSize(horizontal: false, vertical: true)
                .accessibilityLabel(result.referenceText)
            Text("✓ 正确   × 读错   − 漏读   ? 没听清（本次未评）")
                .font(CoachTheme.note).foregroundStyle(CoachTheme.muted)
            ForEach(result.words) { word in
                if word.status != .correct || word.source == .human || ranges == nil {
                    detail(word)
                }
            }
            if !result.extraWords.isEmpty {
                Label("多读的词：\(result.extraWords.joined(separator: "、"))", systemImage: "plus.circle")
                    .foregroundStyle(CoachTheme.attention)
            }
        }
    }

    private func annotatedSentence(_ ranges: [Range<String.Index>]?) -> AttributedString {
        let text = result.referenceText
        var output = AttributedString(text)
        guard let ranges else { return output }
        for (span, word) in zip(ranges, result.words) {
            guard let range = Range(span, in: output) else { return AttributedString(text) }
            let style: Text.LineStyle.Pattern
            switch word.status {
            case .correct: continue
            case .missing: style = .dash
            case .unclear: style = .dot
            case .substituted: style = .solid
            }
            output[range].foregroundColor = word.isUnclear ? CoachTheme.muted : CoachTheme.attention
            output[range].underlineStyle = Text.LineStyle(pattern: style)
        }
        return output
    }

    @ViewBuilder
    private func detail(_ word: WordAssessment) -> some View {
        let title = "第 \(word.id + 1) 词 · \(word.referenceWord)"
        let source = word.source == .human ? "（人工改判）" : ""
        switch word.status {
        case .unclear(let heard):
            Menu {
                Button("确实读对了") { override(word.id, .correct) }
                Button("确实读错了") { override(word.id, .incorrect(heard: heard)) }
            } label: {
                Label("\(title) · 没听清，点此改判", systemImage: "questionmark.circle")
                    .multilineTextAlignment(.leading).frame(minHeight: 44)
            }
            .tint(CoachTheme.accent)
        case .correct:
            Text("✓ \(title)\(source)").foregroundStyle(CoachTheme.positive)
        case .missing:
            Text("− \(title) · 漏读").foregroundStyle(CoachTheme.attention)
        case .substituted(let heard):
            Text("× \(title) · 听到 \(heard)\(source)").foregroundStyle(CoachTheme.attention)
        }
    }
}
