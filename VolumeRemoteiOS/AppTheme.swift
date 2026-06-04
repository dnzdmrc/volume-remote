import SwiftUI
import Observation

enum Skin: String, CaseIterable {
    case arctic = "arctic"
    case ember  = "ember"
    case sand   = "sand"

    var displayName: String {
        switch self {
        case .arctic: "Arctic"
        case .ember:  "Ember"
        case .sand:   "Sand"
        }
    }

    var schemeLabel: String {
        switch self {
        case .arctic, .ember: "Dark"
        case .sand:           "Light"
        }
    }
}

// MARK: — Cute-mode sub-settings

// Each palette is a complete identity shift (v2 spec).
// Raw values are stable keys persisted in UserDefaults.
// "lavender" was renamed to "butter" — existing saved prefs fall back to peony.
enum CutePalette: String, CaseIterable {
    case peony      = "peony"
    case butter     = "butter"
    case matcha     = "matcha"
    case periwinkle = "periwinkle"
    case espresso   = "espresso"

    var displayName: String {
        switch self {
        case .peony:      "Peony"
        case .butter:     "Butter"
        case .matcha:     "Matcha"
        case .periwinkle: "Periwinkle"
        case .espresso:   "Espresso"
        }
    }

    // MARK: Backgrounds
    var bg: Color {
        switch self {
        case .peony:      Color(hex: "F6EFDC")
        case .butter:     Color(hex: "FFF6DA")
        case .matcha:     Color(hex: "EFEED2")
        case .periwinkle: Color(hex: "ECEEF8")
        case .espresso:   Color(hex: "EFE0C4")
        }
    }
    var bgDeep: Color {
        switch self {
        case .peony:      Color(hex: "EEE3C2")
        case .butter:     Color(hex: "F5E8B8")
        case .matcha:     Color(hex: "D9D6AC")
        case .periwinkle: Color(hex: "D2D6EA")
        case .espresso:   Color(hex: "DDC79B")
        }
    }
    var card: Color {
        switch self {
        case .peony:      Color(hex: "FFFCF2")
        case .butter:     Color(hex: "FFFDEE")
        case .matcha:     Color(hex: "FBFAE3")
        case .periwinkle: Color(hex: "F8F9FE")
        case .espresso:   Color(hex: "FBF1DA")
        }
    }
    var cardSoft: Color {
        switch self {
        case .peony:      Color(hex: "F5EBD2")
        case .butter:     Color(hex: "F5E8B8")
        case .matcha:     Color(hex: "DDDAB0")
        case .periwinkle: Color(hex: "D9DDF0")
        case .espresso:   Color(hex: "E0C7A0")
        }
    }

    // MARK: Ink
    var ink: Color {
        switch self {
        case .peony:      Color(hex: "282B4A")
        case .butter:     Color(hex: "2A1F3D")
        case .matcha:     Color(hex: "2B3E1F")
        case .periwinkle: Color(hex: "1F2552")
        case .espresso:   Color(hex: "3D2418")
        }
    }
    var dividerOpacity: Double {
        switch self {
        case .espresso: 0.12
        default:        0.10
        }
    }

    // MARK: Accent
    var accent: Color {
        switch self {
        case .peony:      Color(hex: "F2C6D2")
        case .butter:     Color(hex: "FCE89A")
        case .matcha:     Color(hex: "B5C885")
        case .periwinkle: Color(hex: "C9D3F8")
        case .espresso:   Color(hex: "C68642")
        }
    }
    var accentDeep: Color {
        switch self {
        case .peony:      Color(hex: "D88AA1")
        case .butter:     Color(hex: "E8C661")
        case .matcha:     Color(hex: "7FA869")
        case .periwinkle: Color(hex: "7E91D8")
        case .espresso:   Color(hex: "7A4419")
        }
    }
    var accentSoft: Color {
        switch self {
        case .peony:      Color(hex: "FBE6EC")
        case .butter:     Color(hex: "FFF5C8")
        case .matcha:     Color(hex: "E1E8C7")
        case .periwinkle: Color(hex: "E3E8FA")
        case .espresso:   Color(hex: "F2DEC2")
        }
    }
    var accentInk: Color {
        switch self {
        case .peony:      Color(hex: "3A1E2A")
        case .butter:     Color(hex: "3D3318")
        case .matcha:     Color(hex: "1F3622")
        case .periwinkle: Color(hex: "1A1F40")
        case .espresso:   Color(hex: "2A150A")
        }
    }

