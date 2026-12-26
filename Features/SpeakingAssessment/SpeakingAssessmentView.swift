import SwiftUI
import UIKit
import UniformTypeIdentifiers

struct SpeakingAssessmentView: View {
    @State private var viewModel = SpeakingAssessmentViewModel()
    @State private var isFileImporterPresented = false
    @Environment(\.openURL) private var openURL

    var body: some View {
        @Bindable var viewModel = viewModel

        NavigationStack {
            ScrollView {
                VStack(alignment: .leading, spacing: 20) {
                    samplePicker
                    targetCard
                    recordingSection
                    fileImportSection

                    if let errorMessage = viewModel.errorMessage {
                        errorBanner(errorMessage)
                    }

                    if let assessment = viewModel.assessment {
                        resultSection(assessment)
                    }
                }
                .padding()
            }
            .navigationTitle("口语跟读")
            .navigationBarTitleDisplayMode(.inline)
            .onDisappear {
                viewModel.cancelAll()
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
                    Task {
                        await viewModel.importAudioFile(from: url)
                    }
                case .failure(let error):
                    viewModel.handleFileImportFailure(error)
                }
            }
        }
    }

    private var samplePicker: some View {
        VStack(alignment: .leading, spacing: 8) {
            Text("选择目标句")
                .font(.headline)

            ScrollView(.horizontal, showsIndicators: false) {
                HStack(spacing: 10) {
                    ForEach(viewModel.samples) { sample in
                        Button {
                            viewModel.selectSample(sample)
                        } label: {
                            Text(sample.text)
                                .font(.footnote)
                                .multilineTextAlignment(.leading)
                                .lineLimit(2)
                                .padding(.horizontal, 12)
                                .padding(.vertical, 8)
                                .frame(width: 190, alignment: .leading)
                                .background(
                                    RoundedRectangle(cornerRadius: 10)
                                        .fill(
                                            sample == viewModel.selectedSample
                                                ? Color.accentColor.opacity(0.15)
                                                : Color.secondary.opacity(0.08)
                                        )
                                )
                                .overlay(
                                    RoundedRectangle(cornerRadius: 10)
                                        .stroke(
                                            sample == viewModel.selectedSample ? Color.accentColor : Color.clear,
                                            lineWidth: 1
                                        )
                                )
                        }
                        .buttonStyle(.plain)
                    }
                }
            }
        }
    }

    private var targetCard: some View {
        VStack(alignment: .leading, spacing: 12) {
            Text("目标句")
                .font(.headline)

            Text(viewModel.selectedSample.text)
                .font(.title3)
                .frame(maxWidth: .infinity, alignment: .leading)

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
                Text("正在识别朗读并计算评分…")
                    .foregroundStyle(.secondary)
            }
            .frame(maxWidth: .infinity, alignment: .leading)
            .padding(.vertical, 8)

        case .result:
            VStack(spacing: 10) {
                userAudioPlaybackButton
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
                isFileImporterPresented = true
            } label: {
                Label("选择录音文件", systemImage: "folder")
                    .frame(maxWidth: .infinity)
            }
            .buttonStyle(.bordered)
            .disabled(viewModel.phase == .recording || viewModel.phase == .processing)

            Text("模拟器没有可用麦克风时，可选择一条英文朗读音频文件进行评测")
                .font(.caption)
                .foregroundStyle(.secondary)
        }
    }

    private func resultSection(_ result: SpeakingAssessmentResult) -> some View {
        VStack(alignment: .leading, spacing: 16) {
            Text("评分结果")
                .font(.headline)

            HStack(alignment: .center, spacing: 20) {
                VStack(spacing: 4) {
                    Text("\(result.totalScore)")
                        .font(.system(size: 48, weight: .bold, design: .rounded))
                    Text("总分")
                        .font(.caption)
                        .foregroundStyle(.secondary)
                }
                .frame(minWidth: 86)

                VStack(spacing: 10) {
                    scoreRow(title: "完整度", value: result.completeness, percent: result.completenessPercent)
                    scoreRow(title: "准确度", value: result.accuracy, percent: result.accuracyPercent)
                    scoreRow(title: "流利度", value: result.fluency, percent: result.fluencyPercent)
                }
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

    private func scoreRow(title: String, value: Double, percent: Int) -> some View {
        HStack(spacing: 8) {
            Text(title)
                .font(.footnote)
                .frame(width: 44, alignment: .leading)

            ProgressView(value: min(max(value, 0), 1))

            Text("\(percent)%")
                .font(.footnote.monospacedDigit())
                .frame(width: 40, alignment: .trailing)
        }
    }

    private func wordAnnotationSection(_ result: SpeakingAssessmentResult) -> some View {
        VStack(alignment: .leading, spacing: 8) {
            Text("逐词标注")
                .font(.subheadline)
            Text("绿色：正确　橙色：读错　红色：漏读")
                .font(.caption2)
                .foregroundStyle(.secondary)

            LazyVGrid(
                columns: [GridItem(.adaptive(minimum: 80), spacing: 8, alignment: .leading)],
                alignment: .leading,
                spacing: 8
            ) {
                ForEach(result.words) { word in
                    wordChip(word)
                }
            }

            if !result.extraWords.isEmpty {
                Label("多读的词：\(result.extraWords.joined(separator: "、"))", systemImage: "plus.circle")
                    .font(.footnote)
                    .foregroundStyle(.orange)
            }
        }
    }

    private func wordChip(_ word: WordAssessment) -> some View {
        let text: String
        let color: Color
        switch word.status {
        case .correct:
            text = word.referenceWord
            color = .green
        case .substituted(let heard):
            text = "\(word.referenceWord) → \(heard)"
            color = .orange
        case .missing:
            text = word.referenceWord
            color = .red
        }

        return Text(text)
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

    private func openSettings() {
        if let url = URL(string: UIApplication.openSettingsURLString) {
            openURL(url)
        }
    }
}
