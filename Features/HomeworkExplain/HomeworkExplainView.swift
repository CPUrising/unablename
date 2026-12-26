import SwiftUI

struct HomeworkExplainView: View {
    @State private var viewModel: HomeworkExplainViewModel

    init(mistakeBook: (any MistakeBookSaving)? = nil) {
        _viewModel = State(initialValue: HomeworkExplainViewModel(mistakeBook: mistakeBook))
    }

    var body: some View {
        @Bindable var viewModel = viewModel

        NavigationStack {
            ScrollView {
                VStack(alignment: .leading, spacing: 20) {
                    HomeworkImagePicker { image in
                        viewModel.loadImage(image)
                    }

                    if let selectedImage = viewModel.selectedImage {
                        Image(uiImage: selectedImage)
                            .resizable()
                            .scaledToFit()
                            .frame(maxHeight: 180)
                            .frame(maxWidth: .infinity)
                            .clipShape(RoundedRectangle(cornerRadius: 12))
                    }

                    if viewModel.phase == .recognizing {
                        HStack(spacing: 10) {
                            ProgressView()
                            Text("正在识别题目文字…")
                                .foregroundStyle(.secondary)
                        }
                    }

                    if showsQuestionEditor {
                        VStack(alignment: .leading, spacing: 8) {
                            Text("识别到的题目（可修改）")
                                .font(.headline)
                            TextEditor(text: $viewModel.questionText)
                                .frame(minHeight: 120)
                                .padding(6)
                                .overlay(
                                    RoundedRectangle(cornerRadius: 8)
                                        .stroke(Color.secondary.opacity(0.3))
                                )
                                .disabled(viewModel.phase == .explaining)
                            if viewModel.needsNewExplanation {
                                Text(viewModel.trimmedQuestionText.isEmpty
                                     ? "输入题目后，点「开始讲解」。"
                                     : "题目已修改，点「开始讲解」获取新讲解。")
                                    .font(.subheadline)
                                    .foregroundStyle(.secondary)
                            }
                        }

                        if viewModel.phase == .explaining {
                            HStack(spacing: 10) {
                                ProgressView()
                                Text("正在讲解…")
                                    .foregroundStyle(.secondary)
                                Spacer()
                                Button("停止", role: .destructive) {
                                    viewModel.stopExplanation()
                                }
                            }
                        } else {
                            Button {
                                viewModel.startExplanation()
                            } label: {
                                Label(
                                    viewModel.explanation.isEmpty ? "开始讲解" : "重新讲解",
                                    systemImage: "sparkles"
                                )
                            }
                            .buttonStyle(.borderedProminent)
                            .disabled(!viewModel.canStartExplanation)
                        }
                    }

                    if let errorMessage = viewModel.errorMessage {
                        Label(errorMessage, systemImage: "exclamationmark.triangle.fill")
                            .font(.footnote)
                            .foregroundStyle(.orange)
                            .frame(maxWidth: .infinity, alignment: .leading)
                            .padding(12)
                            .background(Color.orange.opacity(0.1), in: RoundedRectangle(cornerRadius: 10))
                    }

                    if viewModel.hasCurrentExplanation {
                        VStack(alignment: .leading, spacing: 10) {
                            Text("分步讲解")
                                .font(.headline)
                            Text(viewModel.explanation)
                                .textSelection(.enabled)
                                .frame(maxWidth: .infinity, alignment: .leading)
                                .padding(12)
                                .background(Color.secondary.opacity(0.08), in: RoundedRectangle(cornerRadius: 10))
                        }

                        if viewModel.phase == .finished {
                            HStack(spacing: 10) {
                                Button {
                                    if viewModel.speaker.isSpeaking {
                                        viewModel.stopSpeaking()
                                    } else {
                                        viewModel.speakExplanation()
                                    }
                                } label: {
                                    Label(
                                        viewModel.speaker.isSpeaking ? "停止朗读" : "朗读讲解",
                                        systemImage: viewModel.speaker.isSpeaking ? "stop.circle" : "speaker.wave.2"
                                    )
                                }
                                .buttonStyle(.bordered)

                                if viewModel.canSaveToMistakeBook {
                                    Button {
                                        viewModel.saveToMistakeBook()
                                    } label: {
                                        Label(
                                            viewModel.isSavedToMistakeBook ? "已加入错题本" : "加入错题本",
                                            systemImage: viewModel.isSavedToMistakeBook
                                                ? "checkmark.circle.fill"
                                                : "tray.and.arrow.down"
                                        )
                                    }
                                    .buttonStyle(.bordered)
                                    .disabled(viewModel.isSavedToMistakeBook)
                                }
                            }
                        }
                    }
                }
                .padding()
            }
            .navigationTitle("拍照讲题")
            .navigationBarTitleDisplayMode(.inline)
            .onDisappear {
                viewModel.cancelAll()
            }
        }
    }

    private var showsQuestionEditor: Bool {
        switch viewModel.phase {
        case .editing, .explaining, .finished:
            return true
        case .idle, .recognizing:
            return false
        }
    }
}
