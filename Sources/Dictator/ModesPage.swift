import AppKit
import AVFoundation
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
            Card {
                Row(title: "Servicio") {
                    Picker("", selection: $settings.value.aiKind) {
                        ForEach(AIProviderKind.allCases) { Text($0.label).tag($0) }
                    }
                    .labelsHidden().frame(width: 260)
                }
                if settings.value.aiKind == .openAICompatible {
                    Row(title: "Dirección", detail: "Ollama: http://localhost:11434/v1 · LM Studio: http://localhost:1234/v1") {
                        TextField("", text: $settings.value.aiBaseURL).field().frame(width: 260)
                    }
                    Row(title: "Modelo") {
                        TextField("llama3.2", text: $settings.value.aiModelOpenAI).field().frame(width: 260)
                    }
                } else {
                    Row(title: "Modelo") {
                        TextField("claude-opus-5-5", text: $settings.value.aiModelAnthropic).field().frame(width: 260)
                    }
                }
                Row(title: settings.value.aiKind.needsKey ? "Clave de API" : "Clave de API (opcional)",
                    detail: "Se guarda en el Llavero de tu Mac.", divider: false) {
                    HStack(spacing: 6) {
                        SecureField(APIKeyStore.get(settings.value.aiKind) == nil ? L("Pega tu clave") : "••••••••",
                                    text: $apiKey)
                            .field().frame(width: 190)
                            .onSubmit { saveKey() }
                        Button(L("Guardar")) { saveKey() }.buttonStyle(PillButtonStyle())
                            .disabled(apiKey.isEmpty)
                    }
                }
            }
            HStack(spacing: 10) {
                Button(testing ? L("Probando…") : L("Probar")) { test() }
                    .buttonStyle(PillButtonStyle(primary: true)).disabled(testing)
                if let r = testResult {
                    Text(r).font(.system(size: 11)).foregroundStyle(Theme.muted).lineLimit(2)
                }
            }
            .padding(.top, 10)

            ParakeetNote(text: settings.value.aiKind == .openAICompatible && settings.value.aiBaseURL.contains("localhost")
                         ? "Con un servidor en tu Mac (Ollama, LM Studio), el texto no sale del ordenador."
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
