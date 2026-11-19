import AppKit
import AVFoundation
import Combine
import SwiftUI

/// Reproduce el audio guardado de un dictado.
@MainActor
final class AudioPlayback: NSObject, ObservableObject, AVAudioPlayerDelegate {
    static let shared = AudioPlayback()
    @Published private(set) var playingID: String?
    private var player: AVAudioPlayer?

    func toggle(_ id: String) {
        if playingID == id { stop(); return }
        stop()
        guard let p = try? AVAudioPlayer(contentsOf: AudioArchive.url(for: id)) else { return }
        p.delegate = self
        p.play()
        player = p
        playingID = id
    }

    func stop() {
        player?.stop()
        player = nil
        playingID = nil
    }

    nonisolated func audioPlayerDidFinishPlaying(_ player: AVAudioPlayer, successfully flag: Bool) {
        Task { @MainActor in self.stop() }
    }
}

// MARK: - Modos

struct ModesPage: View {
    @ObservedObject var settings: SettingsStore
    @ObservedObject var dictator: DictationController
    @ViewState private var apiKey = ""
    @ViewState private var testing = false
    @ViewState private var testResult: String?

    var body: some View {
        VStack(alignment: .leading, spacing: 0) {
            PageHeader(title: "Modos",
                       subtitle: "Qué hace Dictator con lo que dictas antes de pegarlo. Con instrucciones, una IA lo reescribe.")

            SectionTitle("Modo activo")
            Card {
                Row(title: "Usar", detail: "Si una app tiene su propio modo, se usa ese en esa app.", divider: false) {
                    Picker("", selection: $settings.value.activeModeID) {
                        ForEach(settings.value.modes) { Text($0.name).tag($0.id) }
                    }
                    .labelsHidden().frame(width: 180)
                }
            }

            SectionTitle("Tus modos")
            VStack(spacing: 10) {
                ForEach($settings.value.modes) { $mode in
                    ModeCard(mode: $mode, isNormal: mode.id == DictationMode.normalID) {
                        settings.value.modes.removeAll { $0.id == mode.id }
                        if settings.value.activeModeID == mode.id { settings.value.activeModeID = DictationMode.normalID }
                    }
                }
            }
            Button(L("+ Nuevo modo")) {
                let m = DictationMode(name: L("Nuevo modo"), instructions: L("Describe aquí cómo quieres el texto."))
                settings.value.modes.append(m)
            }
            .buttonStyle(PillButtonStyle())
            .padding(.top, 10)

            SectionTitle("Proveedor de IA")
            Text("Solo se usa en los modos con instrucciones. Elige lo que prefieras: gratis en tu Mac, o en la nube con más calidad.")
                .font(.system(size: 11)).foregroundStyle(Theme.muted).padding(.leading, 4).padding(.bottom, 6)
            Card {
                ForEach(Array(AIProviderKind.allCases.enumerated()), id: \.element) { i, kind in
                    ProviderRow(kind: kind, selected: settings.value.aiKind == kind,
                                last: i == AIProviderKind.allCases.count - 1) {
                        settings.value.aiKind = kind
                    }
                }
            }

            // configuración del elegido
            Card {
                VStack(alignment: .leading, spacing: 0) {
                    switch settings.value.aiKind {
                    case .ollama: OllamaSetup(settings: settings)
                    case .lmStudio: LMStudioSetup(settings: settings)
                    case .anthropic: ClaudeSetup(settings: settings, apiKey: $apiKey, onSave: saveKey)
                    case .openAICompatible: CustomSetup(settings: settings, apiKey: $apiKey, onSave: saveKey)
                    }
                }
            }
            .padding(.top, 10)

            HStack(spacing: 10) {
                Button(testing ? L("Probando…") : L("Probar")) { test() }
                    .buttonStyle(PillButtonStyle(primary: true)).disabled(testing)
                if let r = testResult {
                    Text(r).font(.system(size: 11)).foregroundStyle(Theme.muted).lineLimit(2)
                }
            }
            .padding(.top, 10)

            ParakeetNote(text: settings.value.aiKind.isLocal
                         ? "Con Ollama o LM Studio, el texto no sale de tu Mac."
                         : "Privacidad: en los modos con IA, el texto dictado (y el contexto, si lo activas) se envía al servicio elegido. El modo Normal no envía nada.")
                .padding(.top, 12)
        }
        .onChange(of: settings.value.aiKind) { _, _ in apiKey = ""; testResult = nil }
    }

