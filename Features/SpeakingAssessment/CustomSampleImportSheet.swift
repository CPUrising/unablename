import SwiftUI

struct CustomSampleImportSheet: View {
    @Bindable var viewModel: CustomSampleImportViewModel
    @Environment(LearningFolderStore.self) private var folders
    @Binding var destination: UUID?
    let samples: [SpeakingSample]
    let batchStore: CustomSampleStore?
    let onBatch: (CustomSpeakingSampleRecord, UUID?) -> Void
    let openExisting: (SpeakingSample) -> Void
    @State private var duplicate: SpeakingSample?
    let onSaved: (CustomSpeakingSampleRecord) -> Void
    let onReselect: () -> Void
    @Environment(\.dismiss) private var dismiss

    var body: some View {
        NavigationStack {
            ScrollView {
                VStack(alignment: .leading, spacing: 16) {
                    switch viewModel.phase {
                    case .idle, .validating:
                        progressView("正在检查音频…")
                    case .recognizing(.local):
                        progressView("正在本机识别英文内容…")
                    case .recognizing(.remote):
                        progressView("正在使用大模型识别…")
                    case .failed(let message):
                        failedView(message)
                    case .awaitingConfirmation:
                        confirmationView
                    }
                }
                .padding()
            }
            .navigationTitle("添加示范音频")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .cancellationAction) {
                    Button("取消") {
                        dismiss()
                    }
                }
            }
        }
    }

    private var editableTextBinding: Binding<String> {
        Binding(
            get: { viewModel.draft?.editableText ?? "" },
            set: { viewModel.updateEditableText($0) }
        )
    }

    private func progressView(_ message: String) -> some View {
        HStack(spacing: 10) {
            ProgressView()
            Text(message)
                .foregroundStyle(.secondary)
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .padding(.vertical, 24)
    }

    private func failedView(_ message: String) -> some View {
        VStack(alignment: .leading, spacing: 14) {
            Label(message, systemImage: "exclamationmark.triangle.fill")
                .font(.footnote)
                .foregroundStyle(.orange)
                .frame(maxWidth: .infinity, alignment: .leading)
                .padding(12)
                .background(Color.orange.opacity(0.1), in: RoundedRectangle(cornerRadius: 10))

            Button {
                onReselect()
            } label: {
                Label("重新选择音频", systemImage: "folder")
                    .frame(maxWidth: .infinity)
            }
            .buttonStyle(.borderedProminent)
        }
    }

    @ViewBuilder
    private var confirmationView: some View {
        if let draft = viewModel.draft {
            summaryRow(draft)
            if let batchStore {
                NavigationLink {
                    SentenceSplitView(draft: draft, store: batchStore, samples: samples, destination: $destination) { first, folder in
                        onBatch(first, folder)
                        dismiss()
                    }
                } label: {
                    Label("按句拆分", systemImage: "scissors").frame(maxWidth: .infinity)
                }
                .buttonStyle(.bordered)
                .controlSize(.large)
                Text("可先在下方校对整篇英文。每行一句有助于定位切点。")
                    .font(.footnote).foregroundStyle(.secondary)
            }

            if let notice = draft.notice {
                noticeBox(notice)
            }

            VStack(alignment: .leading, spacing: 6) {
                Text("识别出的英文目标句（可修改）")
                    .font(.subheadline)
                    .foregroundStyle(.secondary)

                TextEditor(text: editableTextBinding)
                    .font(.body)
                    .frame(minHeight: 110)
                    .padding(6)
                    .overlay(
                        RoundedRectangle(cornerRadius: 8)
                            .stroke(Color.secondary.opacity(0.3))
                    )

                Text("请核对并修改识别结果；保存后会加入目标句列表，用于示范与评测。")
                    .font(.caption)
                    .foregroundStyle(.secondary)

                if let issue = viewModel.saveIssueMessage, issue != draft.notice {
                    Label(issue, systemImage: "exclamationmark.circle")
                        .font(.footnote)
                        .foregroundStyle(.orange)
                }
            }

            if viewModel.canUseRemoteRecognition {
                remoteSection(draft)
            }

            if viewModel.canRetryLocalRecognition {
                Button {
                    viewModel.retryLocalRecognition()
                } label: {
                    Label("重试本机识别", systemImage: "arrow.clockwise")
                        .frame(maxWidth: .infinity)
                }
                .buttonStyle(.bordered)
            }

            if folders.available {
                let paths = folders.tree.folders.values.map { folder in
                    (id: folder.id, title: folders.tree.path(to: folder.id).map(\.name).joined(separator: " / "))
                }.sorted { $0.title.localizedStandardCompare($1.title) == .orderedAscending }
                Picker("保存到", selection: $destination) {
                    Text("未归类").tag(nil as UUID?)
                    ForEach(paths, id: \.id) { item in
                        Text(item.title).tag(Optional(item.id))
                    }
                }
                .pickerStyle(.menu)
                .frame(minHeight: 44)
            }

            Button {
                duplicate = samples.first {
                    $0.resembles(text: draft.editableText, file: draft.sourceFileName, seconds: draft.duration)
                }
                if duplicate == nil { save() }
            } label: {
                Label("保存为目标句", systemImage: "checkmark.circle.fill")
                    .frame(maxWidth: .infinity)
            }
            .buttonStyle(.borderedProminent)
            .controlSize(.large)
            .disabled(!viewModel.canSave)
            .alert("可能已有这条素材", isPresented: Binding(get: { duplicate != nil },
                set: { if !$0 { duplicate = nil } }), presenting: duplicate) { sample in
                Button("放弃本次导入并查看已有素材") {
                    openExisting(sample)
                    dismiss()
                }
                Button("保留两份") { save() }
                Button("取消", role: .cancel) {}
            } message: { sample in
                Text("\(sample.fileName)\n\(sample.text)")
            }

            Button {
                onReselect()
            } label: {
                Label("重新选择音频", systemImage: "folder")
                    .frame(maxWidth: .infinity)
            }
            .buttonStyle(.bordered)
        }
    }

    private func save() {
        if let record = viewModel.save() {
            onSaved(record)
            dismiss()
        }
    }

    private func summaryRow(_ draft: CustomSampleImportViewModel.ConfirmationDraft) -> some View {
        let engineText: String
        if draft.isRemoteResult {
            engineText = "大模型识别"
        } else if draft.attempts.contains(where: { $0.engine == .local && $0.failureReason == nil }) {
            engineText = "本机识别"
        } else {
            engineText = "未识别成功"
        }
        return VStack(alignment: .leading, spacing: 4) {
            Label(draft.sourceFileName, systemImage: "doc.fill")
                .font(.footnote.weight(.medium))
                .lineLimit(1)
                .truncationMode(.middle)
            Label(
                String(format: "时长 %.1f 秒 · %@ · 音频质量合格", draft.duration, engineText),
                systemImage: "waveform"
            )
            .font(.footnote)
            .foregroundStyle(.secondary)
        }
    }

    private func noticeBox(_ message: String) -> some View {
        Label(message, systemImage: "info.circle")
            .font(.footnote)
            .foregroundStyle(.secondary)
            .frame(maxWidth: .infinity, alignment: .leading)
            .padding(10)
            .background(Color.secondary.opacity(0.08), in: RoundedRectangle(cornerRadius: 8))
    }

    private func remoteSection(_ draft: CustomSampleImportViewModel.ConfirmationDraft) -> some View {
        VStack(alignment: .leading, spacing: 6) {
            Button {
                viewModel.useRemoteRecognition()
            } label: {
                Label(
                    draft.hasRemoteResult
                        ? "重新使用大模型识别（将上传音频）"
                        : "使用大模型识别（将上传音频）",
                    systemImage: "arrow.up.circle"
                )
                .frame(maxWidth: .infinity)
            }
            .buttonStyle(.bordered)

            Text("大模型识别会把音频上传到当前配置的大模型服务，仅用于转写英文文本。")
                .font(.caption)
                .foregroundStyle(.secondary)
        }
    }
}
