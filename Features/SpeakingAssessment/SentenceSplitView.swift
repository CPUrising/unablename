import AVFoundation
import SwiftUI

struct SentenceSplitView: View {
    let draft: CustomSampleImportViewModel.ConfirmationDraft
    let store: CustomSampleStore
    let samples: [SpeakingSample]
    @State private var folder: SplitFolder
    let finish: (CustomSpeakingSampleRecord, UUID?) -> Void
    @Environment(LearningFolderStore.self) private var folders
    @State private var split = SentenceSplit(duration: 0, clips: [])
    @State private var index = 0
    @State private var player: AVPlayer?
    @State private var preview: Task<Void, Never>?
    @State private var heard = false
    @State private var message: String?
    @State private var saving: Task<Void, Never>?
    @State private var pending: [CustomSpeakingSampleRecord] = []
    @State private var duplicates: Set<UUID> = []
    @State private var levels: [Float] = []
    @State private var asking = false
    @State private var proposing: Task<Void, Never>?
    @State private var notice: String?
    @State private var undo: (before: SentenceSplit, applied: [SentenceClip], index: Int)?
    @State private var confirming = false

    init(draft: CustomSampleImportViewModel.ConfirmationDraft, store: CustomSampleStore,
         samples: [SpeakingSample], parent: UUID?, finish: @escaping (CustomSpeakingSampleRecord, UUID?) -> Void) {
        self.draft = draft
        self.store = store
        self.samples = samples
        self.finish = finish
        _folder = State(initialValue: SplitFolder(parent: parent, file: draft.sourceFileName))
    }

    var body: some View {
        Form {
            if split.clips.isEmpty {
                ProgressView("正在查找停顿…")
            } else if !pending.isEmpty {
                Section("已保存 \(pending.count) 句，归类未完成") {
                    folderPicker
                    Button("重试归类") { place(pending) }.disabled(!canPlace)
                    Button("保留在未归类") { finish(pending[0], nil) }
                }
            } else if saving != nil {
                ProgressView("正在保存原声片段…")
                Button("取消保存", role: .cancel) { saving?.cancel() }
            } else {
                editor
                saveSection.disabled(proposing != nil)
            }
            if let message { Text(message).foregroundStyle(CoachTheme.attention) }
        }
        .navigationTitle("按句拆分")
        .navigationBarTitleDisplayMode(.inline)
        .navigationBarBackButtonHidden(saving != nil || !pending.isEmpty)
        .interactiveDismissDisabled(saving != nil || !pending.isEmpty)
        .task {
            guard split.clips.isEmpty else { return }
            let measured = (try? await ClipAudio.energy(in: draft.audioTempURL)) ?? []
            let pauses = SentenceSplit.pauses(levels: measured, step: 0.01)
            guard !Task.isCancelled else { return }
            levels = measured
            split = SentenceSplit.suggest(text: draft.editableText, duration: draft.duration,
                                          pauses: pauses, timings: draft.timings, levels: measured)
        }
        .onDisappear {
            stop()
            cancelSuggestion()
            saving?.cancel()
        }
    }

    private func time(_ value: Double) -> String {
        String(format: "%02d:%04.1f", Int(value) / 60, value.truncatingRemainder(dividingBy: 60))
    }

    private func select(_ i: Int) {
        stop()
        heard = false
        index = i
    }

