import AppKit
import CoreText
import SwiftUI

// MARK: - Fonts (VT323 + Tiny5, both OFL, both cover Vietnamese + German)

enum PixelFonts {
    static func register() {
        let fm = FileManager.default
        var dirs: [URL] = []
        if let r = Bundle.main.resourceURL { dirs.append(r.appendingPathComponent("Fonts")) }
        dirs.append(URL(fileURLWithPath: fm.currentDirectoryPath).appendingPathComponent("Resources/Fonts"))
        for dir in dirs {
            guard let files = try? fm.contentsOfDirectory(at: dir, includingPropertiesForKeys: nil) else { continue }
            var n = 0
            for f in files where f.pathExtension == "ttf" {
                if CTFontManagerRegisterFontsForURL(f as CFURL, .process, nil) { n += 1 }
            }
            vlog.notice("pixel fonts: registered \(n, privacy: .public) from \(dir.path, privacy: .public)")
            if n > 0 { return }
        }
    }
}

/// Font choice per theme: system rounded normally, pixel fonts in the Pixel theme.
struct UIStyle {
    let pixel: Bool

    func font(_ size: CGFloat, _ weight: Font.Weight = .regular) -> Font {
        guard pixel else { return .system(size: size, weight: weight, design: .rounded) }
        return .custom("VT323", size: max(15, (size * (size >= 18 ? 1.5 : 1.42)).rounded())) // VT323 runs small; ≥15 keeps diacritics legible
    }

    /// Section titles / labels.
    func label(_ size: CGFloat) -> Font {
        pixel ? .custom("VT323", size: (size * 1.6).rounded()) : .system(size: size, weight: .heavy, design: .rounded)
    }
}

// MARK: - Shapes

/// Rectangle with 2-step "staircase" corners — the classic pixel-art rounded box.
struct PixelRect: Shape {
    var px: CGFloat = 2
    func path(in r: CGRect) -> Path {
        let s = px
        var p = Path()
        p.move(to: CGPoint(x: r.minX + 2 * s, y: r.minY))
        p.addLine(to: CGPoint(x: r.maxX - 2 * s, y: r.minY))
        p.addLine(to: CGPoint(x: r.maxX - 2 * s, y: r.minY + s))
        p.addLine(to: CGPoint(x: r.maxX - s, y: r.minY + s))
        p.addLine(to: CGPoint(x: r.maxX - s, y: r.minY + 2 * s))
        p.addLine(to: CGPoint(x: r.maxX, y: r.minY + 2 * s))
        p.addLine(to: CGPoint(x: r.maxX, y: r.maxY - 2 * s))
        p.addLine(to: CGPoint(x: r.maxX - s, y: r.maxY - 2 * s))
        p.addLine(to: CGPoint(x: r.maxX - s, y: r.maxY - s))
        p.addLine(to: CGPoint(x: r.maxX - 2 * s, y: r.maxY - s))
        p.addLine(to: CGPoint(x: r.maxX - 2 * s, y: r.maxY))
        p.addLine(to: CGPoint(x: r.minX + 2 * s, y: r.maxY))
        p.addLine(to: CGPoint(x: r.minX + 2 * s, y: r.maxY - s))
        p.addLine(to: CGPoint(x: r.minX + s, y: r.maxY - s))
        p.addLine(to: CGPoint(x: r.minX + s, y: r.maxY - 2 * s))
        p.addLine(to: CGPoint(x: r.minX, y: r.maxY - 2 * s))
        p.addLine(to: CGPoint(x: r.minX, y: r.minY + 2 * s))
        p.addLine(to: CGPoint(x: r.minX + s, y: r.minY + 2 * s))
        p.addLine(to: CGPoint(x: r.minX + s, y: r.minY + s))
        p.addLine(to: CGPoint(x: r.minX + 2 * s, y: r.minY + s))
        p.closeSubpath()
        return p
    }
}

/// Outlined pixel box with optional Win95 bevel and hard drop shadow.
struct PixelBox: View {
    var fill: Color
    var border: Color
    var px: CGFloat = 2
    var bevel = false
    var shadow = true
    var pressed = false

