import SwiftUI

extension MistakeSources {
    @MainActor
    init(folders: LearningFolderStore, library: HomeworkLibrary, history: LearningHistory?) {
        self.init(tree: folders.available && folders.warning == nil ? folders.tree : nil,
                  homework: library.available ? library.entries : nil,
                  audio: history?.samples.storageWarning == nil ? history?.samples.records : nil)
    }
}

struct MistakeSourceLabel: View {
    let record: MistakeRecord
    let source: MistakeSource
    var compact = false

    var body: some View {
        VStack(alignment: .leading, spacing: 3) {
            switch source {
            case let .current(title, path, _):
                Label(path, systemImage: "folder")
                if !compact || title != record.questionText {
                    Text(title).lineLimit(compact ? 1 : nil)
                }
            case .unlinked:
                Label("来源未关联", systemImage: "link.badge.plus")
            case .deleted, .unavailable:
                Label(source == .deleted ? "原资料已删除" : "来源暂不可用", systemImage: "info.circle")
                let snapshot = [record.sourcePath, record.sourceTitle].compactMap { $0 }.joined(separator: " · ")
                if !snapshot.isEmpty {
                    Text("加入时 · \(snapshot)").lineLimit(compact ? 2 : nil)
                }
            }
        }
        .font(compact ? .caption : .subheadline)
        .foregroundStyle(.secondary)
        .multilineTextAlignment(.leading)
    }
}

struct MistakeSourcePicker: View {
    @Environment(\.dismiss) private var dismiss
    @Environment(LearningFolderStore.self) private var folders
    @Binding var scope: MistakeScope
    @State private var current: UUID?

    var body: some View {
        let tree = folders.tree
        let path = tree.path(to: current)
        NavigationStack {
            List {
                if let current {
                    Button("返回上一级", systemImage: "chevron.left") { self.current = path.last?.parent }
                    Section("含下级目录") { option(.folder(current)) }
                } else {
                    Section {
                        option(.all)
                        option(.unfiled)
                        option(.unlinked)
                        option(.deleted)
                        option(.unavailable)
                    }
                }
                let children = tree.children(of: current)
                if !children.isEmpty && folders.available && folders.warning == nil {
                    Section("选择文件夹") {
                        ForEach(children) { folder in
                            if tree.children(of: folder.id).isEmpty {
                                option(.folder(folder.id), label: folder.name)
                            } else {
                                Button {
                                    self.current = folder.id
                                } label: {
                                    HStack {
                                        Label(folder.name, systemImage: "folder")
                                        Spacer()
                                        Image(systemName: "chevron.right")
                                    }
                                }
                            }
                        }
                    }
                }
            }
            .navigationTitle(path.last?.name ?? "按来源筛选")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .cancellationAction) { Button("取消") { dismiss() } }
            }
        }
    }

    private func option(_ value: MistakeScope, label: String? = nil) -> some View {
        Button {
            scope = value
            dismiss()
        } label: {
            HStack {
                Text(label ?? value.title(in: folders.tree))
                Spacer()
                if scope == value { Image(systemName: "checkmark") }
            }
        }
    }
}
