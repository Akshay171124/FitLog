import Testing
import UIKit
@testable import FitLog

struct ThemeTests {
    @Test func hexParsing() {
        #expect(RGB(hex: 0xFFFFFF).luminance == 1)
        #expect(RGB(hex: 0x000000).luminance == 0)
        #expect(abs(RGB(hex: 0xFFFFFF).contrast(with: RGB(hex: 0x000000)) - 21) < 0.01)
    }

    @Test func bodyTextIsReadableInBothModes() {
        for bg in [Theme.background, Theme.card] {
            #expect(Theme.text.light.contrast(with: bg.light) >= 4.5)
            #expect(Theme.text.dark.contrast(with: bg.dark) >= 4.5)
            #expect(Theme.secondaryText.light.contrast(with: bg.light) >= 4.5)
            #expect(Theme.secondaryText.dark.contrast(with: bg.dark) >= 4.5)
        }
    }

    @Test func smallAccentTextIsReadableOnCards() {
        for tab in TabTheme.allCases {
            #expect(tab.accentText.light.contrast(with: Theme.card.light) >= 4.5, "\(tab) light")
            #expect(tab.accentText.dark.contrast(with: Theme.card.dark) >= 4.5, "\(tab) dark")
        }
        #expect(Theme.success.light.contrast(with: Theme.card.light) >= 4.5)
        #expect(Theme.over.light.contrast(with: Theme.card.light) >= 4.5)
    }

    @Test func headerTextIsReadableOnBothGradientStops() {
        for tab in TabTheme.allCases {
            #expect(tab.onHeader.contrast(with: tab.gradient.0) >= 4.5, "\(tab) start")
            #expect(tab.onHeader.contrast(with: tab.gradient.1) >= 4.5, "\(tab) end")
        }
    }

    @Test func progressHeaderUsesTheDeeperViolet() {
        #expect(TabTheme.progress.gradient.0 == RGB(hex: 0x6D28D9))
        #expect(TabTheme.progress.gradient.1 == RGB(hex: 0x7C3AED))
    }

    // Review fix: the tab bar tint also colours the keyboard Done button, which is small text.
    @Test func tabBarTintIsReadable() {
        for tab in TabTheme.allCases {
            #expect(tab.tabBarTint.light.contrast(with: Theme.background.light) >= 4.5, "\(tab) light")
            #expect(tab.tabBarTint.dark.contrast(with: Theme.background.dark) >= 4.5, "\(tab) dark")
        }
    }

    // Review fix: colours may be resolved off the main thread (Swift 6 isolation checks).
    @Test func themeColoursResolveOffTheMainThread() async {
        let resolved = await Task.detached {
            Theme.card.uiColor.resolvedColor(with: UITraitCollection(userInterfaceStyle: .dark))
        }.value
        var r: CGFloat = 0, g: CGFloat = 0, b: CGFloat = 0, a: CGFloat = 0
        resolved.getRed(&r, green: &g, blue: &b, alpha: &a)
        #expect(abs(r - CGFloat(0x19) / 255) < 0.01)
    }
}