    var body: some View {
        ZStack {
            if shadow && !pressed {
                PixelRect(px: px).fill(border.opacity(0.22)).offset(x: px * 1.5, y: px * 1.5)
            }
            PixelRect(px: px).fill(border)
            PixelRect(px: px).fill(fill).padding(px)
            if bevel {
                GeometryReader { g in
                    let w = g.size.width, h = g.size.height, s = px
                    let light = Color.white.opacity(pressed ? 0.15 : 0.75)
                    let dark = border.opacity(pressed ? 0.05 : 0.28)
                    Path { p in
                        p.addRect(CGRect(x: 2 * s, y: s, width: w - 4 * s, height: s))       // top
                        p.addRect(CGRect(x: s, y: 2 * s, width: s, height: h - 4 * s))       // left
                    }.fill(pressed ? dark : light)
                    Path { p in
                        p.addRect(CGRect(x: 2 * s, y: h - 2 * s, width: w - 4 * s, height: s)) // bottom
                        p.addRect(CGRect(x: w - 2 * s, y: 2 * s, width: s, height: h - 4 * s)) // right
                    }.fill(pressed ? light : dark)
                }
            }
        }
    }
}

// MARK: - Sprites

/// Tiny pixel-art bitmap. "." = transparent; other characters map to palette colors.
/// With `outline`, a 1-px outline is drawn automatically around the shape.
struct Sprite {
    let rows: [String]
    var outline = true
    var w: Int { rows.map(\.count).max() ?? 0 }
    var h: Int { rows.count }

    static let heart = Sprite(rows: [
        ".PP.PP.",
        "PWPPPPP",
        "PPPPPPP",
        ".PPPPP.",
        "..PPP..",
        "...P...",
    ])
    static let sparkle = Sprite(rows: [
        "..S..",
        "..S..",
        "SSWSS",
        "..S..",
        "..S..",
    ], outline: false)
    static let twinkle = Sprite(rows: [".S.", "SWS", ".S."], outline: false)
    static let flower = Sprite(rows: [
        "..W.W..",
        ".WWWWW.",
        "WWWYWWW",
        ".WYYYW.",
        "WWWYWWW",
        ".WWWWW.",
        "..W.W..",
    ])
    static let cloud = Sprite(rows: [
        "....CCC.....",
        "..CCCCCCC...",
        ".CCCCCCCCCC.",
        "CCCCCCCCCCCC",
        ".LLLLLLLLLL.",
    ])
    static let strawberry = Sprite(rows: [
        "..G.G..",
        ".GGGGG.",
        "RRRGRRR",
        "RYRRRYR",
        "RRRYRRR",
        ".RYRRR.",
        "..RRR..",
    ])
    /// Original mascot: "Lese-Häschen", the little reading bunny.
    static let bunny = Sprite(rows: [
        ".WP.....PW.",
        ".WP.....PW.",
        ".WP.....PW.",
        ".WWW...WWW.",
        "WWWWWWWWWWW",
        "WWKWWWWWKWW",
        "WBWWWDWWWBW",
        "WWWWWWWWWWW",
        ".WWWWWWWWW.",
        "..WW...WW..",
    ])
    /// Speech-bubble tail (row 0 sits on the bubble's bottom border).
    static let tailLeft = Sprite(rows: [
        "OFFFFFO",
        "OFFFFO.",
        "OFFFO..",
        "OFFO...",
        "OFO....",
        "OO.....",
    ], outline: false)
    static let tailRight = Sprite(rows: tailLeft.rows.map { String($0.reversed()) }, outline: false)

    // UI icons ("I" = icon color)
    static let speaker = Sprite(rows: [
        "...I......",
        "..II...I..",
        "IIII.I..I.",
        "IIII.I..I.",
        "..II...I..",
        "...I......",
    ], outline: false)
    static let turtle = Sprite(rows: [
        "...III....",
        "..IIIII.II",
        ".IIIIIIIII",
        "..I..I....",
    ], outline: false)
    static let heartLine = Sprite(rows: [
        ".II.II.",
        "I..I..I",
        "I.....I",
        ".I...I.",
        "..I.I..",
        "...I...",
    ], outline: false)
    static let heartFull = Sprite(rows: [
        ".II.II.",
        "IIIIIII",
        "IIIIIII",
        ".IIIII.",
        "..III..",
        "...I...",
    ], outline: false)
    static let pin = Sprite(rows: [
        ".IIIII.",
        "..III..",
        "..III..",
        "IIIIIII",
        "...I...",
        "...I...",
    ], outline: false)
    static let close = Sprite(rows: [
        "I....I",
        ".I..I.",
        "..II..",
        "..II..",
        ".I..I.",
        "I....I",
    ], outline: false)
    static let minimize = Sprite(rows: ["......", "......", "......", "......", "IIIIII", "IIIIII"], outline: false)
    static let restore = Sprite(rows: ["IIIIII", "I....I", "I....I", "I....I", "IIIIII"], outline: false)
    static let back = Sprite(rows: [
        "..I...",
        ".II...",
        "IIIIII",
        ".II...",
        "..I...",
    ], outline: false)

