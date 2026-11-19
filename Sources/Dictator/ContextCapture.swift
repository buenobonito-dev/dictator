import AppKit
import ApplicationServices

/// Lo que se sabe de dónde estás dictando: la app y el texto que tienes seleccionado.
struct DictationContext: Sendable {
    var appName: String?
    var bundleID: String?
    var selectedText: String?

    /// Se capta al empezar a grabar (antes de que el pegado cambie nada).
    @MainActor
    static func capture() -> DictationContext {
        let app = NSWorkspace.shared.frontmostApplication
        var ctx = DictationContext(appName: app?.localizedName, bundleID: app?.bundleIdentifier)
        if AXIsProcessTrusted(), let pid = app?.processIdentifier {
            let el = AXUIElementCreateApplication(pid)
            var focused: CFTypeRef?
            if AXUIElementCopyAttributeValue(el, kAXFocusedUIElementAttribute as CFString, &focused) == .success,
               let f = focused {
                var sel: CFTypeRef?
                if AXUIElementCopyAttributeValue(f as! AXUIElement, kAXSelectedTextAttribute as CFString, &sel) == .success,
                   let s = sel as? String, !s.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty {
                    ctx.selectedText = String(s.prefix(4000))
                }
            }
        }
        return ctx
    }
}
