import SwiftUI

/// 在完整原图上拖拽框选题图范围，返回与识别行同坐标系的归一化 box。
struct WorksheetRegionPicker: View {
    let page: WorksheetPage
    let initial: CGRect
    let finish: (CGRect) -> Void

    @Environment(\.dismiss) private var dismiss
    @State private var box: CGRect
    @State private var start: CGPoint?

    init(page: WorksheetPage, initial: CGRect, finish: @escaping (CGRect) -> Void) {
        self.page = page
        self.initial = initial
        self.finish = finish
        _box = State(initialValue: initial)
    }

    var body: some View {
        NavigationStack {
            GeometryReader { proxy in
                let imageRect = WorksheetRegionMapper.imageRect(
                    container: proxy.size,
                    imageSize: CGSize(width: page.image.width, height: page.image.height)
                )
                ZStack(alignment: .topLeading) {
                    Image(decorative: page.image, scale: 1)
                        .resizable()
                        .scaledToFit()
                        .frame(width: proxy.size.width, height: proxy.size.height)
                    if box != .zero {
                        Rectangle()
                            .stroke(Color.accentColor, lineWidth: 2)
                            .background(Color.accentColor.opacity(0.12))
                            .frame(
                                width: WorksheetRegionMapper.viewRect(for: box, in: imageRect).width,
                                height: WorksheetRegionMapper.viewRect(for: box, in: imageRect).height
                            )
                            .position(
                                x: WorksheetRegionMapper.viewRect(for: box, in: imageRect).midX,
                                y: WorksheetRegionMapper.viewRect(for: box, in: imageRect).midY
                            )
                    }
                }
                .frame(width: proxy.size.width, height: proxy.size.height)
                .contentShape(Rectangle())
                .gesture(
                    DragGesture(minimumDistance: 4)
                        .onChanged { value in
                            if start == nil { start = value.startLocation }
                            guard let start else { return }
                            let rect = CGRect(
                                x: min(start.x, value.location.x),
                                y: min(start.y, value.location.y),
                                width: abs(value.location.x - start.x),
                                height: abs(value.location.y - start.y)
                            )
                            box = WorksheetRegionMapper.normalizedBox(from: rect, in: imageRect)
                        }
                        .onEnded { _ in start = nil }
                )
            }
            .background(Color.black.opacity(0.06))
            .navigationTitle("框选题图")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .cancellationAction) {
                    Button("取消") { dismiss() }
                }
                ToolbarItem(placement: .bottomBar) {
                    Button("重置整页") { box = CGRect(x: 0, y: 0, width: 1, height: 1) }
                }
                ToolbarItem(placement: .confirmationAction) {
                    Button("使用此范围") {
                        finish(box)
                        dismiss()
                    }
                    .disabled(box == .zero)
                }
            }
        }
    }
}
