import Combine
import CoreGraphics
import Foundation

// MARK: - Tecla de dictado

enum Hotkey: String, Codable, CaseIterable, Identifiable {
    case rightCommand = "right_command"
    case rightOption = "right_option"
    case leftOption = "left_option"
    case rightControl = "right_control"
    case fn

    var id: String { rawValue }

    /// Código de tecla virtual.
    var keyCode: Int64 {
        switch self {
        case .rightCommand: 54
        case .rightOption: 61
        case .leftOption: 58
        case .rightControl: 62
        case .fn: 63
        }
    }

    /// Máscara exacta (dependiente del dispositivo) que indica si esa tecla está pulsada.
    var flagMask: UInt64 {
        switch self {
        case .rightCommand: 0x10
        case .rightOption: 0x40
        case .leftOption: 0x20
        case .rightControl: 0x2000
        case .fn: CGEventFlags.maskSecondaryFn.rawValue
        }
    }

    var label: String {
        switch self {
        case .rightCommand: L("⌘ Command derecho")
        case .rightOption: L("⌥ Option derecho")
        case .leftOption: L("⌥ Option izquierdo")
        case .rightControl: L("⌃ Control derecho")
        case .fn: L("fn / 🌐 Globo")
        }
    }

    var shortLabel: String { String(label.split(separator: " ", maxSplits: 1).last ?? "") }
}

// MARK: - Indicador flotante

enum IndicatorStyle: String, Codable, CaseIterable, Identifiable {
    case face, pill
    var id: String { rawValue }
    var label: String { self == .face ? L("Cara") : L("Píldora") }
}

enum IndicatorPosition: String, Codable, CaseIterable, Identifiable {
    case top, bottom, custom
    var id: String { rawValue }
    var label: String {
        switch self {
        case .top: L("Arriba")
        case .bottom: L("Abajo")
        case .custom: L("Libre")
        }
    }
}

enum IndicatorVisibility: String, Codable, CaseIterable, Identifiable {
    case always, whileRecording, never
    var id: String { rawValue }
    var label: String {
        switch self {
        case .always: L("Siempre")
        case .whileRecording: L("Solo al grabar")
        case .never: L("Nunca")
        }
    }
}

// MARK: - Modelos

struct WhisperModel: Identifiable, Hashable {
    enum Engine: Hashable { case whisper, parakeet }

    /// Whisper: nombre de la carpeta en huggingface.co/argmaxinc/whisperkit-coreml
    let id: String
    let name: String
    let detail: String
    let size: String
    let speed: Int
    let accuracy: Int
    var engine: Engine = .whisper

    /// Parakeet no admite vocabulario ni frase de estilo.
    var supportsPrompt: Bool { engine == .whisper }

    /// Whisper Turbo se entrenó solo para transcribir: no traduce. Small y Base sí.
    var canTranslate: Bool { engine == .whisper && !id.contains("turbo") }

    static let all: [WhisperModel] = [
        .init(id: "openai_whisper-large-v3-v20240930_turbo_632MB", name: "Turbo",
              detail: "Casi la máxima precisión, y ligero.",
              size: "632 MB", speed: 4, accuracy: 4),
        .init(id: "parakeet-ultra", name: "Parakeet Ultra",
              detail: "Rapidísimo. 25 idiomas europeos. No usa vocabulario ni frase de estilo.",
              size: "650 MB", speed: 5, accuracy: 4, engine: .parakeet),
        .init(id: "openai_whisper-large-v3-v20240930_turbo", name: "Turbo completo",
              detail: "Un pelín más preciso, ocupa más.",
              size: "1,6 GB", speed: 4, accuracy: 5),
        .init(id: "openai_whisper-small_216MB", name: "Small",
              detail: "Rápido, para frases cortas.",
              size: "216 MB", speed: 5, accuracy: 2),
        .init(id: "openai_whisper-base", name: "Base",
              detail: "El más pequeño.",
              size: "145 MB", speed: 5, accuracy: 1),
    ]

    static let defaultID = all[0].id
    static func named(_ id: String) -> WhisperModel { all.first { $0.id == id } ?? all[0] }
}

let languages: [(code: String?, name: String)] = [
    (nil, "Detectar automáticamente"), ("es", "Español"), ("en", "Inglés"),
    ("ca", "Catalán"), ("gl", "Gallego"), ("eu", "Euskera"), ("fr", "Francés"),
    ("pt", "Portugués"), ("it", "Italiano"), ("de", "Alemán"),
]

// MARK: - Ajustes

struct Replacement: Codable, Hashable, Identifiable {
    var id = UUID()
    var from: String
    var to: String

    enum CodingKeys: String, CodingKey { case from, to }
}

