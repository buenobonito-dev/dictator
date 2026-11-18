import AppKit
import SwiftUI

/// La cara del dictador, en 3D minimalista (estilo emoji): una esfera lisa coral→ámbar,
/// rasgos hundidos en la superficie, coloretes de enfado y un bigote de cepillo que crece
/// con tu voz. Al transcribir mira a los lados.
final class FaceAnimator {
    enum Mode { case recording, busy, still }

    var mode: Mode = .still
    let meter: LevelMeter?
    var level: Double = 0
    /// Enfado acumulado (0…1): sube mientras hablas seguido y baja despacio en las pausas.
    /// 0,35 → empieza a sudar · 0,65 → le sale humo · 1 → rojo del todo.
    var heat: Double = 0
    private var lastTime: TimeInterval?
    static let secondsToBoil = 22.0     // hablando sin parar, tarda esto en llegar al máximo
    static let secondsToCool = 30.0
    private var nextBlink = Date().timeIntervalSinceReferenceDate + 2.5

    init(meter: LevelMeter? = nil) { self.meter = meter }

    /// Al empezar una grabación nueva se le pasa el enfado.
    func resetHeat() { heat = 0; lastTime = nil }

    private func updateHeat(time: TimeInterval, level L: Double) {
        defer { lastTime = time }
        guard let last = lastTime else { return }
        let dt = min(0.25, max(0, time - last))
        if mode == .recording && L > 0.12 {
            heat = min(1, heat + dt / Self.secondsToBoil)
        } else {
            heat = max(0, heat - dt / Self.secondsToCool)
        }
    }

    private func smoothstep(_ a: Double, _ b: Double, _ x: Double) -> Double {
        let t = min(1, max(0, (x - a) / (b - a)))
        return t * t * (3 - 2 * t)
    }

    private static func rgb(_ r: Double, _ g: Double, _ b: Double, _ a: Double = 1) -> Color {
        Color(.sRGB, red: r / 255, green: g / 255, blue: b / 255, opacity: a)
    }

    static let top = rgb(255, 205, 96)       // ámbar claro, arriba
    static let amber = rgb(255, 170, 66)
    static let coral = rgb(250, 104, 86)     // coral, abajo
    static let edge = rgb(214, 70, 66)
    static let feature = rgb(118, 40, 34)    // rasgos: tono hundido de la propia piel
    static let featureDeep = rgb(80, 22, 22)

    /// Dibuja un rasgo «hundido»: borde inferior claro, relleno oscuro y sombra interior arriba.
    private func engrave(_ ctx: inout GraphicsContext, _ shape: Path, r: CGFloat) {
        let d = max(0.6, r * 0.022)
        ctx.fill(shape.offsetBy(dx: 0, dy: d), with: .color(.white.opacity(0.32)))
        let b = shape.boundingRect
        ctx.fill(shape, with: .linearGradient(Gradient(colors: [Self.featureDeep, Self.feature]),
                                              startPoint: CGPoint(x: b.midX, y: b.minY),
                                              endPoint: CGPoint(x: b.midX, y: b.maxY)))
    }

