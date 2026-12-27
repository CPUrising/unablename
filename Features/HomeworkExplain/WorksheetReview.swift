import SwiftUI

struct WorksheetReview: View {
    let page: WorksheetPage
    let finish: () -> Void
    @Environment(HomeworkLibrary.self) private var library
    @Environment(LearningFolderStore.self) private var folders
    @Environment(\.dismiss) private var dismiss
    @State private var parts: [WorksheetPart]
    @State private var destination: UUID?
    @State private var saving: Task<Void, Never>?
    @State private var failure: String?
    @State private var pickingID: UUID?

    init(page: WorksheetPage, text: String, kind: HomeworkKind?, destination: UUID?, finish: @escaping () -> Void) {
        self.page = page
        self.finish = finish
        _destination = State(initialValue: destination)
        _parts = State(initialValue: WorksheetPart.suggest(page.lines, text: text, kind: kind))
    }

    var body: some View {
        let selected = parts.filter(\.selected)
        NavigationStack {
            Form {
                Section {
                    Text(parts.count == 1
                         ? "当前保留整页。可手动拆分，或取消后继续整题讲解。"
                         : "共 \(parts.count) 题。请核对题图是否完整，阅读材料和小题可以合并。")
                        .font(.subheadline)
                    if folders.available {
                        Picker("保存到", selection: $destination) {
                            Text("未归类").tag(nil as UUID?)
                            ForEach(folders.tree.folders.values.sorted { $0.name < $1.name }, id: \.id) { item in
                                Text(folders.tree.path(to: item.id).map(\.name).joined(separator: " / "))
                                    .tag(Optional(item.id))
                            }
                        }
                    }
                }
                ForEach($parts) { $part in
                    if let i = parts.firstIndex(where: { $0.id == part.id }) {
                        Section {
                            Toggle("第 \(i + 1) 题", isOn: $part.selected)
                            WorksheetEditor(page: page, part: $part, pickingID: $pickingID)
                            Button("按框选更新文字") {
                                let text = WorksheetRegionMapper.text(in: part.box, lines: page.lines)
                                if !text.isEmpty { part.text = text }
                            }
                            .disabled(WorksheetRegionMapper.text(in: part.box, lines: page.lines).isEmpty)
                            HStack {
                                Button("从中间拆分") { parts.dividePart(i) }
                                    .disabled(part.box.height < 0.04)
                                Spacer()
                                Button("合并下一题") { parts.mergePart(i) }
                                    .disabled(i + 1 == parts.count)
                            }.buttonStyle(.borderless)
                        }
                    }
                }
            }
            .disabled(saving != nil)
            .scrollDismissesKeyboard(.interactively)
            .navigationTitle("拆成多题")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .cancellationAction) {
                    Button("取消") { saving?.cancel(); dismiss() }
                }
            }
            .safeAreaInset(edge: .bottom) {
                VStack {
                    if let failure { Text(failure).foregroundStyle(.red).font(.footnote) }
                    if saving != nil {
                        ProgressView("正在保存题图…")
                    } else if selected.contains(where: { $0.text.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty }) {
                        Text("请补全选中题目的文字。").font(.footnote)
                    } else {
                        Button("保存选中的 \(selected.count) 题") { save(selected) }
                            .buttonStyle(.borderedProminent).disabled(selected.isEmpty)
                    }
                }.padding(10).frame(maxWidth: .infinity).background(.regularMaterial)
            }
            .sheet(isPresented: Binding(
                get: { pickingID != nil },
                set: { if !$0 { pickingID = nil } }
            )) {
                if let id = pickingID, let index = parts.firstIndex(where: { $0.id == id }) {
                    WorksheetRegionPicker(page: page, initial: parts[index].box) { box in
                        parts[index].box = box
                    }
                }
            }
            .onDisappear { saving?.cancel() }
        }
    }

    private func save(_ selected: [WorksheetPart]) {
        guard saving == nil else { return }
        failure = nil
        saving = Task { @MainActor in
            defer { saving = nil }
            do {
                let batch = try await page.prepareBatch(selected)
                try Task.checkCancellation()
                try library.saveWorksheet(batch, destination: destination)
                finish()
            } catch {
                if !Task.isCancelled { failure = "保存失败，请检查题图、文件夹或存储空间后重试。" }
            }
        }
    }
}

private struct WorksheetEditor: View {
    let page: WorksheetPage
    @Binding var part: WorksheetPart
    @Binding var pickingID: UUID?

    var body: some View {
        if let image = page.crop(part.box) {
            Image(decorative: image, scale: 1).resizable().scaledToFit()
                .frame(maxHeight: 245).frame(maxWidth: .infinity)
        }
        Button("框选题图") { pickingID = part.id }
        TextField("输入题目", text: $part.text, axis: .vertical).lineLimit(2...10)
        Picker("题型", selection: $part.kind) {
            Text("自动 · " + HomeworkKind.suggest(part.text).rawValue).tag(nil as HomeworkKind?)
            ForEach(HomeworkKind.allCases, id: \.self) { kind in
                Text(kind.rawValue).tag(Optional(kind))
            }
        }
    }

}
