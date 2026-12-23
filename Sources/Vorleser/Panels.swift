import AppKit
import Combine
import SwiftUI

/// Borderless floating panel that never steals focus from the app you're reading in.
final class FloatingPanel: NSPanel {
    init() {
        super.init(contentRect: NSRect(x: 0, y: 0, width: 100, height: 100),
                   styleMask: [.borderless, .nonactivatingPanel],
                   backing: .buffered, defer: false)
        isFloatingPanel = true
        level = .popUpMenu
        backgroundColor = .clear
        isOpaque = false
        hasShadow = true
        hidesOnDeactivate = false
        becomesKeyOnlyIfNeeded = true
        isMovableByWindowBackground = true
        isReleasedWhenClosed = false
        collectionBehavior = [.canJoinAllSpaces, .fullScreenAuxiliary, .transient, .ignoresCycle]
        animationBehavior = .utilityWindow
    }
    override var canBecomeKey: Bool { true }
    override var canBecomeMain: Bool { false }
}

/// Hosting view that reacts to the very first click (panel isn't key).
final class FirstMouseHostingView<Content: View>: NSHostingView<Content> {
    override func acceptsFirstMouse(for event: NSEvent?) -> Bool { true }
}

/// Height cap for the real panel (the off-screen measurer never gets one, so it reports the natural size).
final class PanelLayout: ObservableObject {
    @Published var maxHeight: CGFloat?
}

@MainActor
final class LookupPanelController {
    private let layout = PanelLayout()
    private var relayoutScheduled = false
    /// Where to show the panel once the lookup has settled (nil = already shown).
    private var pendingPoint: NSPoint?
    private var pendingKeep = false
    private var revealWork: DispatchWorkItem?
    private var layoutCheck: DispatchWorkItem?
    let model: LookupModel
    private let panel = FloatingPanel()
    private var hosting: FirstMouseHostingView<LookupView>!
    private var cancellables = Set<AnyCancellable>()
    private var growsUp = false
    /// Off-screen controller used only to measure the SwiftUI content (the panel's own hosting view
    /// has sizingOptions = [] so it never resizes the window behind our back, which makes its fittingSize 0).
    private lazy var measurer = NSHostingController(rootView: LookupView(model: model, layout: PanelLayout(), onClose: {}))

    private func measure() -> NSSize {
        let s = measurer.sizeThatFits(in: NSSize(width: 370, height: 4000))
        return NSSize(width: ceil(s.width), height: ceil(s.height))
    } // panel placed above the cursor → keep bottom edge fixed

    var isVisible: Bool { panel.isVisible }

    init(model: LookupModel) {
        self.model = model
        hosting = FirstMouseHostingView(rootView: LookupView(model: model, layout: layout, onClose: { [weak self] in self?.hide() }))
        hosting.sizingOptions = []
        panel.contentView = hosting

        // Many @Published changes arrive in bursts (translation, dictionary, AI, glosses):
        // measure once per run-loop pass instead of once per change.
        let relayout: () -> Void = { [weak self] in
            guard let self, !self.relayoutScheduled else { return }
            self.relayoutScheduled = true
            DispatchQueue.main.async {
                self.relayoutScheduled = false
                if self.pendingPoint != nil {
                    if self.model.isSettled { self.reveal() }
                } else {
                    self.relayout()
                }
            }
        }
        model.objectWillChange.sink { _ in relayout() }.store(in: &cancellables)
        AppSettings.shared.objectWillChange.sink { _ in relayout() }.store(in: &cancellables)
        VocabStore.shared.objectWillChange.sink { _ in relayout() }.store(in: &cancellables)
    }

    /// Natural size, capped to the screen (long texts scroll inside the panel instead).
    private func fittedSize(in vf: NSRect) -> NSSize {
        var size = measure()
        let limit = vf.height - 16
        if size.height > limit {
            size.height = limit
            if layout.maxHeight != limit { layout.maxHeight = limit }
        } else if layout.maxHeight != nil {
            layout.maxHeight = nil
        }
        return size
    }