    @ViewBuilder private var editor: some View {
        let clip = split.clips[index]
        Section {
            HStack {
                Button("上一句") { select(index - 1) }.disabled(index == 0)
                Spacer()
                Menu {
                    ForEach(Array(split.clips.enumerated()), id: \.element.id) { i, row in
                        Button("\(i + 1) · \(row.selected ? row.text.prefix(20).description : "已跳过")") { select(i) }
                    }
                } label: {
                    Label("第 \(index + 1) / \(split.clips.count) 句", systemImage: "list.bullet")
                }
                Spacer()
                Button("下一句") { select(index + 1) }.disabled(index + 1 == split.clips.count)
            }
            .buttonStyle(.borderless)
            Toggle("保存这一句", isOn: $split.clips[index].selected)
            TextField("输入这段英文", text: $split.clips[index].text, axis: .vertical)
                .lineLimit(2...8).font(.title3)
            HStack {
                Button(player == nil ? "试听原声" : "停止", systemImage: player == nil ? "play.fill" : "stop.fill") {
                    if player == nil { play(clip) } else { stop() }
                }
                Spacer()
                Text("\(time(clip.start)) – \(time(clip.end))").font(.caption.monospacedDigit())
            }
            .buttonStyle(.borderless)
            if clip.needsPreview && clip.selected {
                if heard {
                    Button("确认这段原声") {
                        split.clips[index].needsPreview = false
                        if index + 1 < split.clips.count { select(index + 1) }
                    }
                } else {
                    Label("需试听确认，听完后可确认切点。", systemImage: "ear").font(.footnote)
                }
            }
        } header: { Text(draft.sourceFileName) }
        .id(clip.id)
        .disabled(proposing != nil)

        Section {
            if proposing != nil {
                ProgressView("正在分析当前句…")
                Button("取消建议", role: .cancel) { cancelSuggestion() }
            } else {
                Button("AI 语义分句") { stop(); asking = true }
                    .disabled(SemanticCuts(clip.text).tokens.count < 2)
                    .sheet(isPresented: $asking) {
                        SplitModeConfirmation(text: clip.text) { mode in
                            asking = false
                            propose(mode)
                        }
                    }
                if let undo, undo.applied == split.clips {
                    Button("撤销语义分句") {
                        select(undo.index)
                        split = undo.before
                        self.undo = nil
                        notice = nil
                    }
                }
            }
            if let notice { Text(notice).font(.footnote) }
        }

        Section("微调切点 · 相邻两句同步变化") {
            if index > 0 { boundary(index - 1, label: "起点") }
            if index + 1 < split.clips.count { boundary(index, label: "终点") }
            HStack {
                Button("从中间拆分", systemImage: "scissors") {
                    select(index)
                    split.divide(index)
                }.disabled(clip.duration < 0.5)
                Spacer()
                Button("合并下一句") {
                    select(index)
                    split.merge(index)
                }.disabled(index + 1 == split.clips.count)
            }.buttonStyle(.borderless)
        }
        .disabled(proposing != nil)
    }

    private func cancelSuggestion() {
        proposing?.cancel()
        proposing = nil
    }

    private func propose(_ mode: SemanticCuts.Mode) {
        stop()
        notice = nil
        message = nil
        let original = split
        let i = index
        proposing = Task { @MainActor in
            defer { if !Task.isCancelled { proposing = nil } }
            do {
                let client = OpenAICompatibleLLMClient(configuration: try ModelSettings.shared.chatConfiguration())
                let cuts = try await SemanticCuts(original.clips[i].text, mode: mode).request(client)
                guard !Task.isCancelled else { return }
                guard !cuts.isEmpty else {
                    notice = "建议保留当前句。"
                    return
                }
                let updated = try original.subdividing(i, after: cuts, timings: draft.timings, levels: levels)
                undo = (original, updated.clips, i)
                select(i)
                split = updated
            } catch {
                guard !Task.isCancelled else { return }
                notice = (error as? BoundaryError)?.errorDescription ?? "暂时无法获取建议，已保留当前句。请稍后重试。"
            }
        }
    }

    @ViewBuilder private func boundary(_ i: Int, label: String) -> some View {
        let low = split.clips[i].start + 0.25
        let high = split.clips[i + 1].end - 0.25
        if high > low {
            let value = Binding<Double>(get: { split.clips[i].end }, set: {
                stop()
                heard = false
                split.adjust(after: i, to: min(high, max(low, $0)))
            })
            VStack {
                HStack {
                    Text(label + " " + time(value.wrappedValue)).monospacedDigit()
                    Spacer()
                    Stepper("微调 0.1 秒", value: value, in: low...high, step: 0.1).labelsHidden()
                }
                Slider(value: value, in: low...high).accessibilityLabel(label)
            }
        }
    }

    private func stop() {
        preview?.cancel()
        preview = nil
        player?.pause()
        player = nil
    }

    private func play(_ clip: SentenceClip) {
        stop()
        heard = false
        message = nil
        let item = AVPlayerItem(url: draft.audioTempURL)
        item.forwardPlaybackEndTime = CMTime(seconds: clip.end, preferredTimescale: 600)
        let audio = AVPlayer(playerItem: item)
        player = audio
        preview = Task { @MainActor in
            let start = CMTime(seconds: clip.start, preferredTimescale: 600)
            let ready = await audio.seek(to: start, toleranceBefore: .zero, toleranceAfter: .zero)
            guard !Task.isCancelled else { return }
            if ready { audio.play() }
            let deadline = Date().addingTimeInterval(clip.duration + 10)
            while ready && item.status != .failed && Date() < deadline {
                if audio.currentTime().seconds >= clip.end - 0.035 {
                    heard = true
                    break
                }
                try? await Task.sleep(for: .milliseconds(30))
                if Task.isCancelled { return }
            }
            if !heard { message = "试听未完成，请重试或调整边界。" }
            stop()
        }
    }
}

private extension SentenceSplitView {
    var canPlace: Bool {
        folders.available && !folder.title.isEmpty &&
            (folder.parent.map { folders.tree.folders[$0] != nil } ?? true)
    }

