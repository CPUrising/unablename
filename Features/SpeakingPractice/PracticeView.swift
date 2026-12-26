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
            VStack(spacing: 24) {
                switch model.flow.step {
                case .wordCard(let i):
                    let cards = model.plan.wordCards
                    progress("重点词", i, cards.count)
                    selector(cards.map(\.word), selected: i, action: model.goToCard)
                    exercise(cards[i].word, card: cards[i], next: "我再读一遍，继续")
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
                    Label("练习结束", systemImage: "flag.fill").font(.title2.bold())
                    Text("已练词卡 \(summary.practicedCardCount)/\(summary.totalCardCount) · 语块 \(summary.practicedChunkCount)/\(summary.totalChunkCount)")
                    Text(model.plan.sentence).font(.title2.bold())
                    playback
                    Button("整句再测一次") {
                        model.cancelAll()
                        onRetake()
                    }.buttonStyle(.borderedProminent)
                    Button("返回口语跟读") {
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
        }
    }

    private func selector(_ titles: [String], selected: Int, action: @escaping (Int) -> Void) -> some View {
        ScrollView(.horizontal, showsIndicators: false) {
            HStack {
                ForEach(titles.indices, id: \.self) { i in
                    Button(titles[i]) { action(i) }
                        .buttonStyle(.bordered)
                        .tint(i == selected ? Color.accentColor : .secondary)
                }
            }
            .scrollTargetLayout()
        }.defaultScrollAnchor(.leading)
        .scrollPosition(id: .constant(selected), anchor: .center)
    }

    private func exercise(_ text: String, card: PracticeWordCard?, next: String) -> some View {
        @Bindable var model = model
        let script = PracticeScriptBuilder(card: card)
        return VStack(spacing: 20) {
            VStack(spacing: 16) {
                if let card {
                    Text(card.note).foregroundStyle(card.kind == .weak ? Color.orange : .blue)
                }
                Text(text).font(.largeTitle.bold())
                Text(script.childTask).font(.headline)
                playback
            }
            .padding(24)
            .frame(maxWidth: .infinity)
            .background(Color.accentColor.opacity(0.08), in: RoundedRectangle(cornerRadius: 22))
            Button(next, action: model.completeCurrentStep).buttonStyle(.borderedProminent)
            Button("跳过", action: model.skipCurrentStep)
            DisclosureGroup("家长话术", isExpanded: $model.isParentScriptExpanded) {
                Text(script.parentScript).padding(.vertical).multilineTextAlignment(.leading)
            }
        }
    }

    private var playback: some View {
        let playing = model.audioPlayer.isPlaying
        let single = if case .wordCard = model.flow.step { true } else { false }
        return Button {
            if playing { model.stopDemonstration() } else { model.playCurrentDemonstration() }
        } label: {
            Label(playing ? "停止" : (single ? "听示范" : "慢速循环示范"),
                  systemImage: playing ? "stop.fill" : "speaker.wave.2.fill")
        }.buttonStyle(.bordered)
    }
}
