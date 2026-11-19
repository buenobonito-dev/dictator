import AppKit
import SwiftUI

/// Asistente flotante que acompaña al usuario mientras está en Ajustes del Sistema:
/// le dice qué activar y le ofrece el icono de Dictator para arrastrarlo a la lista.
/// Se cierra solo en cuanto el permiso queda concedido y devuelve Dictator al frente.
@MainActor
final class PermissionGuide {
    static let shared = PermissionGuide()

    private var panel: NSPanel?
    private var timer: Timer?
    private var onGranted: (() -> Void)?

    func show(for permission: Permission, onGranted: @escaping () -> Void) {
        close()
        self.onGranted = onGranted
        permission.request()
        guard permission != .microphone else {      // el micrófono usa el aviso del sistema
            watch(permission)
            return
        }
        let view = GuideView(permission: permission) { [weak self] in self?.close() }
        let host = NSHostingView(rootView: view)
        host.frame.size = host.fittingSize
        let p = NSPanel(contentRect: NSRect(origin: .zero, size: host.fittingSize),
                        styleMask: [.titled, .closable, .nonactivatingPanel, .utilityWindow],
                        backing: .buffered, defer: false)
        p.title = "Dictator"
        p.level = .floating
        p.isFloatingPanel = true
        p.hidesOnDeactivate = false
        p.collectionBehavior = [.canJoinAllSpaces, .fullScreenAuxiliary]
        p.contentView = host
        place(p)
        p.orderFrontRegardless()
        // Ajustes del Sistema tarda un momento en abrir su ventana: recolocar al lado
        for delay in [0.6, 1.4] {
            DispatchQueue.main.asyncAfter(deadline: .now() + delay) { [weak self, weak p] in
                guard let p, self?.panel === p else { return }
                self?.place(p)
            }
        }
        panel = p
        watch(permission)
    }

    /// Coloca el panel junto a la ventana de Ajustes del Sistema (a su derecha, o a su izquierda
    /// si no cabe). Si no la encuentra, abajo a la derecha de la pantalla.
    private func place(_ p: NSPanel) {
        let size = p.frame.size
        guard let screen = NSScreen.main else { return }
        let vf = screen.visibleFrame
        if let r = Self.systemSettingsFrame() {
            let right = r.maxX + 12, left = r.minX - 12 - size.width
            let x = right + size.width <= vf.maxX ? right : max(vf.minX, left)
            let y = min(max(vf.minY, r.maxY - size.height - 40), vf.maxY - size.height)
            p.setFrameOrigin(NSPoint(x: x, y: y))
        } else {
            p.setFrameOrigin(NSPoint(x: vf.maxX - size.width - 24, y: vf.minY + 24))
        }
    }

    /// Marco (en coordenadas de AppKit) de la ventana principal de Ajustes del Sistema.
    static func systemSettingsFrame() -> NSRect? {
        guard let app = NSRunningApplication.runningApplications(withBundleIdentifier: "com.apple.systempreferences").first,
              let list = CGWindowListCopyWindowInfo([.optionOnScreenOnly, .excludeDesktopElements], kCGNullWindowID)
                as? [[String: Any]] else { return nil }
        let primaryHeight = NSScreen.screens.first?.frame.height ?? 0
        for w in list {
            guard (w[kCGWindowOwnerPID as String] as? pid_t) == app.processIdentifier,
                  (w[kCGWindowLayer as String] as? Int) == 0,
                  let b = w[kCGWindowBounds as String] as? [String: CGFloat],
                  let x = b["X"], let y = b["Y"], let wd = b["Width"], let h = b["Height"], wd > 300 else { continue }
            return NSRect(x: x, y: primaryHeight - y - h, width: wd, height: h)
        }
        return nil
    }

    private func watch(_ permission: Permission) {
        timer = Timer.scheduledTimer(withTimeInterval: 0.5, repeats: true) { [weak self] _ in
            MainActor.assumeIsolated {
                guard let self, permission.isGranted else { return }
                let done = self.onGranted
                self.close()
                NSApp.activate(ignoringOtherApps: true)
                done?()
            }
        }
    }

    /// Para las capturas de `--snapshot`.
    static func preview(_ p: Permission) -> some View { GuideView(permission: p) {} }

    func close() {
        timer?.invalidate()
        timer = nil
        panel?.orderOut(nil)
        panel = nil
        onGranted = nil
    }
}

struct GuideView: View {
    let permission: Permission
    let onClose: () -> Void
    @ViewState private var hovering = false

    private var icon: some View {
        Image(nsImage: NSApp.applicationIconImage ?? NSImage()).resizable()
    }

