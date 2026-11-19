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

private struct GuideView: View {
    let permission: Permission
    let onClose: () -> Void

    var body: some View {
        VStack(alignment: .leading, spacing: 12) {
            Text(L("Activa Dictator en «%@»", permission.title))
                .font(.system(size: 13, weight: .semibold))

            step(1, L("En la ventana de Ajustes, busca «Dictator» en la lista y enciende su interruptor."))

            HStack(alignment: .top, spacing: 10) {
                badge(2)
                VStack(alignment: .leading, spacing: 6) {
                    Text(L("¿No aparece en la lista? Arrastra este icono y suéltalo sobre la lista de apps. Después, enciende su interruptor."))
                        .font(.system(size: 12)).foregroundStyle(.secondary)
                        .fixedSize(horizontal: false, vertical: true)
                    HStack(spacing: 8) {
                        Image(nsImage: NSApp.applicationIconImage)
                            .resizable().frame(width: 36, height: 36)
                            .onDrag { NSItemProvider(contentsOf: Bundle.main.bundleURL) ?? NSItemProvider() }
                            .help(L("Arrastra este icono a la lista"))
                        Image(systemName: "arrow.right").foregroundStyle(.secondary)
                        Text(L("lista de Ajustes")).font(.system(size: 11)).foregroundStyle(.secondary)
                    }
                }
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
        .frame(width: 340)
    }

    private func badge(_ n: Int) -> some View {
        Text("\(n)").font(.system(size: 11, weight: .bold)).foregroundStyle(.white)
            .frame(width: 18, height: 18)
            .background(Circle().fill(Theme.accent))
    }

    private func step(_ n: Int, _ text: String) -> some View {
        HStack(alignment: .top, spacing: 10) {
            badge(n)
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