    private func saveKey() {
        APIKeyStore.set(apiKey.trimmingCharacters(in: .whitespacesAndNewlines), for: settings.value.aiKind)
        apiKey = ""
        testResult = L("Clave guardada")
    }

    private func test() {
        testing = true
        testResult = nil
        let cfg = settings.value.aiConfig
        let mode = DictationMode(name: "test", instructions: L("Pon la primera letra en mayúscula y termina con un punto."))
        Task {
            do {
                let out = try await AIRewriter.rewrite(L("esto es una prueba de dictator"), mode: mode, context: nil, config: cfg)
                testResult = L("Funciona: «%@»", out)
            } catch {
                testResult = error.localizedDescription
            }
            testing = false
        }
    }
}

struct ModeCard: View {
    @Binding var mode: DictationMode
    let isNormal: Bool
    let onDelete: () -> Void

    var body: some View {
        Card {
            VStack(alignment: .leading, spacing: 8) {
                HStack {
                    TextField("", text: $mode.name).font(.system(size: 13, weight: .semibold)).textFieldStyle(.plain)
                        .disabled(isNormal)
                    Spacer()
                    if !isNormal {
                        Button(action: onDelete) { Image(systemName: "trash").font(.system(size: 11)) }
                            .buttonStyle(.plain).foregroundStyle(Theme.muted).help(L("Borrar modo"))
                    }
                }
                if isNormal {
                    Text("Pega el texto tal cual, sin IA.").font(.system(size: 11)).foregroundStyle(Theme.muted)
                } else {
                    TextEditor(text: $mode.instructions)
                        .scrollContentBackground(.hidden).font(.system(size: 12))
                        .frame(minHeight: 44).padding(4)
                        .background(RoundedRectangle(cornerRadius: 7).fill(Theme.input))
                    HStack(spacing: 8) {
                        Toggle("", isOn: $mode.useContext).toggleStyle(AccentToggleStyle())
                        Text("Usar contexto: la app y el texto que tengas seleccionado")
                            .font(.system(size: 11)).foregroundStyle(Theme.muted)
                    }
                }
                // apps en las que se usa solo
                FlowLayout(spacing: 6) {
                    ForEach(mode.apps, id: \.self) { id in
                        HStack(spacing: 4) {
                            if let icon = AppPicker.icon(id) { Image(nsImage: icon).resizable().frame(width: 14, height: 14) }
                            Text(AppPicker.displayName(id) ?? id).font(.system(size: 11))
                            Button { mode.apps.removeAll { $0 == id } } label: {
                                Image(systemName: "xmark").font(.system(size: 8, weight: .bold))
                            }
                            .buttonStyle(.plain).opacity(0.7)
                        }
                        .padding(.horizontal, 7).padding(.vertical, 3)
                        .background(Capsule().fill(Theme.hover))
                    }
                    Button(mode.apps.isEmpty ? L("+ Usar siempre en una app…") : L("+ App")) {
                        if let a = AppPicker.pick(), !mode.apps.contains(a.id) { mode.apps.append(a.id) }
                    }
                    .buttonStyle(.plain).font(.system(size: 11)).foregroundStyle(Theme.accent)
                }
            }
            .padding(12)
        }
    }
}


// MARK: - Proveedores

struct ProviderRow: View {
    let kind: AIProviderKind
    let selected: Bool
    let last: Bool
    let onSelect: () -> Void

    var body: some View {
        VStack(spacing: 0) {
            HStack(alignment: .top, spacing: 12) {
                Circle()
                    .strokeBorder(selected ? Theme.accent : Theme.faint, lineWidth: selected ? 5 : 2)
                    .frame(width: 16, height: 16).padding(.top, 2)
                Image(systemName: kind.symbol).frame(width: 18).foregroundStyle(Theme.muted).padding(.top, 1)
                VStack(alignment: .leading, spacing: 3) {
                    HStack(spacing: 6) {
                        Text(kind.label).fontWeight(.semibold)
                        if kind.isLocal { Tag("GRATIS"); Tag("PRIVADO", muted: true) }
                        else { Tag("DE PAGO", muted: true) }
                    }
                    Text(kind.detail).font(.system(size: 11)).foregroundStyle(Theme.muted)
                        .fixedSize(horizontal: false, vertical: true)
                }
                Spacer(minLength: 0)
            }
            .padding(.horizontal, 14).padding(.vertical, 10)
            .contentShape(Rectangle())
            .onTapGesture(perform: onSelect)
            if !last { Rectangle().fill(Theme.line).frame(height: 1) }
        }
    }
}

