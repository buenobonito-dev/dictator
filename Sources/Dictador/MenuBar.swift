import AppKit
import Combine

/// Icono y menú de la barra de menús.
@MainActor
final class MenuBarController: NSObject, NSMenuDelegate {
    private let item = NSStatusBar.system.statusItem(withLength: NSStatusItem.variableLength)
    private let dictator: Dictator
    private let openSettings: (SettingsTab) -> Void
    private let statusLine = NSMenuItem(title: "", action: nil, keyEquivalent: "")
    private let recentMenu = NSMenu()
    private var cancellables = Set<AnyCancellable>()
    private var currentIcon = ""

    init(dictator: Dictator, openSettings: @escaping (SettingsTab) -> Void) {
        self.dictator = dictator
        self.openSettings = openSettings
        super.init()

        let menu = NSMenu()
        menu.delegate = self
        statusLine.isEnabled = false
        menu.addItem(statusLine)
        menu.addItem(.separator())
        let recent = NSMenuItem(title: L("Recientes"), action: nil, keyEquivalent: "")
        recent.submenu = recentMenu
        menu.addItem(recent)
        menu.addItem(entry(L("Historial…"), #selector(showHistory)))
        menu.addItem(entry(L("Ajustes…"), #selector(showSettings), key: ","))
        menu.addItem(.separator())
        menu.addItem(entry(L("Acerca de Dictador"), #selector(showAbout)))
        menu.addItem(entry("☕ " + L("Invítame a un café"), #selector(donate)))
        menu.addItem(.separator())
        menu.addItem(entry(L("Salir de Dictador"), #selector(quit), key: "q"))
        item.menu = menu
        item.button?.toolTip = "Dictador"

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
        }
        statusLine.title = dictator.statusText
    }

    func menuWillOpen(_ menu: NSMenu) {
        statusLine.title = dictator.statusText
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
    @objc private func showSettings() { openSettings(.general) }
    @objc private func showAbout() { openSettings(.about) }
    @objc private func donate() { NSWorkspace.shared.open(AppInfo.donationOrFallbackURL) }
    @objc private func quit() { NSApp.terminate(nil) }

    /// Iconos «template» (macOS los tiñe según el tema), dibujados en código.
    static func icon(_ kind: String) -> NSImage {
        let size = NSSize(width: 22, height: 22)
        let img = NSImage(size: size, flipped: false) { rect in
            let c = NSPoint(x: rect.midX, y: rect.midY)
            NSColor.black.setFill()
            switch kind {
            case "rec":
                let r: CGFloat = 6.6
                NSBezierPath(ovalIn: NSRect(x: c.x - r, y: c.y - r, width: 2 * r, height: 2 * r)).fill()
            case "busy":
                let r: CGFloat = 1.75
                for dx in [-5.5, 0, 5.5] as [CGFloat] {
                    NSBezierPath(ovalIn: NSRect(x: c.x + dx - r, y: c.y - r, width: 2 * r, height: 2 * r)).fill()
                }
            default:
                // cara rellena con ojos y bigote recortados
                let r: CGFloat = 9.2
                NSBezierPath(ovalIn: NSRect(x: c.x - r, y: c.y - r, width: 2 * r, height: 2 * r)).fill()
                NSGraphicsContext.current?.compositingOperation = .clear
                for sx in [-1.0, 1.0] as [CGFloat] {
                    let ex = c.x + sx * r * 0.38
                    NSBezierPath(ovalIn: NSRect(x: ex - 1.5, y: c.y + r * 0.30 - 1.75, width: 3, height: 3.5)).fill()
                    let brow = NSBezierPath()
                    brow.lineWidth = 1.3
                    brow.lineCapStyle = .round
                    brow.move(to: NSPoint(x: c.x + sx * r * 0.62, y: c.y + r * 0.66))
                    brow.line(to: NSPoint(x: c.x + sx * r * 0.18, y: c.y + r * 0.50))
                    brow.stroke()
                }
                NSBezierPath(roundedRect: NSRect(x: c.x - r * 0.21, y: c.y - r * 0.44, width: r * 0.42, height: r * 0.22),
                             xRadius: 0.6, yRadius: 0.6).fill()
            }
            return true
        }
        img.isTemplate = true
        return img
    }
}
