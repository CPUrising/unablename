import SwiftUI

enum FolderRequest: Identifiable, Hashable {
    case manage
    case assign(MaterialKey)

    var id: Self { self }
}

struct FolderBrowser: View {
    @Environment(LearningFolderStore.self) private var store
    @Environment(\.dismiss) private var dismiss
    let request: FolderRequest

    @State private var current: UUID?
    @State private var moving: LearningFolder?
    @State private var editing: LearningFolder?
    @State private var deleting: LearningFolder?
    @State private var naming = false
    @State private var name = ""
    @State private var problem: String?

    private var tree: FolderTree { store.tree }
    private var title: String {
        if moving != nil { return "移动文件夹" }
        return request == .manage ? "管理文件夹" : "选择文件夹"
    }

    var body: some View {
        NavigationStack {
            List {
                if let moving {
                    Text("为「\(moving.name)」选择新位置")
                } else if case .assign(let key) = request {
                    Section("当前归属") {
                        Text(tree.title(for: key))
                        if tree.assignments[key] != nil {
                            Button("移回未归类") { assign(key, to: nil) }
                        }
                    }
                }
                Section {
                    if let current {
                        Button {
                            self.current = tree.folders[current]?.parent
                        } label: {
                            Label("返回上一级", systemImage: "arrow.up")
                                .frame(minHeight: 44)
                        }
                    }
                    let children = tree.children(of: current)
                    ForEach(children) { folder in
                        row(folder)
                    }
                    if children.isEmpty {
                        Text("这里还没有子文件夹").foregroundStyle(CoachTheme.muted)
                    }
                    Button {
                        editing = nil
                        name = ""
                        naming = true
                    } label: {
                        Label("新建文件夹", systemImage: "folder.badge.plus").frame(minHeight: 44)
                    }
                } header: {
                    Text((["我的学习资料"] + tree.path(to: current).map(\.name)).joined(separator: " / "))
                        .textCase(nil)
                } footer: {
                    Text("题目和跟读素材共用这些文件夹。")
                }
            }
            .scrollContentBackground(.hidden)
            .background(CoachTheme.canvas)
            .safeAreaInset(edge: .bottom) { destinationAction }
            .navigationTitle(title)
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .cancellationAction) {
                    Button(moving != nil || request != .manage ? "取消" : "完成") {
                        if let moving {
                            current = moving.parent
                            self.moving = nil
                        } else { dismiss() }
                    }
                }
            }
            .alert(editing == nil ? "新建文件夹" : "重命名", isPresented: $naming) {
                TextField("文件夹名称", text: $name)
                Button("取消", role: .cancel) {}
                Button("保存") {
                    perform {
                        if let editing { try $0.rename(editing.id, to: name) }
                        else { try $0.create(name, in: current) }
                    }
                }
            }
            .confirmationDialog("删除文件夹？", isPresented: Binding(
                get: { deleting != nil }, set: { if !$0 { deleting = nil } }
            ), titleVisibility: .visible, presenting: deleting) { folder in
                Button("删除「\(folder.name)」", role: .destructive) {
                    perform { try $0.delete(folder.id) }
                }
                Button("取消", role: .cancel) {}
            } message: { _ in
                Text("两个入口都会同步更新。直接存放的资料回到未归类，子文件夹上移一级。题目、音频和学习历史都会保留。")
            }
            .alert("未能完成整理", isPresented: Binding(
                get: { problem != nil }, set: { if !$0 { problem = nil } }
            )) { Button("知道了") {} } message: { Text(problem ?? "") }
        }
        .tint(CoachTheme.accent)
    }

    private func row(_ folder: LearningFolder) -> some View {
        HStack {
            Button {
                current = folder.id
            } label: {
                HStack {
                    Label(folder.name, systemImage: "folder.fill")
                    Spacer()
                    Image(systemName: "chevron.right").accessibilityHidden(true)
                }
                .frame(minHeight: 44)
                .contentShape(Rectangle())
            }
            .buttonStyle(.borderless)
            .disabled(moving?.id == folder.id)
            if moving == nil && request == .manage {
                Menu {
                    Button("重命名", systemImage: "pencil") {
                        editing = folder
                        name = folder.name
                        naming = true
                    }
                    Button("移动", systemImage: "folder") {
                        moving = folder
                        current = nil
                    }
                    Button("删除文件夹", systemImage: "trash", role: .destructive) { deleting = folder }
                } label: {
                    Image(systemName: "ellipsis.circle").frame(width: 44, height: 44)
                }
                .accessibilityLabel("管理文件夹，\(folder.name)")
            }
        }
    }

    @ViewBuilder private var destinationAction: some View {
        if let moving {
            CoachButton(title: current == nil ? "移到最外层" : "移到这里") {
                if perform({ try $0.move(moving.id, to: current) }) { self.moving = nil }
            }
            .disabled(current == moving.parent)
            .opacity(current == moving.parent ? 0.5 : 1)
            .padding()
            .background(.bar)
        } else if case .assign(let key) = request, let current {
            CoachButton(title: "归入此文件夹") { assign(key, to: current) }
                .padding()
                .background(.bar)
        }
    }

    private func assign(_ key: MaterialKey, to folder: UUID?) {
        if perform({ try $0.assign(key, to: folder) }) { dismiss() }
    }

    @discardableResult
    private func perform(_ change: (inout FolderTree) throws -> Void) -> Bool {
        do {
            try store.update(change)
            return true
        } catch {
            problem = error.localizedDescription
            return false
        }
    }
}

struct FolderManagerButton: View {
    @Environment(LearningFolderStore.self) private var store
    @Binding var request: FolderRequest?

    var body: some View {
        if let warning = store.warning {
            Text(warning).font(CoachTheme.note).foregroundStyle(CoachTheme.attention)
        }
        Button { request = .manage } label: {
            Label("管理文件夹", systemImage: "folder").frame(minHeight: 44)
        }
        .disabled(!store.available)
    }
}

struct MaterialPath: View {
    @Environment(LearningFolderStore.self) private var store
    let key: MaterialKey

    var body: some View {
        if store.available {
            if store.tree.favorites.contains(key) { Label("已收藏", systemImage: "star.fill").font(CoachTheme.note) }
            Label(store.tree.title(for: key), systemImage: "folder")
                .font(CoachTheme.note)
                .foregroundStyle(CoachTheme.muted)
                .multilineTextAlignment(.leading)
        }
    }
}
