import SwiftUI
import UIKit
import UniformTypeIdentifiers

struct SpeakingAssessmentView: View {
    private enum AudioImportTarget {
        case assessmentReading
        case demonstration
    }

    @State private var viewModel: SpeakingAssessmentViewModel
    @State private var importViewModel: CustomSampleImportViewModel
    @State private var isFileImporterPresented = false
    @State private var importTarget: AudioImportTarget = .assessmentReading
    @State private var isImportSheetPresented = false
    @State private var shouldReselectAfterImport = false
    @State private var pendingDeleteSample: SpeakingSample?
    @Environment(\.openURL) private var openURL

    init(mistakeBook: (any MistakeBookSaving)? = nil) {
        let store = CustomSampleStore()
        _viewModel = State(initialValue: SpeakingAssessmentViewModel(mistakeBook: mistakeBook, customStore: store))
        _importViewModel = State(initialValue: CustomSampleImportViewModel(store: store))
    }

    var body: some View {
        @Bindable var viewModel = viewModel

        NavigationStack {
            ScrollView {
                VStack(alignment: .leading, spacing: 20) {
                    targetSection
                    targetCard
                    assessmentSection

                    if let errorMessage = viewModel.errorMessage {
                        errorBanner(errorMessage)
                    }

                    if let warning = viewModel.storageWarning {
                        storageWarningBanner(warning)
                    }

                    if let assessment = viewModel.assessment {
                        resultSection(assessment)
                    }
                }
                .padding()
            }
            .navigationTitle("口语跟读")
            .navigationBarTitleDisplayMode(.inline)
            .navigationDestination(isPresented: $viewModel.isPracticePresented) {
                if let plan = viewModel.practicePlan {
                    PracticeView(
                        plan: plan,
                        demoAudioURL: viewModel.selectedSample.demoAudioURL(),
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
                importViewModel.cancel()
            }
            .alert("需要权限", isPresented: $viewModel.isPermissionAlertPresented) {
                Button("去设置") {
                    openSettings()
                }
                Button("取消", role: .cancel) {}
            } message: {
                Text(viewModel.permissionAlertMessage)
            }
            .fileImporter(
                isPresented: $isFileImporterPresented,
                allowedContentTypes: [.audio],
                allowsMultipleSelection: false
            ) { result in
                switch result {
                case .success(let urls):
                    guard let url = urls.first else { return }
                    switch importTarget {
                    case .assessmentReading:
                        Task {
                            await viewModel.importAudioFile(from: url)
                        }
                    case .demonstration:
                        importViewModel.importAudio(from: url)
                        isImportSheetPresented = true
                    }
                case .failure(let error):
                    viewModel.handleFileImportFailure(error)
                }
            }
            .sheet(isPresented: $isImportSheetPresented, onDismiss: {
                importViewModel.cancel()
                if shouldReselectAfterImport {
                    shouldReselectAfterImport = false
                    presentImporter(.demonstration)
                }
            }) {
                CustomSampleImportSheet(
                    viewModel: importViewModel,
                    onSaved: { record in
                        viewModel.handleCustomSampleSaved(record)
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
                Text("删除后该音频与评测历史会一并移除，其他目标句不受影响。")
            }
        }
    }

    private var targetSection: some View {
        VStack(alignment: .leading, spacing: 10) {
            HStack {
                Text("目标句（共 \(viewModel.samples.count) 条）")
                    .font(.headline)
                Spacer()
                Button {
                    presentImporter(.demonstration)
                } label: {
                    Label("添加音频", systemImage: "plus.circle")
                        .font(.footnote)
                }
                .buttonStyle(.bordered)
                .controlSize(.small)
                .disabled(viewModel.phase == .recording || viewModel.phase == .processing)
            }

            Text("点选目标句后听示范或开始跟读评测；添加的示范音频会识别成英文，保存前可修改。")
                .font(.caption)
                .foregroundStyle(.secondary)

            VStack(spacing: 8) {
                ForEach(viewModel.samples) { sample in
                    targetRow(sample)
                }
            }
        }
    }

    private func targetRow(_ sample: SpeakingSample) -> some View {
        let isSelected = sample == viewModel.selectedSample
        return HStack(alignment: .top, spacing: 10) {
            Button {
                viewModel.selectSample(sample)
            } label: {
                HStack(alignment: .top, spacing: 10) {
                    Image(systemName: isSelected ? "largecircle.fill.circle" : "circle")
                        .font(.body)
                        .foregroundStyle(isSelected ? Color.accentColor : Color.secondary)
                        .padding(.top, 1)

                    VStack(alignment: .leading, spacing: 6) {
                        Text(sample.text)
                            .font(.subheadline)
                            .multilineTextAlignment(.leading)
                            .frame(maxWidth: .infinity, alignment: .leading)
                            .lineLimit(2)
                        audioMetaLabel(sample)
                    }
                }
                .contentShape(Rectangle())
            }
            .buttonStyle(.plain)

            if sample.customID != nil {
                Button(role: .destructive) {
                    pendingDeleteSample = sample
                } label: {
                    Image(systemName: "trash")
                        .font(.footnote)
                        .foregroundStyle(.secondary)
                        .padding(.vertical, 4)
                        .padding(.horizontal, 2)
                }
                .buttonStyle(.plain)
                .accessibilityLabel("删除 \(sample.fileName)")
            }
        }
        .padding(12)
        .frame(maxWidth: .infinity, alignment: .leading)
        .background(
            RoundedRectangle(cornerRadius: 12)
                .fill(isSelected ? Color.accentColor.opacity(0.12) : Color.secondary.opacity(0.06))
        )
        .overlay(
            RoundedRectangle(cornerRadius: 12)
                .stroke(isSelected ? Color.accentColor : Color.clear, lineWidth: 1)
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
        VStack(alignment: .leading, spacing: 12) {
            Text("当前目标句")
                .font(.headline)

            Text(viewModel.selectedSample.text)
                .font(.title3)
                .frame(maxWidth: .infinity, alignment: .leading)

            audioMetaLabel(viewModel.selectedSample)

            Button {
                viewModel.toggleDemonstration()
            } label: {
                Label(
                    viewModel.isPlayingDemo ? "停止示范" : "听示范朗读",
                    systemImage: viewModel.isPlayingDemo ? "stop.circle" : "speaker.wave.2"
                )
            }
            .buttonStyle(.bordered)
            .disabled(viewModel.phase == .recording)
        }
        .padding(16)
        .frame(maxWidth: .infinity, alignment: .leading)
        .background(Color.secondary.opacity(0.08), in: RoundedRectangle(cornerRadius: 12))
    }

    private var assessmentSection: some View {
        VStack(alignment: .leading, spacing: 12) {
            Text("跟读评测")
                .font(.headline)
            recordingSection
            fileImportSection
        }
        .padding(16)
        .frame(maxWidth: .infinity, alignment: .leading)
        .background(Color.secondary.opacity(0.06), in: RoundedRectangle(cornerRadius: 12))
    }

    @ViewBuilder
    private var recordingSection: some View {
        switch viewModel.phase {
        case .ready:
            VStack(spacing: 10) {
                userAudioPlaybackButton
                Button {
                    Task {
                        await viewModel.startRecording()
                    }
                } label: {
                    Label("开始录音", systemImage: "mic.fill")
                        .frame(maxWidth: .infinity)
                }
                .buttonStyle(.borderedProminent)
                .controlSize(.large)
            }

        case .recording:
            VStack(spacing: 10) {
                Text(String(format: "正在录音… %.1f 秒", viewModel.recordingDuration))
                    .font(.headline)
                Text("请清晰朗读目标句，读完后点击停止")
                    .font(.footnote)
                    .foregroundStyle(.secondary)

                Button(role: .destructive) {
                    viewModel.stopRecording()
                } label: {
                    Label("停止录音", systemImage: "stop.fill")
                        .frame(maxWidth: .infinity)
                }
                .buttonStyle(.borderedProminent)
                .controlSize(.large)
            }
            .frame(maxWidth: .infinity, alignment: .leading)

        case .processing:
            HStack(spacing: 10) {
                ProgressView()
                Text("正在检查录音、识别朗读并计算评分…")
                    .foregroundStyle(.secondary)
            }
            .frame(maxWidth: .infinity, alignment: .leading)
            .padding(.vertical, 8)

        case .result:
            VStack(spacing: 10) {
                userAudioPlaybackButton
                if !viewModel.needsRetryPrompt {
                    Button {
                        viewModel.retryRecording()
                    } label: {
                        Label("重新录音", systemImage: "arrow.counterclockwise")
                            .frame(maxWidth: .infinity)
                    }
                    .buttonStyle(.borderedProminent)
                    .controlSize(.large)
                }
            }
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
                .frame(maxWidth: .infinity)
            }
            .buttonStyle(.bordered)
        }
    }

    private var fileImportSection: some View {
        VStack(alignment: .leading, spacing: 6) {
            Button {
                presentImporter(.assessmentReading)
            } label: {
                Label("选择我的朗读文件", systemImage: "folder")
                    .frame(maxWidth: .infinity)
            }
            .buttonStyle(.bordered)
            .disabled(viewModel.phase == .recording || viewModel.phase == .processing)

            Text("用一段英文朗读音频代替录音参与本次评测，不会加入目标句")
                .font(.caption)
                .foregroundStyle(.secondary)
        }
    }

    private func resultSection(_ result: SpeakingAssessmentResult) -> some View {
        VStack(alignment: .leading, spacing: 16) {
            Text("评测结果")
                .font(.headline)

            if viewModel.needsRetryPrompt {
                retryPromptBar(result)
            }

            if result.isInsufficient {
                insufficientSection(result)
            } else {
                headlineSection(result)
            }

            if viewModel.canSaveToMistakeBook {
                Button {
                    viewModel.saveToMistakeBook()
                } label: {
                    Label(
                        viewModel.isSavedToMistakeBook ? "已加入错题本" : "加入错题本",
                        systemImage: viewModel.isSavedToMistakeBook ? "checkmark.circle.fill" : "tray.and.arrow.down"
                    )
                }
                .buttonStyle(.bordered)
                .disabled(viewModel.isSavedToMistakeBook)
            }

            if viewModel.canStartPractice {
                Button("开始练习", systemImage: "play.circle", action: viewModel.startPractice)
                    .buttonStyle(.borderedProminent)
            }

            if !viewModel.transcript.isEmpty {
                VStack(alignment: .leading, spacing: 4) {
                    Text("识别到的朗读")
                        .font(.subheadline)
                        .foregroundStyle(.secondary)
                    Text(viewModel.transcript)
                        .frame(maxWidth: .infinity, alignment: .leading)
                        .padding(10)
                        .background(Color.secondary.opacity(0.08), in: RoundedRectangle(cornerRadius: 8))
                }
            }

            wordAnnotationSection(result)
            adviceSection
        }
        .padding(16)
        .frame(maxWidth: .infinity, alignment: .leading)
        .background(Color.secondary.opacity(0.06), in: RoundedRectangle(cornerRadius: 12))
    }

    private func retryPromptBar(_ result: SpeakingAssessmentResult) -> some View {
        VStack(alignment: .leading, spacing: 10) {
            Label(
                "有 \(result.unclearWordCount) 个词没听清（本次未评），可以再读一遍试试",
                systemImage: "questionmark.circle"
            )
            .font(.footnote)

            HStack(spacing: 8) {
                Button("重录整句") {
                    Task {
                        await viewModel.retryWithRecording()
                    }
                }
                .buttonStyle(.borderedProminent)

                Button("重新选择文件") {
                    presentImporter(.assessmentReading)
                }
                .buttonStyle(.bordered)

                Button("先看当前结果") {
                    viewModel.keepCurrentResult()
                }
                .buttonStyle(.bordered)
            }
            .font(.footnote)
        }
        .padding(12)
        .frame(maxWidth: .infinity, alignment: .leading)
        .background(Color.purple.opacity(0.1), in: RoundedRectangle(cornerRadius: 10))
    }

    private func insufficientSection(_ result: SpeakingAssessmentResult) -> some View {
        VStack(alignment: .leading, spacing: 10) {
            Label("本次未评分", systemImage: "exclamationmark.circle")
                .font(.headline)
            Text("能听清的内容太少（已确认 \(result.confirmedWordCount)/\(result.referenceWordCount) 词）。请靠近手机、在安静环境完整朗读整句，或重新选择更清晰的音频文件。")
                .font(.footnote)
                .foregroundStyle(.secondary)

            HStack(spacing: 8) {
                Button("重新录音") {
                    viewModel.retryRecording()
                }
                .buttonStyle(.bordered)

                Button("重新选择文件") {
                    presentImporter(.assessmentReading)
                }
                .buttonStyle(.bordered)
            }
            .font(.footnote)
        }
        .padding(12)
        .frame(maxWidth: .infinity, alignment: .leading)
        .background(Color.orange.opacity(0.1), in: RoundedRectangle(cornerRadius: 10))
    }

    private func headlineSection(_ result: SpeakingAssessmentResult) -> some View {
        let grade = result.grade
        return HStack(alignment: .center, spacing: 14) {
            if let grade {
                Text(grade.title)
                    .font(.title3.bold())
                    .padding(.horizontal, 14)
                    .padding(.vertical, 6)
                    .background(gradeColor(grade).opacity(0.15), in: Capsule())
                    .foregroundStyle(gradeColor(grade))
            }

            VStack(alignment: .leading, spacing: 2) {
                Text(confirmedSummary(result))
                    .font(.footnote.weight(.medium))
                Text("等级由已确认的词计算，没听清的词本次不计分")
                    .font(.caption2)
                    .foregroundStyle(.secondary)
            }
        }
    }

    private func confirmedSummary(_ result: SpeakingAssessmentResult) -> String {
        var summary = "已确认 \(result.confirmedWordCount)/\(result.referenceWordCount) 词"
        if result.unclearWordCount > 0 {
            summary += " · \(result.unclearWordCount) 词未评"
        }
        return summary
    }

    private func gradeColor(_ grade: SpeakingGrade) -> Color {
        switch grade {
        case .great:
            .green
        case .good:
            .blue
        case .needsWork:
            .orange
        }
    }

    private func wordAnnotationSection(_ result: SpeakingAssessmentResult) -> some View {
        VStack(alignment: .leading, spacing: 8) {
            Text("逐词标注")
                .font(.subheadline)
            Text("✓ 正确　? 没听清（本次未评）　× 读错　— 漏读")
                .font(.caption2)
                .foregroundStyle(.secondary)

            LazyVGrid(
                columns: [GridItem(.adaptive(minimum: 96), spacing: 8, alignment: .leading)],
                alignment: .leading,
                spacing: 8
            ) {
                ForEach(result.words) { word in
                    wordChip(word)
                }
            }

            if result.unclearWordCount > 0 {
                Text("点按带 ? 的词可以改判为“确实读对/确实读错”（可选，不影响流程完成）")
                    .font(.caption2)
                    .foregroundStyle(.secondary)
            }

            if !result.extraWords.isEmpty {
                Label("多读的词：\(result.extraWords.joined(separator: "、"))", systemImage: "plus.circle")
                    .font(.footnote)
                    .foregroundStyle(.orange)
            }
        }
    }

    @ViewBuilder
    private func wordChip(_ word: WordAssessment) -> some View {
        if case .unclear(let heard) = word.status {
            Menu {
                Button("确实读对了") {
                    viewModel.overrideWord(id: word.id, decision: .correct)
                }
                Button("确实读错了") {
                    viewModel.overrideWord(id: word.id, decision: .incorrect(heard: heard))
                }
            } label: {
                chipLabel(text: "? \(word.referenceWord)（没听清）", color: .purple, word: word, showsMenuHint: true)
            }
        } else {
            chipLabel(text: chipText(word), color: chipColor(word), word: word, showsMenuHint: false)
        }
    }

    private func chipText(_ word: WordAssessment) -> String {
        switch word.status {
        case .correct:
            "✓ \(word.referenceWord)"
        case .substituted(let heard):
            "× \(word.referenceWord) → \(heard)"
        case .unclear:
            "? \(word.referenceWord)（没听清）"
        case .missing:
            "— \(word.referenceWord)"
        }
    }

    private func chipColor(_ word: WordAssessment) -> Color {
        switch word.status {
        case .correct:
            .green
        case .substituted:
            .orange
        case .unclear:
            .purple
        case .missing:
            .red
        }
    }

    private func chipLabel(
        text: String,
        color: Color,
        word: WordAssessment,
        showsMenuHint: Bool
    ) -> some View {
        HStack(spacing: 4) {
            Text(text)
            if word.source == .human {
                Text("人工改判")
                    .font(.caption2)
                    .padding(.horizontal, 4)
                    .padding(.vertical, 1)
                    .background(color.opacity(0.25), in: RoundedRectangle(cornerRadius: 4))
            }
            if showsMenuHint {
                Image(systemName: "chevron.down")
                    .font(.caption2)
            }
        }
        .font(.footnote)
        .padding(.horizontal, 8)
        .padding(.vertical, 4)
        .background(color.opacity(0.15), in: Capsule())
        .foregroundStyle(color)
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

    private func presentImporter(_ target: AudioImportTarget) {
        importTarget = target
        isFileImporterPresented = true
    }

    private func openSettings() {
        if let url = URL(string: UIApplication.openSettingsURLString) {
            openURL(url)
        }
    }
}
