import AppKit
import Combine

/// Icono y menú de la barra de menús.
@MainActor
final class MenuBarController: NSObject, NSMenuDelegate {
    private let item: NSStatusItem
    static let autosaveName = "DictatorStatusItem"
    private let dictator: DictationController
    private let openSettings: (SettingsTab) -> Void
    private let statusLine = NSMenuItem(title: "", action: nil, keyEquivalent: "")
    private let recentMenu = NSMenu()
    private let modeMenu = NSMenu()
    private var cancellables = Set<AnyCancellable>()
    private var currentIcon = ""
    private var lookTimer: Timer?

    init(dictator: DictationController, openSettings: @escaping (SettingsTab) -> Void) {
        self.dictator = dictator
        self.openSettings = openSettings
        // Los iconos nuevos entran por la izquierda y, con la barra llena, acaban detrás del notch.
        // Pedimos a macOS que coloque el de Dictator cerca de los del sistema (a la derecha).
        let key = "NSStatusItem Preferred Position \(Self.autosaveName)"
        if UserDefaults.standard.object(forKey: key) == nil { UserDefaults.standard.set(230, forKey: key) }
        item = NSStatusBar.system.statusItem(withLength: NSStatusItem.variableLength)
        item.autosaveName = Self.autosaveName
        super.init()

        let menu = NSMenu()
        menu.delegate = self
        statusLine.isEnabled = false
        menu.addItem(statusLine)
        menu.addItem(.separator())
        let recent = NSMenuItem(title: L("Recientes"), action: nil, keyEquivalent: "")
        recent.submenu = recentMenu
        menu.addItem(recent)
        let modes = NSMenuItem(title: L("Modo"), action: nil, keyEquivalent: "")
        modes.submenu = modeMenu
        menu.addItem(modes)
        menu.addItem(entry(L("Transcribir archivo…"), #selector(transcribeFile)))
        menu.addItem(entry(L("Historial…"), #selector(showHistory)))
        menu.addItem(entry(L("Ajustes…"), #selector(showSettings), key: ","))
        menu.addItem(.separator())
        menu.addItem(entry(L("Acerca de Dictator"), #selector(showAbout)))
        menu.addItem(entry("☕ " + L("Invítame a un café"), #selector(donate)))
        menu.addItem(.separator())
        menu.addItem(entry(L("Salir de Dictator"), #selector(quit), key: "q"))
        item.menu = menu
        item.button?.toolTip = "Dictator"

        dictator.objectWillChange
            .receive(on: RunLoop.main)
            .sink { [weak self] in self?.refresh() }
            .store(in: &cancellables)
        refresh()
    }

    private func entry(_ title: String, _ sel: Selector, key: String = "") -> NSMenuItem {
        let i = NSMenuItem(title: title, action: sel, keyEquivalent: key)
        i.target = self
        return i
    }

    private func refresh() {
        let kind = dictator.recording ? "rec" : (dictator.busy || !dictator.isReady) ? "busy" : "idle"
        if kind != currentIcon {
            currentIcon = kind
            item.button?.image = Self.icon(kind)
            // transcribiendo / cargando: los ojos miran a un lado y a otro
            lookTimer?.invalidate()
            lookTimer = nil
            if kind == "busy" {
                var step = 0
                lookTimer = Timer.scheduledTimer(withTimeInterval: 0.35, repeats: true) { [weak self] _ in
                    MainActor.assumeIsolated {
                        step += 1
                        self?.item.button?.image = Self.icon("busy", look: [0, 1, 0, -1][step % 4])
                    }
                }
            }
        }
        statusLine.title = dictator.statusText
    }

    func menuWillOpen(_ menu: NSMenu) {
        statusLine.title = dictator.statusText
        modeMenu.removeAllItems()
        let s = dictator.settings.value
        for m in s.modes {
            let i = entry(m.name, #selector(pickMode(_:)))
            i.representedObject = m.id
            i.state = m.id == s.activeModeID ? .on : .off
            if !m.apps.isEmpty {
                i.toolTip = L("Automático en: %@", m.apps.compactMap(AppPicker.displayName).joined(separator: ", "))
            }
            modeMenu.addItem(i)
        }
        modeMenu.addItem(.separator())
        modeMenu.addItem(entry(L("Editar modos…"), #selector(showModes)))
        recentMenu.removeAllItems()
        let items = dictator.history.items.prefix(8)
        if items.isEmpty {
            let e = NSMenuItem(title: L("(vacío)"), action: nil, keyEquivalent: "")
            e.isEnabled = false
            recentMenu.addItem(e)
        }
        for h in items {
            let label = h.text.count <= 60 ? h.text : String(h.text.prefix(57)) + "…"
            let i = entry(label, #selector(copyRecent(_:)))
            i.representedObject = h.text
            i.toolTip = L("Clic para copiar")
            recentMenu.addItem(i)
        }
    }

    @objc private func copyRecent(_ sender: NSMenuItem) {
        if let t = sender.representedObject as? String { Paster.setClipboard(t) }
    }
    @objc private func showHistory() { openSettings(.history) }
    @objc private func showModes() { openSettings(.modes) }
    @objc private func transcribeFile() { dictator.chooseFileToTranscribe() }
    @objc private func pickMode(_ sender: NSMenuItem) {
        if let id = sender.representedObject as? String { dictator.settings.value.activeModeID = id }
    }
    @objc private func showSettings() { openSettings(.general) }
    @objc private func showAbout() { openSettings(.about) }
    @objc private func donate() { NSWorkspace.shared.open(AppInfo.donationOrFallbackURL) }
    @objc private func quit() { NSApp.terminate(nil) }

    /// Icono «template» de la barra de menús (macOS lo tiñe según el tema), en vectorial.
    /// - idle: la cara en contorno
    /// - rec: la cara rellena, con el bigote más grande
    /// - busy: contorno, con los ojos mirando a un lado (`look` de -1 a 1)
    static func icon(_ kind: String, look: CGFloat = 0) -> NSImage {
        let img = NSImage(size: NSSize(width: 18, height: 18), flipped: false) { rect in
            let c = NSPoint(x: rect.midX, y: rect.midY)
            let r: CGFloat = 7.7
            let filled = kind == "rec"
            NSColor.black.set()

            let head = NSBezierPath(ovalIn: NSRect(x: c.x - r, y: c.y - r, width: 2 * r, height: 2 * r))
            if filled {
                head.fill()
                NSGraphicsContext.current?.compositingOperation = .clear   // rasgos recortados
            } else {
                let ring = NSBezierPath(ovalIn: NSRect(x: c.x - r + 0.7, y: c.y - r + 0.7,
                                                       width: 2 * r - 1.4, height: 2 * r - 1.4))
                ring.lineWidth = 1.4
                ring.stroke()
            }

            let dx = kind == "busy" ? look * 1.1 : 0
            for sx in [-1.0, 1.0] as [CGFloat] {
                // ojo
                NSBezierPath(ovalIn: NSRect(x: c.x + sx * 2.6 - 1.0 + dx, y: c.y - 0.4, width: 2.0, height: 2.5)).fill()
                // ceja de enfado: más baja hacia el centro
                let brow = NSBezierPath()
                brow.lineWidth = 1.35
                brow.lineCapStyle = .round
                brow.move(to: NSPoint(x: c.x + sx * 3.9, y: c.y + 3.4))
                brow.line(to: NSPoint(x: c.x + sx * 1.15, y: c.y + 2.45))
                brow.stroke()
            }
            // bigote de cepillo
            let mw: CGFloat = filled ? 5.4 : 4.4, mh: CGFloat = filled ? 2.6 : 1.9
            NSBezierPath(roundedRect: NSRect(x: c.x - mw / 2, y: c.y - 3.3 - mh / 2, width: mw, height: mh),
                         xRadius: 0.7, yRadius: 0.7).fill()
            return true
        }
        img.isTemplate = true
        img.accessibilityDescription = "Dictator"
        return img
    }
}
