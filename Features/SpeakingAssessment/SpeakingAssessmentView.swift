import SwiftUI
import UIKit
import UniformTypeIdentifiers

struct SpeakingAssessmentView: View {
    @Environment(LearningFolderStore.self) private var folders
    @State private var browser = SpeakingBrowse()
    @State private var missingFolder = false
    @State private var edit = MaterialEdit()
    @State private var selection = MaterialSelection()
    @State private var folderRequest: FolderRequest?
    @State private var detailFolderRequest: FolderRequest?
    @State private var viewModel: SpeakingAssessmentViewModel
    @State private var importViewModel: CustomSampleImportViewModel
    @State private var showingDetail = false
    @State private var failedPlacement: String?
    @State private var destination: UUID?
    @State private var existingSample: SpeakingSample?
    @State private var addingSample = false
    @State private var choosingReading = false
    @State private var isImportSheetPresented = false
    @State private var shouldReselectAfterImport = false
    @State private var pendingDeleteSample: SpeakingSample?
    @Environment(\.openURL) private var openURL

    init(mistakeBook: (any MistakeBookSaving)? = nil, history: LearningHistory? = nil) {
        let store = history?.samples ?? CustomSampleStore()
        _viewModel = State(initialValue: SpeakingAssessmentViewModel(mistakeBook: mistakeBook, customStore: store, history: history))
        _importViewModel = State(initialValue: CustomSampleImportViewModel(store: store))
    }

    var body: some View {
        NavigationStack {
            ScrollView {
                LazyVStack(alignment: .leading, spacing: CoachTheme.Space.medium) {
                    HStack(spacing: CoachTheme.Space.page) {
                        CoachIcon(kind: .headphones)
                        VStack(alignment: .leading, spacing: CoachTheme.Space.tiny) {
                            Text("选一句，读一读").font(CoachTheme.sectionTitle)
                            Text("先听示范，再试着自己读。")
                                .font(CoachTheme.note).foregroundStyle(CoachTheme.muted)
                        }
                        Spacer(minLength: 0)
                    }
                    .padding(CoachTheme.Space.page)
                    .background(CoachTheme.lavender.gradient, in: RoundedRectangle(cornerRadius: CoachTheme.cardRadius))

                    CoachButton(title: "添加跟读素材") {
                        destination = browser.scope.id
                        addingSample = true
                    }
                    Text("可导入 5 分钟内的示范音频，整段保存或按句拆分。")
                        .font(CoachTheme.note).foregroundStyle(CoachTheme.muted)
                    if let warning = viewModel.storageWarning { storageWarningBanner(warning) }
                    if let error = viewModel.errorMessage { errorBanner(error) }
                    if let key = failedPlacement, folders.tree.assignments[.reading(key)] == nil,
                       let sample = viewModel.samples.first(where: { $0.id == key }) {
                        storageWarningBanner("「\(sample.fileName)」已保存，归类失败。")
                        Button("重新选择文件夹") { folderRequest = .assign(.reading(key)) }
                    }
                    folderControls
                    if !selection.active { recentSamples }
                    sampleList
                }
                .padding(CoachTheme.Space.page)
            }
            .background(CoachTheme.canvas)
            .foregroundStyle(CoachTheme.ink)
            .navigationTitle("口语跟读")
            .toolbar { ToolbarItem(placement: .topBarTrailing) { ModelSettingsButton() } }
            .onChange(of: browser.scope) { selection.clear() }
            .onChange(of: browser.favoritesOnly) { selection.clear() }
            .onChange(of: browser.search) { selection.clear() }
            .onChange(of: folders.tree.assignments) { _, assignments in
                if let key = failedPlacement, assignments[.reading(key)] != nil { failedPlacement = nil }
            }
            .onChange(of: folders.tree.folders) { _, items in
                if let id = browser.scope.id, items[id] == nil {
                    browser.scope = .all
                    missingFolder = true
                }
            }
            .modifier(MaterialEditor(edit: $edit))
            .sheet(item: $folderRequest) { FolderBrowser(request: $0) }
            .navigationDestination(isPresented: $showingDetail) { readingDetail }
            .onChange(of: showingDetail) { _, _ in
                viewModel.errorMessage = nil
            }
            .fileImporter(isPresented: $addingSample, allowedContentTypes: [.audio]) { result in
                switch result {
                case .success(let url):
                    importViewModel.importAudio(from: url, allowManualSplit: true)
                    isImportSheetPresented = true
                case .failure(let error):
                    viewModel.handleFileImportFailure(error)
                }
            }
            .sheet(isPresented: $isImportSheetPresented, onDismiss: {
                importViewModel.cancel()
                if let existingSample {
                    viewModel.selectSample(existingSample)
                    self.existingSample = nil
                    showingDetail = true
                }
                if shouldReselectAfterImport {
                    shouldReselectAfterImport = false
                    addingSample = true
                }
            }) {
                CustomSampleImportSheet(
                    viewModel: importViewModel,
                    destination: $destination,
                    samples: viewModel.samples,
                    batchStore: viewModel.customStore as? CustomSampleStore,
                    onBatch: { first, folder in
                        viewModel.handleCustomSampleSaved(first)
                        browser = SpeakingBrowse(scope: folder.map(SpeakingBrowse.Scope.folder) ?? .all, order: .added)
                        missingFolder = false
                        selection = MaterialSelection()
                    },
                    openExisting: { existingSample = $0 },
                    onSaved: { record in
                        viewModel.handleCustomSampleSaved(record)
                        placeImport(record.id)
                    },
                    onReselect: {
                        shouldReselectAfterImport = true
                        isImportSheetPresented = false
                    }
                )
            }
            .confirmationDialog(
                "删除自定义目标句？",
                isPresented: Binding(
                    get: { pendingDeleteSample != nil },
                    set: { if !$0 { pendingDeleteSample = nil } }
                ),
                titleVisibility: .visible
            ) {
                if let sample = pendingDeleteSample, let id = sample.customID {
                    Button("删除", role: .destructive) {
                        viewModel.deleteCustomSample(id: id)
                        pendingDeleteSample = nil
                    }
                }
                Button("取消", role: .cancel) {
                    pendingDeleteSample = nil
                }
            } message: {
                Text("删除后该音频与评测历史会一并移除，学习报告会随之更新。")
            }
        }
    }

