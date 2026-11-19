import AppKit
import Foundation

/// El dictado de macOS tiene su propio atajo (p. ej. «Pulsar ⌘ dos veces»). Si coincide con la tecla
/// de Dictator, el modo manos libres (toque + toque) lo dispara también. Aquí se detecta para avisar.
enum SystemDictation {
    private static func value(_ key: String, _ domain: String) -> Any? {
        CFPreferencesCopyAppValue(key as CFString, domain as CFString)
    }

    static var isEnabled: Bool {
        (value("Dictation Enabled", "com.apple.assistant.support") as? Bool) ?? false
    }

    /// Máscara de la tecla modificadora del atajo de dictado (164 en las teclas simbólicas), si es de ese tipo.
    private static var shortcutModifierMask: Int? {
        guard let keys = value("AppleSymbolicHotKeys", "com.apple.symbolichotkeys") as? [String: Any],
              let entry = keys["164"] as? [String: Any],
              (entry["enabled"] as? Bool ?? (entry["enabled"] as? Int).map { $0 != 0 }) == true,
              let v = entry["value"] as? [String: Any],
              (v["type"] as? String) == "modifier",
              let params = v["parameters"] as? [Any], let first = params.first else { return nil }
        return (first as? Int) ?? (first as? NSNumber)?.intValue
    }

    /// ¿El dictado de macOS se activa con una doble pulsación de la misma tecla que usa Dictator?
    static func conflicts(with hotkey: Hotkey) -> Bool {
        guard isEnabled, let mask = shortcutModifierMask else { return false }
        switch hotkey {
        case .rightCommand: return mask & 0x100000 != 0          // ⌘
        case .rightControl: return mask & 0x40000 != 0           // ⌃
        case .fn: return mask & 0x800000 != 0                    // fn / 🌐
        case .rightOption, .leftOption: return mask & 0x80000 != 0
        }
    }

    static func openKeyboardSettings() {
        NSWorkspace.shared.open(URL(string: "x-apple.systempreferences:com.apple.Keyboard-Settings.extension")!)
    }
}