    /// Waits until the lookup has settled (max ~1 s) so the panel appears once, at its final size.
    func show(near point: NSPoint, keepPosition: Bool = false) {
        pendingPoint = point
        pendingKeep = keepPosition
        revealWork?.cancel()
        if model.isSettled { reveal(); return }
        let w = DispatchWorkItem { [weak self] in self?.reveal() }
        revealWork = w
        DispatchQueue.main.asyncAfter(deadline: .now() + 0.45, execute: w)
    }

    private func reveal() {
        guard let point = pendingPoint else { return }
        pendingPoint = nil
        revealWork?.cancel()
        present(near: point, keepPosition: pendingKeep)
    }

    private func present(near point: NSPoint, keepPosition: Bool) {
        panel.hasShadow = !AppSettings.shared.palette.isPixel // Pixel draws its own hard shadow
        if keepPosition, panel.isVisible { relayout(); return } // pinned: stay where the user put it
        let screen = NSScreen.screens.first { $0.frame.contains(point) } ?? NSScreen.main
        let vf = screen?.visibleFrame ?? NSRect(x: 0, y: 0, width: 1440, height: 900)
        let size = fittedSize(in: vf)

        var origin = NSPoint(x: point.x - 30, y: point.y - 22 - size.height)
        growsUp = false
        if origin.y < vf.minY + 8 { // not enough room below → show above the cursor
            origin.y = point.y + 22
            growsUp = true
        }
        origin.x = min(max(origin.x, vf.minX + 8), vf.maxX - size.width - 8)
        origin.y = min(max(origin.y, vf.minY + 8), vf.maxY - size.height - 8)

        panel.setFrame(NSRect(origin: origin, size: size), display: true)
        panel.alphaValue = 0
        panel.orderFrontRegardless()
        NSAnimationContext.runAnimationGroup { ctx in
            ctx.duration = 0.14
            panel.animator().alphaValue = 1
        }
        vlog.notice("panel show at=\(NSStringFromPoint(point), privacy: .public) frame=\(NSStringFromRect(self.panel.frame), privacy: .public) size=\(NSStringFromSize(size), privacy: .public) visible=\(self.panel.isVisible, privacy: .public) screen=\(NSStringFromRect(vf), privacy: .public)")
    }

    func hide() {
        pendingPoint = nil
        revealWork?.cancel()
        guard panel.isVisible else { return }
        model.pinned = false
        NSAnimationContext.runAnimationGroup({ ctx in
            ctx.duration = 0.1
            panel.animator().alphaValue = 0
        }, completionHandler: { [weak self] in
            self?.panel.orderOut(nil)
        })
    }

    /// Click somewhere else → close (unless pinned).
    func handleOutsideClick(_ p: NSPoint) {
        guard panel.isVisible, !model.pinned, !panel.frame.contains(p) else { return }
        hide()
    }

    private func relayout() {
        guard panel.isVisible else { return }
        let vf = panel.screen?.visibleFrame ?? NSScreen.main?.visibleFrame ?? .zero
        let size = fittedSize(in: vf)
        var f = panel.frame
        if ProcessInfo.processInfo.arguments.contains("--check-layout") {
            vlog.notice("relayout measured=\(NSStringFromSize(size), privacy: .public) frame=\(NSStringFromRect(f), privacy: .public)")
        }
        guard abs(f.size.height - size.height) > 0.5 || abs(f.size.width - size.width) > 0.5 else { return }
        if !growsUp { f.origin.y = f.maxY - size.height }
        f.size = size
        if f.minY < vf.minY + 8 { f.origin.y = vf.minY + 8 }
        if f.maxY > vf.maxY - 8 { f.origin.y = vf.maxY - 8 - f.height }
        // No animated resize: reading `frame` mid-animation returns an in-between size, which made
        // rapid changes (switching 🇻🇳/🇬🇧) settle on a frame smaller than the content — clipped, square corners.
        panel.setFrame(f, display: true, animate: false)
        panel.invalidateShadow()
        scheduleLayoutCheck()
    }

