import SwiftUI
import UIKit

/// 拍照/相册选图后的四边形框选页：确认后输出透视校正后的题目图。
struct HomeworkCropView: View {
    let retakeTitle: String
    let onRetake: () -> Void
    let onCancel: () -> Void
    let onConfirm: (UIImage) -> Void

    @State private var viewModel: HomeworkCropViewModel

    init(
        image: UIImage,
        retakeTitle: String = "重拍/重选",
        onRetake: @escaping () -> Void,
        onCancel: @escaping () -> Void,
        onConfirm: @escaping (UIImage) -> Void
    ) {
        self.retakeTitle = retakeTitle
        self.onRetake = onRetake
        self.onCancel = onCancel
        self.onConfirm = onConfirm
        _viewModel = State(initialValue: HomeworkCropViewModel(originalImage: image))
    }

    var body: some View {
        NavigationStack {
            ZStack {
                Color.black.ignoresSafeArea()
                GeometryReader { proxy in
                    let imageRect = WorksheetRegionMapper.imageRect(
                        container: proxy.size,
                        imageSize: viewModel.originalImage.size
                    )
                    ZStack(alignment: .topLeading) {
                        Image(uiImage: viewModel.originalImage)
                            .resizable()
                            .scaledToFit()
                            .frame(width: proxy.size.width, height: proxy.size.height)
                        quadPath(in: imageRect)
                            .stroke(CoachTheme.accent, lineWidth: 2)
                        ForEach(viewModel.points.indices, id: \.self) { index in
                            handle(at: index, imageRect: imageRect)
                        }
                    }
                    .frame(width: proxy.size.width, height: proxy.size.height)
                }
                if viewModel.isProcessing {
                    Color.black.opacity(0.6).ignoresSafeArea()
                    ProgressView("正在校正题图…")
                        .tint(.white)
                        .foregroundStyle(.white)
                }
            }
            .safeAreaInset(edge: .bottom) { bottomBar }
            .navigationTitle("框选题目范围")
            .navigationBarTitleDisplayMode(.inline)
            .toolbarBackground(.black, for: .navigationBar)
            .toolbarColorScheme(.dark, for: .navigationBar)
            .toolbar {
                ToolbarItem(placement: .cancellationAction) {
                    Button("取消") { onCancel() }
                }
            }
            .task { await viewModel.detectIfNeeded() }
        }
        .tint(CoachTheme.accent)
    }

    private var bottomBar: some View {
        VStack(spacing: 10) {
            if let message = viewModel.errorMessage {
                Text(message).font(.footnote).foregroundStyle(.orange)
            }
            if let confidence = viewModel.detectionConfidence {
                Text(String(format: "已自动检测题图范围（置信度 %.2f），可拖动四角微调", confidence))
                    .font(.caption)
                    .foregroundStyle(.secondary)
            } else {
                Text("未检测到边界，请拖动四个角点调整范围，或选择整页")
                    .font(.caption)
                    .foregroundStyle(.secondary)
            }
            HStack(spacing: 10) {
                Button("整页") { viewModel.resetToWholePage() }
                    .buttonStyle(.bordered)
                Button(retakeTitle) { onRetake() }
                    .buttonStyle(.bordered)
                Button("下一步") { confirm() }
                    .buttonStyle(.borderedProminent)
                    .disabled(viewModel.isProcessing)
            }
        }
        .padding()
        .frame(maxWidth: .infinity)
        .background(.regularMaterial)
    }

    private func handle(at index: Int, imageRect: CGRect) -> some View {
        Circle()
            .fill(CoachTheme.accent)
            .overlay(Circle().stroke(.white, lineWidth: 2))
            .frame(width: 26, height: 26)
            .position(WorksheetRegionMapper.point(from: viewModel.points[index], in: imageRect))
            .gesture(
                DragGesture(minimumDistance: 0)
                    .onChanged { value in
                        viewModel.movePoint(
                            at: index,
                            to: WorksheetRegionMapper.normalized(value.location, in: imageRect)
                        )
                    }
            )
            .accessibilityLabel("第 \(index + 1) 个角点")
    }

    private func quadPath(in rect: CGRect) -> Path {
        var path = Path()
        let points = viewModel.points.map { WorksheetRegionMapper.point(from: $0, in: rect) }
        guard let first = points.first else { return path }
        path.move(to: first)
        for point in points.dropFirst() { path.addLine(to: point) }
        path.closeSubpath()
        return path
    }

    private func confirm() {
        Task {
            if let image = await viewModel.process() {
                onConfirm(image)
            }
        }
    }
}