struct Settings: Codable, Equatable {
    var hotkey: Hotkey = .rightCommand
    var model: String = WhisperModel.defaultID
    var language: String? = nil
    var initialPrompt: String = ""   // opcional: cada palabra añade tiempo a cada dictado
    var useStylePrompt = false       // la frase se guarda aunque esté desactivada
    var vocabulary: [String] = []
    var replacements: [Replacement] = []
    var restoreClipboard = true
    var autoEnter = false
    var sounds = true
    var showRecorder = true
    var indicatorStyle: IndicatorStyle = .face
    var indicatorPosition: IndicatorPosition = .bottom
    var indicatorVisibility: IndicatorVisibility = .always
    /// Posición libre: centro de la carita como fracción de la pantalla (0…1).
    var indicatorCustomX: Double = 0.5
    var indicatorCustomY: Double = 0.08
    var translateToEnglish = false
    var duckAudio = true
    var saveAudio = true
    var modes: [DictationMode] = DictationMode.defaults
    var activeModeID: String = DictationMode.normalID
    var aiKind: AIProviderKind = .ollama          // gratis y privado por defecto
    var aiBaseURL = "https://api.openai.com/v1"   // para «otro servicio compatible»
    var aiModelAnthropic = "claude-haiku-5-5"
    var aiModelOpenAI = ""
    var aiModelOllama = "qwen2.5:7b"
    var aiModelLMStudio = ""
    var showInDock = false   // si no, solo con la ventana de ajustes abierta
    var onboardingDone = false

    init() {}

    /// Modo que toca: el de la app donde dictas, si alguno la tiene asignada; si no, el activo.
    func mode(for bundleID: String?) -> DictationMode {
        if let b = bundleID, let m = modes.first(where: { $0.apps.contains(b) }) { return m }
        return modes.first { $0.id == activeModeID } ?? modes[0]
    }

    var aiConfig: AIConfig {
        let model: String
        switch aiKind {
        case .ollama: model = aiModelOllama
        case .lmStudio: model = aiModelLMStudio
        case .anthropic: model = aiModelAnthropic
        case .openAICompatible: model = aiModelOpenAI
        }
        return AIConfig(kind: aiKind, baseURL: aiKind.baseURL ?? aiBaseURL, model: model,
                        apiKey: aiKind.needsKey ? APIKeyStore.get(aiKind) : nil)
    }

    /// Frase que se le pasa a Whisper (vacía si el interruptor está apagado).
    var activeStylePrompt: String { useStylePrompt ? initialPrompt : "" }

    // Decodificación tolerante: claves que falten toman su valor por defecto.
    init(from decoder: Decoder) throws {
        let c = try decoder.container(keyedBy: CodingKeys.self)
        let d = Settings()
        hotkey = (try? c.decode(Hotkey.self, forKey: .hotkey)) ?? d.hotkey
        model = (try? c.decode(String.self, forKey: .model)) ?? d.model
        language = (try? c.decodeIfPresent(String.self, forKey: .language)) ?? d.language
        initialPrompt = (try? c.decode(String.self, forKey: .initialPrompt)) ?? d.initialPrompt
        // versiones anteriores: si había frase, se usaba
        useStylePrompt = (try? c.decode(Bool.self, forKey: .useStylePrompt))
            ?? !initialPrompt.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty
        vocabulary = (try? c.decode([String].self, forKey: .vocabulary)) ?? d.vocabulary
        replacements = (try? c.decode([Replacement].self, forKey: .replacements)) ?? d.replacements
        restoreClipboard = (try? c.decode(Bool.self, forKey: .restoreClipboard)) ?? d.restoreClipboard
        autoEnter = (try? c.decode(Bool.self, forKey: .autoEnter)) ?? d.autoEnter
        sounds = (try? c.decode(Bool.self, forKey: .sounds)) ?? d.sounds
        showRecorder = (try? c.decode(Bool.self, forKey: .showRecorder)) ?? d.showRecorder
        indicatorStyle = (try? c.decode(IndicatorStyle.self, forKey: .indicatorStyle)) ?? d.indicatorStyle
        indicatorPosition = (try? c.decode(IndicatorPosition.self, forKey: .indicatorPosition)) ?? d.indicatorPosition
        indicatorVisibility = (try? c.decode(IndicatorVisibility.self, forKey: .indicatorVisibility))
            ?? (showRecorder ? .always : .never)
        indicatorCustomX = (try? c.decode(Double.self, forKey: .indicatorCustomX)) ?? d.indicatorCustomX
        indicatorCustomY = (try? c.decode(Double.self, forKey: .indicatorCustomY)) ?? d.indicatorCustomY
        translateToEnglish = (try? c.decode(Bool.self, forKey: .translateToEnglish)) ?? d.translateToEnglish
        duckAudio = (try? c.decode(Bool.self, forKey: .duckAudio)) ?? d.duckAudio
        saveAudio = (try? c.decode(Bool.self, forKey: .saveAudio)) ?? d.saveAudio
        modes = (try? c.decode([DictationMode].self, forKey: .modes)) ?? d.modes
        if !modes.contains(where: { $0.id == DictationMode.normalID }) { modes.insert(DictationMode.defaults[0], at: 0) }
        activeModeID = (try? c.decode(String.self, forKey: .activeModeID)) ?? d.activeModeID
        aiKind = (try? c.decode(AIProviderKind.self, forKey: .aiKind)) ?? d.aiKind
        aiBaseURL = (try? c.decode(String.self, forKey: .aiBaseURL)) ?? d.aiBaseURL
        aiModelAnthropic = (try? c.decode(String.self, forKey: .aiModelAnthropic)) ?? d.aiModelAnthropic
        aiModelOpenAI = (try? c.decode(String.self, forKey: .aiModelOpenAI)) ?? d.aiModelOpenAI
        aiModelOllama = (try? c.decode(String.self, forKey: .aiModelOllama)) ?? d.aiModelOllama
        aiModelLMStudio = (try? c.decode(String.self, forKey: .aiModelLMStudio)) ?? d.aiModelLMStudio
        showInDock = (try? c.decode(Bool.self, forKey: .showInDock)) ?? d.showInDock
        onboardingDone = (try? c.decode(Bool.self, forKey: .onboardingDone)) ?? d.onboardingDone
        if WhisperModel.all.first(where: { $0.id == model }) == nil { model = d.model }
    }
}

