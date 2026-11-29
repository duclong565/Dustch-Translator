import SwiftUI
import AppKit

struct Theme {
    let bgTop: Color
    let bgBottom: Color
    let card: Color
    let border: Color
    let accent: Color
    let accentSoft: Color
    let text: Color
    let subtext: Color
    let der: Color
    let die: Color
    let das: Color
    let scheme: ColorScheme

    static let milk = Theme(
        bgTop: Color(hex: 0xFFF6FA),
        bgBottom: Color(hex: 0xFFE2EE),
        card: Color.white.opacity(0.72),
        border: Color(hex: 0xFFC4DA),
        accent: Color(hex: 0xFF5C9A),
        accentSoft: Color(hex: 0xFFD8E8),
        text: Color(hex: 0x5A2A41),
        subtext: Color(hex: 0xA2647F),
        der: Color(hex: 0x5B9BFF),
        die: Color(hex: 0xFF5C9A),
        das: Color(hex: 0x2FBF8F),
        scheme: .light
    )

    static let night = Theme(
        bgTop: Color(hex: 0x2E1A29),
        bgBottom: Color(hex: 0x3D1F36),
        card: Color.white.opacity(0.07),
        border: Color(hex: 0x6E3659),
        accent: Color(hex: 0xFF8DBA),
        accentSoft: Color(hex: 0x5C2A47),
        text: Color(hex: 0xFFE8F1),
        subtext: Color(hex: 0xDDA6BF),
        der: Color(hex: 0x8DBDFF),
        die: Color(hex: 0xFF8DBA),
        das: Color(hex: 0x6FE0B8),
        scheme: .dark
    )

    var background: LinearGradient {
        LinearGradient(colors: [bgTop, bgBottom], startPoint: .top, endPoint: .bottom)
    }

    func articleColor(_ article: String) -> Color {
        switch article {
        case "der": return der
        case "die": return die
        case "das": return das
        default: return accent
        }
    }
}

extension Color {
    init(hex: UInt32, alpha: Double = 1) {
        self.init(.sRGB,
                  red: Double((hex >> 16) & 0xFF) / 255,
                  green: Double((hex >> 8) & 0xFF) / 255,
                  blue: Double(hex & 0xFF) / 255,
                  opacity: alpha)
    }
}

extension NSColor {
    static let vorleserPink = NSColor(srgbRed: 1.0, green: 0.36, blue: 0.60, alpha: 1)
}

/// Small rounded pill used for tags (part of speech, article…)
struct Pill: View {
    let text: String
    let color: Color
    var filled = false
    var body: some View {
        Text(text)
            .font(.system(size: 11, weight: .bold, design: .rounded))
            .padding(.horizontal, 8)
            .padding(.vertical, 3)
            .foregroundStyle(filled ? Color.white : color)
            .background(Capsule().fill(filled ? color : color.opacity(0.15)))
    }
}

/// Round icon button in the pink style.
struct CuteIconButton: View {
    let symbol: String
    let help: String
    var active = false
    var animate = false
    let action: () -> Void
    @ObservedObject private var settings = AppSettings.shared

    var body: some View {
        let t = settings.palette
        Button(action: action) {
            Image(systemName: symbol)
                .font(.system(size: 13, weight: .semibold))
                .symbolEffect(.variableColor.iterative, isActive: animate)
                .frame(width: 28, height: 28)
                .foregroundStyle(active ? Color.white : t.accent)
                .background(Circle().fill(active ? t.accent : t.accentSoft))
                .contentShape(Circle())
        }
        .buttonStyle(.plain)
        .help(help)
    }
}

struct BouncingHearts: View {
    @ObservedObject private var settings = AppSettings.shared
    var body: some View {
        HStack(spacing: 4) {
            ForEach(0..<3) { i in
                Image(systemName: "heart.fill")
                    .font(.system(size: 9))
                    .foregroundStyle(settings.palette.accent.opacity(1 - Double(i) * 0.25))
                    .symbolEffect(.bounce.up.byLayer, options: .repeating.speed(0.8 + Double(i) * 0.2))
            }
        }
    }
}
