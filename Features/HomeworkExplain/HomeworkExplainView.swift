import SwiftUI

struct HomeworkExplainView: View {
    @Environment(HomeworkLibrary.self) private var library
    @State private var viewModel: HomeworkExplainViewModel
    @State private var showingDetail = false
    @State private var pendingDeletion: UUID?
    @State private var filter: HomeworkKind?
    @State private var expanded: Set<HomeworkTimeline.Group> = []
    @State private var now = Date()
    @Environment(\.scenePhase) private var scenePhase

    init(mistakeBook: (any MistakeBookSaving)? = nil, history: LearningHistory? = nil) {
        _viewModel = State(initialValue: HomeworkExplainViewModel(mistakeBook: mistakeBook, history: history))
    }

    var body: some View {
        let timeline = HomeworkTimeline(entries: library.entries, filter: filter, expanded: expanded, now: now)
        return NavigationStack {
            ScrollView {
                LazyVStack(alignment: .leading, spacing: CoachTheme.Space.medium) {
                    HomeworkImagePicker { image in
                        viewModel.loadImage(image)
                        showingDetail = true
                    }
                    if let warning = library.warning { notice(warning) }
                    filterHeader(timeline)
                    if library.entries.isEmpty && library.warning == nil {
                        CoachCard {
                            Text("拍照或从相册选题，开始讲解后就能在这里找到它。")
                                .foregroundStyle(CoachTheme.muted)
                        }
                    }
                    ForEach(timeline.sections) { section in
                        sectionHeader(section)
                        if !section.id.collapsible {
                            ForEach(section.entries, id: \.id) { entry in
                                questionRow(entry)
                            }
                        }
                    }
                }
                .padding(CoachTheme.Space.page)
            }
            .background(CoachTheme.canvas)
            .foregroundStyle(CoachTheme.ink)
            .navigationTitle("拍照讲题")
            .onAppear { now = .now }
            .onChange(of: scenePhase) { _, phase in
                if phase == .active { now = .now }
            }
            .onReceive(NotificationCenter.default.publisher(for: UIApplication.significantTimeChangeNotification)) { _ in
                now = .now
            }
            .onChange(of: timeline.counts) { _, counts in
                if let filter, counts[filter] == nil { self.filter = nil }
            }
            .navigationDestination(isPresented: $showingDetail) { detail }
            .confirmationDialog("从我的题目中删除？", isPresented: Binding(
                get: { pendingDeletion != nil },
                set: { if !$0 { pendingDeletion = nil } }
            ), titleVisibility: .visible, presenting: pendingDeletion) { id in
                Button("删除题目", role: .destructive) { library.delete(id: id) }
                Button("取消", role: .cancel) {}
            } message: { _ in
                Text("删除后无法恢复，已加入错题本的记录会保留。")
            }
        }
        .tint(CoachTheme.accent)
    }

    private func filterHeader(_ timeline: HomeworkTimeline) -> some View {
        let count = filter.flatMap { timeline.counts[$0] } ?? library.entries.count
        return HStack {
            Text("我的题目").font(CoachTheme.sectionTitle)
            Spacer()
            Menu {
                Picker("筛选题型", selection: $filter) {
                    Text("全部 · \(library.entries.count)").tag(nil as HomeworkKind?)
                    ForEach(HomeworkKind.allCases, id: \.self) { kind in
                        if let number = timeline.counts[kind] {
                            Text("\(kind.rawValue) · \(number)").tag(Optional(kind))
                        }
                    }
                }
            } label: {
                Label("\(filter?.rawValue ?? "全部") · \(count)", systemImage: "line.3.horizontal.decrease.circle")
                    .font(CoachTheme.action)
                    .padding(.horizontal, CoachTheme.Space.medium)
                    .frame(minHeight: 44)
                    .background(CoachTheme.lavender, in: Capsule())
            }
            .disabled(library.entries.isEmpty)
        }
        .padding(.top, CoachTheme.Space.small)
    }