@MainActor
final class SettingsStore: ObservableObject {
    @Published var value: Settings {
        didSet { if value != oldValue { scheduleSave() } }
    }
    private(set) var isFirstRun: Bool
    private let url = AppInfo.dataDirectory.appendingPathComponent("settings.json")
    private var saveTask: Task<Void, Never>?

    init() {
        if let data = try? Data(contentsOf: url),
           let s = try? JSONDecoder().decode(Settings.self, from: data) {
            value = s
            isFirstRun = false
        } else {
            value = Settings()
            isFirstRun = true
            LegacyImport.importSettings(into: &value)
            save()
        }
    }

    private func scheduleSave() {
        saveTask?.cancel()
        saveTask = Task { [weak self] in
            try? await Task.sleep(nanoseconds: 300_000_000)
            guard !Task.isCancelled else { return }
            self?.save()
        }
    }

    func save() {
        let enc = JSONEncoder()
        enc.outputFormatting = [.prettyPrinted, .sortedKeys]
        if let data = try? enc.encode(value) {
            try? data.write(to: url, options: .atomic)
        }
    }
}

// MARK: - Importar ajustes e historial de la versión Python (si existe)

enum LegacyImport {
    static let legacyDir = FileManager.default.urls(for: .applicationSupportDirectory, in: .userDomainMask)[0]
        .appendingPathComponent("Dictador", isDirectory: true)

    static func importSettings(into s: inout Settings) {
        guard let data = try? Data(contentsOf: legacyDir.appendingPathComponent("config.json")),
              let obj = try? JSONSerialization.jsonObject(with: data) as? [String: Any] else { return }
        if let h = obj["hotkey"] as? String, let hk = Hotkey(rawValue: h) { s.hotkey = hk }
        if let l = obj["language"] as? String { s.language = l }
        if let p = obj["initial_prompt"] as? String { s.initialPrompt = p; s.useStylePrompt = !p.isEmpty }
        if let v = obj["vocabulary"] as? [String] { s.vocabulary = v }
        if let r = obj["replacements"] as? [String: String] {
            s.replacements = r.sorted { $0.key < $1.key }.map { Replacement(from: $0.key, to: $0.value) }
        }
        if let b = obj["restore_clipboard"] as? Bool { s.restoreClipboard = b }
        if let b = obj["auto_enter"] as? Bool { s.autoEnter = b }
        if let b = obj["sounds"] as? Bool { s.sounds = b }
        if let b = obj["show_recorder"] as? Bool { s.showRecorder = b }
        if let b = obj["show_in_dock"] as? Bool { s.showInDock = b }
        NSLog("Dictator: ajustes importados de la versión anterior")
    }

    static func legacyHistory() -> [HistoryEntry] {
        guard let data = try? Data(contentsOf: legacyDir.appendingPathComponent("history.json")) else { return [] }
        return (try? JSONDecoder().decode([HistoryEntry].self, from: data)) ?? []
    }
}
