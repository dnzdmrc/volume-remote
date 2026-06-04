import SwiftUI

extension Color {
    init(hex: String) {
        let hex = hex.trimmingCharacters(in: CharacterSet.alphanumerics.inverted)
        var int: UInt64 = 0
        Scanner(string: hex).scanHexInt64(&int)
        let r = Double((int >> 16) & 0xFF) / 255
        let g = Double((int >> 8)  & 0xFF) / 255
        let b = Double( int        & 0xFF) / 255
        self.init(red: r, green: g, blue: b)
    }
}

enum DesignTokens {
    static let appBackground    = Color(red: 0.03, green: 0.04, blue: 0.04)
    static let buttonBackground = Color.white.opacity(0.045)
    static let buttonStroke     = Color.white.opacity(0.07)

    static let connected        = Color(red: 0.42, green: 0.84, blue: 0.58)
    static let disconnected     = Color(red: 1.0,  green: 0.60, blue: 0.63)

    static let labelSecondary   = Color.white.opacity(0.32)
    static let iconDimmed       = Color.white.opacity(0.58)

    static let ringTrack        = Color.white.opacity(0.07)
    static let ringFill         = Color(red: 0.81, green: 0.89, blue: 1.0)
    static let ringMuted        = Color.red.opacity(0.25)
}

enum Timings {
    static let transientBannerNs: UInt64 = 4_000_000_000
    static let postQuitReloadNs: UInt64  = 300_000_000
    static let holdRampInitialNs: UInt64 = 320_000_000
    static let holdRampStepNs: UInt64    = 55_000_000
    static let nsPerSec: UInt64          = 1_000_000_000
    static let appHintNs: UInt64         = 1_500_000_000
    static let statusResetNs: UInt64     = 800_000_000
}
