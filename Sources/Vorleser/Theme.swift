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
    var isPixel = false
    /// Pixel theme only: hard outline, title bar, checkerboard, sparkle tint.
    var outline: Color = .clear
    var titleBar: Color = .clear
    var checkerA: Color = .clear
    var checkerB: Color = .clear
    var sparkle: Color = .clear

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

    static let pixel = Theme(
        bgTop: Color(hex: 0xFFF3F8),
        bgBottom: Color(hex: 0xFCE4F0),
        card: Color(hex: 0xFFFBFD),
        border: Color(hex: 0x8E4A6B),
        accent: Color(hex: 0xF26CA7),
        accentSoft: Color(hex: 0xFFD3E6),
        text: Color(hex: 0x5B2343),
        subtext: Color(hex: 0x9A6582),
        der: Color(hex: 0x6C8CFF),
        die: Color(hex: 0xF26CA7),
        das: Color(hex: 0x2DB88A),
        scheme: .light,
        isPixel: true,
        outline: Color(hex: 0x6B2F4F),
        titleBar: Color(hex: 0xF9B4D2),
        checkerA: Color(hex: 0xFDEAF3),
        checkerB: Color(hex: 0xF3E6FB),
        sparkle: Color(hex: 0xC9A7F5)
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

/// Small pill used for tags (part of speech, article…).
struct Pill: View {
    let text: String
    let color: Color
    var filled = false
    @ObservedObject private var settings = AppSettings.shared

    var body: some View {
        let t = settings.palette
        if t.isPixel {
            Text(text)
                .font(.custom("VT323", size: 17))
                .padding(.horizontal, 7)
                .padding(.top, 3)       // room for Vietnamese diacritics above the cap height
                .padding(.bottom, 1)
                .foregroundStyle(filled ? Color.white : color)
                .themedChip(t, fill: filled ? color : t.card, stroke: filled ? t.outline : color)
        } else {
            Text(text)
                .font(.system(size: 11, weight: .bold, design: .rounded))
                .padding(.horizontal, 8)
                .padding(.vertical, 3)
                .foregroundStyle(filled ? Color.white : color)
                .background(Capsule().fill(filled ? color : color.opacity(0.15)))
        }
    }
}

/// Icon button: soft circle normally, bevelled pixel button with a sprite icon in the Pixel theme.
struct CuteIconButton: View {
    let symbol: String
    let help: String
    var active = false
    var animate = false
    let action: () -> Void
    @ObservedObject private var settings = AppSettings.shared
    @State private var down = false

    var body: some View {
        let t = settings.palette
        if t.isPixel {
            Button(action: action) {
                Group {
                    if let sprite = Sprite.icon(for: symbol) {
                        t.sprite(sprite, scale: 2, icon: active ? .white : t.outline)
                            .opacity(animate ? 0.75 : 1)
                    } else {
                        Image(systemName: symbol).font(.system(size: 12, weight: .bold)).foregroundStyle(t.outline)
                    }
                }
                .frame(width: 28, height: 26)
                .background(PixelBox(fill: active ? t.accent : t.accentSoft, border: t.outline, px: 2, bevel: true,
                                     shadow: !down, pressed: down))
                .offset(y: down ? 1 : 0)
                .contentShape(Rectangle())
            }
            .buttonStyle(PressTracking(down: $down))
            .help(help)
        } else {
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
}

/// Loading indicator: bouncing hearts, or a block progress bar in the Pixel theme.
struct BouncingHearts: View {
    @ObservedObject private var settings = AppSettings.shared
    var body: some View {
        let t = settings.palette
        if t.isPixel {
            PixelProgress(t: t)
        } else {
            HStack(spacing: 4) {
                ForEach(0..<3) { i in
                    Image(systemName: "heart.fill")
                        .font(.system(size: 9))
                        .foregroundStyle(t.accent.opacity(1 - Double(i) * 0.25))
                        .symbolEffect(.bounce.up.byLayer, options: .repeating.speed(0.8 + Double(i) * 0.2))
                }
            }
        }
    }
}