    static func icon(for symbol: String) -> Sprite? {
        switch symbol {
        case "speaker.wave.2.fill", "speaker.wave.1": return .speaker
        case "tortoise.fill": return .turtle
        case "heart": return .heartLine
        case "heart.fill": return .heartFull
        case "pin", "pin.fill": return .pin
        case "xmark": return .close
        case "chevron.left": return .back
        default: return nil
        }
    }
}

extension Theme {
    /// Colors for sprite characters.
    func spritePalette(icon: Color? = nil, fill: Color? = nil) -> [Character: Color] {
        [
            "W": .white, "P": accent, "D": Color(hex: 0xC94F86), "K": outline, "Y": Color(hex: 0xF7D774),
            "G": Color(hex: 0x7BC77E), "R": Color(hex: 0xF25C78), "S": sparkle, "L": Color(hex: 0xE3D6FA),
            "C": .white, "B": Color(hex: 0xFFA3C8), "O": outline, "F": fill ?? card, "I": icon ?? outline,
        ]
    }
}

struct PixelSprite: View {
    let sprite: Sprite
    var scale: CGFloat = 2
    var palette: [Character: Color]
    var outlineColor: Color

    var body: some View {
        let o = sprite.outline ? 1 : 0
        let grid = sprite.rows.map { Array($0) }
        Canvas { ctx, _ in
            func filled(_ x: Int, _ y: Int) -> Bool {
                y >= 0 && y < grid.count && x >= 0 && x < grid[y].count && grid[y][x] != "."
            }
            for y in -o..<(grid.count + o) {
                for x in -o..<(sprite.w + o) {
                    var c: Color?
                    if filled(x, y) { c = palette[grid[y][x]] }
                    else if o == 1, filled(x - 1, y) || filled(x + 1, y) || filled(x, y - 1) || filled(x, y + 1) { c = outlineColor }
                    if let c {
                        ctx.fill(Path(CGRect(x: CGFloat(x + o) * scale, y: CGFloat(y + o) * scale, width: scale, height: scale)),
                                 with: .color(c))
                    }
                }
            }
        }
        .frame(width: CGFloat(sprite.w + 2 * o) * scale, height: CGFloat(sprite.h + 2 * o) * scale)
        .allowsHitTesting(false)
    }
}

extension Theme {
    func sprite(_ s: Sprite, scale: CGFloat = 2, icon: Color? = nil, fill: Color? = nil, outline: Color? = nil) -> PixelSprite {
        PixelSprite(sprite: s, scale: scale, palette: spritePalette(icon: icon, fill: fill), outlineColor: outline ?? self.outline)
    }
}

// MARK: - Backgrounds & decorations

/// Soft pink/lavender checkerboard with a few scattered sparkles.
struct CheckerBackground: View {
    let t: Theme
    var cell: CGFloat = 10

    var body: some View {
        Canvas { ctx, size in
            let cols = Int(size.width / cell) + 1, rows = Int(size.height / cell) + 1
            ctx.fill(Path(CGRect(origin: .zero, size: size)), with: .color(t.checkerA))
            for r in 0..<rows {
                for c in 0..<cols where (r + c) % 2 == 0 {
                    ctx.fill(Path(CGRect(x: CGFloat(c) * cell, y: CGFloat(r) * cell, width: cell, height: cell)),
                             with: .color(t.checkerB.opacity(0.55)))
                }
            }
            // deterministic "random" dots
            var seed: UInt64 = 0x5EED
            for _ in 0..<Int(size.width * size.height / 2600) {
                seed = seed &* 6364136223846793005 &+ 1442695040888963407
                let x = CGFloat(seed % UInt64(max(1, Int(size.width)))), y = CGFloat((seed >> 20) % UInt64(max(1, Int(size.height))))
                let s: CGFloat = 2
                ctx.fill(Path(CGRect(x: x.rounded(), y: y.rounded(), width: s, height: s)), with: .color(t.sparkle.opacity(0.45)))
            }
        }
    }
}

