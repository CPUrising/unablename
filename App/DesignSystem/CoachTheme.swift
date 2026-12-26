import SwiftUI
import UIKit

enum CoachTheme {
    static let canvas = adaptive(0xF5F6FF, 0x101329)
    static let surface = adaptive(0xFFFFFF, 0x1D213C)
    static let ink = adaptive(0x121937, 0xF5F6FF)
    static let muted = adaptive(0x505878, 0xBDC4DE)
    static let accent = adaptive(0x414FE5, 0xB8BDFF)
    static let onAccent = adaptive(0xFFFFFF, 0x121937)
    static let lavender = adaptive(0xEDEEFF, 0x282D50)
    static let mint = adaptive(0xDDF7EF, 0x103C35)
    static let positive = adaptive(0x075B48, 0x82EBD1)
    static let attention = adaptive(0xA83E05, 0xFFB280)

    private static func adaptive(_ light: Int, _ dark: Int) -> Color {
        Color(uiColor: UIColor { traits in
            let rgb = traits.userInterfaceStyle == .dark ? dark : light
            return UIColor(red: CGFloat(rgb >> 16) / 255,
                           green: CGFloat((rgb >> 8) & 255) / 255,
                           blue: CGFloat(rgb & 255) / 255, alpha: 1)
        })
    }
}

extension CoachTheme {
    enum Space {
        static let tiny: CGFloat = 4
        static let small: CGFloat = 8
        static let medium: CGFloat = 12
        static let page: CGFloat = 16
        static let large: CGFloat = 24
        static let section: CGFloat = 32
    }

    static let cardRadius: CGFloat = 20
    static let buttonRadius: CGFloat = 14
    static let pageTitle = Font.largeTitle.bold()
    static let sectionTitle = Font.title2.bold()
    static let action = Font.headline
    static let body = Font.body
    static let note = Font.footnote
}

#Preview("窄屏 · 中英文") {
    ScrollView {
        VStack(alignment: .leading, spacing: CoachTheme.Space.page) {
            Text("自主练习").font(CoachTheme.pageTitle)
            Text("分块跟读").font(CoachTheme.sectionTitle)
            Text("Once when I was six years old I saw a magnificent picture in a book.")
                .font(CoachTheme.body)
            Text("听一遍示范，再自己读一遍。").font(CoachTheme.note)
                .foregroundStyle(CoachTheme.muted)
        }
        .padding(CoachTheme.Space.page)
    }
    .frame(width: 320)
    .foregroundStyle(CoachTheme.ink)
    .background(CoachTheme.canvas)
}
