import SwiftUI

/// The app's colours: a night the scenes fade into, light for the usual range, and three states beside their marks.
enum Theme {
    /// The page: the scenes (Scene.metal) fade into exactly this.
    static let night = Color(hex: 0x080D12)
    static let backgroundTop = night
    static let backgroundBottom = night
    static let card = Color(hex: 0x0D151B)
    static let card2 = Color(hex: 0x121C23)
    static let line = Color.white.opacity(0.09)
    static let hair = Color.white.opacity(0.10)
    static let track = Color.white.opacity(0.16)
    static let label = Color(hex: 0xF2F6F3)
    static let secondary = Color(hex: 0x9FB0AA)
    static let soft = Color(hex: 0xC9D4CF)
    /// A value against its own usual range: inside it, over it, under it. Chosen to stay apart for colour-blind eyes
    /// too, and always shown beside a mark (dot, triangle up, triangle down) and a word.
    static let usual = Color(hex: 0x52D695)
    static let above = Color(hex: 0xF5A742)
    static let below = Color(hex: 0x6E9FFF)
    /// What the charts draw with: one pale tone for lines, bars and blocks, the newest at full strength and the rest
    /// fainter. No part of the app has a colour of its own; colour says where a value sits against its range.
    static let mark = Color(hex: 0xDCE6E1)
    static let sleep = mark
    static let load = mark
    /// The app's green in three weights: the deep tone fills (buttons, switches), the light one draws lines, the
    /// palest is for text.
    static let accent = Color(hex: 0x0C9D49)
    static let accentLight = Color(hex: 0x4FDC93)
    static let accentText = Color(hex: 0xB8EDCD)
    /// Healthspan's light green (onboarding, the line on the welcome picture).
    static let healthspan = Color(hex: 0x94E6B7)
    /// Attention: always next to a label or mark, never alone.
    static let attention = Color(hex: 0xFF9F0A)
    static let attentionText = Color(hex: 0xFFB340)
}

extension Color {
    init(hex: UInt32) {
        self.init(red: Double((hex >> 16) & 0xFF) / 255, green: Double((hex >> 8) & 0xFF) / 255, blue: Double(hex & 0xFF) / 255)
    }
}