    private var readingDetail: some View {
        @Bindable var viewModel = viewModel
        return ScrollViewReader { proxy in
            ScrollView {
                VStack(spacing: CoachTheme.Space.page) {
                    if viewModel.isRecording {
                        CoachIcon(kind: .microphone).id("recordingStart")
                        Text(viewModel.selectedSample?.text ?? "")
                            .font(CoachTheme.pageTitle)
                            .foregroundStyle(CoachTheme.ink)
                            .frame(maxWidth: .infinity, alignment: .leading)
                            .fixedSize(horizontal: false, vertical: true)
                    } else if viewModel.phase == .preview {
                        CoachCard {
                            Label("朗读已就绪", systemImage: "waveform").font(CoachTheme.sectionTitle)
                            Text(viewModel.selectedSample?.text ?? "").font(.title3)
                            Text("可以直接开始评测，也可以先听听自己的朗读。")
                                .foregroundStyle(CoachTheme.muted)
                            userAudioPlaybackButton
                        }
                        .id("preview")
                        CoachButton(title: "开始评测", action: viewModel.confirmReading)
                        CoachButton(title: "重新录音", emphasis: .secondary) {
                            Task { await viewModel.startRecording() }
                        }
                        fileImportSection
                        Button(action: viewModel.cancelAll) {
                            Text("放弃本次朗读").frame(minHeight: 44)
                        }
                    } else if viewModel.isProcessing {
                        CoachFeedback.loading("正在检查录音、识别朗读并计算评分…")
                    } else if let assessment = viewModel.assessment {
                        resultSection(assessment).id("feedback")
                    } else {
                        targetCard
                        if viewModel.isStartingRecording {
                            CoachFeedback.loading("正在准备录音…")
                            CoachButton(title: "取消", emphasis: .secondary, action: viewModel.cancelAll)
                        } else {
                            assessmentSection
                        }
                    }
                    if viewModel.historyFailed {
                        Button("重试保存跟读历史", action: viewModel.retryHistory)
                    }
                    if let message = viewModel.errorMessage { errorBanner(message) }
                    if let warning = viewModel.storageWarning { storageWarningBanner(warning) }
                }
                .padding(CoachTheme.Space.page)
            }
            .onChange(of: viewModel.phase) { _, phase in
                if phase == .preview { proxy.scrollTo("preview", anchor: .top) }
            }
            .onChange(of: viewModel.hasResult) { _, available in
                if available { proxy.scrollTo("feedback", anchor: .top) }
            }
            .onChange(of: viewModel.isRecording) { _, recording in
                if recording { proxy.scrollTo("recordingStart", anchor: .top) }
            }
        }
            .background(CoachTheme.canvas)
            .safeAreaInset(edge: .bottom, spacing: 0) {
                if viewModel.isRecording { recordingControls }
            }
            .navigationTitle(viewModel.isRecording ? "正在录音" : (viewModel.hasResult ? "跟读结果" : "跟读练习"))
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .topBarTrailing) {
                    Menu {
                        Button("选择文件夹", systemImage: "folder") {
                            if let sample = viewModel.selectedSample { detailFolderRequest = .assign(.reading(sample.id)) }
                        }
                        .disabled(!folders.available)
                    } label: {
                        Image(systemName: "ellipsis.circle")
                            .frame(width: 44, height: 44)
                    }
                    .accessibilityLabel("管理跟读素材")
                }
            }
            .sheet(item: $detailFolderRequest) { FolderBrowser(request: $0) }
            .fileImporter(isPresented: $choosingReading, allowedContentTypes: [.audio]) { result in
                switch result {
                case .success(let url):
                    Task { await viewModel.importAudioFile(from: url) }
                case .failure(let error):
                    viewModel.handleFileImportFailure(error)
                }
            }
            .navigationDestination(isPresented: $viewModel.isPracticePresented) {
                if let plan = viewModel.practicePlan {
                    PracticeView(
                        plan: plan,
                        demoAudioURL: viewModel.selectedSample?.demoAudioURL(),
                        onRetake: viewModel.prepareRetake,
                        onFinish: viewModel.finishPractice
                    )
                }
            }
            .onChange(of: viewModel.isPracticePresented) { _, presented in
                if !presented { viewModel.finishPractice() }
            }
            .onDisappear {
                if !viewModel.isPracticePresented { viewModel.cancelAll() }
            }
            .alert("需要权限", isPresented: $viewModel.isPermissionAlertPresented) {
                Button("去设置") {
                    openSettings()
                }
                Button("取消", role: .cancel) {}
            } message: {
                Text(viewModel.permissionAlertMessage)
            }
    }

    private func targetRow(_ sample: SpeakingSample) -> some View {
        let isSelected = sample == viewModel.selectedSample
        return HStack(alignment: .top, spacing: 10) {
            if selection.active {
                Button { selection.toggle(.reading(sample.id)) } label: {
                    Image(systemName: selection.keys.contains(.reading(sample.id)) ? "checkmark.circle.fill" : "circle")
                        .foregroundStyle(CoachTheme.accent).frame(width: 36, height: 44)
                }
                .accessibilityLabel(selection.keys.contains(.reading(sample.id)) ? "取消选中" : "选中")
            }
            Button {
                if selection.active { selection.toggle(.reading(sample.id)); return }
                viewModel.selectSample(sample)
                showingDetail = true
            } label: {
                HStack(alignment: .top, spacing: 10) {
                    if !selection.active {
                        Image(systemName: isSelected ? "largecircle.fill.circle" : "circle")
                            .font(.body)
                            .foregroundStyle(isSelected ? CoachTheme.accent : CoachTheme.muted)
                            .padding(.top, 1)
                            .accessibilityHidden(true)
                    }

                    VStack(alignment: .leading, spacing: 6) {
                        if let title = folders.tree.titles[.reading(sample.id)] ?? sample.origin?.title(file: sample.fileName) {
                            Text(title).font(.headline)
                        }
                        if selection.active && sample.customID == nil {
                            Label("受保护", systemImage: "lock").font(CoachTheme.note)
                        }
                        Text(sample.text)
                            .font(CoachTheme.action)
                            .multilineTextAlignment(.leading)
                            .frame(maxWidth: .infinity, alignment: .leading)
                            .fixedSize(horizontal: false, vertical: true)
                        audioMetaLabel(sample)
                        MaterialPath(key: .reading(sample.id))
                    }
                }
                .contentShape(Rectangle())
            }
            .buttonStyle(.plain)
            .accessibilityAddTraits((selection.active ? selection.keys.contains(.reading(sample.id)) : isSelected) ? .isSelected : [])

            if !selection.active {
                Menu {
                    MaterialMenuItems(edit: $edit, key: .reading(sample.id)).disabled(!folders.available)
                    Button("选择文件夹", systemImage: "folder") {
                        folderRequest = .assign(.reading(sample.id))
                    }
                    .disabled(!folders.available)
                    if sample.customID != nil {
                        Button("删除素材", systemImage: "trash", role: .destructive) {
                            pendingDeleteSample = sample
                        }
                    }
                } label: {
                    Image(systemName: "ellipsis.circle").font(.title3)
                        .frame(width: 44, height: 44)
                }
                .accessibilityLabel("管理跟读素材，\(sample.fileName)")
            }
        }
        .padding(12)
        .frame(maxWidth: .infinity, alignment: .leading)
        .background(
            RoundedRectangle(cornerRadius: CoachTheme.cardRadius)
                .fill((selection.active ? selection.keys.contains(.reading(sample.id)) : isSelected) ? CoachTheme.lavender : CoachTheme.surface)
        )
        .overlay(
            RoundedRectangle(cornerRadius: CoachTheme.cardRadius)
                .stroke(isSelected ? CoachTheme.accent : Color.clear, lineWidth: 1)
        )
    }

    private func audioMetaLabel(_ sample: SpeakingSample) -> some View {
        HStack(spacing: 4) {
            Image(systemName: "doc.fill")
            Text(sample.fileName)
                .lineLimit(1)
                .truncationMode(.middle)
            if let duration = sample.duration {
                Text("· \(formattedDuration(duration))")
            }
        }
        .font(.caption2)
        .foregroundStyle(.secondary)
    }

    private func formattedDuration(_ duration: TimeInterval) -> String {
        String(format: "%.1f 秒", duration)
    }

    private var targetCard: some View {
        CoachCard {
            Text("跟读原句").font(CoachTheme.action).foregroundStyle(CoachTheme.muted)
            Text(viewModel.selectedSample?.text ?? "")
                .font(CoachTheme.sectionTitle)
                .fixedSize(horizontal: false, vertical: true)
            if let sample = viewModel.selectedSample { audioMetaLabel(sample) }
            CoachButton(title: viewModel.isPlayingDemo ? "停止示范" : "听示范朗读",
                        emphasis: .secondary, action: viewModel.toggleDemonstration)
        }
    }

    private var recordingControls: some View {
        VStack(spacing: CoachTheme.Space.small) {
            Text(String(format: "%02d:%02d", Int(viewModel.recordingDuration) / 60,
                        Int(viewModel.recordingDuration) % 60))
                .font(.title2.monospacedDigit().bold())
                .foregroundStyle(CoachTheme.positive)
                .accessibilityLabel("已录音 \(Int(viewModel.recordingDuration)) 秒")
            CoachButton(title: "结束录音", action: viewModel.stopRecording)
            CoachButton(title: "取消", emphasis: .secondary, action: viewModel.cancelAll)
        }
        .padding(CoachTheme.Space.page)
        .background(CoachTheme.surface)
    }

    private var assessmentSection: some View {
        VStack(spacing: CoachTheme.Space.medium) {
            userAudioPlaybackButton
            CoachButton(title: "开始录音") {
                Task { await viewModel.startRecording() }
            }
            fileImportSection
        }
    }

    @ViewBuilder
    private var userAudioPlaybackButton: some View {
        if viewModel.hasUserAudio {
            Button {
                viewModel.toggleUserAudioPlayback()
            } label: {
                Label(
                    viewModel.isPlayingUserAudio ? "停止播放我的音频" : "播放我的音频",
                    systemImage: viewModel.isPlayingUserAudio ? "stop.circle" : "play.circle"
                )
                .fixedSize(horizontal: false, vertical: true)
                .frame(maxWidth: .infinity, minHeight: 44)
            }
            .buttonStyle(.bordered)
        }
    }

    private var fileImportSection: some View {
        VStack(alignment: .leading, spacing: 6) {
            CoachButton(title: "选择我的朗读文件", emphasis: .secondary) {
                choosingReading = true
            }
            Text("所选文件仅用于本次评测，不会加入目标句。")
                .font(.caption)
                .foregroundStyle(.secondary)
        }
    }

    private func resultSection(_ result: SpeakingAssessmentResult) -> some View {
        let summary = ReadingFeedback(result, retryPending: viewModel.needsRetryPrompt)
        return VStack(alignment: .leading, spacing: CoachTheme.Space.page) {
            CoachCard {
                HStack {
                    CoachIcon(kind: result.isInsufficient ? .microphone : .star)
                    VStack(alignment: .leading) {
                        Text(result.grade?.title ?? "本次未评分").font(CoachTheme.sectionTitle)
                        Text("已确认 \(result.confirmedWordCount)/\(result.referenceWordCount) 词")
                            .font(CoachTheme.note).foregroundStyle(CoachTheme.muted)
                    }
                }
                if result.isInsufficient {
                    Text("听清的内容太少了。请靠近手机重读整句，或选择更清晰的录音。")
                } else {
                    ViewThatFits(in: .horizontal) {
                        HStack { metrics(summary) }.fixedSize(horizontal: true, vertical: false)
                        VStack { metrics(summary) }
                    }
                    .frame(maxWidth: .infinity)
                    .padding(.vertical, CoachTheme.Space.medium)
                    .background(CoachTheme.lavender, in: RoundedRectangle(cornerRadius: CoachTheme.buttonRadius))
                    if summary.unclear > 0 {
                        Text("没听清的词本次未评，不扣分。").font(CoachTheme.note)
                    }
                }
                nextAction(summary.next)
            }
            ReadingFeedbackCard(result: result, beforeListening: viewModel.stopForWordPlayback) { id, choice in
                viewModel.overrideWord(id: id, decision: choice)
            }
            CoachCard {
                adviceSection
                if !viewModel.transcript.isEmpty {
                    DisclosureGroup("识别到的朗读") {
                        Text(viewModel.transcript).frame(maxWidth: .infinity, alignment: .leading)
                    }
                }
                userAudioPlaybackButton
                if summary.next != .listen { demoButton }
                if !viewModel.needsRetryPrompt && !result.isInsufficient {
                    CoachButton(title: "重新录音", emphasis: .secondary, action: viewModel.retryRecording)
                    fileImportSection
                }
                if viewModel.canStartPractice && summary.next != .practice {
                    CoachButton(title: "开始练习", emphasis: .secondary, action: viewModel.startPractice)
                }
                if viewModel.canSaveToMistakeBook {
                    Button(action: viewModel.saveToMistakeBook) {
                        Label(viewModel.isSavedToMistakeBook ? "已加入错题本" : "加入错题本",
                              systemImage: viewModel.isSavedToMistakeBook ? "checkmark.circle.fill" : "bookmark")
                            .frame(maxWidth: .infinity, minHeight: 44)
                    }
                    .disabled(viewModel.isSavedToMistakeBook)
                }
            }
        }
        .tint(CoachTheme.accent)
    }

    @ViewBuilder
    private func metrics(_ summary: ReadingFeedback) -> some View {
        metric("读对了", summary.correct, CoachTheme.positive)
        metric("需练习", summary.practice, CoachTheme.attention)
        metric("没听清", summary.unclear, CoachTheme.muted)
    }

    private func metric(_ title: String, _ count: Int, _ color: Color) -> some View {
        VStack(spacing: CoachTheme.Space.tiny) {
            Text("\(count)").font(.title.bold()).foregroundStyle(color)
            Text(title).font(CoachTheme.note)
        }
        .padding(.horizontal, CoachTheme.Space.medium)
        .accessibilityElement(children: .combine)
    }

    private var demoButton: some View {
        CoachButton(title: viewModel.isPlayingDemo ? "停止示范" : "听示范朗读",
                    emphasis: .secondary, action: viewModel.toggleDemonstration)
    }

    @ViewBuilder
    private func nextAction(_ next: ReadingFeedback.Next) -> some View {
        switch next {
        case .insufficient, .retry:
            CoachButton(title: "重录整句") {
                if viewModel.needsRetryPrompt {
                    Task { await viewModel.retryWithRecording() }
                } else {
                    viewModel.retryRecording()
                }
            }
            CoachButton(title: "重新选择文件", emphasis: .secondary) { choosingReading = true }
            if viewModel.needsRetryPrompt {
                CoachButton(title: "先看当前结果", emphasis: .secondary, action: viewModel.keepCurrentResult)
            }
        case .practice:
            if viewModel.canStartPractice {
                CoachButton(title: "开始练习", action: viewModel.startPractice)
            }
        case .listen:
            demoButton
        case .chooseSentence:
            CoachButton(title: "换一句") { showingDetail = false }
        }
    }

    private var adviceSection: some View {
        VStack(alignment: .leading, spacing: 8) {
            Text("纠正建议")
                .font(.subheadline)

            if viewModel.adviceState == .loading {
                HStack(spacing: 8) {
                    ProgressView()
                    Text(viewModel.advice.isEmpty ? "正在生成纠正建议…" : "正在补充建议…")
                        .font(.footnote)
                        .foregroundStyle(.secondary)
                }
            }

            if !viewModel.advice.isEmpty {
                Text(viewModel.advice)
                    .frame(maxWidth: .infinity, alignment: .leading)
                    .padding(10)
                    .background(Color.secondary.opacity(0.08), in: RoundedRectangle(cornerRadius: 8))
            }

            if viewModel.adviceState == .fallback {
                Label("AI 建议暂不可用，已展示本地建议", systemImage: "info.circle")
                    .font(.caption)
                    .foregroundStyle(.secondary)
            }
        }
    }

    private func errorBanner(_ message: String) -> some View {
        Label(message, systemImage: "exclamationmark.triangle.fill")
            .font(.footnote)
            .foregroundStyle(.orange)
            .frame(maxWidth: .infinity, alignment: .leading)
            .padding(12)
            .background(Color.orange.opacity(0.1), in: RoundedRectangle(cornerRadius: 10))
    }

    private func storageWarningBanner(_ message: String) -> some View {
        Label(message, systemImage: "externaldrive.badge.exclamationmark")
            .font(.footnote)
            .foregroundStyle(.orange)
            .frame(maxWidth: .infinity, alignment: .leading)
            .padding(12)
            .background(Color.orange.opacity(0.1), in: RoundedRectangle(cornerRadius: 10))
    }

    private func openSettings() {
        if let url = URL(string: UIApplication.openSettingsURLString) {
            openURL(url)
        }
    }
}