    @ViewBuilder
    private func sectionHeader(_ section: HomeworkTimeline.Section) -> some View {
        let label = Text("\(section.title) · \(section.entries.count) 道")
        if section.id.collapsible {
            let open = expanded.contains(section.id)
            Button {
                if open { expanded.remove(section.id) }
                else { expanded.insert(section.id) }
            } label: {
                HStack {
                    Image(systemName: "calendar")
                    label.font(CoachTheme.action).foregroundStyle(CoachTheme.ink)
                    Spacer()
                    Image(systemName: open ? "chevron.down" : "chevron.right")
                }
                .padding(.horizontal, CoachTheme.Space.page)
                .frame(minHeight: 52)
                .background(CoachTheme.surface, in: RoundedRectangle(cornerRadius: CoachTheme.buttonRadius))
            }
            .accessibilityValue(open ? "已展开" : "已折叠")
            .padding(.leading, CGFloat(section.depth) * CoachTheme.Space.medium)
        } else {
            label.font(.subheadline.weight(.semibold)).foregroundStyle(CoachTheme.muted)
                .padding(.leading, CGFloat(section.depth) * CoachTheme.Space.medium)
        }
    }

    private func questionRow(_ entry: HomeworkEntry) -> some View {
        let title = HomeworkSamples.all.first { $0.id == entry.sampleID }?.preview
            ?? entry.question.split(whereSeparator: \.isNewline).prefix(2).joined(separator: " ")
        return HStack(spacing: CoachTheme.Space.small) {
            Button {
                viewModel.open(entry)
                showingDetail = true
            } label: {
                VStack(alignment: .leading, spacing: CoachTheme.Space.small) {
                    HStack {
                        Text(entry.kind.rawValue)
                            .font(.footnote.weight(.semibold))
                            .foregroundStyle(CoachTheme.positive)
                            .padding(.horizontal, CoachTheme.Space.small)
                            .padding(.vertical, CoachTheme.Space.tiny)
                            .background(CoachTheme.mint, in: Capsule())
                        Spacer()
                        if entry.sampleID == nil {
                            Text(entry.submitted, style: .time).font(CoachTheme.note)
                                .foregroundStyle(CoachTheme.muted)
                        }
                    }
                    Text(title).font(CoachTheme.action)
                        .multilineTextAlignment(.leading)
                        .lineLimit(3)
                }
                .frame(maxWidth: .infinity, minHeight: 48, alignment: .leading)
                .contentShape(Rectangle())
            }
            .buttonStyle(.plain)
            Menu {
                Menu("修改题型") {
                    kindOptions(manual: entry.manualKind) { choice in
                        library.reclassify(id: entry.id, as: choice)
                    }
                }
                Button("删除题目", systemImage: "trash", role: .destructive) { pendingDeletion = entry.id }
            } label: {
                Image(systemName: "ellipsis.circle").font(.title3)
                    .frame(width: 44, height: 44)
            }
            .accessibilityLabel("管理题目，\(title)")
        }
        .padding(.leading, CoachTheme.Space.page)
        .padding(.vertical, CoachTheme.Space.medium)
        .background(CoachTheme.surface, in: RoundedRectangle(cornerRadius: CoachTheme.cardRadius))
    }

    @ViewBuilder
    private func kindOptions(manual: HomeworkKind?, choose: @escaping (HomeworkKind?) -> Void) -> some View {
        Button { choose(nil) } label: {
            Label("自动分类", systemImage: manual == nil ? "checkmark" : "wand.and.stars")
        }
        ForEach(HomeworkKind.allCases, id: \.self) { kind in
            Button { choose(kind) } label: {
                if manual == kind { Label(kind.rawValue, systemImage: "checkmark") }
                else { Text(kind.rawValue) }
            }
        }
    }

    private func notice(_ message: String) -> some View {
        Label(message, systemImage: "exclamationmark.triangle.fill")
            .font(CoachTheme.note)
            .foregroundStyle(CoachTheme.attention)
            .padding(CoachTheme.Space.medium)
            .background(CoachTheme.surface, in: RoundedRectangle(cornerRadius: CoachTheme.buttonRadius))
    }

