import AppKit
import Combine
import SwiftUI
import WhisperKit

@MainActor
final class AppDelegate: NSObject, NSApplicationDelegate, NSWindowDelegate {
    private var settings: SettingsStore!
    private var history: HistoryStore!
    private var dictator: Dictator!
    private var menuBar: MenuBarController!
    private var hud: RecorderHUD!
    private let nav = SettingsNavigation()
    private var window: NSWindow?
    private var cancellables = Set<AnyCancellable>()

    func applicationDidFinishLaunching(_ note: Notification) {
        settings = SettingsStore()
        history = HistoryStore(importLegacy: settings.isFirstRun)
        dictator = Dictator(settings: settings, history: history)
        hud = RecorderHUD(meter: dictator.recorder.meter)
        menuBar = MenuBarController(dictator: dictator) { [weak self] tab in self?.showSettings(tab) }
        installMainMenu()

        dictator.objectWillChange
            .receive(on: RunLoop.main)
            .sink { [weak self] in
                guard let self else { return }
                hud.update(recording: dictator.recording, busy: dictator.busy,
                           enabled: settings.value.showRecorder)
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

        if !settings.value.onboardingDone || !Permission.allGranted {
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

    func applicationWillTerminate(_ notification: Notification) { settings?.save() }

    // MARK: ventana de ajustes

    func showSettings(_ tab: SettingsTab?) {
        if let tab { nav.tab = tab }
        if window == nil {
            let root = SettingsRootView(nav: nav, dictator: dictator, settings: settings, history: history)
            let w = NSWindow(contentRect: NSRect(x: 0, y: 0, width: 880, height: 620),
                             styleMask: [.titled, .closable, .miniaturizable, .resizable, .fullSizeContentView],
                             backing: .buffered, defer: false)
            w.title = "Dictador"
            w.titlebarAppearsTransparent = true
            w.isReleasedWhenClosed = false
            w.contentView = NSHostingView(rootView: root)
            w.minSize = NSSize(width: 760, height: 520)
            w.center()
            w.setFrameAutosaveName("DictadorSettings")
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
        let app = NSMenu(title: "Dictador")
        app.addItem(withTitle: L("Acerca de Dictador"), action: #selector(showAbout), keyEquivalent: "").target = self
        app.addItem(withTitle: L("Ajustes…"), action: #selector(showGeneral), keyEquivalent: ",").target = self
        app.addItem(.separator())
        app.addItem(withTitle: L("Ocultar Dictador"), action: #selector(NSApplication.hide(_:)), keyEquivalent: "h")
        app.addItem(withTitle: L("Salir de Dictador"), action: #selector(NSApplication.terminate(_:)), keyEquivalent: "q")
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
        func save(_ view: NSView, _ name: String) {
            view.layoutSubtreeIfNeeded()
            guard let rep = view.bitmapImageRepForCachingDisplay(in: view.bounds) else { return }
            view.cacheDisplay(in: view.bounds, to: rep)
            try? rep.representation(using: .png, properties: [:])?.write(to: dir.appendingPathComponent(name + ".png"))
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
//   Dictador --transcribe audio.wav [--language es] [--model <id>]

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
        let t1 = Date()
        let text = try await t.transcribe(audio, language: value("--language"), prompt: value("--prompt"))
        print(text)
        FileHandle.standardError.write(String(format: "%.1f s de audio en %.2f s\n",
            Double(audio.count) / 16_000, Date().timeIntervalSince(t1)).data(using: .utf8)!)
        return 0
    } catch {
        FileHandle.standardError.write("Error: \(error)\n".data(using: .utf8)!)
        return 1
    }
}

let arguments = CommandLine.arguments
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
