import CoreGraphics
import Foundation

/// Escucha (sin bloquear) la tecla de dictado y Esc en todo el sistema con un CGEventTap.
/// Requiere el permiso «Monitorización de entrada».
final class HotkeyMonitor {
    var hotkey: Hotkey
    /// (pulsada) — se llama en el hilo principal.
    var onHotkey: ((Bool) -> Void)?
    /// keycode de cualquier otra tecla pulsada.
    var onKeyDown: ((Int64) -> Void)?

    private var tap: CFMachPort?
    private var source: CFRunLoopSource?

    init(hotkey: Hotkey) { self.hotkey = hotkey }

    var isRunning: Bool { tap != nil }

    /// Devuelve `false` si el sistema no deja crear el tap (falta permiso).
    @discardableResult
    func start() -> Bool {
        if tap != nil { return true }
        let mask = (1 << CGEventType.flagsChanged.rawValue) | (1 << CGEventType.keyDown.rawValue)
        let refcon = Unmanaged.passUnretained(self).toOpaque()
        guard let tap = CGEvent.tapCreate(
            tap: .cgSessionEventTap, place: .headInsertEventTap, options: .listenOnly,
            eventsOfInterest: CGEventMask(mask),
            callback: { _, type, event, refcon in
                guard let refcon else { return Unmanaged.passUnretained(event) }
                let me = Unmanaged<HotkeyMonitor>.fromOpaque(refcon).takeUnretainedValue()
                me.handle(type: type, event: event)
                return Unmanaged.passUnretained(event)
            },
            userInfo: refcon) else { return false }
        self.tap = tap
        let src = CFMachPortCreateRunLoopSource(nil, tap, 0)
        CFRunLoopAddSource(CFRunLoopGetMain(), src, .commonModes)
        CGEvent.tapEnable(tap: tap, enable: true)
        source = src
        return true
    }

    func stop() {
        if let tap { CGEvent.tapEnable(tap: tap, enable: false) }
        if let source { CFRunLoopRemoveSource(CFRunLoopGetMain(), source, .commonModes) }
        tap = nil
        source = nil
    }

    private func handle(type: CGEventType, event: CGEvent) {
        switch type {
        case .tapDisabledByTimeout, .tapDisabledByUserInput:
            if let tap { CGEvent.tapEnable(tap: tap, enable: true) }
        case .flagsChanged:
            let code = event.getIntegerValueField(.keyboardEventKeycode)
            if code == hotkey.keyCode {
                onHotkey?(event.flags.rawValue & hotkey.flagMask != 0)
            }
        case .keyDown:
            onKeyDown?(event.getIntegerValueField(.keyboardEventKeycode))
        default:
            break
        }
    }
}