    // MARK: Sticker-color trio (lavender / butter / matcha slots)
    var lavender: Color {
        switch self {
        case .peony:      Color(hex: "D7C9F0")
        case .butter:     Color(hex: "D7C9F0")
        case .matcha:     Color(hex: "E0BCA5")  // clay
        case .periwinkle: Color(hex: "D9CEEC")
        case .espresso:   Color(hex: "8B5A2B")  // mocha
        }
    }
    var lavenderDeep: Color {
        switch self {
        case .peony:      Color(hex: "9B86CD")
        case .butter:     Color(hex: "9B86CD")
        case .matcha:     Color(hex: "B89172")
        case .periwinkle: Color(hex: "9B86CD")
        case .espresso:   Color(hex: "5C3719")
        }
    }
    var butterColor: Color {
        switch self {
        case .peony:      Color(hex: "FCE89A")
        case .butter:     Color(hex: "FFD1A8")  // peach
        case .matcha:     Color(hex: "F7E36B")
        case .periwinkle: Color(hex: "FFE9B0")
        case .espresso:   Color(hex: "E0A961")  // cinnamon honey
        }
    }
    var butterDeep: Color {
        switch self {
        case .peony:      Color(hex: "E8C661")
        case .butter:     Color(hex: "E89F66")
        case .matcha:     Color(hex: "D9C03A")
        case .periwinkle: Color(hex: "E8C661")
        case .espresso:   Color(hex: "B17A33")
        }
    }
    var matchaColor: Color {
        switch self {
        case .peony:      Color(hex: "C5D49B")
        case .butter:     Color(hex: "F4B8C4")  // blush
        case .matcha:     Color(hex: "9BB575")
        case .periwinkle: Color(hex: "B7DDD0")  // mint
        case .espresso:   Color(hex: "B5A37A")  // café-au-lait olive
        }
    }
    var matchaDeep: Color {
        switch self {
        case .peony:      Color(hex: "7FA869")
        case .butter:     Color(hex: "D88AA1")
        case .matcha:     Color(hex: "658B47")
        case .periwinkle: Color(hex: "7AAEA0")
        case .espresso:   Color(hex: "7E6E48")
        }
    }
}

enum CuteDialStyle: String, CaseIterable {
    case ring   = "ring"
    case flower = "flower"
    case jar    = "jar"

    var displayName: String {
        switch self {
        case .ring:   "Ring"
        case .flower: "Flower"
        case .jar:    "Jar"
        }
    }
}

// MARK: — AppTheme

@Observable
final class AppTheme {

    // ── Existing skin ──────────────────────────────────────────
    var skin: Skin {
        didSet { UserDefaults.standard.set(skin.rawValue, forKey: "appSkin"); updateColors() }
    }

    // ── Cute mode master toggle ────────────────────────────────
    // Written to both standard and App Group so widgets can read it.
    var cuteMode: Bool {
        didSet {
            UserDefaults.standard.set(cuteMode, forKey: "cuteMode")
            UserDefaults(suiteName: "group.com.volumeremote.shared")?.set(cuteMode, forKey: "cuteMode")
            updateColors()
        }
    }

    // ── Cute sub-tweaks ────────────────────────────────────────
    var cutePalette: CutePalette {
        didSet {
            UserDefaults.standard.set(cutePalette.rawValue, forKey: "cute.palette")
            UserDefaults(suiteName: "group.com.volumeremote.shared")?.set(cutePalette.rawValue, forKey: "cute.palette")
            updateColors()
        }
    }

    var cuteDialStyle: CuteDialStyle {
        didSet { UserDefaults.standard.set(cuteDialStyle.rawValue, forKey: "cute.dialStyle") }
    }

    var cuteFontSerif: Bool {
        didSet { UserDefaults.standard.set(cuteFontSerif, forKey: "cute.fontSerif") }
    }

    var cuteMascotOn: Bool {
        didSet { UserDefaults.standard.set(cuteMascotOn, forKey: "cute.mascotOn") }
    }

    // MARK: — init

