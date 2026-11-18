import AppKit
import ApplicationServices
import AVFoundation
import ServiceManagement

enum Permission: String, CaseIterable, Identifiable {
    case microphone, inputMonitoring, accessibility

    var id: String { rawValue }

    var title: String {
        switch self {
        case .microphone: L("Micrófono")
        case .inputMonitoring: L("Monitorización de entrada")
        case .accessibility: L("Accesibilidad")
        }
    }

    var explanation: String {
        switch self {
        case .microphone: L("Para oír tu voz. Solo se abre mientras grabas.")
        case .inputMonitoring: L("Para detectar tu tecla de dictado en cualquier app.")
        case .accessibility: L("Para pegar el texto (⌘V) donde tengas el cursor. Sin él, el texto queda copiado.")
        }
    }

    var symbol: String {
        switch self {
        case .microphone: "mic.fill"
        case .inputMonitoring: "keyboard"
        case .accessibility: "hand.raised.fill"
        }
    }

    private var settingsAnchor: String {
        switch self {
        case .microphone: "Privacy_Microphone"
        case .inputMonitoring: "Privacy_ListenEvent"
        case .accessibility: "Privacy_Accessibility"
        }
    }

    var isGranted: Bool {
        switch self {
        case .microphone: AVCaptureDevice.authorizationStatus(for: .audio) == .authorized
        case .inputMonitoring: CGPreflightListenEventAccess()
        case .accessibility: AXIsProcessTrusted()
        }
    }

    /// Pide el permiso (muestra el aviso del sistema la primera vez) y, si ya se denegó, abre su panel.
    @MainActor
    func request() {
        switch self {
        case .microphone:
            switch AVCaptureDevice.authorizationStatus(for: .audio) {
            case .notDetermined: AVCaptureDevice.requestAccess(for: .audio) { _ in }
            default: openSettings()
            }
        case .inputMonitoring:
            if !CGRequestListenEventAccess() { openSettings() }
        case .accessibility:
            let key = kAXTrustedCheckOptionPrompt.takeUnretainedValue() as String
            if !AXIsProcessTrustedWithOptions([key: true] as CFDictionary) { openSettings() }
        }
    }

    func openSettings() {
        let url = URL(string: "x-apple.systempreferences:com.apple.preference.security?\(settingsAnchor)")!
        NSWorkspace.shared.open(url)
    }

    static var allGranted: Bool { allCases.allSatisfy(\.isGranted) }
}

enum LoginItem {
    static var isEnabled: Bool { SMAppService.mainApp.status == .enabled }

    static func set(_ on: Bool) throws {
        if on { try SMAppService.mainApp.register() } else { try SMAppService.mainApp.unregister() }
    }

    static var needsApproval: Bool { SMAppService.mainApp.status == .requiresApproval }
}
