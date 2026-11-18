import AppKit
import SwiftUI

/// La cara del dictador: círculo coral→ámbar, ojos que parpadean, cejas de enfado
/// y un bigote de cepillo que crece con tu voz.
final class FaceAnimator {
    enum Mode { case recording, busy, still }

    var mode: Mode = .still
    let meter: LevelMeter?
    var level: Double = 0
    private var nextBlink = Date().timeIntervalSinceReferenceDate + 2.5

    init(meter: LevelMeter? = nil) { self.meter = meter }

    static let coral = Color(red: 255 / 255, green: 94 / 255, blue: 98 / 255)
    static let amber = Color(red: 255 / 255, green: 178 / 255, blue: 64 / 255)
    static let ink = Color(red: 24 / 255, green: 22 / 255, blue: 30 / 255)
    static let recRed = Color(red: 255 / 255, green: 59 / 255, blue: 48 / 255)

    func draw(_ ctx: inout GraphicsContext, size: CGSize, time: TimeInterval, inset: CGFloat = 7) {
        let target = mode == .recording ? Double(meter?.peak ?? 0) : 0
        level += (target - level) * (target > level ? 0.55 : 0.18)   // sube rápido, baja suave
        let L = min(1, level)
        let phase = time * 10.5

        let W = size.width, H = size.height
        let cx = W / 2, cy = H / 2
        let r = min(W, H) / 2 - inset

        // cara
        let faceRect = CGRect(x: cx - r, y: cy - r, width: 2 * r, height: 2 * r)
        let face = Path(ellipseIn: faceRect)
        ctx.fill(face, with: .linearGradient(Gradient(colors: [Self.amber, Self.coral]),
                                             startPoint: CGPoint(x: cx, y: cy - r),
                                             endPoint: CGPoint(x: cx, y: cy + r)))
        ctx.stroke(face, with: .color(.black.opacity(0.18)), lineWidth: 1)

        // ojos: parpadean; al transcribir miran a los lados
        var blink = 1.0
        if mode != .still, time > nextBlink {
            blink = 0.15
            if time > nextBlink + 0.12 { nextBlink = time + 2.5 + 3 * abs(sin(time)) }
        }
        let look = mode == .busy ? sin(phase * 0.5) * r * 0.10 : 0
        let ex = r * 0.38, ey = cy - r * 0.18
        let ew = r * 0.22, eh = r * 0.27 * blink
        for sx in [-1.0, 1.0] {
            ctx.fill(Path(ellipseIn: CGRect(x: cx + sx * ex - ew / 2 + look, y: ey - eh / 2, width: ew, height: eh)),
                     with: .color(Self.ink))
            // ceja de mal genio (se arquea un poco más al gritar)
            var brow = Path()
            let lift = r * 0.06 * L
            brow.move(to: CGPoint(x: cx + sx * (ex + r * 0.20), y: ey - r * 0.36 - lift))
            brow.addLine(to: CGPoint(x: cx + sx * (ex - r * 0.17), y: ey - r * 0.22))
            ctx.stroke(brow, with: .color(Self.ink), style: StrokeStyle(lineWidth: r * 0.075, lineCap: .round))
        }

        // bigote: crece con la voz; tiembla un poco al transcribir
        let wig = mode == .busy ? sin(phase * 1.7) * r * 0.02 : 0
        let mw = r * 0.36 * (1 + 0.55 * L)
        let mh = r * 0.19 * (1 + 1.3 * L)
        let my = cy + r * 0.30 + r * 0.10 * L
        ctx.fill(Path(roundedRect: CGRect(x: cx - mw / 2 + wig, y: my - mh / 2, width: mw, height: mh),
                      cornerRadius: r * 0.04),
                 with: .color(Self.ink))

        // piloto rojo de grabación
        if mode == .recording {
            let a = 0.55 + 0.45 * sin(phase * 0.5)
            let d = r * 0.26
            ctx.fill(Path(ellipseIn: CGRect(x: cx + r * 0.62, y: cy - r * 0.62 - d, width: d, height: d)),
                     with: .color(Self.recRed.opacity(a)))
        }
    }
}

/// Cara animada (para el grabador flotante).
struct LiveFaceView: View {
    let animator: FaceAnimator

    var body: some View {
        TimelineView(.animation) { tl in
            Canvas { ctx, size in
                animator.draw(&ctx, size: size, time: tl.date.timeIntervalSinceReferenceDate)
            }
        }
    }
}

/// Cara quieta (para la ventana de ajustes).
struct StillFaceView: View {
    var body: some View {
        Canvas { ctx, size in
            FaceAnimator().draw(&ctx, size: size, time: 0, inset: 1)
        }
    }
}

// MARK: - Mini grabador flotante

@MainActor
final class RecorderHUD {
    private let panel: NSPanel
    private let animator: FaceAnimator

    init(meter: LevelMeter) {
        animator = FaceAnimator(meter: meter)
        let size: CGFloat = 76
        panel = NSPanel(contentRect: NSRect(x: 0, y: 0, width: size, height: size),
                        styleMask: [.borderless, .nonactivatingPanel], backing: .buffered, defer: false)
        panel.level = NSWindow.Level(rawValue: NSWindow.Level.floating.rawValue + 1)
        panel.isOpaque = false
        panel.backgroundColor = .clear
        panel.hasShadow = true
        panel.ignoresMouseEvents = true
        panel.hidesOnDeactivate = false
        panel.collectionBehavior = [.canJoinAllSpaces, .fullScreenAuxiliary, .stationary]
        let host = NSHostingView(rootView: LiveFaceView(animator: animator))
        host.frame = NSRect(x: 0, y: 0, width: size, height: size)
        panel.contentView = host
    }

    func update(recording: Bool, busy: Bool, enabled: Bool) {
        let show = enabled && (recording || busy)
        animator.mode = recording ? .recording : .busy
        if show {
            if !panel.isVisible {
                position()
                panel.orderFrontRegardless()
            }
        } else if panel.isVisible {
            panel.orderOut(nil)
        }
    }

    private func position() {
        let screen = NSScreen.screens.first { $0.frame.contains(NSEvent.mouseLocation) } ?? NSScreen.main
        guard let f = screen?.visibleFrame else { return }
        let s = panel.frame.size
        panel.setFrameOrigin(NSPoint(x: f.midX - s.width / 2, y: f.minY + 60))
    }
}
