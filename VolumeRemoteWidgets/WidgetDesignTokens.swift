import SwiftUI

// MARK: — Normal-mode static tokens (used by LockScreenWidgets and as WidgetTheme.normal source)

enum WDS {
    static let background    = Color(wHex: "08090b")
    static let bgDeep        = Color(wHex: "161821")
    static let bgDeeperBlack = Color(wHex: "050608")

    static let surface       = Color.white.opacity(0.045)
    static let surface2      = Color.white.opacity(0.08)
    static let hairline      = Color.white.opacity(0.07)
    static let veryFaint     = Color.white.opacity(0.14)

    static let fg            = Color(wHex: "f4f4f6")
    static let fg2           = Color(wHex: "f4f4f6").opacity(0.58)
    static let fg3           = Color(wHex: "f4f4f6").opacity(0.32)

    static let accent        = Color(wHex: "CAD2F8")
    static let accentDeep    = Color(wHex: "6E80D6")
    static let accentInk     = Color(wHex: "1A1F3D")
    static let accent2       = Color(wHex: "CAD2F8").opacity(0.16)

    static let good          = Color(wHex: "7DD49B")
    static let danger        = Color(wHex: "ff9aa2")

    static let widgetRadius: CGFloat = 28
}

// MARK: — WidgetTheme — per-entry token set, supports normal + cute mode

struct WidgetTheme {
    let bg:          Color
    let bgDeep:      Color
    let bgGradBot:   Color
    let surface:     Color
    let surface2:    Color
    let hairline:    Color
    let fg:          Color
    let fg2:         Color
    let fg3:         Color
    let ink:         Color
    let accent:      Color
    let accentDeep:  Color
    let accentInk:   Color
    let good:        Color
    let danger:      Color
    let widgetRadius: CGFloat
    let isCute:      Bool

    static let normal = WidgetTheme(
        bg:          WDS.background,
        bgDeep:      WDS.bgDeep,
        bgGradBot:   WDS.bgDeeperBlack,
        surface:     WDS.surface,
        surface2:    WDS.surface2,
        hairline:    WDS.hairline,
        fg:          WDS.fg,
        fg2:         WDS.fg2,
        fg3:         WDS.fg3,
        ink:         WDS.fg,
        accent:      WDS.accent,
        accentDeep:  WDS.accentDeep,
        accentInk:   WDS.accentInk,
        good:        WDS.good,
        danger:      WDS.danger,
        widgetRadius: WDS.widgetRadius,
        isCute:      false
    )

    // Cute mode — resolves the correct palette from the raw string key.
    // Maps the same keys that CutePalette in AppTheme writes to App Group UserDefaults.
    static func cute(palette: String) -> WidgetTheme {
        switch palette {
        // good = "7FA869" constant across all palettes — spec `on` token stays semantic green
        case "butter":     return makeCute(
            bg: "FFF6DA", bgDeep: "F5E8B8", card: "FFFDEE", cardSoft: "F5E8B8",
            inkHex: "2A1F3D", divAlpha: 0.10,
            accent: "FCE89A", accentDeep: "E8C661", accentInk: "3D3318",
            good: "7FA869", danger: "D88AA1"
        )
        case "matcha":     return makeCute(
            bg: "EFEED2", bgDeep: "D9D6AC", card: "FBFAE3", cardSoft: "DDDAB0",
            inkHex: "2B3E1F", divAlpha: 0.10,
            accent: "B5C885", accentDeep: "7FA869", accentInk: "1F3622",
            good: "7FA869", danger: "D88AA1"
        )
        case "periwinkle": return makeCute(
            bg: "ECEEF8", bgDeep: "D2D6EA", card: "F8F9FE", cardSoft: "D9DDF0",
            inkHex: "1F2552", divAlpha: 0.10,
            accent: "C9D3F8", accentDeep: "7E91D8", accentInk: "1A1F40",
            good: "7FA869", danger: "D88AA1"
        )
        case "espresso":   return makeCute(
            bg: "EFE0C4", bgDeep: "DDC79B", card: "FBF1DA", cardSoft: "E0C7A0",
            inkHex: "3D2418", divAlpha: 0.12,
            accent: "C68642", accentDeep: "7A4419", accentInk: "2A150A",
            good: "7FA869", danger: "7A4419"
        )
        default:           return makeCute(  // "peony" + fallback
            bg: "F6EFDC", bgDeep: "EEE3C2", card: "FFFCF2", cardSoft: "F5EBD2",
            inkHex: "282B4A", divAlpha: 0.10,
            accent: "F2C6D2", accentDeep: "D88AA1", accentInk: "3A1E2A",
            good: "7FA869", danger: "D88AA1"
        )
        }
    }

    private static func makeCute(
        bg: String, bgDeep: String, card: String, cardSoft: String,
        inkHex: String, divAlpha: Double,
        accent: String, accentDeep: String, accentInk: String,
        good: String, danger: String
    ) -> WidgetTheme {
        let ink = Color(wHex: inkHex)
        return WidgetTheme(
            bg:          Color(wHex: bg),
            bgDeep:      Color(wHex: bgDeep),
            bgGradBot:   Color(wHex: bg),
            surface:     Color(wHex: card),
            surface2:    Color(wHex: cardSoft),
            hairline:    ink.opacity(divAlpha),
            fg:          ink,
            fg2:         ink.opacity(0.65),
            fg3:         ink.opacity(0.40),
            ink:         ink,
            accent:      Color(wHex: accent),
            accentDeep:  Color(wHex: accentDeep),
            accentInk:   Color(wHex: accentInk),
            good:        Color(wHex: good),
            danger:      Color(wHex: danger),
            widgetRadius: 28,
            isCute:      true
        )
    }
}

// MARK: — Color helpers

extension Color {
    init(wHex: String) {
        let hex = wHex.trimmingCharacters(in: CharacterSet.alphanumerics.inverted)
        var int: UInt64 = 0
        Scanner(string: hex).scanHexInt64(&int)
        let r = Double((int >> 16) & 0xFF) / 255
        let g = Double((int >> 8)  & 0xFF) / 255
        let b = Double( int        & 0xFF) / 255
        self.init(red: r, green: g, blue: b)
    }
}
