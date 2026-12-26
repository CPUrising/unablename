import SwiftUI

enum CoachFeedback: View {
    case loading(String)
    case empty(CoachIcon.Kind, String, String, () -> Void)
    case failure(String, retry: () -> Void)

    var body: some View {
        CoachCard {
            switch self {
            case .loading(let message):
                ProgressView { Text(message) }.tint(CoachTheme.accent)
            case let .empty(icon, message, title, action):
                CoachIcon(kind: icon)
                Text(message).font(CoachTheme.body)
                CoachButton(title: title, action: action)
            case let .failure(reason, retry):
                Label("暂时无法完成", systemImage: "exclamationmark.triangle.fill")
                    .foregroundStyle(CoachTheme.attention)
                    .font(CoachTheme.action)
                Text(reason).font(CoachTheme.body)
                CoachButton(title: "重试", action: retry)
            }
        }
    }
}

#if DEBUG
private struct CoachShowcase: View {
    @State private var busy = false

    var body: some View {
        ScrollView {
            VStack(spacing: CoachTheme.Space.page) {
                CoachCard {
                    Text("跟读练习").font(CoachTheme.sectionTitle)
                    Text("I like green apples and my brother likes red ones.")
                    CoachButton(title: "开始练习", loading: busy) { busy = true }
                    CoachButton(title: "取消", emphasis: .secondary) { busy = false }
                }
                CoachFeedback.loading("正在识别题目…")
                CoachFeedback.empty(.report, "还没有跟读记录", "去跟读", {})
                CoachFeedback.failure("网络连接中断，请检查网络后再试。", retry: {})
                LazyVGrid(columns: [GridItem(.adaptive(minimum: 100))]) {
                    ForEach(CoachIcon.Kind.allCases, id: \.self) { CoachIcon(kind: $0) }
                }
                Label("备用图标", systemImage: CoachIcon.symbol("unknown.coach.symbol"))
            }
            .padding(CoachTheme.Space.page)
        }
        .background(CoachTheme.canvas)
    }
}

#Preview("组件 · 浅色") { CoachShowcase().preferredColorScheme(.light) }
#Preview("组件 · 深色大字") {
    CoachShowcase().frame(width: 320).dynamicTypeSize(.accessibility3).preferredColorScheme(.dark)
}
#endif