    var body: some View {
        VStack(alignment: .leading, spacing: 12) {
            // cabecera
            HStack(spacing: 10) {
                icon.frame(width: 30, height: 30)
                VStack(alignment: .leading, spacing: 1) {
                    Text(L("Activa Dictator")).font(.system(size: 14, weight: .bold))
                    Text(L("en «%@»", permission.title)).font(.system(size: 11)).foregroundStyle(.secondary)
                }
            }

            // paso 1: encender el interruptor (con dibujo de la fila)
            step(1, L("Enciende el interruptor de Dictator en la lista:"))
            HStack(spacing: 8) {
                icon.frame(width: 18, height: 18)
                Text("Dictator").font(.system(size: 12))
                Spacer()
                Capsule().fill(Color.accentColor).frame(width: 28, height: 16)
                    .overlay(alignment: .trailing) { Circle().fill(.white).frame(width: 13, height: 13).padding(1.5) }
            }
            .padding(.horizontal, 10).padding(.vertical, 7)
            .background(RoundedRectangle(cornerRadius: 7).fill(Color.primary.opacity(0.06)))
            .padding(.leading, 26)

            // paso 2: arrastrar si no aparece
            step(2, L("¿No está en la lista? Arrastra esto dentro de la lista:"))
            HStack(spacing: 8) {
                Image(systemName: "line.3.horizontal").font(.system(size: 11)).foregroundStyle(.secondary)
                icon.frame(width: 22, height: 22)
                Text("Dictator").font(.system(size: 12, weight: .semibold))
                Spacer()
                Text(L("Arrástrame")).font(.system(size: 11)).foregroundStyle(.secondary)
                Image(systemName: "arrow.up.left").font(.system(size: 11, weight: .semibold)).foregroundStyle(Color.accentColor)
            }
            .padding(.horizontal, 10).padding(.vertical, 7)
            .background(RoundedRectangle(cornerRadius: 7).fill(Color.accentColor.opacity(hovering ? 0.16 : 0.08)))
            .overlay(RoundedRectangle(cornerRadius: 7).strokeBorder(Color.accentColor.opacity(0.6),
                                                                    style: StrokeStyle(lineWidth: 1, dash: [4, 3])))
            .padding(.leading, 26)
            .overlay(AppDragSource())          // arrastre nativo, como desde el Finder
            .onHover { hovering = $0 }

            Button(L("O muéstralo en el Finder y arrástralo desde allí")) {
                NSWorkspace.shared.activateFileViewerSelecting([Bundle.main.bundleURL])
            }
            .buttonStyle(.link).font(.system(size: 11))
            .padding(.leading, 26)

            Divider()
            HStack(spacing: 6) {
                ProgressView().controlSize(.small)
                Text(L("Esperando… se cerrará solo.")).font(.system(size: 11)).foregroundStyle(.secondary)
                Spacer()
                Button(L("Cerrar"), action: onClose).controlSize(.small)
            }
        }
        .padding(14)
        .frame(width: 320)
    }

    private func step(_ n: Int, _ text: String) -> some View {
        HStack(alignment: .firstTextBaseline, spacing: 8) {
            Text("\(n)").font(.system(size: 11, weight: .bold)).foregroundStyle(.white)
                .frame(width: 18, height: 18).background(Circle().fill(Color.accentColor))
            Text(text).font(.system(size: 12)).fixedSize(horizontal: false, vertical: true)
        }
    }
}

/// Repara permisos «atascados»: borra los registros antiguos de Dictator en macOS
/// (p. ej. de una versión anterior con otra firma) para poder concederlos de nuevo.
enum PermissionRepair {
    static func reset() {
        let id = Bundle.main.bundleIdentifier ?? "io.github.dictator.Dictator"
        for service in ["ListenEvent", "Accessibility", "PostEvent"] {
            let p = Process()
            p.executableURL = URL(fileURLWithPath: "/usr/bin/tccutil")
            p.arguments = ["reset", service, id]
            try? p.run()
            p.waitUntilExit()
        }
    }
}

/// Zona que se arrastra como si fuera Dictator.app en el Finder (una URL de archivo),
/// que es lo que aceptan las listas de Privacidad de Ajustes del Sistema.
struct AppDragSource: NSViewRepresentable {
    func makeNSView(context: Context) -> DragView { DragView() }
    func updateNSView(_ nsView: DragView, context: Context) {}

    final class DragView: NSView, NSDraggingSource {
        private var downEvent: NSEvent?

        override func acceptsFirstMouse(for event: NSEvent?) -> Bool { true }
        override func resetCursorRects() { addCursorRect(bounds, cursor: .openHand) }
        override func mouseDown(with event: NSEvent) { downEvent = event }

        override func mouseDragged(with event: NSEvent) {
            guard let down = downEvent else { return }
            downEvent = nil
            let url = Bundle.main.bundleURL as NSURL
            let item = NSDraggingItem(pasteboardWriter: url)
            let icon = NSWorkspace.shared.icon(forFile: Bundle.main.bundlePath)
            let p = convert(down.locationInWindow, from: nil)
            item.setDraggingFrame(NSRect(x: p.x - 24, y: p.y - 24, width: 48, height: 48), contents: icon)
            beginDraggingSession(with: [item], event: down, source: self)
        }

        func draggingSession(_ session: NSDraggingSession,
                             sourceOperationMaskFor context: NSDraggingContext) -> NSDragOperation {
            context == .outsideApplication ? [.copy, .link, .generic] : []
        }
    }
}