    init() {
        let stored = UserDefaults.standard.string(forKey: "appSkin") ?? ""
        skin = Skin(rawValue: stored) ?? .arctic

        cuteMode      = UserDefaults.standard.bool(forKey: "cuteMode")
        cutePalette   = CutePalette(rawValue: UserDefaults.standard.string(forKey: "cute.palette") ?? "") ?? .peony
        cuteDialStyle = CuteDialStyle(rawValue: UserDefaults.standard.string(forKey: "cute.dialStyle") ?? "") ?? .ring
        cuteFontSerif = UserDefaults.standard.object(forKey: "cute.fontSerif") as? Bool ?? true
        cuteMascotOn  = UserDefaults.standard.object(forKey: "cute.mascotOn")  as? Bool ?? true
        updateColors()
    }

    // MARK: — Color scheme

    var colorScheme: ColorScheme {
        if cuteMode { return .light }
        switch skin {
        case .arctic, .ember: return .dark
        case .sand:           return .light
        }
    }

    // MARK: — Cached Color tokens
    // Stored once; recomputed only when skin / cuteMode / cutePalette changes.
    // Eliminates repeated Color(hex:) parsing on every SwiftUI layout pass.

    private(set) var background:     Color = .clear
    private(set) var backgroundSoft: Color = .clear
    private(set) var surface:        Color = .clear
    private(set) var surface2:       Color = .clear
    private(set) var hairline:       Color = .clear
    private(set) var veryFaint:      Color = .clear
    private(set) var fg:             Color = .clear
    private(set) var fg2:            Color = .clear
    private(set) var fg3:            Color = .clear
    private(set) var accent:         Color = .clear
    private(set) var accent2:        Color = .clear
    private(set) var accentDeep:     Color = .clear
    private(set) var accentInk:      Color = .clear
    private(set) var cuteLavender:   Color = .clear
    private(set) var cuteButter:     Color = .clear
    private(set) var cuteMatcha:     Color = .clear
    private(set) var cuteMatchaDeep: Color = .clear
    private(set) var danger:         Color = .clear
    private(set) var good:           Color = .clear

    private func updateColors() {
        if cuteMode {
            background     = cutePalette.bg
            backgroundSoft = cutePalette.bgDeep
            surface        = cutePalette.card
            surface2       = cutePalette.cardSoft
            hairline       = cutePalette.ink.opacity(cutePalette.dividerOpacity)
            veryFaint      = cutePalette.ink.opacity(0.06)
            let fgB        = cutePalette.ink
            fg             = fgB
            fg2            = fgB.opacity(0.65)
            fg3            = fgB.opacity(0.40)
            let acB        = cutePalette.accent
            accent         = acB
            accent2        = acB.opacity(0.20)
            accentDeep     = cutePalette.accentDeep
            accentInk      = cutePalette.accentInk
            cuteLavender   = cutePalette.lavender
            cuteButter     = cutePalette.butterColor
            cuteMatcha     = cutePalette.matchaColor
            cuteMatchaDeep = cutePalette.matchaDeep
            danger         = Color(hex: "D88AA1")
            good           = Color(hex: "7FA869")
        } else {
            switch skin {
            case .arctic:
                background     = Color(hex: "08090b")
                backgroundSoft = Color(hex: "0e1014")
                surface        = Color.white.opacity(0.045)
                surface2       = Color.white.opacity(0.08)
                hairline       = Color.white.opacity(0.07)
                veryFaint      = Color.white.opacity(0.14)
                let fgB        = Color(hex: "f4f4f6")
                fg = fgB; fg2 = fgB.opacity(0.58); fg3 = fgB.opacity(0.32)
                let acB        = Color(hex: "cfe2ff")
                accent = acB; accent2 = acB.opacity(0.16)
                accentDeep     = Color(hex: "6E80D6")
                accentInk      = Color(hex: "1A1F3D")
                danger         = Color(hex: "ff9aa2")
                good           = Color(hex: "6bd494")
            case .ember:
                background     = Color(hex: "0d0a07")
                backgroundSoft = Color(hex: "141008")
                surface        = Color.white.opacity(0.045)
                surface2       = Color.white.opacity(0.08)
                hairline       = Color.white.opacity(0.07)
                veryFaint      = Color.white.opacity(0.14)
                let fgB        = Color(hex: "f5ede0")
                fg = fgB; fg2 = fgB.opacity(0.58); fg3 = fgB.opacity(0.32)
                let acB        = Color(hex: "d4922a")
                accent = acB; accent2 = acB.opacity(0.16)
                accentDeep     = Color(hex: "7a4e10")
                accentInk      = Color(hex: "1a0d02")
                danger         = Color(hex: "ff9196")
                good           = Color(hex: "7dba6e")
            case .sand:
                background     = Color(hex: "f0ebe3")
                backgroundSoft = Color(hex: "e8e0d5")
                surface        = Color.black.opacity(0.05)
                surface2       = Color.black.opacity(0.09)
                hairline       = Color.black.opacity(0.08)
                veryFaint      = Color.black.opacity(0.06)
                let fgB        = Color(hex: "1c1712")
                fg = fgB; fg2 = fgB.opacity(0.55); fg3 = fgB.opacity(0.30)
                let acB        = Color(hex: "b84c27")
                accent = acB; accent2 = acB.opacity(0.12)
                accentDeep     = Color(hex: "7a2e12")
                accentInk      = Color(hex: "f0ebe3")
                danger         = Color(hex: "c53030")
                good           = Color(hex: "2d6a4f")
            }
            cuteLavender   = Color(hex: "D7C9F0")
            cuteButter     = Color(hex: "FCE89A")
            cuteMatcha     = Color(hex: "C5D49B")
            cuteMatchaDeep = Color(hex: "7FA869")
        }
    }

