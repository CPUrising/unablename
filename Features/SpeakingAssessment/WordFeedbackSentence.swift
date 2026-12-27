import AVFoundation
import SwiftUI

struct WordFeedbackSentence: View {
    let sentence: String
    let words: [EvaluationWordSnapshot]
    var differencesOnly = false
    var human: Set<Int> = []
    var beforeListening: () -> Void = {}
    var decide: ((Int, WordOverride.Decision) -> Void)?
    @State private var selected: Int?

    var body: some View {
        let spans = differencesOnly ? nil : ReadingFeedback.ranges(in: sentence, references: words.map(\.referenceWord))
        VStack(alignment: .leading, spacing: 8) {
            if spans == nil {
                Text(sentence).font(.title3.bold())
                if !words.isEmpty {
                    Text(differencesOnly ? "仅保存了以下差异词" : "按评测词序显示").font(.footnote)
                }
            }
            if words.isEmpty {
                Text("没有保存逐词信息。").foregroundStyle(CoachTheme.muted)
            } else {
                WordWrap {
                    ForEach(words.indices, id: \.self) { i in
                        let word = words[i]
                        let style = word.status.feedback
                        Button {
                            selected = i
                        } label: {
                            Text(style.mark + display(i, spans))
                                .font(.title3.weight(.semibold))
                                .foregroundStyle(style.color)
                                .padding(.horizontal, 4)
                                .frame(minHeight: 44)
                                .background(style.color.opacity(0.08), in: RoundedRectangle(cornerRadius: 8))
                        }
                        .buttonStyle(.plain)
                        .accessibilityLabel("\(word.referenceWord)，\(style.title)")
                        .popover(isPresented: Binding(get: { selected == i }, set: {
                            if !$0 && selected == i { selected = nil }
                        })) {
                            WordBubble(word: word, human: human.contains(i), beforeListening: beforeListening,
                                       canDecide: decide != nil) { decision in
                                selected = nil
                                decide?(i, decision)
                            }
                            .presentationCompactAdaptation(.popover)
                        }
                    }
                }
                Text("点单词查看反馈，听示范发音").font(CoachTheme.note).foregroundStyle(CoachTheme.muted)
            }
        }
    }

    private func display(_ i: Int, _ spans: [Range<String.Index>]?) -> String {
        guard let spans else { return words[i].referenceWord }
        let start = i == 0 ? sentence.startIndex : spans[i].lowerBound
        let end = i + 1 == spans.count ? sentence.endIndex : spans[i + 1].lowerBound
        return String(sentence[start..<end]).trimmingCharacters(in: .whitespacesAndNewlines)
    }
}

private extension EvaluationWordStatus {
    var feedback: (mark: String, title: String, color: Color, tip: String) {
        switch self {
        case .correct: ("✓ ", "读对了", CoachTheme.positive, "再听一遍，试着连起来读。")
        case .substituted: ("× ", "读错了", CoachTheme.attention, "听清开头和结尾的音，再跟读一遍。")
        case .missing: ("− ", "漏读", CoachTheme.attention, "把这个词和前后的词一起慢读一遍。")
        case .unclear: ("? ", "没听清，本次未评", CoachTheme.muted, "这次没能确认这个词。找个安静的地方再读一次。")
        }
    }
}

private struct WordBubble: View {
    let word: EvaluationWordSnapshot
    let human: Bool
    let beforeListening: () -> Void
    let canDecide: Bool
    let decide: (WordOverride.Decision) -> Void
    @State private var voice = AVSpeechSynthesizer()
    @Environment(\.dismiss) private var dismiss

    var body: some View {
        VStack(alignment: .leading, spacing: 10) {
            HStack {
                Text(word.referenceWord).font(.title2.bold())
                Spacer()
                Button("关闭", systemImage: "xmark.circle.fill") { dismiss() }.labelStyle(.iconOnly)
            }
            Text(word.status.feedback.title + (human ? "（人工改判）" : ""))
                .foregroundStyle(word.status.feedback.color)
            if let heard = word.heard, !heard.isEmpty, word.status == .substituted || word.status == .unclear {
                Text(word.status == .unclear ? "可能听到 \(heard)" : "识别为 \(heard)")
            }
            Text(word.status.feedback.tip).font(.subheadline)
            Button("听示范发音", systemImage: "speaker.wave.2") {
                beforeListening()
                voice.stopSpeaking(at: .immediate)
                let utterance = AVSpeechUtterance(string: word.referenceWord)
                utterance.voice = AVSpeechSynthesisVoice(language: "en-US")
                utterance.rate = 0.42
                voice.speak(utterance)
            }
            if canDecide && word.status == .unclear {
                Divider()
                Button("确实读对了") { decide(.correct) }
                Button("确实读错了") { decide(.incorrect(heard: word.heard ?? "")) }
            }
        }
        .buttonStyle(.borderless)
        .padding().frame(width: 256).fixedSize(horizontal: false, vertical: true)
        .onDisappear { voice.stopSpeaking(at: .immediate) }
    }
}

private struct WordWrap: Layout {
    func sizeThatFits(proposal: ProposedViewSize, subviews: Subviews, cache: inout ()) -> CGSize {
        let width = proposal.width ?? subviews.reduce(0) { $0 + $1.sizeThatFits(.unspecified).width + 6 }
        return CGSize(width: width, height: layout(width, subviews).map(\.maxY).max() ?? 0)
    }

    func placeSubviews(in bounds: CGRect, proposal: ProposedViewSize, subviews: Subviews, cache: inout ()) {
        for (view, rect) in zip(subviews, layout(bounds.width, subviews)) {
            view.place(at: CGPoint(x: bounds.minX + rect.minX, y: bounds.minY + rect.minY),
                       proposal: ProposedViewSize(rect.size))
        }
    }

    private func layout(_ width: CGFloat, _ views: Subviews) -> [CGRect] {
        var x: CGFloat = 0, y: CGFloat = 0, bottom: CGFloat = 0
        return views.map { view in
            let size = view.sizeThatFits(ProposedViewSize(width: width, height: nil))
            if x > 0 && x + size.width > width { x = 0; y = bottom + 6 }
            let rect = CGRect(origin: CGPoint(x: x, y: y), size: size)
            bottom = max(bottom, rect.maxY)
            x = rect.maxX + 6
            return rect
        }
    }
}
