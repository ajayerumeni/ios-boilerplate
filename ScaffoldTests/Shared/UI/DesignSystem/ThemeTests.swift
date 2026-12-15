//
//  ThemeTests.swift
//  ScaffoldTests
//

import SwiftUI
import Testing
@testable import Scaffold

/// Two decisions the theme makes for every screen: Reduce Motion removes movement at the
/// token, so no call site can forget it, and every text colour pair stays readable in both
/// appearances when someone retunes a colour.
@MainActor
struct ThemeTests {
    private let theme = Theme.standard

    @Test func `resolve drops the animation under Reduce Motion`() {
        #expect(theme.motion.resolve(theme.motion.standard, reduceMotion: true) == nil)
    }

    @Test func `resolve keeps the animation otherwise`() {
        #expect(theme.motion.resolve(theme.motion.standard, reduceMotion: false) == theme.motion.standard)
    }

    /// WCAG AA for body text, 4.5:1, for every foreground the components put on a fill.
    @Test(arguments: [ColorScheme.light, .dark])
    func `every text pair clears AA contrast`(scheme: ColorScheme) {
        let color = theme.color
        let pairs: [ContrastPair] = [
            ContrastPair("textPrimary on background", color.textPrimary, color.background),
            ContrastPair("textPrimary on surface", color.textPrimary, color.surface),
            ContrastPair("textSecondary on background", color.textSecondary, color.background),
            ContrastPair("textSecondary on surface", color.textSecondary, color.surface),
            ContrastPair("onAccent on accent", color.onAccent, color.accent),
            ContrastPair("accent on surface", color.accent, color.surface),
            ContrastPair("accent on background", color.accent, color.background),
            ContrastPair("accent on accentMuted", color.accent, color.accentMuted),
            ContrastPair("textPrimary on accentMuted", color.textPrimary, color.accentMuted),
            ContrastPair("textSecondary on accentMuted", color.textSecondary, color.accentMuted),
            ContrastPair("danger on surface", color.danger, color.surface),
            ContrastPair("success on surface", color.success, color.surface),
            ContrastPair("success on background", color.success, color.background),
        ]

        var environment = EnvironmentValues()
        environment.colorScheme = scheme

        for pair in pairs {
            let ratio = Self.contrast(
                pair.foreground.resolve(in: environment),
                pair.background.resolve(in: environment),
            )
            #expect(ratio >= 4.5, "\(pair.name) in \(scheme): \(ratio)")
        }
    }

    private struct ContrastPair {
        let name: String
        let foreground: Color
        let background: Color

        init(_ name: String, _ foreground: Color, _ background: Color) {
            self.name = name
            self.foreground = foreground
            self.background = background
        }
    }

    /// WCAG 2 contrast ratio. `Color.Resolved` exposes linear sRGB components, which is what
    /// relative luminance is defined over.
    private static func contrast(_ first: Color.Resolved, _ second: Color.Resolved) -> Double {
        let lighter = max(luminance(first), luminance(second))
        let darker = min(luminance(first), luminance(second))
        return (lighter + 0.05) / (darker + 0.05)
    }

    private static func luminance(_ color: Color.Resolved) -> Double {
        0.2126 * Double(color.linearRed) + 0.7152 * Double(color.linearGreen) + 0.0722 * Double(color.linearBlue)
    }
}

/// SwiftUI resolves colours off the main thread while it animates. A token whose provider
/// inherited main-actor isolation trapped there, which crashed the app on every animated
/// selection; this resolves one on a background executor to keep that from coming back.
struct ThemeOffMainTests {
    @Test(arguments: [ColorScheme.light, .dark])
    func `a token resolves off the main thread as it does on it`(scheme: ColorScheme) async {
        let (token, onMain) = await MainActor.run {
            var environment = EnvironmentValues()
            environment.colorScheme = scheme
            let token = Theme.standard.color.accentMuted
            return (token, token.resolve(in: environment))
        }

        let offMain = await Task.detached {
            var environment = EnvironmentValues()
            environment.colorScheme = scheme
            return token.resolve(in: environment)
        }.value

        #expect(offMain == onMain)
    }
}