/// Sparkles that twinkle on and off (cheap: one redraw every 0.7 s).
struct Twinkles: View {
    let t: Theme
    let points: [(CGFloat, CGFloat, Bool)] // unit x, unit y, big?

    var body: some View {
        TimelineView(.periodic(from: .now, by: 0.7)) { ctx in
            let tick = Int(ctx.date.timeIntervalSinceReferenceDate / 0.7)
            GeometryReader { g in
                ForEach(Array(points.enumerated()), id: \.offset) { i, p in
                    t.sprite(p.2 ? .sparkle : .twinkle)
                        .opacity((tick + i) % 3 == 0 ? 0.25 : 1)
                        .position(x: p.0 * g.size.width, y: p.1 * g.size.height)
                }
            }
        }
        .allowsHitTesting(false)
    }
}

/// Loading bar made of blocks: ▮▮▮▯▯
struct PixelProgress: View {
    let t: Theme
    var body: some View {
        TimelineView(.periodic(from: .now, by: 0.15)) { ctx in
            let n = Int(ctx.date.timeIntervalSinceReferenceDate / 0.15) % 9
            HStack(spacing: 2) {
                ForEach(0..<8, id: \.self) { i in
                    Rectangle().fill(i < n ? t.accent : t.accentSoft).frame(width: 6, height: 8)
                }
            }
            .padding(2)
            .background(Rectangle().stroke(t.outline, lineWidth: 1))
        }
    }
}

// MARK: - Window chrome ("vorleser.exe")

struct PixelTitleButton: View {
    let t: Theme
    let sprite: Sprite
    var active = false
    let help: String
    let action: () -> Void
    @State private var down = false

    var body: some View {
        Button(action: action) {
            t.sprite(sprite, scale: 1.5, icon: active ? .white : t.outline)
                .frame(width: 20, height: 18)
                .background(PixelBox(fill: active ? t.accent : t.accentSoft, border: t.outline, px: 1.5, bevel: true,
                                     shadow: false, pressed: down))
                .offset(y: down ? 1 : 0)
        }
        .buttonStyle(PressTracking(down: $down))
        .help(help)
    }
}

/// Tracks the pressed state so pixel buttons can "sink" when clicked.
struct PressTracking: ButtonStyle {
    @Binding var down: Bool
    func makeBody(configuration: Configuration) -> some View {
        configuration.label
            .onChange(of: configuration.isPressed) { _, p in down = p }
    }
}

struct PixelWindow<Content: View>: View {
    let t: Theme
    var title = "vorleser.exe"
    var minimized: Bool? = nil
    var onMinimize: (() -> Void)? = nil
    var pinned: Bool? = nil
    var onPin: (() -> Void)? = nil
    var onClose: (() -> Void)? = nil
    @ViewBuilder var content: Content

    var body: some View {
        VStack(spacing: 0) {
            HStack(spacing: 6) {
                t.sprite(.heart, scale: 1.5)
                Text(title)
                    .font(.custom("Tiny5", size: 13))
                    .foregroundStyle(t.outline)
                Spacer(minLength: 4)
                if let onMinimize {
                    PixelTitleButton(t: t, sprite: minimized == true ? .restore : .minimize,
                                     help: minimized == true ? "Mở rộng" : "Thu gọn", action: onMinimize)
                }
                if let onPin {
                    PixelTitleButton(t: t, sprite: .pin, active: pinned == true, help: "Ghim panel", action: onPin)
                }
                if let onClose {
                    PixelTitleButton(t: t, sprite: .close, help: "Đóng (Esc)", action: onClose)
                }
            }
            .padding(.horizontal, 8)
            .frame(height: 28)
            .background(
                ZStack(alignment: .top) {
                    t.titleBar
                    Rectangle().fill(Color.white.opacity(0.55)).frame(height: 2)
                }
            )
            Rectangle().fill(t.outline).frame(height: 2)
            content
                .background(CheckerBackground(t: t))
        }
        .clipShape(PixelRect(px: 2))
        .padding(2)
        .background(PixelRect(px: 2).fill(t.outline))
        .background(PixelRect(px: 2).fill(t.outline.opacity(0.2)).offset(x: 4, y: 4))
        // little friends on the frame
        .overlay(alignment: .topTrailing) {
            HStack(alignment: .top, spacing: 2) {
                t.sprite(.twinkle, scale: 2).offset(y: 8)
                t.sprite(.sparkle, scale: 2.5)
            }
            .offset(x: 7, y: -9)
        }
        .overlay(alignment: .topLeading) {
            t.sprite(.cloud, scale: 2, outline: Color(hex: 0xC9B8E8)).offset(x: -12, y: -12)
        }
        .overlay(alignment: .bottomLeading) {
            HStack(alignment: .bottom, spacing: -3) {
                t.sprite(.flower, scale: 2.5)
                t.sprite(.heart, scale: 2).offset(y: -8)
            }
            .offset(x: -11, y: 11)
        }
        .overlay(alignment: .bottomTrailing) { t.sprite(.strawberry, scale: 2.5).offset(x: 8, y: 9) }
        .padding(EdgeInsets(top: 14, leading: 13, bottom: 14, trailing: 13))
    }
}