struct OllamaSetup: View {
    @ObservedObject var settings: SettingsStore
    @ViewState private var state: LocalAI.OllamaState = .checking
    @ViewState private var pulling: String?
    @ViewState private var pullProgress = 0.0
    @ViewState private var error: String?
    private let timer = Timer.publish(every: 3, on: .main, in: .common).autoconnect()

    var body: some View {
        VStack(alignment: .leading, spacing: 10) {
            switch state {
            case .checking:
                HStack { ProgressView().controlSize(.small); Text("Buscando Ollama…").font(.system(size: 12)) }
            case .notInstalled:
                step("1", "Instala Ollama (gratis).", button: L("Descargar Ollama")) {
                    NSWorkspace.shared.open(URL(string: "https://ollama.com/download")!)
                }
                Text("Cuando lo hayas instalado y abierto, esta sección lo detectará sola.")
                    .font(.system(size: 11)).foregroundStyle(Theme.muted)
            case .notRunning:
                step("1", "Ollama está instalado pero no está abierto.", button: L("Abrir Ollama")) { LocalAI.openOllama() }
            case .running(let installed):
                HStack(spacing: 6) {
                    Image(systemName: "checkmark.circle.fill").foregroundStyle(Theme.green)
                    Text("Ollama está funcionando.").font(.system(size: 12, weight: .medium))
                }
                Text("Modelo").font(.system(size: 11, weight: .semibold)).foregroundStyle(Theme.muted)
                VStack(spacing: 6) {
                    ForEach(OllamaChoice.recommended) { m in
                        modelRow(m.id, note: m.note, installed: installed.contains { $0 == m.id || $0.hasPrefix(m.id + ":") })
                    }
                    ForEach(installed.filter { n in !OllamaChoice.recommended.contains { n == $0.id } }, id: \.self) { n in
                        modelRow(n, note: L("Ya descargado"), installed: true)
                    }
                }
            }
            if let error { Text(error).font(.system(size: 11)).foregroundStyle(Theme.red) }
        }
        .padding(14)
        .task { await refresh() }
        .onReceive(timer) { _ in if pulling == nil { Task { await refresh() } } }
    }

    private func refresh() async {
        let s = await LocalAI.ollamaState()
        if s != state { state = s }
    }

    private func step(_ n: String, _ text: String, button: String, action: @escaping () -> Void) -> some View {
        HStack(spacing: 10) {
            Text(L(text)).font(.system(size: 12))
            Spacer()
            Button(button, action: action).buttonStyle(PillButtonStyle(primary: true))
        }
    }

    private func modelRow(_ id: String, note: String, installed: Bool) -> some View {
        let selected = settings.value.aiModelOllama == id
        return HStack(spacing: 10) {
            Circle().strokeBorder(selected ? Theme.accent : Theme.faint, lineWidth: selected ? 5 : 2)
                .frame(width: 14, height: 14)
            VStack(alignment: .leading, spacing: 1) {
                Text(id).font(.system(size: 12, weight: .medium, design: .monospaced))
                Text(note).font(.system(size: 11)).foregroundStyle(Theme.muted)
            }
            Spacer()
            if pulling == id {
                ProgressView(value: pullProgress).frame(width: 90).tint(Theme.accent)
                Text("\(Int(pullProgress * 100)) %").font(.system(size: 11)).foregroundStyle(Theme.muted).frame(width: 34)
            } else if installed {
                Text("Descargado").font(.system(size: 11)).foregroundStyle(Theme.green)
            } else {
                Button(L("Descargar")) { pull(id) }.buttonStyle(PillButtonStyle()).disabled(pulling != nil)
            }
        }
        .contentShape(Rectangle())
        .onTapGesture { if installed { settings.value.aiModelOllama = id } }
        .opacity(installed || pulling == id ? 1 : 0.85)
    }

    private func pull(_ id: String) {
        pulling = id
        pullProgress = 0
        error = nil
        Task {
            do {
                try await LocalAI.pullOllama(id) { p in Task { @MainActor in pullProgress = p } }
                settings.value.aiModelOllama = id
            } catch {
                self.error = error.localizedDescription
            }
            pulling = nil
            await refresh()
        }
    }
}

struct LMStudioSetup: View {
    @ObservedObject var settings: SettingsStore
    @ViewState private var models: [String]?
    @ViewState private var checked = false
    private let timer = Timer.publish(every: 3, on: .main, in: .common).autoconnect()