    // MARK: — Typography

    var fontDesign: Font.Design {
        if cuteMode { return cuteFontSerif ? .serif : .rounded }
        switch skin {
        case .arctic, .ember: return .default
        case .sand:           return .rounded
        }
    }

    var cuteDisplayFont: Font.Design { .serif }

    var sectionTitleSize: CGFloat { 18 }
    var bodySize:         CGFloat { 15 }
    var labelSize:        CGFloat { 11 }
    var captionSize:      CGFloat { 10 }

    // MARK: — Shape

    var chipRadius: CGFloat {
        if cuteMode { return 12 }
        switch skin {
        case .arctic, .ember: return 8
        case .sand:           return 10
        }
    }

    var buttonRadius: CGFloat {
        if cuteMode { return 22 }
        switch skin {
        case .arctic, .ember: return 12
        case .sand:           return 14
        }
    }

    var cardRadius: CGFloat {
        if cuteMode { return 22 }
        switch skin {
        case .arctic, .ember: return 14
        case .sand:           return 18
        }
    }

    var panelRadius: CGFloat {
        if cuteMode { return 28 }
        switch skin {
        case .arctic, .ember: return 18
        case .sand:           return 22
        }
    }

    // MARK: — Spacing & sizing

    var sectionSpacing: CGFloat {
        if cuteMode { return 28 }
        switch skin {
        case .arctic, .ember: return 28
        case .sand:           return 32
        }
    }

    var cardPadding: CGFloat {
        if cuteMode { return 16 }
        switch skin {
        case .arctic, .ember: return 14
        case .sand:           return 16
        }
    }

    var buttonHeight: CGFloat {
        if cuteMode { return 52 }
        switch skin {
        case .arctic, .ember: return 48
        case .sand:           return 50
        }
    }

    var largeButtonHeight: CGFloat {
        if cuteMode { return 58 }
        switch skin {
        case .arctic, .ember: return 56
        case .sand:           return 58
        }
    }

    // MARK: — Animations

    var springAnimation: Animation {
        if cuteMode {
            return .spring(response: 0.45, dampingFraction: 0.62)
        }
        return .easeInOut(duration: 0.2)
    }

    var cuteSpringSnappy: Animation { .spring(response: 0.32, dampingFraction: 0.52) }
    var cuteSpringSmooth: Animation { .spring(response: 0.50, dampingFraction: 0.82) }
    var cuteSpringMicro:  Animation { .spring(response: 0.20, dampingFraction: 0.80) }
}

// MARK: — Preview helpers

extension Skin {
    var previewAccent: Color {
        switch self {
        case .arctic: Color(hex: "cfe2ff")
        case .ember:  Color(hex: "d4922a")
        case .sand:   Color(hex: "b84c27")
        }
    }
    var previewBackground: Color {
        switch self {
        case .arctic: Color(hex: "08090b")
        case .ember:  Color(hex: "0d0a07")
        case .sand:   Color(hex: "f0ebe3")
        }
    }
    var previewFg: Color {
        switch self {
        case .arctic, .ember: .white
        case .sand:           Color(hex: "1c1712")
        }
    }
}
