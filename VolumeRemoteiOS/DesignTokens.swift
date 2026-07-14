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

enum Timings {
    static let transientBannerNs: UInt64 = 4_000_000_000
    static let postQuitReloadNs: UInt64  = 300_000_000
    static let statusResetNs: UInt64     = 800_000_000
}