// MARK: - Themed building blocks used across the app

enum TailSide { case left, right }

extension View {
    /// Card background: rounded in the soft themes, outlined pixel box (+ optional speech tail) in Pixel.
    @ViewBuilder
    func themedCard(_ t: Theme, fill: Color, tail: TailSide? = nil) -> some View {
        if t.isPixel {
            self
                .background(PixelBox(fill: fill, border: t.outline, px: 2, shadow: true))
                .overlay(alignment: tail == .right ? .bottomTrailing : .bottomLeading) {
                    if let tail {
                        t.sprite(tail == .left ? .tailLeft : .tailRight, fill: fill)
                            .offset(x: tail == .left ? 14 : -14, y: 10)
                    }
                }
                .padding(.bottom, tail == nil ? 0 : 10)
        } else {
            self.background(RoundedRectangle(cornerRadius: 14, style: .continuous).fill(fill))
        }
    }

    /// Chip/capsule background.
    @ViewBuilder
    func themedChip(_ t: Theme, fill: Color, stroke: Color? = nil) -> some View {
        if t.isPixel {
            self.background(PixelBox(fill: fill, border: stroke ?? t.outline, px: 1.5, shadow: false))
        } else {
            self
                .background(Capsule().fill(fill))
                .overlay { if let stroke { Capsule().strokeBorder(stroke, lineWidth: 1) } }
        }
    }
}

extension NSImage {
    /// Menu-bar icon for the Pixel theme.
    @MainActor static func pixelHeart(_ t: Theme) -> NSImage? {
        let r = ImageRenderer(content: t.sprite(.heart, scale: 2).padding(1))
        r.scale = 2
        return r.nsImage
    }
}

/// Bevelled pixel push button for regular `Button`s in the Pixel theme.
struct PixelPushButtonStyle: ButtonStyle {
    let t: Theme
    var prominent = false
    func makeBody(configuration: Configuration) -> some View {
        configuration.label
            .font(.custom("VT323", size: 19))
            .foregroundStyle(prominent ? Color.white : t.outline)
            .padding(.horizontal, 12).padding(.vertical, 3)
            .background(PixelBox(fill: prominent ? t.accent : t.accentSoft, border: t.outline, px: 2, bevel: true,
                                 shadow: !configuration.isPressed, pressed: configuration.isPressed))
            .offset(y: configuration.isPressed ? 1 : 0)
    }
}

/// Soft pink capsule button for the Hồng sữa / Hồng đêm themes (instead of grey system buttons).
struct SoftButtonStyle: ButtonStyle {
    let t: Theme
    var prominent = false
    func makeBody(configuration: Configuration) -> some View {
        configuration.label
            .font(.system(size: 12.5, weight: .bold, design: .rounded))
            .foregroundStyle(prominent ? (t.scheme == .dark ? t.bgTop : Color.white) : t.accent)
            .padding(.horizontal, 14).padding(.vertical, 6)
            .background(Capsule().fill((prominent ? t.accent : t.accentSoft).opacity(configuration.isPressed ? 0.6 : 1)))
            .scaleEffect(configuration.isPressed ? 0.97 : 1)
    }
}

extension View {
    /// Theme-styled push buttons (pixel bevel or soft pink capsule).
    @ViewBuilder
    func pixelButtons(_ t: Theme, prominent: Bool = false) -> some View {
        if t.isPixel { self.buttonStyle(PixelPushButtonStyle(t: t, prominent: prominent)) }
        else { self.buttonStyle(SoftButtonStyle(t: t, prominent: prominent)) }
    }
}
