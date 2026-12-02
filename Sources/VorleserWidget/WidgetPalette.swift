import SwiftUI

/// Theme colours for the widgets (and the whole iPhone app).
struct WidgetPalette {
    let top, bottom, text, sub, der, die, das, verb: Color
    let pixel: Bool

    static func named(_ n: String) -> WidgetPalette {
        switch n {
        case "night": WidgetPalette(top: c(0x2E1A29), bottom: c(0x3D1F36), text: c(0xFFE8F1), sub: c(0xDDA6BF),
                                    der: c(0x8DBDFF), die: c(0xFF8DBA), das: c(0x6FE0B8), verb: c(0xC9A7F5), pixel: false)
        case "pixel": WidgetPalette(top: c(0xFFF3F8), bottom: c(0xFCE4F0), text: c(0x5B2343), sub: c(0x8A5573),
                                    der: c(0x4A6BE8), die: c(0xD9448A), das: c(0x1F8A66), verb: c(0x8050C4), pixel: true)
        default: WidgetPalette(top: c(0xFFF6FA), bottom: c(0xFFE2EE), text: c(0x5A2A41), sub: c(0x8F5570),
                               der: c(0x2F6FDC), die: c(0xE0357C), das: c(0x148060), verb: c(0x8050C4), pixel: false)
        }
    }

    private static func c(_ h: UInt32) -> Color {
        Color(.sRGB, red: Double((h >> 16) & 255) / 255, green: Double((h >> 8) & 255) / 255, blue: Double(h & 255) / 255)
    }

    func color(_ article: String?) -> Color {
        switch article { case "der": der; case "die": die; case "das": das; default: verb }
    }

    func font(_ size: CGFloat, _ weight: Font.Weight) -> Font {
        pixel ? .custom("VT323", fixedSize: size * 1.25) : .system(size: size, weight: weight, design: .rounded)
    }
}
