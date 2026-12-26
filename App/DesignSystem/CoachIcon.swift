import SwiftUI

struct CoachIcon: View {
    enum Kind: String, CaseIterable {
        case camera = "camera.fill"
        case headphones = "headphones"
        case microphone = "mic.fill"
        case star = "star.fill"
        case cards = "rectangle.stack.fill"
        case report = "chart.bar.fill"
    }

    let kind: Kind
    @ScaledMetric private var side: CGFloat = 64

    static func symbol(_ name: String) -> String {
        UIImage(systemName: name) == nil ? "square.fill" : name
    }

    var body: some View {
        let mint = kind == .star || kind == .report
        let size = min(side, 96)
        Image(systemName: Self.symbol(kind.rawValue))
            .font(.system(size: size * 0.48, weight: .semibold))
            .foregroundStyle((mint ? CoachTheme.positive : CoachTheme.accent).gradient)
            .frame(width: size, height: size)
            .background((mint ? CoachTheme.mint : CoachTheme.lavender).gradient,
                        in: RoundedRectangle(cornerRadius: size * 0.32))
            .accessibilityHidden(true)
    }
}
