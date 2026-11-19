import AppKit
import Combine
import SwiftUI
import WhisperKit

@MainActor
final class AppDelegate: NSObject, NSApplicationDelegate, NSWindowDelegate {
    private var settings: SettingsStore!
    private var history: HistoryStore!
    private var dictator: DictationController!
    private var menuBar: MenuBarController!
    private var hud: RecorderHUD!
    private let nav = SettingsNavigation()
    private var window: NSWindow?
    private var cancellables = Set<AnyCancellable>()

    func applicationDidFinishLaunching(_ note: Notification) {
        settings = SettingsStore()
        ModelStorage.cleanLegacyCaches()
        DispatchQueue.global(qos: .utility).async { AudioArchive.prune() }
        history = HistoryStore(importLegacy: settings.isFirstRun)
        dictator = DictationController(settings: settings, history: history)
        hud = RecorderHUD(meter: dictator.recorder.meter)
        hud.onPlaced = { [weak self] x, y in
            self?.settings.value.indicatorCustomX = x
            self?.settings.value.indicatorCustomY = y
        }
        menuBar = MenuBarController(dictator: dictator) { [weak self] tab in self?.showSettings(tab) }
        installMainMenu()

        dictator.objectWillChange
            .receive(on: RunLoop.main)
            .sink { [weak self] in
                guard let self else { return }
                hud.update(recording: dictator.recording, busy: dictator.busy, settings: settings.value)
            }
            .store(in: &cancellables)
        settings.$value
            .receive(on: RunLoop.main)
            .sink { [weak self] s in
                guard let self else { return }
                hud.update(recording: dictator.recording, busy: dictator.busy, settings: s)
            }
            .store(in: &cancellables)
        settings.$value.map(\.showInDock).removeDuplicates()
            .receive(on: RunLoop.main)
            .sink { [weak self] _ in self?.applyDockPolicy() }
            .store(in: &cancellables)

        if let i = CommandLine.arguments.firstIndex(of: "--snapshot"), i + 1 < CommandLine.arguments.count {
            snapshot(to: URL(fileURLWithPath: CommandLine.arguments[i + 1]))
            return
        }

        dictator.start()

        if ProcessInfo.processInfo.environment["DICTATOR_NO_WINDOW"] == nil,
           !settings.value.onboardingDone || !Permission.allGranted {
            showSettings(Permission.allGranted ? .general : .permissions)
            settings.value.onboardingDone = true
        } else {
            applyDockPolicy()
        }
    }

    func applicationShouldHandleReopen(_ sender: NSApplication, hasVisibleWindows: Bool) -> Bool {
        showSettings(nil)
        return true
    }

    func applicationShouldTerminateAfterLastWindowClosed(_ sender: NSApplication) -> Bool { false }

    func applicationWillTerminate(_ notification: Notification) {
        AudioDucker.shared.restore()      // nunca dejar el Mac en silencio
        settings?.save()
    }

    // MARK: ventana de ajustes

    func showSettings(_ tab: SettingsTab?) {
        if let tab { nav.tab = tab }
        if window == nil {
            let root = SettingsRootView(nav: nav, dictator: dictator, settings: settings, history: history)
            let w = NSWindow(contentRect: NSRect(x: 0, y: 0, width: 720, height: 540),
                             styleMask: [.titled, .closable, .miniaturizable, .resizable, .fullSizeContentView],
                             backing: .buffered, defer: false)
            w.title = "Dictator"
            w.titlebarAppearsTransparent = true
            w.isReleasedWhenClosed = false
            w.contentView = NSHostingView(rootView: root)
            w.minSize = NSSize(width: 640, height: 460)
            w.center()
            w.setFrameAutosaveName("DictatorSettings2")   // tamaño nuevo, más compacto
            w.delegate = self
            window = w
        }
        NSApp.setActivationPolicy(.regular)
        window?.makeKeyAndOrderFront(nil)
        NSApp.activate(ignoringOtherApps: true)
    }

    func windowWillClose(_ notification: Notification) {
        DispatchQueue.main.async { self.applyDockPolicy() }
    }

    private func applyDockPolicy() {
        let windowOpen = window?.isVisible ?? false
        NSApp.setActivationPolicy(settings.value.showInDock || windowOpen ? .regular : .accessory)
    }

