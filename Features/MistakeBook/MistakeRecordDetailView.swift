import SwiftUI
import UIKit

struct MistakeRecordDetailView: View {
    let record: MistakeRecord
    let history: LearningHistory?
    @Environment(HomeworkLibrary.self) private var library
    @Environment(LearningFolderStore.self) private var folders
    @Environment(MistakeBookStore.self) private var store
    @Environment(\.dismiss) private var dismiss
    @State private var isDeleteConfirmPresented = false
    @State private var errorMessage: String?

    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 16) {
                if let errorMessage {
                    Label(errorMessage, systemImage: "exclamationmark.triangle.fill")
                        .font(.footnote)
                        .foregroundStyle(.orange)
                        .frame(maxWidth: .infinity, alignment: .leading)
                        .padding(12)
                        .background(Color.orange.opacity(0.1), in: RoundedRectangle(cornerRadius: 10))
                }

                header
                if !store.isDemo {
                    let sources = MistakeSources(folders: folders, library: library, history: history)
                    MistakeSourceLabel(record: record, source: sources.resolve(record))
                }

                if record.kind == .speaking {
                    speakingDetail
                } else {
                    homeworkDetail
                }

                Button(role: .destructive) {
                    isDeleteConfirmPresented = true
                } label: {
                    Label("删除这条记录", systemImage: "trash")
                        .frame(maxWidth: .infinity)
                }
                .buttonStyle(.bordered)
            }
            .padding()
        }
        .navigationTitle("记录详情")
        .navigationBarTitleDisplayMode(.inline)
        .confirmationDialog("确认删除这条记录？", isPresented: $isDeleteConfirmPresented, titleVisibility: .visible) {
            Button("删除", role: .destructive) {
                deleteRecord()
            }
            Button("取消", role: .cancel) {}
        } message: {
            Text("仅删除这条错题，原资料保留。相关薄弱词、观察项与复习进度会重新计算。")
        }
    }

    private var header: some View {
        HStack {
            Label(kindTitle, systemImage: record.kind == .speaking ? "waveform" : "camera.viewfinder")
                .font(.subheadline.weight(.medium))
            Spacer()
            Text(record.createdAt.formatted(date: .numeric, time: .shortened))
                .font(.caption)
                .foregroundStyle(.secondary)
        }
    }

    private var kindTitle: String {
        record.kind == .speaking ? "口语跟读记录" : "拍照讲题记录"
    }

    private var speakingDetail: some View {
        VStack(alignment: .leading, spacing: 12) {
            section("目标句") {
                Text(record.targetSentence)
            }
            if !record.recognizedText.isEmpty {
                section("识别到的朗读") {
                    Text(record.recognizedText)
                }
            }
            section("评测结果") {
                Text(speakingSummary)
            }
            section("逐词差异与观察项") {
                if record.wordDiffs.isEmpty {
                    Text("本次没有读错或没听清的词")
                        .foregroundStyle(.secondary)
                } else {
                    VStack(alignment: .leading, spacing: 6) {
                        ForEach(Array(record.wordDiffs.enumerated()), id: \.offset) { _, diff in
                            diffRow(diff)
                        }
                    }
                }
            }
        }
    }

    private var speakingSummary: String {
        let grade = record.gradeTitle.isEmpty ? "本次未评分" : record.gradeTitle
        var text = "\(grade) · 已确认 \(record.confirmedWordCount)/\(record.referenceWordCount) 词 · 确认正确 \(record.confirmedCorrectCount) 词"
        let unclearCount = record.wordDiffs.filter { $0.outcome == .unclear }.count
        if unclearCount > 0 {
            text += " · \(unclearCount) 词未评"
        }
        return text
    }

    private func diffRow(_ diff: StoredWordDiff) -> some View {
        let text: String
        let color: Color
        switch diff.outcome {
        case .substituted:
            text = "× \(diff.referenceWord) → \(diff.heard ?? "")（读错）"
            color = .orange
        case .missing:
            text = "— \(diff.referenceWord)（漏读）"
            color = .red
        case .unclear:
            text = "? \(diff.referenceWord)（没听清，本次未评，仅作观察项）"
            color = .purple
        }
        return Text(text)
            .font(.footnote)
            .foregroundStyle(color)
    }

    private var homeworkDetail: some View {
        VStack(alignment: .leading, spacing: 12) {
            if let data = record.questionImageData, let image = UIImage(data: data) {
                section("题目图片") {
                    Image(uiImage: image)
                        .resizable()
                        .scaledToFit()
                        .frame(maxWidth: .infinity)
                        .accessibilityLabel("保存的题目图片")
                }
            }
            section("题目") {
                Text(record.questionText)
            }
            section("讲解") {
                Text(record.explanationText)
            }
        }
    }

    private func section<Content: View>(
        _ title: String,
        @ViewBuilder content: () -> Content
    ) -> some View {
        VStack(alignment: .leading, spacing: 6) {
            Text(title)
                .font(.subheadline)
                .foregroundStyle(.secondary)
            content()
                .frame(maxWidth: .infinity, alignment: .leading)
        }
        .padding(12)
        .frame(maxWidth: .infinity, alignment: .leading)
        .background(Color.secondary.opacity(0.06), in: RoundedRectangle(cornerRadius: 10))
    }

    private func deleteRecord() {
        do {
            try store.delete(record)
            dismiss()
        } catch {
            errorMessage = (error as? LocalizedError)?.errorDescription ?? "删除失败，请重试。"
        }
    }
}
