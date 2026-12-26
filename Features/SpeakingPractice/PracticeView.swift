import SwiftUI

struct PracticeView: View {
    @Environment(\.scenePhase) private var phase
    @State private var model: PracticeViewModel
    let onRetake: () -> Void
    let onFinish: () -> Void

    init(plan: PracticePlan, demoAudioURL: URL?, onRetake: @escaping () -> Void, onFinish: @escaping () -> Void) {
        _model = State(initialValue: PracticeViewModel(plan: plan, demoAudioURL: demoAudioURL))
        self.onRetake = onRetake
        self.onFinish = onFinish
    }

    var body: some View {
        ScrollView {
            VStack(spacing: CoachTheme.Space.page) {
                switch model.flow.step {
                case .wordCard(let i):
                    let cards = model.plan.wordCards
                    progress("重点词", i, cards.count)
                    selector(cards.map(\.word), selected: i, action: model.goToCard)
                    exercise(cards[i].word, card: cards[i], next: "读完了，继续")
                case .chunk(let i):
                    let chunks = model.plan.chunks
                    progress("分块跟读", i, chunks.count)
                    if chunks.count > 1 {
                        selector(chunks.indices.map { "第 \($0 + 1) 块" }, selected: i, action: model.goToChunk)
                    }
                    exercise(chunks[i].text, card: nil, next: i + 1 == chunks.count ? "读完了" : "下一块")
                    if i > 0 { Button("上一块", action: model.goToPreviousChunk) }
                case .finished:
                    let summary = model.flow.summary
                    CoachCard {
                        CoachIcon(kind: .star)
                        Text("练习结束").font(CoachTheme.sectionTitle)
                        if summary.totalCardCount > 0 {
                            Text("已练词卡 \(summary.practicedCardCount) / \(summary.totalCardCount)")
                        }
                        Text("已练语块 \(summary.practicedChunkCount) / \(summary.totalChunkCount)")
                        Text(model.plan.sentence)
                            .font(CoachTheme.sectionTitle)
                            .multilineTextAlignment(.leading)
                            .fixedSize(horizontal: false, vertical: true)
                    }
                    CoachButton(title: "整句再测一次") {
                        model.cancelAll()
                        onRetake()
                    }
                    CoachButton(title: "返回口语跟读", emphasis: .secondary) {
                        model.cancelAll()
                        onFinish()
                    }
                }
            }
            .frame(maxWidth: .infinity)
            .padding()
            .multilineTextAlignment(.center)
            .controlSize(.large)
        }
        .id(model.flow.step)
        .background(CoachTheme.canvas)
        .foregroundStyle(CoachTheme.ink)
        .tint(CoachTheme.accent)
        .safeAreaInset(edge: .bottom, spacing: 0) {
            playback
                .padding(CoachTheme.Space.medium)
                .background(CoachTheme.surface)
        }
        .navigationTitle("自主练习")
        .navigationBarTitleDisplayMode(.inline)
        .onChange(of: phase) { _, value in
            if value != .active { model.stopDemonstration() }
        }
        .onDisappear { model.cancelAll() }
    }

    private func progress(_ title: String, _ index: Int, _ total: Int) -> some View {
        VStack {
            Text("\(title)  \(index + 1) / \(total)").font(.headline)
            ProgressView(value: Double(index + 1), total: Double(total))
                .tint(CoachTheme.positive)
        }
    }

    private func selector(_ titles: [String], selected: Int, action: @escaping (Int) -> Void) -> some View {
        ScrollView(.horizontal, showsIndicators: false) {
            HStack {
                ForEach(titles.indices, id: \.self) { i in
                    Button { action(i) } label: {
                        Text(titles[i])
                            .font(CoachTheme.action)
                            .padding(.horizontal, CoachTheme.Space.page)
                            .frame(minHeight: 48)
                            .foregroundStyle(i == selected ? CoachTheme.onAccent : CoachTheme.accent)
                            .background(i == selected ? CoachTheme.accent : CoachTheme.lavender,
                                        in: RoundedRectangle(cornerRadius: CoachTheme.buttonRadius))
                    }
                    .buttonStyle(.plain)
                    .accessibilityAddTraits(i == selected ? .isSelected : [])
                }
            }
            .scrollTargetLayout()
        }.defaultScrollAnchor(.leading)
        .scrollPosition(id: .constant(selected), anchor: .center)
    }

    private func exercise(_ text: String, card: PracticeWordCard?, next: String) -> some View {
        @Bindable var model = model
        let script = PracticeScriptBuilder(card: card)
        return VStack(spacing: CoachTheme.Space.page) {
            VStack(spacing: CoachTheme.Space.medium) {
                CoachIcon(kind: .star)
                if let card {
                    Text(card.note).font(CoachTheme.action)
                        .foregroundStyle(card.kind == .weak ? CoachTheme.attention : CoachTheme.muted)
                }
                Text(text)
                    .font(card == nil ? CoachTheme.sectionTitle : CoachTheme.pageTitle)
                    .lineSpacing(5)
                    .fixedSize(horizontal: false, vertical: true)
            }
            .padding(CoachTheme.Space.large)
            .frame(maxWidth: .infinity)
            .background(CoachTheme.lavender, in: RoundedRectangle(cornerRadius: CoachTheme.cardRadius))

            Text(script.childTask)
                .font(CoachTheme.action)
                .foregroundStyle(CoachTheme.positive)
                .padding(CoachTheme.Space.medium)
                .frame(maxWidth: .infinity)
                .background(CoachTheme.mint, in: RoundedRectangle(cornerRadius: CoachTheme.buttonRadius))
            CoachButton(title: next, action: model.completeCurrentStep)
            CoachButton(title: "跳过", emphasis: .secondary, action: model.skipCurrentStep)
            CoachCard {
                DisclosureGroup("家长话术", isExpanded: $model.isParentScriptExpanded) {
                    Text(script.parentScript).padding(.vertical).multilineTextAlignment(.leading)
                }
            }
        }
    }

    private var playback: some View {
        let playing = model.audioPlayer.isPlaying
        let title: String
        switch model.flow.step {
        case .wordCard: title = "听单词示范"
        case .chunk, .finished: title = "慢速播放"
        }
        return CoachButton(title: playing ? "停止播放" : title, emphasis: playing ? .primary : .secondary) {
            if playing { model.stopDemonstration() } else { model.playCurrentDemonstration() }
        }
    }
}
