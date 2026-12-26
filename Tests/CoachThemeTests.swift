import SwiftUI
import Testing
@testable import EnglishCoach

@MainActor
struct CoachThemeTests {
    @Test func readableInBothAppearances() {
        for style in [UIUserInterfaceStyle.light, .dark] {
            var environment = EnvironmentValues()
            environment.colorScheme = style == .dark ? .dark : .light
            func luminance(_ color: Color) -> Double {
                let resolved = color.resolve(in: environment)
                return 0.2126 * Double(resolved.linearRed)
                    + 0.7152 * Double(resolved.linearGreen)
                    + 0.0722 * Double(resolved.linearBlue)
            }
            typealias T = CoachTheme
            let pairs = [(T.ink, T.canvas), (T.ink, T.surface), (T.muted, T.surface),
                         (T.accent, T.lavender), (T.onAccent, T.accent),
                         (T.positive, T.mint), (T.attention, T.surface)]
            for (text, background) in pairs {
                let a = luminance(text), b = luminance(background)
                let ratio = (max(a, b) + 0.05) / (min(a, b) + 0.05)
                #expect(ratio >= 4.5)
            }
            #expect(style == .dark ? luminance(T.canvas) < 0.1 : luminance(T.canvas) > 0.8)
        }
    }
}

extension CoachThemeTests {
    @Test func nativeIconsAndFallback() {
        for kind in CoachIcon.Kind.allCases {
            #expect(CoachIcon.symbol(kind.rawValue) == kind.rawValue)
        }
        let fallback = CoachIcon.symbol("unknown.coach.symbol")
        #expect(fallback == "square.fill")
        #expect(UIImage(systemName: fallback) != nil)
    }
}

extension CoachThemeTests {
    @Test func loadingBlocksRepeatedActions() {
        var calls = 0
        var button = CoachButton(title: "重试", loading: true) { calls += 1 }
        button.activate()
        button.activate()
        #expect(calls == 0)
        button.loading = false
        button.activate()
        #expect(calls == 1)
    }
}