    private func installMainMenu() {
        let main = NSMenu()
        let appItem = NSMenuItem()
        main.addItem(appItem)
        let app = NSMenu(title: "Dictator")
        app.addItem(withTitle: L("Acerca de Dictator"), action: #selector(showAbout), keyEquivalent: "").target = self
        app.addItem(withTitle: L("Ajustes…"), action: #selector(showGeneral), keyEquivalent: ",").target = self
        app.addItem(.separator())
        app.addItem(withTitle: L("Ocultar Dictator"), action: #selector(NSApplication.hide(_:)), keyEquivalent: "h")
        app.addItem(withTitle: L("Salir de Dictator"), action: #selector(NSApplication.terminate(_:)), keyEquivalent: "q")
        appItem.submenu = app

        let editItem = NSMenuItem()
        main.addItem(editItem)
        let edit = NSMenu(title: L("Edición"))
        edit.addItem(withTitle: L("Deshacer"), action: Selector(("undo:")), keyEquivalent: "z")
        edit.addItem(withTitle: L("Rehacer"), action: Selector(("redo:")), keyEquivalent: "Z")
        edit.addItem(.separator())
        edit.addItem(withTitle: L("Cortar"), action: #selector(NSText.cut(_:)), keyEquivalent: "x")
        edit.addItem(withTitle: L("Copiar"), action: #selector(NSText.copy(_:)), keyEquivalent: "c")
        edit.addItem(withTitle: L("Pegar"), action: #selector(NSText.paste(_:)), keyEquivalent: "v")
        edit.addItem(withTitle: L("Seleccionar todo"), action: #selector(NSText.selectAll(_:)), keyEquivalent: "a")
        editItem.submenu = edit

        let winItem = NSMenuItem()
        main.addItem(winItem)
        let win = NSMenu(title: L("Ventana"))
        win.addItem(withTitle: L("Cerrar"), action: #selector(NSWindow.performClose(_:)), keyEquivalent: "w")
        win.addItem(withTitle: L("Minimizar"), action: #selector(NSWindow.performMiniaturize(_:)), keyEquivalent: "m")
        winItem.submenu = win
        NSApp.mainMenu = main
    }

    /// `--snapshot <carpeta>`: guarda capturas PNG de cada sección de los ajustes y del grabador
    /// (para el README y para revisar la interfaz). No toca el micrófono ni la tecla.
    private func snapshot(to dir: URL) {
        try? FileManager.default.createDirectory(at: dir, withIntermediateDirectories: true)
        showSettings(.general)
        window?.setFrameAutosaveName("")      // las capturas no deben cambiar el tamaño guardado
        if let h = ProcessInfo.processInfo.environment["DICTATOR_SNAPSHOT_HEIGHT"].flatMap(Double.init) {
            window?.setContentSize(NSSize(width: 720, height: h))
        }
        func save(_ view: NSView, _ name: String) {
            view.layoutSubtreeIfNeeded()
            guard let rep = view.bitmapImageRepForCachingDisplay(in: view.bounds) else { return }
            view.cacheDisplay(in: view.bounds, to: rep)
            try? rep.representation(using: .png, properties: [:])?.write(to: dir.appendingPathComponent(name + ".png"))
        }
        // iconos de la barra de menús, a 8× sobre fondo claro y oscuro
        let states: [(String, CGFloat)] = [("idle", 0), ("rec", 0), ("busy", -1), ("busy", 1)]
        let scale: CGFloat = 8, cell: CGFloat = 26
        if let rep = NSBitmapImageRep(bitmapDataPlanes: nil, pixelsWide: Int(cell * scale) * states.count,
                                      pixelsHigh: Int(cell * scale) * 2, bitsPerSample: 8, samplesPerPixel: 4,
                                      hasAlpha: true, isPlanar: false, colorSpaceName: .deviceRGB, bytesPerRow: 0, bitsPerPixel: 0) {
            NSGraphicsContext.saveGraphicsState()
            NSGraphicsContext.current = NSGraphicsContext(bitmapImageRep: rep)
            for (row, dark) in [false, true].enumerated() {
                let y = CGFloat(1 - row) * cell * scale
                (dark ? NSColor(white: 0.13, alpha: 1) : NSColor(white: 0.93, alpha: 1)).setFill()
                NSRect(x: 0, y: y, width: cell * scale * CGFloat(states.count), height: cell * scale).fill()
                for (i, st) in states.enumerated() {
                    let icon = MenuBarController.icon(st.0, look: st.1)
                    let tinted = NSImage(size: icon.size, flipped: false) { r in
                        icon.draw(in: r)
                        (dark ? NSColor.white : NSColor.black).set()
                        r.fill(using: .sourceAtop)
                        return true
                    }
                    tinted.draw(in: NSRect(x: CGFloat(i) * cell * scale + 4 * scale, y: y + 4 * scale,
                                           width: 18 * scale, height: 18 * scale))
                }
            }
            NSGraphicsContext.restoreGraphicsState()
            try? rep.representation(using: .png, properties: [:])?.write(to: dir.appendingPathComponent("menubar.png"))
        }
        // página de Modos entera (más alta que la pantalla)
        let modesHost = NSHostingView(rootView: ModesPage(settings: settings, dictator: dictator)
            .padding(24).frame(width: 640).background(Theme.bg).font(.system(size: 13)))
        modesHost.frame.size = modesHost.fittingSize
        let mw = NSWindow(contentRect: modesHost.frame, styleMask: .borderless, backing: .buffered, defer: false)
        mw.contentView = modesHost
        mw.orderFront(nil)
        DispatchQueue.main.asyncAfter(deadline: .now() + 3.5) { save(modesHost, "modes-full"); mw.orderOut(nil) }
        // prueba de animación: la vista real, grabando, debe cambiar entre dos fotogramas
        let liveMeter = LevelMeter()
        let liveModel = IndicatorModel()
        let liveFace = FaceAnimator(meter: liveMeter)
        liveFace.mode = .recording
        liveModel.active = true
        let liveHost = NSHostingView(rootView: IndicatorView(model: liveModel, animator: liveFace, meter: liveMeter)
            .frame(width: 190, height: 120))
        liveHost.frame = NSRect(x: 0, y: 0, width: 190, height: 120)
        let lw = NSWindow(contentRect: liveHost.frame, styleMask: .borderless, backing: .buffered, defer: false)
        lw.contentView = liveHost
        lw.orderFront(nil)
        let feed = Timer.scheduledTimer(withTimeInterval: 0.03, repeats: true) { _ in liveMeter.push(Float.random(in: 0.2...0.9)) }
        DispatchQueue.main.asyncAfter(deadline: .now() + 1.0) { save(liveHost, "live-a") }
        DispatchQueue.main.asyncAfter(deadline: .now() + 1.4) { save(liveHost, "live-b"); feed.invalidate(); lw.orderOut(nil) }
        // indicador: estilos en reposo y grabando, sobre fondo claro
        let ind = NSHostingView(rootView: HStack(spacing: 0) {
            IndicatorPreview(style: .face, active: false)
            IndicatorPreview(style: .face, active: true)
            IndicatorPreview(style: .pill, active: false)
            IndicatorPreview(style: .pill, active: true)
        }.background(Color(white: 0.92)))
        ind.frame.size = ind.fittingSize
        let iw = NSWindow(contentRect: ind.frame, styleMask: .borderless, backing: .buffered, defer: false)
        iw.contentView = ind
        iw.orderFront(nil)
        DispatchQueue.main.asyncAfter(deadline: .now() + 0.6) { save(ind, "indicator"); iw.orderOut(nil) }
        // asistente de permisos
        let guide = NSHostingView(rootView: PermissionGuide.preview(.inputMonitoring)
            .background(Color(nsColor: .windowBackgroundColor)))
        guide.frame.size = guide.fittingSize
        let gw = NSWindow(contentRect: guide.frame, styleMask: .borderless, backing: .buffered, defer: false)
        gw.contentView = guide
        gw.orderFront(nil)
        DispatchQueue.main.asyncAfter(deadline: .now() + 0.4) { save(guide, "guide"); gw.orderOut(nil) }
        // asistente de permisos
        do {
            let host = NSHostingView(rootView: GuideView(permission: .inputMonitoring) {}.background(Color(nsColor: .windowBackgroundColor)))
            host.frame.size = host.fittingSize
            let w = NSWindow(contentRect: host.frame, styleMask: .borderless, backing: .buffered, defer: false)
            w.contentView = host
            w.orderFront(nil)
            save(host, "permission-guide")
            w.orderOut(nil)
        }
        var tabs = SettingsTab.allCases
        func next() {
            guard let tab = tabs.first else {
                // el grabador: fotogramas (quieta, hablando, gritando, transcribiendo ×2)
                // (modo, voz, tiempo, enfado)
                let frames: [(FaceAnimator.Mode, Double, Double, Double)] = [
                    (.still, 0, 0, 0), (.recording, 0.25, 0.3, 0), (.recording, 0.9, 0.3, 0),
                    (.recording, 0.5, 0.3, 0.45), (.recording, 0.6, 0.55, 0.75), (.recording, 0.9, 0.8, 1),
                    (.busy, 0, 0.3, 0.6)]
                let side: CGFloat = 260
                let strip = HStack(spacing: 0) {
                    ForEach(0..<frames.count, id: \.self) { i in
                        Canvas { ctx, size in
                            let f = FaceAnimator(meter: LevelMeter())
                            f.mode = frames[i].0
                            f.level = frames[i].1
                            f.heat = frames[i].3
                            f.meter?.push(Float(frames[i].1))
                            f.draw(&ctx, size: size, time: frames[i].2 / 1.05 * .pi / 5, inset: size.width * 0.23)
                        }
                        .frame(width: side, height: side)
                    }
                }
                let host = NSHostingView(rootView: strip)
                host.frame = NSRect(x: 0, y: 0, width: side * CGFloat(frames.count), height: side)
                let w = NSWindow(contentRect: host.frame, styleMask: .borderless, backing: .buffered, defer: false)
                w.isOpaque = false
                w.backgroundColor = .clear
                w.contentView = host
                w.orderFront(nil)
                DispatchQueue.main.asyncAfter(deadline: .now() + 0.5) {
                    save(host, "recorder-frames")
                    let one = NSHostingView(rootView: Canvas { ctx, size in
                        let f = FaceAnimator(meter: LevelMeter())
                        f.mode = .recording
                        f.level = 0.8
                        f.meter?.push(0.8)
                        f.draw(&ctx, size: size, time: 0.3)
                    }.frame(width: side, height: side))
                    one.frame = NSRect(x: 0, y: 0, width: side, height: side)
                    w.contentView = one
                    DispatchQueue.main.asyncAfter(deadline: .now() + 0.3) {
                        save(one, "recorder")
                        NSApp.terminate(nil)
                    }
                }
                return
            }
            tabs.removeFirst()
            nav.tab = tab
            DispatchQueue.main.asyncAfter(deadline: .now() + 0.6) {
                if let v = self.window?.contentView { save(v, "settings-\(tab.rawValue)") }
                next()
            }
        }
        DispatchQueue.main.asyncAfter(deadline: .now() + 0.8) { next() }
    }

    @objc private func showAbout() { showSettings(.about) }
    @objc private func showGeneral() { showSettings(.general) }

    static func relaunch() {
        let path = Bundle.main.bundlePath
        let task = Process()
        task.executableURL = URL(fileURLWithPath: "/bin/sh")
        task.arguments = ["-c", "sleep 0.6; open \"$0\"", path]
        try? task.run()
        NSApp.terminate(nil)
    }
}

// MARK: - Modo línea de órdenes (diagnóstico)
//   Dictator --transcribe audio.wav [--language es] [--model <id>]

func runCommandLine(_ args: [String]) async -> Int32 {
    guard let i = args.firstIndex(of: "--transcribe"), i + 1 < args.count else { return 2 }
    func value(_ flag: String) -> String? {
        args.firstIndex(of: flag).flatMap { $0 + 1 < args.count ? args[$0 + 1] : nil }
    }
    let model = value("--model") ?? WhisperModel.defaultID
    let t = Transcriber()
    do {
        let t0 = Date()
        try await t.load(model: model) { phase in
            if case .downloading(let p) = phase {
                FileHandle.standardError.write("\rDescargando \(Int(p * 100)) %".data(using: .utf8)!)
            }
        }
        FileHandle.standardError.write(String(format: "\nModelo listo en %.1f s\n", Date().timeIntervalSince(t0)).data(using: .utf8)!)
        let audio = try AudioProcessor.loadAudioAsFloatArray(fromPath: args[i + 1])
        if args.contains("--simulate") {
            // Simula que hablas en tiempo real y sueltas la tecla 0,3 s después de terminar.
            let full = audio + [Float](repeating: 0, count: Int((Double(value("--release-delay") ?? "0.3") ?? 0.3) * 16_000))
            let session = StreamingSession(transcriber: t, language: value("--language"), prompt: value("--prompt"))
            let begin = Date()
            await session.start(snapshot: {
                let n = min(full.count, Int(Date().timeIntervalSince(begin) * 16_000))
                return Array(full[0..<n])
            })
            try await Task.sleep(nanoseconds: UInt64(Double(full.count) / 16_000 * 1e9))
            let t1 = Date()
            let pieces = try await session.finish(full)
            let latency = Date().timeIntervalSince(t1)
            print(TextTools.join(pieces, vocabulary: ["Claude", "Claude Code"]))
            let spec = await session.speculations, reused = await session.reusedSpeculation
            FileHandle.standardError.write(String(format: "SIMULADO %.1f s de audio → %.2f s tras soltar (%d especulaciones, reutilizada: %@)\n",
                Double(audio.count) / 16_000, latency, spec, reused ? "sí" : "no").data(using: .utf8)!)
            return 0
        }
        let repeats = Int(value("--repeat") ?? "1") ?? 1
        for _ in 0..<repeats {
            let t1 = Date()
            let text = try await t.transcribe(audio, language: value("--language"), prompt: value("--prompt"),
                                              translate: args.contains("--translate"))
            print(text)
            FileHandle.standardError.write(String(format: "%.1f s de audio en %.2f s\n",
                Double(audio.count) / 16_000, Date().timeIntervalSince(t1)).data(using: .utf8)!)
        }
        return 0
    } catch {
        FileHandle.standardError.write("Error: \(error)\n".data(using: .utf8)!)
        return 1
    }
}

let arguments = CommandLine.arguments
// Autoprueba de las piezas sin interfaz:  Dictator --selftest <audio>
if let i = arguments.firstIndex(of: "--selftest"), i + 1 < arguments.count {
    let url = URL(fileURLWithPath: arguments[i + 1])
    let sem = DispatchSemaphore(value: 0)
    Task.detached {
        do {
            let a = try MediaDecoder.samples(from: url)
            print("decodificar:", url.lastPathComponent, "→", a.count, "muestras =", String(format: "%.2f s", Double(a.count) / 16_000))
            AudioArchive.save(a, id: "selftest")
            let b = AudioArchive.load("selftest") ?? []
            print("archivo de audio:", AudioArchive.exists("selftest"), "· recuperadas", b.count, "muestras")
            AudioArchive.delete("selftest")
            print("borrado:", !AudioArchive.exists("selftest"))
        } catch { print("ERROR decodificar:", error) }
        AudioDucker.shared.duck(); usleep(400_000); AudioDucker.shared.restore()
        print("silenciar/restaurar: ok")
        let mode = DictationMode(name: "t", instructions: "Hazlo formal.")
        let ctx = DictationContext(appName: "Mail", bundleID: "com.apple.mail", selectedText: "¿Vienes mañana?")
        print("--- prompt ---\n" + AIRewriter.userPrompt(text: "si claro voy", mode: mode, context: ctx))
        for cfg in [AIConfig(kind: .anthropic, baseURL: "", model: "claude-opus-5-5", apiKey: "sk-ant-invalida"),
                    AIConfig(kind: .ollama, baseURL: "http://localhost:11434/v1", model: "qwen2.5:7b", apiKey: nil)] {
            do { print("IA \(cfg.kind):", try await AIRewriter.rewrite("hola", mode: mode, context: nil, config: cfg)) }
            catch { print("IA \(cfg.kind) error esperado:", error.localizedDescription) }
        }
        sem.signal()
    }
    sem.wait()
    exit(0)
}
// Diagnóstico / instalación: registra la app para abrirse al iniciar sesión (SMAppService).
if arguments.contains("--enable-login") || arguments.contains("--disable-login") {
    do {
        try LoginItem.set(arguments.contains("--enable-login"))
        print("Abrir al iniciar sesión:", LoginItem.isEnabled ? "activado" : (LoginItem.needsApproval ? "pendiente de aprobar" : "desactivado"))
        exit(0)
    } catch {
        FileHandle.standardError.write("Error: \(error)\n".data(using: .utf8)!)
        exit(1)
    }
}
if arguments.contains("--transcribe") {
    let sem = DispatchSemaphore(value: 0)
    var code: Int32 = 0
    Task.detached {
        code = await runCommandLine(arguments)
        sem.signal()
    }
    sem.wait()
    exit(code)
}

MainActor.assumeIsolated {
    let app = NSApplication.shared
    let delegate = AppDelegate()
    app.delegate = delegate
    app.setActivationPolicy(.accessory)
    withExtendedLifetime(delegate) { app.run() }
}
