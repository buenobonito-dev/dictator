import AppKit
import SwiftUI

/// La cara del dictador, en 3D minimalista (estilo emoji): una esfera lisa coral→ámbar,
/// rasgos hundidos en la superficie, coloretes de enfado y un bigote de cepillo que crece
/// con tu voz. Al transcribir mira a los lados.
final class FaceAnimator {
    /// still: dibujo fijo (iconos) · idle: esperando, con vida sutil
    enum Mode { case recording, busy, idle, still }

    /// Sin sudor ni humo (para dibujos diminutos).
    var effects = true
    private var glanceTarget: Double = 0
    private var glance: Double = 0
    private var nextGlance = Date().timeIntervalSinceReferenceDate + 6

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

    /// Reposo: ¿está ahora mismo parpadeando o moviendo la mirada? (entonces hacen falta fotogramas)
    func needsIdleFrames(at time: TimeInterval) -> Bool {
        (time >= nextBlink - 0.02 && time <= nextBlink + 0.25) || abs(glanceTarget - glance) > 0.02 || time >= nextGlance
    }

    /// Próximo momento en que pasará algo en reposo.
    var nextIdleEvent: TimeInterval { min(nextBlink, nextGlance) }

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
        // reposo: de vez en cuando echa un vistazo a un lado, sin prisa
        if mode == .idle {
            if time > nextGlance {
                glanceTarget = glanceTarget == 0 ? (Bool.random() ? 0.7 : -0.7) : 0
                nextGlance = time + (glanceTarget == 0 ? Double.random(in: 7...14) : Double.random(in: 1.2...2.2))
            }
        } else {
            glanceTarget = 0
        }
        glance += (glanceTarget - glance) * 0.12
        let turn = mode == .busy ? sin(phase * 0.5) : glance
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
        if effects && sweat > 0 {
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
        if effects && steam > 0 {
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

/// Cara quieta (para la ventana de ajustes).
struct StillFaceView: View {
    var body: some View {
        Canvas { ctx, size in
            FaceAnimator().draw(&ctx, size: size, time: 0, inset: 1)
        }
    }
}

// MARK: - Indicador flotante

/// Estado del indicador que la vista SwiftUI observa.
@MainActor
final class IndicatorModel: ObservableObject {
    @Published var active = false          // grabando o transcribiendo
    @Published var style: IndicatorStyle = .face
    @Published var position: IndicatorPosition = .bottom
    @Published var placing = false
    /// En reposo no hay animación continua: se redibuja solo cuando cambia este contador.
    @Published var frame = 0
    /// Mientras crece o se encoge.
    @Published var transitioning = false
}

/// Tamaño que tiene el dibujo, suavizado entre reposo y activo.
/// Tamaño del dibujo entre reposo (0) y activo (1), animado por tiempo (no por fotogramas):
/// crece con un pequeño rebote y se encoge con una curva suave, a cualquier frecuencia.
final class IndicatorSizer {
    var t: Double = 0
    private var from: Double = 0, to: Double = 0, start: TimeInterval = 0
    static let growDuration = 0.38
    static let shrinkDuration = 0.42

    func value(active: Bool, time: TimeInterval) -> Double {
        let target: Double = active ? 1 : 0
        if target != to { from = t; to = target; start = time }
        let d = to > from ? Self.growDuration : Self.shrinkDuration
        let p = min(1, max(0, (time - start) / d))
        let e = to > from ? Self.easeOutBack(p) : Self.easeInOutCubic(p)
        t = from + (to - from) * e
        return t
    }

    static func easeOutBack(_ x: Double) -> Double {
        let c1 = 1.4, c3 = c1 + 1
        return 1 + c3 * pow(x - 1, 3) + c1 * pow(x - 1, 2)
    }

    static func easeInOutCubic(_ x: Double) -> Double {
        x < 0.5 ? 4 * x * x * x : 1 - pow(-2 * x + 2, 3) / 2
    }
}

struct IndicatorView: View {
    @ObservedObject var model: IndicatorModel
    let animator: FaceAnimator
    let meter: LevelMeter
    var sizer = IndicatorSizer()

    var body: some View {
        // Grabando, transcribiendo o creciendo/encogiéndose: a la frecuencia de la pantalla.
        // En reposo la línea de tiempo se pausa y RecorderHUD pide fotogramas sueltos (parpadeo, vistazo).
        let animating = model.active || model.transitioning
        let frame = model.frame
        TimelineView(.animation(minimumInterval: nil, paused: !animating)) { tl in
            // El dibujo tiene que depender de la hora del reloj (y del contador de fotogramas de reposo);
            // si no, SwiftUI cree que no ha cambiado nada y no redibuja.
            let time = animating ? tl.date.timeIntervalSinceReferenceDate : Date().timeIntervalSinceReferenceDate
            Canvas { ctx, size in
                _ = frame
                render(&ctx, size: size, time: time)
            }
        }
        .overlay {
            if model.placing {
                // solo un aro alrededor de la carita (o la píldora), nada más
                VStack(spacing: 4) {
                    Group {
                        if model.style == .face {
                            Circle().strokeBorder(Theme.accent, style: StrokeStyle(lineWidth: 1.5, dash: [4, 3]))
                                .frame(width: 40, height: 40)
                        } else {
                            Capsule().strokeBorder(Theme.accent, style: StrokeStyle(lineWidth: 1.5, dash: [4, 3]))
                                .frame(width: 72, height: 34)
                        }
                    }
                    .contentShape(Rectangle())
                    .gesture(DragGesture(minimumDistance: 0)
                        .onChanged { _ in onDrag?(.changed) }
                        .onEnded { _ in onDrag?(.ended) })
                    Text(L("Arrástrame"))
                        .font(.system(size: 9, weight: .semibold)).foregroundStyle(.white)
                        .padding(.horizontal, 5).padding(.vertical, 1)
                        .background(Capsule().fill(Theme.accent))
                }
                .offset(y: 8)
            }
        }
    }

    private func render(_ ctx: inout GraphicsContext, size: CGSize, time: TimeInterval) {
        let t = sizer.value(active: model.active, time: time)
        let anchor: Anchor = model.position == .top ? .top : model.position == .bottom ? .bottom : .center
        switch model.style {
        case .face: drawFace(&ctx, size: size, time: time, t: t, anchor: anchor)
        case .pill: drawPill(&ctx, size: size, time: time, t: t, anchor: anchor)
        }
    }

    enum Anchor { case top, bottom, center }
    enum DragPhase { case changed, ended }
    var onDrag: ((DragPhase) -> Void)? = nil

    private func lerp(_ a: Double, _ b: Double, _ t: Double) -> Double { a + (b - a) * t }

    private func drawFace(_ ctx: inout GraphicsContext, size: CGSize, time: TimeInterval, t: Double, anchor: Anchor) {
        // cara de 26 pt en reposo, 62 pt activa; el cuadro deja margen para sudor y humo
        let face = lerp(26, 62, t)
        let box = face / 0.54
        let margin = 4.0
        let y: Double
        switch anchor {
        case .top: y = margin - (box - face) / 2
        case .bottom: y = size.height - margin - box + (box - face) / 2
        case .center: y = (size.height - box) / 2
        }
        var c = ctx
        c.opacity = lerp(0.85, 1, min(1, t))
        c.translateBy(x: (size.width - box) / 2, y: y)
        animator.effects = t > 0.6
        animator.draw(&c, size: CGSize(width: box, height: box), time: time, inset: box * 0.23)
    }

    private func drawPill(_ ctx: inout GraphicsContext, size: CGSize, time: TimeInterval, t: Double, anchor: Anchor) {
        let w = lerp(58, 176, t), h = lerp(22, 38, t)
        let margin = 6.0
        let y: Double
        switch anchor {
        case .top: y = margin
        case .bottom: y = size.height - margin - h
        case .center: y = (size.height - h) / 2
        }
        let rect = CGRect(x: (size.width - w) / 2, y: y, width: w, height: h)
        let pill = Path(roundedRect: rect, cornerRadius: h / 2)
        var c = ctx
        c.opacity = lerp(0.85, 1, min(1, t))
        if t > 0.05 { c.addFilter(.shadow(color: .black.opacity(0.25), radius: 4, y: 1)) }
        c.fill(pill, with: .color(Color(white: 0.09, opacity: 0.88)))
        c.stroke(pill, with: .color(.white.opacity(0.12)), lineWidth: 0.5)

        // carita a la izquierda
        let fd = h - 6
        var fc = ctx
        fc.opacity = c.opacity
        fc.translateBy(x: rect.minX + 3, y: rect.minY + 3)
        animator.effects = false
        animator.draw(&fc, size: CGSize(width: fd, height: fd), time: time, inset: 0.5)

        // barras de sonido
        let x0 = rect.minX + fd + 10, x1 = rect.maxX - h / 2
        guard x1 - x0 > 8 else { return }
        let count = max(4, Int((x1 - x0) / 5))
        let step = (x1 - x0) / Double(count)
        let levels = meter.levels
        let phase = time * 6
        var bars = Path()
        for i in 0..<count {
            var v: Double
            switch animator.mode {
            case .recording:
                let idx = levels.count - count + i
                v = idx >= 0 && idx < levels.count ? Double(levels[idx]) : 0
            case .busy:
                v = 0.25 + 0.2 * sin(phase - Double(i) * 0.6)
            default:
                v = 0.06                                            // en reposo, plano
            }
            let bh = max(2, min(h - 12, v * (h - 12) * 1.4 + 2))
            let x = x0 + Double(i) * step + step / 2
            bars.addRoundedRect(in: CGRect(x: x - 1.25, y: rect.midY - bh / 2, width: 2.5, height: bh),
                                cornerSize: CGSize(width: 1.25, height: 1.25))
        }
        c.fill(bars, with: .color(.white.opacity(animator.mode == .recording ? 0.95 : 0.55)))
    }
}

/// Indicador flotante: Dictator pequeñito esperando, que crece al dictar.
@MainActor
final class RecorderHUD {
    static weak var shared: RecorderHUD?
    /// Se llama al terminar de colocar el indicador, con su origen como fracción de la pantalla.
    var onPlaced: ((Double, Double) -> Void)?

    private let panel: NSPanel
    private let animator: FaceAnimator
    private let model = IndicatorModel()
    private var observer: NSObjectProtocol?
    private var custom = (x: 0.5, y: 0.1)
    private var dragStart: (mouse: NSPoint, origin: NSPoint)?
    private let sizer = IndicatorSizer()
    private var idleTimer: Timer?
    private var transitionEnd: DispatchWorkItem?
    var isPlacing: Bool { model.placing }

    init(meter: LevelMeter) {
        animator = FaceAnimator(meter: meter)
        animator.mode = .idle
        panel = NSPanel(contentRect: NSRect(x: 0, y: 0, width: 190, height: 120),
                        styleMask: [.borderless, .nonactivatingPanel], backing: .buffered, defer: false)
        panel.level = NSWindow.Level(rawValue: NSWindow.Level.floating.rawValue + 1)
        panel.isOpaque = false
        panel.backgroundColor = .clear
        panel.hasShadow = false
        panel.ignoresMouseEvents = true       // los clics lo atraviesan: nunca molesta
        panel.hidesOnDeactivate = false
        panel.collectionBehavior = [.canJoinAllSpaces, .fullScreenAuxiliary, .stationary, .ignoresCycle]
        var view = IndicatorView(model: model, animator: animator, meter: meter)
        view.sizer = sizer
        let host = NSHostingView(rootView: view)
        host.frame = panel.contentRect(forFrameRect: panel.frame)
        panel.contentView = host
        observer = NotificationCenter.default.addObserver(
            forName: NSApplication.didChangeScreenParametersNotification, object: nil, queue: .main) { [weak self] _ in
            MainActor.assumeIsolated { self?.position() }
        }
        // el arrastre necesita la referencia al panel
        var v = IndicatorView(model: model, animator: animator, meter: meter)
        v.sizer = sizer
        v.onDrag = { [weak self] phase in MainActor.assumeIsolated { self?.drag(phase) } }
        (panel.contentView as? NSHostingView<IndicatorView>)?.rootView = v
        RecorderHUD.shared = self
    }

    // MARK: reposo sin gastar

    /// Programa el siguiente fotograma de reposo: rápido mientras parpadea, mira o se encoge;
    /// si no, duerme hasta el próximo parpadeo o vistazo.
    private func scheduleIdleFrame() {
        idleTimer?.invalidate()
        idleTimer = nil
        guard !model.active, panel.isVisible else { return }
        let now = Date().timeIntervalSinceReferenceDate
        let animating = animator.needsIdleFrames(at: now)
        let delay = animating ? 1.0 / 24 : max(0.05, animator.nextIdleEvent - now)
        idleTimer = Timer.scheduledTimer(withTimeInterval: delay, repeats: false) { [weak self] _ in
            MainActor.assumeIsolated {
                guard let self else { return }
                self.model.frame &+= 1
                self.scheduleIdleFrame()
            }
        }
    }

    // MARK: colocar a mano

    func beginPlacement() {
        model.placing = true
        panel.ignoresMouseEvents = false
        position()
        panel.orderFrontRegardless()
    }

    func endPlacement() {
        guard model.placing else { return }
        model.placing = false
        panel.ignoresMouseEvents = true
        if let f = NSScreen.screens.first?.frame {
            let c = NSPoint(x: panel.frame.midX, y: panel.frame.midY)
            custom = (x: max(0, min(1, (c.x - f.minX) / f.width)),
                      y: max(0, min(1, (c.y - f.minY) / f.height)))
            onPlaced?(custom.x, custom.y)
        }
    }

    private func drag(_ phase: IndicatorView.DragPhase) {
        let mouse = NSEvent.mouseLocation
        switch phase {
        case .changed:
            if dragStart == nil { dragStart = (mouse, panel.frame.origin) }
            guard let st = dragStart else { return }
            var o = NSPoint(x: st.origin.x + mouse.x - st.mouse.x, y: st.origin.y + mouse.y - st.mouse.y)
            if let f = NSScreen.screens.first?.frame {
                // limita el centro (la carita), no la ventana invisible que la rodea
                let hw = panel.frame.width / 2, hh = panel.frame.height / 2, edge: CGFloat = 16
                o.x = max(f.minX + edge - hw, min(f.maxX - edge - hw, o.x))
                o.y = max(f.minY + edge - hh, min(f.maxY - edge - hh, o.y))
            }
            panel.setFrameOrigin(o)
        case .ended:
            dragStart = nil
        }
    }

    func update(recording: Bool, busy: Bool, settings s: Settings) {
        if recording && animator.mode != .recording { animator.resetHeat() }
        animator.mode = recording ? .recording : busy ? .busy : .idle
        let active = recording || busy
        if model.active != active {
            model.active = active
            model.transitioning = true
            transitionEnd?.cancel()
            let work = DispatchWorkItem { [weak self] in self?.model.transitioning = false }
            transitionEnd = work
            DispatchQueue.main.asyncAfter(deadline: .now() + IndicatorSizer.shrinkDuration + 0.1, execute: work)
        }
        if model.style != s.indicatorStyle { model.style = s.indicatorStyle }
        var moved = model.position != s.indicatorPosition
        if moved { model.position = s.indicatorPosition }
        if (s.indicatorCustomX, s.indicatorCustomY) != custom, !model.placing {
            custom = (s.indicatorCustomX, s.indicatorCustomY)
            moved = moved || s.indicatorPosition == .custom
        }
        if model.placing { return }          // mientras se coloca, siempre visible

        let show: Bool
        switch s.indicatorVisibility {
        case .always: show = true
        case .whileRecording: show = active
        case .never: show = false
        }
        if show {
            if !panel.isVisible || moved {
                position()
                panel.orderFrontRegardless()
            }
            if !active && idleTimer == nil { scheduleIdleFrame() }
            if !active { model.frame &+= 1 }      // dibuja el cambio (p. ej. de estilo) una vez
        } else if panel.isVisible {
            panel.orderOut(nil)
            idleTimer?.invalidate()
            idleTimer = nil
        }
        if active { idleTimer?.invalidate(); idleTimer = nil }
    }

    /// Con el Dock abajo y «ocultar automáticamente», macOS no le reserva espacio: aparece encima de
    /// lo que haya al acercar el ratón. Dejamos ese hueco para que no tape a Dictator.
    static var hiddenDockHeight: CGFloat {
        func pref(_ k: String) -> Any? { CFPreferencesCopyAppValue(k as CFString, "com.apple.dock" as CFString) }
        let autohide = (pref("autohide") as? Bool) ?? false
        let orientation = (pref("orientation") as? String) ?? "bottom"
        guard autohide, orientation == "bottom" else { return 0 }
        let tile = CGFloat((pref("tilesize") as? NSNumber)?.doubleValue ?? 48)
        return tile + 22
    }

    private func position() {
        // en la pantalla principal (la de la barra de menús)
        guard let screen = NSScreen.screens.first else { return }
        let f = screen.visibleFrame
        let s = panel.frame.size
        switch model.position {
        case .top: panel.setFrameOrigin(NSPoint(x: f.midX - s.width / 2, y: f.maxY - s.height))
        case .bottom: panel.setFrameOrigin(NSPoint(x: f.midX - s.width / 2, y: f.minY + 4 + Self.hiddenDockHeight))
        case .custom:
            let full = screen.frame
            panel.setFrameOrigin(NSPoint(x: full.minX + custom.x * full.width - s.width / 2,
                                         y: full.minY + custom.y * full.height - s.height / 2))
        }
    }
}

/// Para las capturas de `--snapshot`.
struct IndicatorPreview: View {
    let style: IndicatorStyle
    let active: Bool
    var body: some View {
        let m = IndicatorModel()
        m.style = style
        m.active = active
        let meter = LevelMeter()
        for i in 0..<28 { meter.push(Float(0.2 + 0.6 * abs(sin(Double(i) * 0.7)))) }
        let a = FaceAnimator(meter: meter)
        a.mode = active ? .recording : .idle
        a.level = active ? 0.5 : 0
        let v = IndicatorView(model: m, animator: a, meter: meter)
        v.sizer.t = active ? 1 : 0
        return v.frame(width: 190, height: 120)
    }
}