    /// Safety net: re-measure shortly after a resize and fix any drift between content and frame.
    private func scheduleLayoutCheck() {
        layoutCheck?.cancel()
        let w = DispatchWorkItem { [weak self] in
            guard let self, self.panel.isVisible else { return }
            let want = self.measure(), have = self.panel.frame.size
            let ok = abs(want.height - have.height) <= 1 || self.layout.maxHeight != nil
            if ProcessInfo.processInfo.arguments.contains("--check-layout") {
                vlog.notice("layout check want=\(NSStringFromSize(want), privacy: .public) have=\(NSStringFromSize(have), privacy: .public) \(ok ? "ok" : "MISMATCH", privacy: .public)")
            }
            if !ok { self.relayout() }
        }
        layoutCheck = w
        DispatchQueue.main.asyncAfter(deadline: .now() + 0.25, execute: w)
    }
}

// MARK: - Bubble (small 🔊 / 文A buttons like the GG Translate extension)

struct BubbleView: View {
    var onSpeak: () -> Void
    var onTranslate: () -> Void
    @ObservedObject private var settings = AppSettings.shared

    var body: some View {
        let t = settings.palette
        if t.isPixel {
            HStack(spacing: 4) {
                PixelBubbleButton(t: t, help: "Đọc + dịch", action: onSpeak) { t.sprite(.speaker, scale: 2, icon: t.outline) }
                PixelBubbleButton(t: t, help: settings.target == .vi ? "Dịch sang tiếng Việt" : "Translate to English",
                                  action: onTranslate) {
                    Text("文A").font(.custom("VT323", size: 17)).foregroundStyle(t.outline)
                }
            }
            .padding(5)
            .background(PixelBox(fill: t.card, border: t.outline, px: 2, shadow: true))
            .overlay(alignment: .topTrailing) { t.sprite(.heart, scale: 1.5).offset(x: 5, y: -5) }
            .padding(7)
        } else {
            HStack(spacing: 4) {
                BubbleButton(symbol: "speaker.wave.2.fill", help: "Đọc + dịch", action: onSpeak)
                BubbleButton(symbol: "translate", help: settings.target == .vi ? "Dịch sang tiếng Việt" : "Translate to English",
                             action: onTranslate)
            }
            .padding(4)
            .background(Capsule().fill(.white.opacity(settings.theme == .night ? 0.12 : 0.85)))
            .padding(2)
        }
    }
}

private struct PixelBubbleButton<Label: View>: View {
    let t: Theme
    let help: String
    let action: () -> Void
    @ViewBuilder var label: Label
    @State private var down = false

    var body: some View {
        Button(action: action) {
            label
                .frame(width: 30, height: 26)
                .background(PixelBox(fill: t.accentSoft, border: t.outline, px: 2, bevel: true, shadow: false, pressed: down))
                .offset(y: down ? 1 : 0)
                .contentShape(Rectangle())
        }
        .buttonStyle(PressTracking(down: $down))
        .help(help)
    }
}

private struct BubbleButton: View {
    let symbol: String
    let help: String
    let action: () -> Void
    @ObservedObject private var settings = AppSettings.shared
    @State private var hover = false

    var body: some View {
        let t = settings.palette
        Button(action: action) {
            ZStack {
                Circle().fill(LinearGradient(colors: [t.accent.opacity(0.8), t.accent], startPoint: .top, endPoint: .bottom))
                Image(systemName: symbol)
                    .font(.system(size: 12, weight: .bold))
                    .foregroundStyle(.white)
            }
            .frame(width: 28, height: 28)
            .scaleEffect(hover ? 1.12 : 1)
            .animation(.spring(duration: 0.2), value: hover)
        }
        .buttonStyle(.plain)
        .onHover { hover = $0 }
        .help(help)
    }
}

