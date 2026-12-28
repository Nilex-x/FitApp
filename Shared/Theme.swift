import SwiftUI

extension Color {
    init(hex: UInt32) {
        self.init(
            red: Double((hex >> 16) & 0xFF) / 255,
            green: Double((hex >> 8) & 0xFF) / 255,
            blue: Double(hex & 0xFF) / 255
        )
    }
}

enum Theme {
    static let background = Color(hex: 0x0E0F11)
    static let card = Color(hex: 0x1A1C20)
    static let accent = Color(hex: 0xC8F135)
    static let text = Color(hex: 0xF4F5F2)
    static let secondary = Color(hex: 0xA3A7AE)
    static let alert = Color(hex: 0xFF9F43)
}
