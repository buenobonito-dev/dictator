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
                        styleMask: [.titled, .closable, .nonactivatingPanel, .utilityWindow, .hudWindow],
                        backing: .buffered, defer: false)
        p.title = "Dictator"
        p.level = .floating
        p.isFloatingPanel = true
        p.hidesOnDeactivate = false
        p.collectionBehavior = [.canJoinAllSpaces, .fullScreenAuxiliary]
        p.contentView = host
        if let f = NSScreen.main?.visibleFrame {
            // abajo a la derecha, donde no tapa la lista de Ajustes del Sistema
            p.setFrameOrigin(NSPoint(x: f.maxX - p.frame.width - 24, y: f.minY + 24))
        }
        p.orderFrontRegardless()
        panel = p
        watch(permission)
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

    func close() {
        timer?.invalidate()
        timer = nil
        panel?.orderOut(nil)
        panel = nil
        onGranted = nil
    }
}

private struct GuideView: View {
    let permission: Permission
    let onClose: () -> Void

    var body: some View {
        VStack(alignment: .leading, spacing: 10) {
            Text(L("Activa «Dictator» en %@", permission.title))
                .font(.system(size: 13, weight: .semibold))
            HStack(spacing: 12) {
                Image(nsImage: NSApp.applicationIconImage)
                    .resizable().frame(width: 44, height: 44)
                    .onDrag { NSItemProvider(contentsOf: Bundle.main.bundleURL) ?? NSItemProvider() }
                    .help(L("Arrastra este icono a la lista"))
                VStack(alignment: .leading, spacing: 3) {
                    Text(L("Enciende su interruptor en la lista."))
                    Text(L("¿No aparece? Arrastra este icono a la lista."))
                        .foregroundStyle(.secondary)
                }
                .font(.system(size: 12))
            }
            HStack(spacing: 6) {
                ProgressView().controlSize(.small)
                Text(L("Esperando… se cerrará solo."))
                    .font(.system(size: 11)).foregroundStyle(.secondary)
                Spacer()
                Button(L("Cerrar"), action: onClose).controlSize(.small)
            }
        }
        .padding(14)
        .frame(width: 330)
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