@MainActor
final class BubbleController {
    private let panel = FloatingPanel()
    private var hideWork: DispatchWorkItem?

    init() {
        panel.isMovableByWindowBackground = false
        panel.hasShadow = true
    }

    func show(at p: NSPoint, onSpeak: @escaping () -> Void, onTranslate: @escaping () -> Void) {
        let view = BubbleView(
            onSpeak: { [weak self] in self?.hide(); onSpeak() },
            onTranslate: { [weak self] in self?.hide(); onTranslate() }
        )
        let hosting = FirstMouseHostingView(rootView: view)
        panel.contentView = hosting
        panel.hasShadow = !AppSettings.shared.palette.isPixel
        let size = hosting.fittingSize
        panel.setFrame(NSRect(x: p.x + 8, y: p.y + 6, width: size.width, height: size.height), display: true)
        panel.alphaValue = 1
        panel.orderFrontRegardless()
        panel.invalidateShadow()
        hideWork?.cancel()
        let w = DispatchWorkItem { [weak self] in self?.hide() }
        hideWork = w
        DispatchQueue.main.asyncAfter(deadline: .now() + 5, execute: w)
    }

    /// A small explanation instead of silence ("not German?", "nothing selected"), with an optional action.
    func showHint(_ message: String, button: String? = nil, at p: NSPoint, duration: Double = 3.5,
                  action: (() -> Void)? = nil) {
        let view = HintView(message: message, button: button, action: { [weak self] in self?.hide(); action?() })
        let hosting = FirstMouseHostingView(rootView: view)
        panel.contentView = hosting
        panel.hasShadow = !AppSettings.shared.palette.isPixel
        let size = hosting.fittingSize
        let maxX = NSScreen.screens.first { NSMouseInRect(p, $0.frame, false) }?.visibleFrame.maxX ?? .infinity
        panel.setFrame(NSRect(x: min(p.x + 8, maxX - size.width), y: p.y + 6, width: size.width, height: size.height), display: true)
        panel.alphaValue = 1
        panel.orderFrontRegardless()
        panel.invalidateShadow()
        hideWork?.cancel()
        let w = DispatchWorkItem { [weak self] in self?.hide() }
        hideWork = w
        DispatchQueue.main.asyncAfter(deadline: .now() + duration, execute: w)
    }

    func hide() {
        hideWork?.cancel()
        panel.orderOut(nil)
    }

    func handleOutsideClick(_ p: NSPoint) {
        guard panel.isVisible, !panel.frame.contains(p) else { return }
        hide()
    }
}

struct HintView: View {
    let message: String
    let button: String?
    let action: () -> Void
    @ObservedObject private var settings = AppSettings.shared

    var body: some View {
        let t = settings.palette
        let ui = UIStyle(pixel: t.isPixel)
        HStack(spacing: 8) {
            Text(message)
                .font(ui.font(12, .semibold))
                .foregroundStyle(t.text)
                .fixedSize()
            if let button {
                Button(action: action) {
                    Text(button)
                        .font(ui.font(11, .bold))
                        .foregroundStyle(Color.white)
                        .padding(.horizontal, 8).padding(.vertical, 3)
                        .themedChip(t, fill: t.accent, stroke: t.isPixel ? t.outline : nil)
                }
                .buttonStyle(.plain)
            }
        }
        .padding(.horizontal, 10).padding(.vertical, 6)
        .background {
            if t.isPixel {
                PixelBox(fill: t.card, border: t.outline, px: 2, shadow: true)
            } else {
                Capsule().fill(t.bgTop.opacity(settings.theme == .night ? 0.95 : 0.97))
                    .overlay(Capsule().strokeBorder(t.border, lineWidth: 1))
            }
        }
        .padding(4)
    }
}