private extension SpeakingAssessmentView {
    func placeImport(_ id: UUID) {
        missingFolder = false
        do {
            try browser.placeImport(id, destination: destination, store: folders)
            failedPlacement = nil
        } catch {
            failedPlacement = SpeakingSample.customKey(id)
        }
    }

    @ViewBuilder var folderControls: some View {
        let tree = folders.tree
        let path = tree.path(to: browser.scope.id)
        HStack {
            if folders.available {
                Menu {
                    Button("全部素材") { navigate(.all) }
                    Button("未归类") { navigate(.unfiled) }
                    ForEach(tree.children(of: browser.scope.id)) { child in
                        Button(child.name, systemImage: "folder") { navigate(.folder(child.id)) }
                    }
                } label: {
                    Label(browser.scope == .unfiled ? "未归类" : path.last?.name ?? "全部素材",
                          systemImage: "folder").frame(minHeight: 44)
                }
            }
            Spacer()
            FolderManagerButton(request: $folderRequest)
        }
        if browser.scope != .all {
            Button {
                navigate(path.last?.parent.map(SpeakingBrowse.Scope.folder) ?? .all)
            } label: {
                Label((["全部素材"] + (browser.scope == .unfiled ? ["未归类"] : path.map(\.name)))
                    .joined(separator: " / "), systemImage: "chevron.left")
                    .font(CoachTheme.note).frame(minHeight: 44)
            }
        }
        if missingFolder { storageWarningBanner("文件夹已失效，已返回全部素材。") }
    }