    private var detail: some View {
        @Bindable var vm = viewModel
        return ScrollView {
            VStack(alignment: .leading, spacing: CoachTheme.Space.page) {
                if let image = vm.selectedImage {
                    Image(uiImage: image).resizable().scaledToFit()
                        .frame(maxHeight: 180)
                        .frame(maxWidth: .infinity)
                        .clipShape(RoundedRectangle(cornerRadius: CoachTheme.buttonRadius))
                        .accessibilityLabel("题目原图")
                }
                if vm.phase == .recognizing {
                    CoachFeedback.loading("正在识别题目文字…")
                } else {
                    CoachCard {
                        Menu {
                            kindOptions(manual: vm.manualKind, choose: vm.chooseKind)
                        } label: {
                            HStack {
                                Text(vm.manualKind == nil ? "建议题型" : "题目类型")
                                    .foregroundStyle(CoachTheme.muted)
                                Spacer()
                                Text(vm.displayedKind.rawValue)
                                Image(systemName: "chevron.up.chevron.down")
                            }
                            .font(CoachTheme.action)
                            .frame(minHeight: 44)
                        }
                        .disabled(vm.phase == .explaining)
                        Label("核对题目", systemImage: "pencil.line").font(CoachTheme.action)
                        TextEditor(text: $vm.questionText)
                            .font(.body)
                            .scrollContentBackground(.hidden)
                            .frame(minHeight: 120)
                            .padding(6)
                            .background(CoachTheme.canvas, in: RoundedRectangle(cornerRadius: 12))
                            .disabled(vm.phase == .explaining)
                            .accessibilityLabel("题目文字，可修改")
                        if vm.needsNewExplanation {
                            Text("题目已修改，请重新讲解。").font(CoachTheme.note)
                        }
                        if vm.phase == .explaining {
                            ProgressView("正在讲解…")
                            CoachButton(title: "停止生成", emphasis: .secondary, action: vm.stopExplanation)
                        } else {
                            Text("开始讲解会在本机保存题目文字，并把文字发送给 AI。请先删去姓名、班级等信息。")
                                .font(CoachTheme.note).foregroundStyle(CoachTheme.muted)
                            CoachButton(title: vm.explanation.isEmpty ? "开始讲解" : "重新讲解") {
                                vm.startExplanation(in: library)
                                if vm.saveWarning == nil {
                                    now = .now
                                    if let filter, vm.displayedKind != filter { self.filter = nil }
                                }
                            }
                            .disabled(!vm.canStartExplanation)
                            .opacity(vm.canStartExplanation ? 1 : 0.55)
                        }
                    }
                }
                if let warning = vm.saveWarning { notice(warning) }
                if vm.pendingHistoryID != nil {
                    Button("未保存到学习报告，点此重试", action: vm.retryHistory)
                }
                if let error = vm.errorMessage { notice(error) }
                if vm.hasCurrentExplanation {
                    ExplanationSections(text: vm.explanation, streaming: vm.phase == .explaining)
                    if vm.phase == .finished {
                        CoachButton(title: vm.speaker.isSpeaking ? "停止朗读" : "朗读讲解") {
                            if vm.speaker.isSpeaking { vm.stopSpeaking() }
                            else { vm.speakExplanation() }
                        }
                        if vm.canSaveToMistakeBook {
                            CoachButton(title: vm.isSavedToMistakeBook ? "已加入错题本" : "加入错题本",
                                        emphasis: .secondary, action: vm.saveToMistakeBook)
                                .disabled(vm.isSavedToMistakeBook)
                        }
                    }
                }
            }
            .padding(CoachTheme.Space.page)
        }
        .scrollDismissesKeyboard(.interactively)
        .background(CoachTheme.canvas)
        .navigationTitle("分步讲解")
        .navigationBarTitleDisplayMode(.inline)
        .onDisappear { vm.cancelAll() }
    }
}
