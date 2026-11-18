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
        app.addItem(withTitle: "Acerca de Dictador", action: #selector(showAbout), keyEquivalent: "").target = self
        app.addItem(withTitle: "Ajustes…", action: #selector(showGeneral), keyEquivalent: ",").target = self
        app.addItem(.separator())
        app.addItem(withTitle: "Ocultar Dictador", action: #selector(NSApplication.hide(_:)), keyEquivalent: "h")
        app.addItem(withTitle: "Salir de Dictador", action: #selector(NSApplication.terminate(_:)), keyEquivalent: "q")
        appItem.submenu = app

        let editItem = NSMenuItem()
        main.addItem(editItem)
        let edit = NSMenu(title: "Edición")
        edit.addItem(withTitle: "Deshacer", action: Selector(("undo:")), keyEquivalent: "z")
        edit.addItem(withTitle: "Rehacer", action: Selector(("redo:")), keyEquivalent: "Z")
        edit.addItem(.separator())
        edit.addItem(withTitle: "Cortar", action: #selector(NSText.cut(_:)), keyEquivalent: "x")
        edit.addItem(withTitle: "Copiar", action: #selector(NSText.copy(_:)), keyEquivalent: "c")
        edit.addItem(withTitle: "Pegar", action: #selector(NSText.paste(_:)), keyEquivalent: "v")
        edit.addItem(withTitle: "Seleccionar todo", action: #selector(NSText.selectAll(_:)), keyEquivalent: "a")
        editItem.submenu = edit

        let winItem = NSMenuItem()
        main.addItem(winItem)
        let win = NSMenu(title: "Ventana")
        win.addItem(withTitle: "Cerrar", action: #selector(NSWindow.performClose(_:)), keyEquivalent: "w")
        win.addItem(withTitle: "Minimizar", action: #selector(NSWindow.performMiniaturize(_:)), keyEquivalent: "m")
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
                // el grabador: una cara gritando
                let meter = LevelMeter()
                let face = FaceAnimator(meter: meter)
                face.mode = .recording
                face.level = 0.8
                meter.push(0.8)
                let host = NSHostingView(rootView: Canvas { ctx, size in
                    face.draw(&ctx, size: size, time: 1.0)
                }.frame(width: 152, height: 152))
                host.frame = NSRect(x: 0, y: 0, width: 152, height: 152)
                let w = NSWindow(contentRect: host.frame, styleMask: .borderless, backing: .buffered, defer: false)
                w.isOpaque = false
                w.backgroundColor = .clear
                w.contentView = host
                w.orderFront(nil)
                DispatchQueue.main.asyncAfter(deadline: .now() + 0.5) {
                    save(host, "recorder")
                    NSApp.terminate(nil)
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