    func draw(_ ctx: inout GraphicsContext, size: CGSize, time: TimeInterval, inset: CGFloat = 7) {
        let target = mode == .recording ? Double(meter?.peak ?? 0) : 0
        level += (target - level) * (target > level ? 0.55 : 0.18)   // sube rápido, baja suave
        let L = min(1, level)
        let phase = time * 10.5
        if mode != .still { updateHeat(time: time, level: L) }
        let red = smoothstep(0.0, 1.0, heat)
        let sweat = smoothstep(0.30, 0.45, heat)
        let steam = smoothstep(0.60, 0.80, heat)

        let W = size.width, H = size.height
        let cx = W / 2, cy = H / 2
        let r = min(W, H) / 2 - inset

        // al transcribir gira la cabeza a un lado y a otro; los rasgos se desplazan (parallax)
        let turn = mode == .busy ? sin(phase * 0.5) : 0
        let fx = turn * r * 0.12

        // ---- esfera: degradado suave de arriba (luz) a abajo, borde algo más oscuro
        let sphere = Path(ellipseIn: CGRect(x: cx - r, y: cy - r, width: 2 * r, height: 2 * r))
        ctx.fill(sphere, with: .radialGradient(
            Gradient(stops: [.init(color: Self.top, location: 0), .init(color: Self.amber, location: 0.45),
                             .init(color: Self.coral, location: 0.85), .init(color: Self.edge, location: 1)]),
            center: CGPoint(x: cx, y: cy - r * 0.45), startRadius: 0, endRadius: r * 1.55))
        // se va poniendo rojo
        if red > 0 {
            ctx.fill(sphere, with: .radialGradient(
                Gradient(colors: [Self.rgb(236, 44, 40, 0.62 * red), Self.rgb(200, 20, 30, 0.80 * red)]),
                center: CGPoint(x: cx, y: cy + r * 0.2), startRadius: 0, endRadius: r * 1.2))
        }

        // brillo suave arriba (se desvanece hacia los bordes, sin cortes)
        var glow = ctx
        glow.translateBy(x: cx, y: cy - r * 0.62)
        glow.scaleBy(x: 1, y: 0.52)
        glow.fill(Path(ellipseIn: CGRect(x: -r * 0.68, y: -r * 0.68, width: r * 1.36, height: r * 1.36)),
                  with: .radialGradient(Gradient(colors: [.white.opacity(0.45), .white.opacity(0)]),
                                        center: .zero, startRadius: 0, endRadius: r * 0.68))

        // ---- coloretes: se encienden al gritar
        for sx in [-1.0, 1.0] {
            let c = CGPoint(x: cx + sx * r * 0.56 + fx * 0.6, y: cy + r * 0.20)
            ctx.fill(Path(ellipseIn: CGRect(x: c.x - r * 0.28, y: c.y - r * 0.20, width: r * 0.56, height: r * 0.40)),
                     with: .radialGradient(Gradient(colors: [Self.rgb(240, 50, 50, min(0.85, 0.32 + 0.30 * L + 0.25 * red)), Self.rgb(240, 50, 50, 0)]),
                                           center: c, startRadius: 0, endRadius: r * 0.28))
        }

        // ---- ojos y cejas de enfado
        var blink = 1.0
        if mode != .still, time > nextBlink {
            blink = 0.15
            if time > nextBlink + 0.12 { nextBlink = time + 2.5 + 3 * abs(sin(time)) }
        }
        let ex = r * 0.34, ey = cy - r * 0.08
        let ew = r * 0.19, eh = r * 0.27 * blink
        let lift = r * 0.06 * L
        for sx in [-1.0, 1.0] {
            let squash = 1 - 0.2 * max(0, sx * turn)          // el lado que se aleja se estrecha
            let ecx = cx + sx * ex + fx * (1 + 0.2 * sx * turn)
            engrave(&ctx, Path(ellipseIn: CGRect(x: ecx - ew * squash / 2, y: ey - eh / 2,
                                                 width: ew * squash, height: eh)), r: r)
            var brow = Path()
            brow.move(to: CGPoint(x: ecx + sx * r * 0.21 * squash, y: ey - r * 0.34 - lift))
            brow.addQuadCurve(to: CGPoint(x: ecx - sx * r * 0.17 * squash, y: ey - r * 0.21),
                              control: CGPoint(x: ecx + sx * r * 0.02, y: ey - r * 0.32 - lift))
            engrave(&ctx, brow.strokedPath(StrokeStyle(lineWidth: r * 0.075, lineCap: .round)), r: r)
        }

        // ---- bigote de cepillo: crece con la voz; tiembla un poco al transcribir
        let wig = mode == .busy ? sin(phase * 1.7) * r * 0.02 : 0
        let mw = r * 0.38 * (1 + 0.55 * L)
        let mh = r * 0.19 * (1 + 1.3 * L)
        let my = cy + r * 0.36 + r * 0.08 * L
        engrave(&ctx, Path(roundedRect: CGRect(x: cx + fx * 1.1 + wig - mw / 2, y: my - mh / 2, width: mw, height: mh),
                           cornerRadius: r * 0.06), r: r)

        // ---- gotas de sudor
        if sweat > 0 {
            let drops: [(x: Double, y: Double, speed: Double, delay: Double, from: Double)] = [
                (0.64, -0.46, 0.45, 0.0, 0.30), (-0.70, -0.30, 0.38, 0.5, 0.55), (0.40, -0.70, 0.52, 0.25, 0.80)]
            for d in drops where heat >= d.from {
                let appear = smoothstep(d.from, d.from + 0.1, heat) * sweat
                let p = (time * d.speed + d.delay).truncatingRemainder(dividingBy: 1)   // 0…1: resbala
                let s = r * 0.13
                let c = CGPoint(x: cx + r * d.x + fx * 0.5, y: cy + r * d.y + p * r * 0.40)
                var drop = Path()
                drop.move(to: CGPoint(x: c.x, y: c.y - s * 1.6))
                drop.addCurve(to: CGPoint(x: c.x + s, y: c.y + s * 0.15),
                              control1: CGPoint(x: c.x + s * 0.25, y: c.y - s * 0.9),
                              control2: CGPoint(x: c.x + s, y: c.y - s * 0.55))
                drop.addArc(center: CGPoint(x: c.x, y: c.y + s * 0.15), radius: s,
                            startAngle: .zero, endAngle: .degrees(180), clockwise: false)
                drop.addCurve(to: CGPoint(x: c.x, y: c.y - s * 1.6),
                              control1: CGPoint(x: c.x - s, y: c.y - s * 0.55),
                              control2: CGPoint(x: c.x - s * 0.25, y: c.y - s * 0.9))
                let alpha = appear * (p < 0.8 ? 1 : (1 - p) / 0.2)
                ctx.fill(drop, with: .linearGradient(
                    Gradient(colors: [Self.rgb(190, 232, 255, 0.95 * alpha), Self.rgb(70, 160, 240, 0.95 * alpha)]),
                    startPoint: CGPoint(x: c.x, y: c.y - s * 1.6), endPoint: CGPoint(x: c.x, y: c.y + s * 1.2)))
                ctx.fill(Path(ellipseIn: CGRect(x: c.x - s * 0.5, y: c.y - s * 0.2, width: s * 0.35, height: s * 0.5)),
                         with: .color(.white.opacity(0.85 * alpha)))
            }
        }

        // ---- humo por las orejas
        if steam > 0 {
            for sx in [-1.0, 1.0] {
                for i in 0..<4 {
                    let p = (time * 0.7 + Double(i) / 4 + (sx > 0 ? 0.12 : 0)).truncatingRemainder(dividingBy: 1)
                    let pr = r * (0.11 + 0.17 * p) * (0.7 + 0.3 * steam)
                    let c = CGPoint(x: cx + sx * (r * 0.92 + p * r * 0.30),
                                    y: cy - r * 0.05 - p * r * 0.75 + sin(p * 9 + Double(i)) * r * 0.04)
                    let a = steam * (p < 0.15 ? p / 0.15 : (1 - p))
                    ctx.fill(Path(ellipseIn: CGRect(x: c.x - pr, y: c.y - pr, width: 2 * pr, height: 2 * pr)),
                             with: .radialGradient(Gradient(stops: [
                                                .init(color: Self.rgb(246, 244, 248, a), location: 0),
                                                .init(color: Self.rgb(196, 192, 204, a * 0.9), location: 0.65),
                                                .init(color: Self.rgb(150, 146, 160, 0), location: 1)]),
                                                   center: CGPoint(x: c.x - pr * 0.2, y: c.y - pr * 0.25),
                                                   startRadius: 0, endRadius: pr))
                }
            }
        }

        // ---- piloto rojo de grabación
        if mode == .recording {
            let a = 0.55 + 0.45 * sin(phase * 0.5)
            let d = r * 0.26
            let rect = CGRect(x: cx + r * 0.62, y: cy - r * 0.62 - d, width: d, height: d)
            ctx.fill(Path(ellipseIn: rect), with: .radialGradient(
                Gradient(colors: [Self.rgb(255, 110, 100, a), Self.rgb(235, 30, 36, a)]),
                center: CGPoint(x: rect.midX, y: rect.minY + d * 0.3), startRadius: 0, endRadius: d * 0.7))
        }
    }
}

/// Cara animada (para el grabador flotante).
struct LiveFaceView: View {
    let animator: FaceAnimator

    var body: some View {
        TimelineView(.animation) { tl in
            Canvas { ctx, size in
                animator.draw(&ctx, size: size, time: tl.date.timeIntervalSinceReferenceDate,
                              inset: (min(size.width, size.height) - 62) / 2)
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
        let size: CGFloat = 116          // cara de ~62 pt + margen para el humo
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
        if recording && animator.mode != .recording { animator.resetHeat() }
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
        panel.setFrameOrigin(NSPoint(x: f.midX - s.width / 2, y: f.minY + 40))
    }
}
