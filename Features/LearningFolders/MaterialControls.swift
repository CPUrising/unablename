import SwiftUI

struct MaterialControls: View {
    @Environment(LearningFolderStore.self) private var folders
    @Binding var selection: MaterialSelection
    let available: Set<MaterialKey>
    let remove: (MaterialKey) -> Bool
    @State private var confirmingDeletion = false
    @State private var moving = false
    @State private var destination: UUID?
    @State private var error: String?

    var body: some View {
        if selection.active {
            HStack {
                Button(!available.isEmpty && selection.keys == available ? "取消全选" : "全选 \(available.count)") {
                    selection.selectAll(available)
                }
                .disabled(available.isEmpty && selection.keys.isEmpty)
                Spacer()
                Text("已选 \(selection.keys.count)").font(CoachTheme.note)
                Spacer()
                Button("移动") {
                    destination = nil
                    error = nil
                    moving = true
                }
                .disabled(selection.keys.isEmpty || !folders.available)
                Spacer()
                Button("删除", role: .destructive) { confirmingDeletion = true }
                    .disabled(selection.keys.isEmpty || selection.protected)
                    .confirmationDialog("确认删除选中的 \(selection.keys.count) 项？",
                                        isPresented: $confirmingDeletion, titleVisibility: .visible) {
                        Button("删除 \(selection.keys.count) 项", role: .destructive) {
                            selection.delete(available: available, remove: remove)
                        }
                        Button("取消", role: .cancel) {}
                    } message: {
                        if case .homework = selection.keys.first {
                            Text("题目与历次讲解将一并删除。独立错题和学习报告会保留。")
                        } else {
                            Text("音频和相关评测记录将一并删除，学习报告会随之更新。")
                        }
                    }
            }
            .frame(minHeight: 44)
            .onChange(of: available) { _, current in
                if !selection.keys.isSubset(of: current) { selection.clear() }
            }
            .sheet(isPresented: $moving) { moveSheet }
            if selection.protected {
                Text("包含不可删除的素材。请先取消勾选受保护项，仍可批量移动。").font(CoachTheme.note)
            }
            if let summary = selection.deletionSummary {
                Text(summary).foregroundStyle(CoachTheme.attention)
            }
        }
    }

    private var moveSheet: some View {
        let paths = folders.tree.folders.values.map { folder in
            (id: folder.id, path: folders.tree.path(to: folder.id).map(\.name).joined(separator: " / "))
        }.sorted { $0.path.localizedStandardCompare($1.path) == .orderedAscending }
        let name = paths.first { $0.id == destination }?.path ?? "未归类"
        return NavigationStack {
            List {
                Picker("目标文件夹", selection: $destination) {
                    Text("未归类").tag(nil as UUID?)
                    ForEach(paths, id: \.id) { item in Text(item.path).tag(Optional(item.id)) }
                }
                .pickerStyle(.inline)
                Section {
                    Text("将 \(selection.keys.count) 项移至「\(name)」")
                    if let error { Text(error).foregroundStyle(CoachTheme.attention) }
                    Button("确认移动") {
                        do {
                            try selection.move(to: destination, available: available, store: folders)
                            moving = false
                        } catch { self.error = error.localizedDescription }
                    }
                }
            }
            .navigationTitle("移动资料")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .cancellationAction) { Button("取消") { moving = false } }
            }
        }
    }
}

struct MaterialMenuItems: View {
    @Environment(LearningFolderStore.self) private var folders
    @Binding var edit: MaterialEdit
    let key: MaterialKey

    var body: some View {
        let favorite = folders.tree.favorites.contains(key)
        Button(favorite ? "取消收藏" : "收藏", systemImage: favorite ? "star.slash" : "star") {
            do { try folders.update { $0.toggleFavorite(key) } }
            catch { edit.error = error.localizedDescription }
        }
        Button("修改标题", systemImage: "pencil") {
            edit.text = folders.tree.titles[key] ?? ""
            edit.key = key
        }
    }
}

struct MaterialEdit {
    var key: MaterialKey?
    var text = ""
    var error: String?
}

struct MaterialEditor: ViewModifier {
    @Environment(LearningFolderStore.self) private var folders
    @Binding var edit: MaterialEdit

    func body(content: Content) -> some View {
        content
            .alert("修改显示标题", isPresented: Binding(get: { edit.key != nil },
                set: { if !$0 { edit.key = nil } }), presenting: edit.key) { key in
                TextField("输入标题", text: $edit.text)
                Button("保存") { save(edit.text, key) }
                    .disabled(edit.text.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty)
                Button("恢复默认标题") { save(nil, key) }
                Button("取消", role: .cancel) {}
            }
            .alert("未能保存", isPresented: Binding(get: { edit.error != nil },
                set: { if !$0 { edit.error = nil } })) {
                Button("知道了", role: .cancel) {}
            } message: { Text(edit.error ?? "") }
    }

    private func save(_ title: String?, _ key: MaterialKey) {
        do { try folders.update { $0.setTitle(title, for: key) } }
        catch { edit.error = error.localizedDescription }
    }
}
