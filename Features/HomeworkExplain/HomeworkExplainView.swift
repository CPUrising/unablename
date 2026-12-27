import SwiftUI

struct HomeworkExplainView: View {
    @Environment(HomeworkLibrary.self) private var library
    @Environment(LearningFolderStore.self) private var folders
    @State private var edit = MaterialEdit()
    @State private var selection = MaterialSelection()
    @State private var folderRequest: FolderRequest?
    @State private var detailFolderRequest: FolderRequest?
    @State private var viewModel: HomeworkExplainViewModel
    @State private var showingDetail = false
    @State private var splitting = false
    @State private var choosingOriginal = false
    @State private var confirmReuse = false
    @State private var pendingDeletion: UUID?
    @State private var query = HomeworkQuery()
    @State private var scope = HomeworkScope.all
    @State private var missingFolder = false
    @State private var filter: HomeworkKind?
    @State private var expanded: Set<HomeworkTimeline.Group> = []
    @State private var now = Date()
    @Environment(\.scenePhase) private var scenePhase

    init(mistakeBook: (any MistakeBookSaving)? = nil, history: LearningHistory? = nil) {
        _viewModel = State(initialValue: HomeworkExplainViewModel(mistakeBook: mistakeBook, history: history))
    }

    var body: some View {
        let scoped = library.entries.filter { scope.contains($0, in: folders.tree) }
        let results = scoped.filter { query.matches($0, now: now, tree: folders.tree) }
        let timeline = HomeworkTimeline(entries: results, filter: filter, expanded: expanded, now: now)
        return NavigationStack {
            ScrollView {
                LazyVStack(alignment: .leading, spacing: CoachTheme.Space.medium) {
                    HomeworkImagePicker { image in
                        viewModel.loadImage(image, folder: scope.id)
                        showingDetail = true
                    }
                    if let warning = library.warning { notice(warning) }
                    FolderManagerButton(request: $folderRequest)
                    if folders.available { folderNavigation }
                    if missingFolder { notice("文件夹已失效，已返回全部题目。") }
                    if !selection.active && scope == .all && filter == nil && !query.active { recent }
                    filterHeader(timeline, total: results.count)
                    MaterialControls(selection: $selection, available: MaterialSelection.homework(results, kind: filter)) { key in
                        guard case .homework(let id) = key else { return false }
                        return library.delete(id: id)
                    }
                    searchControls
                    if scoped.isEmpty && !library.entries.isEmpty {
                        Text("这里还没有题目，可以拍照或从相册添加。")
                    } else if !scoped.isEmpty && timeline.sections.isEmpty {
                        Text("没有符合条件的题目。")
                    }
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
            .toolbar { ToolbarItem(placement: .topBarTrailing) { ModelSettingsButton() } }
            .onChange(of: scope) { selection.clear() }
            .onChange(of: query) { selection.clear() }
            .onChange(of: filter) { selection.clear() }
            .onAppear { now = .now }
            .onChange(of: scenePhase) { _, phase in
                if phase == .active { now = .now }
            }
            .onReceive(NotificationCenter.default.publisher(for: UIApplication.significantTimeChangeNotification)) { _ in
                now = .now
            }
            .onChange(of: folders.tree.folders) { _, items in
                if let id = scope.id, items[id] == nil {
                    scope = .all
                    missingFolder = true
                }
            }
            .modifier(MaterialEditor(edit: $edit))
            .sheet(item: $folderRequest) { FolderBrowser(request: $0) }
            .navigationDestination(isPresented: $showingDetail) { detail }
            .confirmationDialog("从我的题目中删除？", isPresented: Binding(
                get: { pendingDeletion != nil },
                set: { if !$0 { pendingDeletion = nil } }
            ), titleVisibility: .visible, presenting: pendingDeletion) { id in
                Button("删除题目", role: .destructive) { library.delete(id: id) }
                Button("取消", role: .cancel) {}
            } message: { _ in
                Text("这道题和历次讲解将一并删除。已加入错题本的记录和学习报告会保留。")
            }
        }
        .tint(CoachTheme.accent)
    }

    private func filterHeader(_ timeline: HomeworkTimeline, total: Int) -> some View {
        let count = filter.map { timeline.counts[$0] ?? 0 } ?? total
        return HStack {
            Text("我的题目").font(CoachTheme.sectionTitle)
            Button(selection.active ? "完成" : "选择") {
                selection = MaterialSelection(active: !selection.active)
            }.frame(minHeight: 44)
            Spacer()
            Menu {
                Picker("筛选题型", selection: $filter) {
                    Text("全部 · \(total)").tag(nil as HomeworkKind?)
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
        let title = folders.tree.titles[.homework(entry.id)] ?? HomeworkSamples.all.first { $0.id == entry.sampleID }?.preview
            ?? entry.question.split(whereSeparator: \.isNewline).prefix(2).joined(separator: " ")
        return HStack(spacing: CoachTheme.Space.small) {
            if selection.active {
                Button { selection.toggle(.homework(entry.id)) } label: {
                    Image(systemName: selection.keys.contains(.homework(entry.id)) ? "checkmark.circle.fill" : "circle")
                        .foregroundStyle(CoachTheme.accent).frame(width: 36, height: 44)
                }
                .accessibilityLabel(selection.keys.contains(.homework(entry.id)) ? "取消选中" : "选中")
            }
            Button {
                if selection.active { selection.toggle(.homework(entry.id)); return }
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
                    if entry.explanationData != nil {
                        Label("已讲解", systemImage: "clock.arrow.circlepath")
                            .font(CoachTheme.note).foregroundStyle(CoachTheme.accent)
                    }
                    MaterialPath(key: .homework(entry.id))
                }
                .frame(maxWidth: .infinity, minHeight: 48, alignment: .leading)
                .contentShape(Rectangle())
            }
            .buttonStyle(.plain)
            if !selection.active {
                Menu {
                    MaterialMenuItems(edit: $edit, key: .homework(entry.id)).disabled(!folders.available)
                    Button("选择文件夹", systemImage: "folder") {
                        folderRequest = .assign(.homework(entry.id))
                    }
                    .disabled(!folders.available)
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
                if vm.needsOriginalImage && vm.phase != .explaining {
                    CoachCard {
                        Text("上次读图使用的照片未保存在题库。回看无需原图，再次读图请补选同一道题的照片。")
                            .font(CoachTheme.note)
                        CoachButton(title: "重新选择原图", emphasis: .secondary) {
                            vm.stopSpeaking()
                            choosingOriginal = true
                        }
                    }
                }
                if let image = vm.selectedImage {
                    Image(uiImage: image).resizable().scaledToFit()
                        .frame(maxHeight: 320)
                        .frame(maxWidth: .infinity)
                        .clipShape(RoundedRectangle(cornerRadius: CoachTheme.buttonRadius))
                        .accessibilityLabel("题目原图")
                }
                if vm.phase == .recognizing {
                    CoachFeedback.loading("正在识别题目文字…")
                } else {
                    if vm.worksheet != nil && vm.entryID == nil && vm.phase == .editing {
                        CoachButton(title: "拆成多题", emphasis: .secondary) {
                            vm.stopSpeaking()
                            splitting = true
                        }
                    }
                    CoachCard {
                        Menu {
                            kindOptions(manual: vm.manualKind, choose: vm.chooseKind)
                        } label: {
                            ViewThatFits(in: .horizontal) {
                                HStack {
                                    Text(vm.manualKind == nil ? "建议题型" : "题目类型")
                                        .foregroundStyle(CoachTheme.muted)
                                    Spacer()
                                    Text(vm.displayedKind.rawValue)
                                    Image(systemName: "chevron.up.chevron.down")
                                }
                                .lineLimit(1)
                                VStack(alignment: .leading, spacing: 6) {
                                    Text(vm.manualKind == nil ? "建议题型" : "题目类型")
                                        .foregroundStyle(CoachTheme.muted)
                                    Label(vm.displayedKind.rawValue, systemImage: "chevron.up.chevron.down")
                                }
                                .fixedSize(horizontal: false, vertical: true)
                            }
                            .font(CoachTheme.action)
                            .frame(minHeight: 44)
                        }
                        .accessibilityLabel(vm.manualKind == nil ? "建议题型" : "题目类型")
                        .accessibilityValue(vm.displayedKind.rawValue)
                        .disabled(vm.phase == .explaining)
                        if vm.selectedImage != nil {
                            Toggle("结合原图讲解", isOn: $vm.includeImage)
                                .disabled(vm.phase == .explaining)
                            Text("看图题、下划线题建议开启。")
                                .font(CoachTheme.note).foregroundStyle(CoachTheme.muted)
                            if vm.includeImage && vm.trimmedQuestionText.isEmpty {
                                Button("使用读图指令") {
                                    vm.questionText = "请识别原图中的题目，按题号逐项讲解。"
                                    vm.errorMessage = nil
                                }
                            }
                        }
                        if folders.available {
                            destinationMenu.disabled(vm.phase == .explaining)
                            if let message = vm.placementError {
                                notice(message)
                                Button("重试归类") { vm.retryPlacement(in: library); revealSubmission() }
                            }
                        } else if let warning = folders.warning {
                            notice(warning)
                        }
                        Label("核对题目", systemImage: "pencil.line").font(CoachTheme.action)
                        TextEditor(text: $vm.questionText)
                            .font(.body)
                            .scrollContentBackground(.hidden)
                            .frame(minHeight: 120)
                            .padding(6)
                            .background(CoachTheme.canvas, in: RoundedRectangle(cornerRadius: 12))
                            .accessibilityLabel("题目文字，可修改")
                        if vm.needsNewExplanation {
                            Text("题目已修改，请重新讲解。").font(CoachTheme.note)
                        }
                        if vm.phase == .explaining {
                            ProgressView("正在讲解…")
                            CoachButton(title: "停止生成", emphasis: .secondary, action: vm.stopExplanation)
                        } else {
                            Text(vm.includeImage
                                ? "开始讲解会把整张题图和文字发送给 AI。请确认图片和文字中没有姓名、班级等隐私信息。"
                                : "开始讲解仅发送题目文字给 AI。请先删去姓名、班级等信息。")
                                .font(CoachTheme.note).foregroundStyle(CoachTheme.muted)
                            if let latest = vm.lastVersion {
                                LatestExplanationLink(latest: latest)
                            }
                            CoachButton(title: vm.generationTitle) {
                                if let match = library.matchingText(vm.trimmedQuestionText, editing: vm.entryID,
                                                                    usingImage: vm.includeImage), match.id != vm.entryID {
                                    confirmReuse = true
                                } else { generate() }
                            }
                            .alert("题库中已有相同文字的题目", isPresented: $confirmReuse) {
                                Button("继续讲解") { generate() }
                                Button("取消", role: .cancel) {}
                            } message: {
                                Text("继续将复用已有题目并保留历次讲解。若正在修改另一题，两题会合并。")
                            }
                            .disabled(!vm.canStartExplanation)
                            .opacity(vm.canStartExplanation ? 1 : 0.55)
                            if vm.versions.count > 1 || (!vm.versions.isEmpty && vm.lastVersion == nil) {
                                ExplanationHistoryLink(versions: vm.versions)
                            }
                        }
                    }
                }
                if let warning = vm.saveWarning { notice(warning) }
                if vm.pendingVersion != nil {
                    CoachButton(title: "讲解未保存，重试本地保存", emphasis: .secondary) {
                        vm.retryVersion(in: library)
                        if vm.pendingVersion == nil { revealSubmission() }
                    }
                }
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
        .sheet(isPresented: $splitting) {
            if let page = vm.worksheet {
                WorksheetReview(page: page, text: vm.questionText, kind: vm.manualKind,
                                destination: vm.destination.id) {
                    splitting = false
                    query = HomeworkQuery()
                    filter = nil
                    scope = .all
                    now = .now
                    showingDetail = false
                }
            }
        }
        .sheet(isPresented: $choosingOriginal) {
            NavigationStack {
                ScrollView {
                    HomeworkImagePicker { image in
                        vm.reattachOriginal(image)
                        choosingOriginal = false
                    }
                    .padding()
                }
                .navigationTitle("补选本题原图")
                .navigationBarTitleDisplayMode(.inline)
                .toolbar {
                    ToolbarItem(placement: .cancellationAction) {
                        Button("取消") { choosingOriginal = false }
                    }
                }
            }
        }
        .navigationTitle("分步讲解")
        .navigationBarTitleDisplayMode(.inline)
        .toolbar {
            ToolbarItem(placement: .topBarTrailing) {
                Menu {
                    Button("选择文件夹", systemImage: "folder") {
                        guard let key = viewModel.prepareAssignment(in: library) else { return }
                        detailFolderRequest = .assign(key)
                    }
                    .disabled(!folders.available)
                } label: {
                    Image(systemName: "ellipsis.circle")
                        .frame(width: 44, height: 44)
                }
                .accessibilityLabel("管理题目")
            }
        }
        .sheet(item: $detailFolderRequest, onDismiss: {
            viewModel.syncDestinationAfterAssignment()
            revealSubmission()
        }) { FolderBrowser(request: $0) }
        .onDisappear { vm.cancelAll() }
    }
}

private extension HomeworkExplainView {
    func generate() {
        viewModel.startExplanation(in: library)
        if viewModel.saveWarning == nil { revealSubmission() }
    }

    func revealSubmission() {
        now = .now
        guard let row = library.entries.first(where: { $0.id == viewModel.entryID }) else { return }
        if !scope.contains(row, in: folders.tree) || !query.matches(row, now: now, tree: folders.tree)
            || (filter != nil && filter != row.kind) {
            scope = .all
            query = HomeworkQuery()
            filter = nil
        }
    }

    var destinationMenu: some View {
        let tree = folders.tree
        let current = viewModel.entryID.flatMap { tree.assignments[.homework($0)] }
        let target = viewModel.destination
        let id = target == .automatic(nil) ? current : target.id
        let path = tree.path(to: id).map(\.name).joined(separator: " / ")
        let options = tree.folders.values.map { folder in
            (id: folder.id, path: tree.path(to: folder.id).map(\.name).joined(separator: " / "))
        }.sorted { $0.path.localizedStandardCompare($1.path) == .orderedAscending }
        return Menu {
            Button("未归类") { viewModel.destination = .chosen(nil) }
            ForEach(options, id: \.id) { item in
                Button(item.path) { viewModel.destination = .chosen(item.id) }
            }
        } label: {
            Label("归入文件夹 · \(path.isEmpty ? "未归类" : path)", systemImage: "folder")
                .frame(minHeight: 44)
        }
    }

    var searchControls: some View {
        VStack(alignment: .leading) {
            TextField("搜索题干或标题", text: $query.text)
                .textFieldStyle(.roundedBorder)
                .autocorrectionDisabled()
            HStack {
                Menu {
                    Picker("日期", selection: $query.period) {
                        ForEach(HomeworkQuery.Period.allCases, id: \.self) { period in
                            Text(period.rawValue).tag(period)
                        }
                    }
                } label: {
                    Label(query.period.rawValue, systemImage: "calendar").frame(minHeight: 44)
                }
                Spacer()
                Toggle("只看收藏", isOn: $query.favoritesOnly).toggleStyle(.button)
                if query.active || filter != nil {
                    Button("清空筛选") { query = HomeworkQuery(); filter = nil }
                        .frame(minHeight: 44)
                }
            }
            if query.period == .range {
                DatePicker("开始", selection: $query.start, in: ...query.end, displayedComponents: .date)
                DatePicker("结束", selection: $query.end, in: query.start..., displayedComponents: .date)
            }
        }
    }

    var folderNavigation: some View {
        let tree = folders.tree
        let path = tree.path(to: scope.id)
        return VStack(alignment: .leading) {
            if scope != .all {
                Button {
                    scope = path.last?.parent.map(HomeworkScope.folder) ?? .all
                } label: {
                    Label(scope == .unfiled ? "未归类" : path.map(\.name).joined(separator: " / "),
                          systemImage: "chevron.left").frame(minHeight: 44)
                }
            }
            if scope != .unfiled {
                ScrollView(.horizontal, showsIndicators: false) {
                    HStack {
                        if scope == .all { folderLink("未归类", .unfiled) }
                        ForEach(tree.children(of: scope.id)) { folder in
                            folderLink(folder.name, .folder(folder.id))
                        }
                    }
                }
            }
        }
    }

    func folderLink(_ name: String, _ target: HomeworkScope) -> some View {
        let count = library.entries.filter { target.contains($0, in: folders.tree) }.count
        return Button {
            scope = target
            missingFolder = false
        } label: {
            Label("\(name) · \(count)", systemImage: "folder")
                .padding(.horizontal, 12).frame(minHeight: 44)
                .background(CoachTheme.surface, in: Capsule())
        }
    }

    @ViewBuilder var recent: some View {
        let rows = HomeworkScope.recent(library.entries)
        if !rows.isEmpty {
            Text("最近练习").font(CoachTheme.sectionTitle)
            ScrollView(.horizontal, showsIndicators: false) {
                HStack {
                    ForEach(rows, id: \.id) { row in
                        Button {
                            viewModel.open(row)
                            showingDetail = true
                        } label: {
                            Text(folders.tree.titles[.homework(row.id)] ?? row.question).lineLimit(2).multilineTextAlignment(.leading)
                                .frame(width: 160, alignment: .leading).padding(12)
                                .background(CoachTheme.surface, in: RoundedRectangle(cornerRadius: 12))
                        }
                    }
                }
            }
        }
    }
}