    var body: some View {
        VStack(alignment: .leading, spacing: 10) {
            if !checked {
                HStack { ProgressView().controlSize(.small); Text("Buscando LM Studio…").font(.system(size: 12)) }
            } else if let models {
                HStack(spacing: 6) {
                    Image(systemName: "checkmark.circle.fill").foregroundStyle(Theme.green)
                    Text("LM Studio está funcionando.").font(.system(size: 12, weight: .medium))
                }
                if models.isEmpty {
                    Text("Carga un modelo en LM Studio (pestaña Developer) y aparecerá aquí.")
                        .font(.system(size: 11)).foregroundStyle(Theme.muted)
                } else {
                    Picker("", selection: $settings.value.aiModelLMStudio) {
                        ForEach(models, id: \.self) { Text($0).tag($0) }
                    }
                    .labelsHidden().frame(maxWidth: 320)
                    .onAppear { if !models.contains(settings.value.aiModelLMStudio) { settings.value.aiModelLMStudio = models[0] } }
                }
            } else {
                HStack(spacing: 10) {
                    Text("No encuentro LM Studio. Ábrelo y activa el servidor local (Developer → Start Server).")
                        .font(.system(size: 12)).fixedSize(horizontal: false, vertical: true)
                    Spacer()
                    Button(L("Descargar LM Studio")) { NSWorkspace.shared.open(URL(string: "https://lmstudio.ai")!) }
                        .buttonStyle(PillButtonStyle())
                }
            }
        }
        .padding(14)
        .task { await refresh() }
        .onReceive(timer) { _ in Task { await refresh() } }
    }

    private func refresh() async {
        let m = await LocalAI.lmStudioModels()
        if m != models { models = m }
        checked = true
    }
}

struct ClaudeSetup: View {
    @ObservedObject var settings: SettingsStore
    @Binding var apiKey: String
    let onSave: () -> Void

    var body: some View {
        VStack(alignment: .leading, spacing: 10) {
            Text("Modelo").font(.system(size: 11, weight: .semibold)).foregroundStyle(Theme.muted)
            ForEach(ClaudeChoice.all) { c in
                let selected = settings.value.aiModelAnthropic == c.id
                HStack(spacing: 10) {
                    Circle().strokeBorder(selected ? Theme.accent : Theme.faint, lineWidth: selected ? 5 : 2)
                        .frame(width: 14, height: 14)
                    VStack(alignment: .leading, spacing: 1) {
                        Text(c.name).font(.system(size: 12, weight: .medium))
                        Text(c.note).font(.system(size: 11)).foregroundStyle(Theme.muted)
                    }
                    Spacer()
                }
                .contentShape(Rectangle())
                .onTapGesture { settings.value.aiModelAnthropic = c.id }
            }
            KeyField(kind: .anthropic, apiKey: $apiKey, onSave: onSave)
            Button(L("Conseguir una clave en console.anthropic.com")) {
                NSWorkspace.shared.open(URL(string: "https://console.anthropic.com/settings/keys")!)
            }
            .buttonStyle(.plain).font(.system(size: 11)).foregroundStyle(Theme.accent)
        }
        .padding(14)
    }
}

struct CustomSetup: View {
    @ObservedObject var settings: SettingsStore
    @Binding var apiKey: String
    let onSave: () -> Void

    var body: some View {
        VStack(alignment: .leading, spacing: 10) {
            labeled("Dirección") { TextField("https://api.openai.com/v1", text: $settings.value.aiBaseURL).field() }
            labeled("Modelo") { TextField(L("p. ej. el nombre del modelo del servicio"), text: $settings.value.aiModelOpenAI).field() }
            KeyField(kind: .openAICompatible, apiKey: $apiKey, onSave: onSave)
        }
        .padding(14)
    }

    private func labeled<C: View>(_ t: String, @ViewBuilder _ c: () -> C) -> some View {
        HStack(spacing: 10) {
            Text(L(t)).font(.system(size: 12)).frame(width: 80, alignment: .leading)
            c()
        }
    }
}

struct KeyField: View {
    let kind: AIProviderKind
    @Binding var apiKey: String
    let onSave: () -> Void

    var body: some View {
        HStack(spacing: 6) {
            Text("Clave de API").font(.system(size: 12)).frame(width: 80, alignment: .leading)
            SecureField(APIKeyStore.get(kind) == nil ? L("Pega tu clave") : "••••••••  " + L("(guardada)"), text: $apiKey)
                .field()
                .onSubmit(onSave)
            Button(L("Guardar"), action: onSave).buttonStyle(PillButtonStyle()).disabled(apiKey.isEmpty)
        }
    }
}
