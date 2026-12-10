import SwiftUI

/// The approved design's colours (design/teslim.md, direction B: dark).
enum Theme {
    static let backgroundTop = Color(hex: 0x10131C)
    static let backgroundBottom = Color(hex: 0x07080C)
    static let card = Color(hex: 0x12141B)
    static let card2 = Color(hex: 0x171A23)
    static let line = Color.white.opacity(0.07)
    static let track = Color(hex: 0x1E2130)
    static let label = Color(hex: 0xF5F6FA)
    static let secondary = Color(hex: 0x9A9FAE)
    static let soft = Color(hex: 0xC9CCD8)
    /// Recovery and Healthspan.
    static let purple = Color(hex: 0x7C6CFF)
    static let purpleLight = Color(hex: 0x9D90FF)
    static let purpleText = Color(hex: 0xC9C3FF)
    static let sleep = Color(hex: 0x16AFC5)
    static let load = Color(hex: 0x3D7BFF)
    /// Healthspan's light purple (onboarding, the line on the welcome picture).
    static let healthspan = Color(hex: 0xB9B1FF)
    /// Attention: always next to a label or mark, never alone.
    static let attention = Color(hex: 0xFF9F0A)
    static let attentionText = Color(hex: 0xFFB340)
}

extension Color {
    init(hex: UInt32) {
        self.init(red: Double((hex >> 16) & 0xFF) / 255, green: Double((hex >> 8) & 0xFF) / 255, blue: Double(hex & 0xFF) / 255)
    }
}