    func navigate(_ scope: SpeakingBrowse.Scope) {
        browser.scope = scope
        missingFolder = false
    }

    @ViewBuilder var recentSamples: some View {
        let rows = browser.recent(viewModel.samples, dates: viewModel.readingDates)
        if !rows.isEmpty {
            Text("最近练习").font(CoachTheme.action)
            ScrollView(.horizontal, showsIndicators: false) {
                HStack {
                    ForEach(rows) { sample in
                        Button {
                            viewModel.selectSample(sample)
                            showingDetail = true
                        } label: {
                            VStack(alignment: .leading, spacing: 6) {
                                Text(folders.tree.titles[.reading(sample.id)] ?? sample.text).lineLimit(2).multilineTextAlignment(.leading)
                                audioMetaLabel(sample)
                            }
                            .frame(width: 172, alignment: .leading).padding(12)
                            .background(CoachTheme.surface, in: RoundedRectangle(cornerRadius: 12))
                        }
                    }
                }
            }
        }
    }
}

private extension SpeakingAssessmentView {
    @ViewBuilder var sampleList: some View {
        let added = (viewModel.customStore?.records ?? []).reduce(into: [String: Date]()) {
            $0[SpeakingSample.customKey($1.id)] = $1.createdAt
        }
        let rows = browser.results(viewModel.samples, tree: folders.tree, dates: viewModel.readingDates, added: added)
        HStack {
            Text("我的句子 · \(rows.count)").font(CoachTheme.action)
            Button(selection.active ? "完成" : "选择") {
                selection = MaterialSelection(active: !selection.active)
            }.frame(minHeight: 44)
            Spacer()
            Menu {
                Picker("排序", selection: $browser.order) {
                    ForEach(SpeakingBrowse.Order.allCases, id: \.self) { order in
                        Text(order.rawValue).tag(order)
                    }
                }
            } label: {
                Label(browser.order.rawValue, systemImage: "arrow.up.arrow.down").frame(minHeight: 44)
            }
        }
        MaterialControls(selection: $selection, available: Set(rows.map { .reading($0.id) })) { key in
            guard case .reading(let keyID) = key,
                  let id = viewModel.samples.first(where: { $0.id == keyID })?.customID else { return false }
            viewModel.deleteCustomSample(id: id)
            return viewModel.customStore?.records.contains { $0.id == id } == false
        }
        HStack {
            TextField("搜索原句、标题或文件名", text: $browser.search)
                .textFieldStyle(.roundedBorder).autocorrectionDisabled()
            Toggle("只看收藏", isOn: $browser.favoritesOnly).toggleStyle(.button)
            if !browser.search.isEmpty {
                Button("清空") { browser.search = "" }.frame(minHeight: 44)
            }
        }
        if rows.isEmpty {
            Text(browser.keyword.isEmpty && !browser.favoritesOnly ? "这里还没有句子，点上方「添加跟读素材」导入音频。" : "没有找到匹配的句子，试试其他关键词。")
                .foregroundStyle(CoachTheme.muted)
        }
        ForEach(rows) { sample in targetRow(sample) }
    }
}
