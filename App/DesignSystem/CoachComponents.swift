import SwiftUI

struct CoachCard<Content: View>: View {
    @ViewBuilder let content: () -> Content

    var body: some View {
        VStack(alignment: .leading, spacing: CoachTheme.Space.medium, content: content)
            .foregroundStyle(CoachTheme.ink)
            .padding(CoachTheme.Space.page)
            .frame(maxWidth: .infinity, alignment: .leading)
            .background(CoachTheme.surface, in: RoundedRectangle(cornerRadius: CoachTheme.cardRadius))
    }
}

struct CoachButton: View {
    enum Emphasis { case primary, secondary }
    let title: String
    var emphasis: Emphasis = .primary
    var loading = false
    let action: () -> Void

    func activate() {
        guard !loading else { return }
        action()
    }

    var body: some View {
        let primary = emphasis == .primary
        let ink = primary ? CoachTheme.onAccent : CoachTheme.accent
        Button(action: activate) {
            HStack(spacing: CoachTheme.Space.small) {
                if loading { ProgressView().tint(ink) }
                Text(loading ? "处理中…" : title)
                    .font(CoachTheme.action)
                    .multilineTextAlignment(.center)
                    .fixedSize(horizontal: false, vertical: true)
            }
            .foregroundStyle(ink)
            .padding(CoachTheme.Space.medium)
            .frame(maxWidth: .infinity, minHeight: 50)
            .background(primary ? CoachTheme.accent : CoachTheme.lavender,
                        in: RoundedRectangle(cornerRadius: CoachTheme.buttonRadius))
            .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .disabled(loading)
    }
}