    @ViewBuilder var folderPicker: some View {
        if folders.available {
            let options = folders.tree.folders.values.map { folder in
                (id: folder.id, name: folders.tree.path(to: folder.id).map(\.name).joined(separator: " / "))
            }.sorted { $0.name.localizedStandardCompare($1.name) == .orderedAscending }
            Picker("父文件夹", selection: $folder.parent) {
                Text("顶层").tag(nil as UUID?)
                ForEach(options, id: \.id) { option in Text(option.name).tag(Optional(option.id)) }
            }
            TextField("音频文件夹名称", text: $folder.name)
                .textInputAutocapitalization(.never)
                .autocorrectionDisabled()
            if !canPlace {
                Text(folder.title.isEmpty ? "请输入文件夹名称。" : "父文件夹已失效，请重新选择。")
            } else if let existing = folder.existing(in: folders.tree) {
                Text("将存入已有文件夹「\(existing.name)」。修改名称可新建文件夹。").font(.footnote)
            } else {
                Text("将新建文件夹「\(folder.title)」。").font(.footnote)
            }
        } else {
            Text("文件夹暂不可用，保存后可选择保留在未归类。").font(.footnote)
        }
    }

    var saveSection: some View {
        let count = split.clips.filter(\.selected).count
        return Section("准备保存 \(count) 句，共 \(split.clips.count) 句") {
            folderPicker
            if let issue = split.issue { Text(issue).font(.footnote).foregroundStyle(CoachTheme.attention) }
            Button("保存选中的 \(count) 句") {
                stop()
                duplicates = split.duplicates(in: folder.contents(samples, in: folders.tree), file: draft.sourceFileName)
                if duplicates.isEmpty { save() } else { confirming = true }
            }
            .disabled(split.issue != nil || (folders.available && !canPlace))
            .confirmationDialog("有 \(duplicates.count) 句可能已在目标文件夹中", isPresented: $confirming,
                                titleVisibility: .visible) {
                if count > duplicates.count {
                    Button("跳过重复，保存其余 \(count - duplicates.count) 句") {
                        for i in split.clips.indices where duplicates.contains(split.clips[i].id) {
                            split.clips[i].selected = false
                        }
                        save()
                    }
                }
                Button("保留两份") { save() }
                Button("取消", role: .cancel) {}
            }
        }
    }

    func save() {
        guard saving == nil, pending.isEmpty, split.issue == nil else { return }
        message = nil
        let analysis = SampleAnalysisRecord(qualityMetrics: draft.qualityMetrics, qualityResult: draft.qualityResult,
                                            attempts: draft.attempts, manualEntry: draft.originalRecognizedText == nil)
        saving = Task { @MainActor in
            defer { saving = nil }
            do {
                let records = try await store.saveClips(split, source: draft.audioTempURL,
                                                        file: draft.sourceFileName, analysis: analysis)
                place(records)
            } catch is CancellationError {
                message = "已取消保存，校对内容已保留。"
            } catch {
                message = "保存失败，未添加任何片段。请检查音频或可用空间后重试。"
            }
        }
    }

    func place(_ records: [CustomSpeakingSampleRecord]) {
        guard let first = records.first else { return }
        do {
            let target = try folder.place(records, in: folders)
            finish(first, target)
        } catch {
            pending = records
            message = "音频已保存。\(error.localizedDescription) 重试不会重复添加。"
        }
    }
}

private struct SplitModeConfirmation: View {
    let text: String
    let send: (SemanticCuts.Mode) -> Void
    @Environment(\.dismiss) private var dismiss
    @State private var mode = SemanticCuts.Mode.sentence

    var body: some View {
        NavigationStack {
            Form {
                Section {
                    Picker("分句方式", selection: $mode) {
                        ForEach(SemanticCuts.Mode.allCases, id: \.self) { option in
                            Text(option.rawValue).tag(option)
                        }
                    }
                    .pickerStyle(.segmented)
                    Text(mode == .sentence
                         ? "只在完整句子之间拆分，长句也保留整句。"
                         : "把长句按意思拆成几段，方便逐段跟读。")
                        .font(.subheadline)
                }
                Section {
                    Text(text)
                } header: { Text("将发送的文字") } footer: {
                    Text("只向配置的对话服务 发送以上文字和词序号，不发送音频。请先删去姓名等个人信息。分句会保留这段原声的起止时间。")
                }
                Button("发送文字") { send(mode) }
            }
            .navigationTitle("AI 语义分句")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .cancellationAction) {
                    Button("取消") { dismiss() }
                }
            }
        }
        .presentationDetents([.large])
    }
}
