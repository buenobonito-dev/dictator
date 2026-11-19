import AppKit
import SwiftUI

enum SettingsTab: String, CaseIterable, Identifiable {
    case general, model, vocabulary, modes, history, permissions, about
    var id: String { rawValue }

    var title: String {
        switch self {
        case .general: L("General")
        case .model: L("Modelo e idioma")
        case .vocabulary: L("Vocabulario")
        case .modes: L("Modos")
        case .history: L("Historial")
        case .permissions: L("Permisos")
        case .about: L("Acerca de")
        }
    }

    var symbol: String {
        switch self {
        case .general: "gearshape"
        case .model: "waveform"
        case .vocabulary: "text.book.closed"
        case .modes: "wand.and.stars"
        case .history: "clock"
        case .permissions: "lock.shield"
        case .about: "info.circle"
        }
    }
}

final class SettingsNavigation: ObservableObject {
    @Published var tab: SettingsTab = .general
}

struct SettingsRootView: View {
    @ObservedObject var nav: SettingsNavigation
    @ObservedObject var dictator: DictationController
    @ObservedObject var settings: SettingsStore
    @ObservedObject var history: HistoryStore

    var body: some View {
        HStack(spacing: 0) {
            sidebar
            Rectangle().fill(Theme.line).frame(width: 1)
            ScrollView {
                Group {
                    switch nav.tab {
                    case .general: GeneralPage(dictator: dictator, settings: settings, history: history)
                    case .model: ModelPage(dictator: dictator, settings: settings)
                    case .vocabulary: VocabularyPage(settings: settings)
                    case .modes: ModesPage(settings: settings, dictator: dictator)
                    case .history: HistoryPage(history: history, dictator: dictator, settings: settings)
                    case .permissions: PermissionsPage(dictator: dictator)
                    case .about: AboutPage()
                    }
                }
                .frame(maxWidth: 640, alignment: .leading)
                .frame(maxWidth: .infinity, alignment: .leading)
                .padding(.horizontal, 24).padding(.top, 18).padding(.bottom, 20)
            }
            .background(Theme.bg)
        }
        .foregroundStyle(Theme.text)
        .font(.system(size: 13))
        .frame(minWidth: 640, minHeight: 460)
        .overlay(alignment: .bottom) { Toast(message: $dictator.lastMessage) }
    }

    private var sidebar: some View {
        VStack(alignment: .leading, spacing: 2) {
            HStack(spacing: 10) {
                StillFaceView().frame(width: 34, height: 34)
                VStack(alignment: .leading, spacing: 0) {
                    Text("Dictator").font(.system(size: 15, weight: .bold))
                    Text("Voz a texto, en local").font(.system(size: 11)).foregroundStyle(Theme.muted).lineLimit(1)
                }
            }
            .padding(.horizontal, 6).padding(.bottom, 12)

            ForEach(SettingsTab.allCases) { tab in
                let active = nav.tab == tab
                Button { nav.tab = tab } label: {
                    HStack(spacing: 10) {
                        Image(systemName: tab.symbol).frame(width: 16)
                        Text(tab.title).lineLimit(1)
                        Spacer()
                        if tab == .permissions && !Permission.allGranted {
                            Circle().fill(Theme.accent).frame(width: 7, height: 7)
                        }
                    }
                    .font(.system(size: 13, weight: active ? .semibold : .regular))
                    .foregroundStyle(active ? Theme.accent : Theme.text)
                    .padding(.horizontal, 10).padding(.vertical, 5)
                    .background(RoundedRectangle(cornerRadius: 7).fill(active ? Theme.accentSoft : .clear))
                    .contentShape(Rectangle())
                }
                .buttonStyle(.plain)
            }

            Spacer()

            Button { NSWorkspace.shared.open(AppInfo.donationOrFallbackURL) } label: {
                HStack(spacing: 8) {
                    Text("☕")
                    Text("Invítame a un café").fontWeight(.medium)
                }
                .frame(maxWidth: .infinity, alignment: .leading)
                .padding(.horizontal, 10).padding(.vertical, 7)
                .contentShape(Rectangle())
            }
            .buttonStyle(.plain)
            .foregroundStyle(Theme.muted)

            StatusBadge(dictator: dictator)
        }
        .padding(.horizontal, 12).padding(.vertical, 18)
        .frame(width: 208)
        .background(Theme.side)
    }
}

struct StatusBadge: View {
    @ObservedObject var dictator: DictationController
    @ViewState private var pulse = false

    var body: some View {
        let color = dictator.recording ? Theme.red : (dictator.busy || !dictator.isReady) ? Theme.accent2 : Theme.green
        let animating = dictator.recording || dictator.busy || !dictator.isReady
        HStack(spacing: 8) {
            Circle().fill(color).frame(width: 8, height: 8)
                .opacity(animating && pulse ? 0.35 : 1)
                .animation(animating ? .easeInOut(duration: 0.5).repeatForever() : .default, value: pulse)
                .onAppear { pulse = true }
            Text(dictator.statusText).font(.system(size: 12)).foregroundStyle(Theme.muted).lineLimit(2)
        }
        .padding(10)
        .frame(maxWidth: .infinity, alignment: .leading)
        .background(RoundedRectangle(cornerRadius: 10).fill(Theme.card))
    }
}

struct Toast: View {
    @Binding var message: String?
    var body: some View {
        Group {
            if let message {
                Text(message)
                    .font(.system(size: 12)).foregroundStyle(.white)
                    .padding(.horizontal, 14).padding(.vertical, 7)
                    .background(RoundedRectangle(cornerRadius: 8).fill(Color(white: 0.11)))
                    .padding(.bottom, 18)
                    .transition(.move(edge: .bottom).combined(with: .opacity))
                    .task(id: message) {
                        try? await Task.sleep(nanoseconds: 2_500_000_000)
                        withAnimation { self.message = nil }
                    }
            }
        }
        .animation(.easeOut(duration: 0.2), value: message)
    }
}

// MARK: - General

struct GeneralPage: View {
    @ObservedObject var dictator: DictationController
    @ObservedObject var settings: SettingsStore
    @ObservedObject var history: HistoryStore
    @ViewState private var launchAtLogin = LoginItem.isEnabled
    @ViewState private var placing = false
    @ViewState private var dictationConflict = false
    private let conflictTimer = Timer.publish(every: 2, on: .main, in: .common).autoconnect()

    var body: some View {
        VStack(alignment: .leading, spacing: 0) {
            PageHeader(title: "General", subtitle: "Habla en cualquier app. El texto aparece donde tengas el cursor.")

            SectionTitle("Atajo")
            Card {
                Row(title: "Tecla para dictar", detail: "Mantén y suelta para pegar · Toque: manos libres · esc: cancelar",
                    divider: false) {
                    Picker("", selection: $settings.value.hotkey) {
                        ForEach(Hotkey.allCases) { Text($0.label).tag($0) }
                    }
                    .labelsHidden().frame(width: 190)
                }
            }

            if dictationConflict {
                HStack(alignment: .top, spacing: 8) {
                    Image(systemName: "exclamationmark.triangle.fill").foregroundStyle(Theme.accent2)
                    VStack(alignment: .leading, spacing: 6) {
                        Text("El dictado de macOS también se activa pulsando esta tecla dos veces, así que puede saltar a la vez que Dictator. Cambia su atajo en Teclado → Dictado (por ejemplo a «Pulsar 🌐») o desactívalo.")
                            .font(.system(size: 11)).foregroundStyle(Theme.muted)
                            .fixedSize(horizontal: false, vertical: true)
                        Button("Abrir ajustes de Teclado") { SystemDictation.openKeyboardSettings() }
                            .buttonStyle(PillButtonStyle())
                    }
                }
                .padding(12)
                .background(RoundedRectangle(cornerRadius: 10).fill(Theme.accent2.opacity(0.12)))
                .padding(.top, 8)
            }

            SectionTitle("Indicador")
            Card {
                Row(title: "Mostrar a Dictator", detail: "Pequeñito y tranquilo hasta que dictas.") {
                    Picker("", selection: $settings.value.indicatorVisibility) {
                        ForEach(IndicatorVisibility.allCases) { Text($0.label).tag($0) }
                    }
                    .labelsHidden().frame(width: 150)
                }
                Row(title: "Estilo") {
                    Picker("", selection: $settings.value.indicatorStyle) {
                        ForEach(IndicatorStyle.allCases) { Text($0.label).tag($0) }
                    }
                    .pickerStyle(.segmented).labelsHidden().frame(width: 150)
                }
                .disabled(settings.value.indicatorVisibility == .never)
                Row(title: "Posición", divider: settings.value.indicatorPosition == .custom) {
                    HStack(spacing: 8) {
                        Picker("", selection: Binding(get: { settings.value.indicatorPosition }, set: { p in
                            settings.value.indicatorPosition = p
                            if p == .custom, !placing {
                                DispatchQueue.main.async { RecorderHUD.shared?.beginPlacement(); placing = true }
                            } else if p != .custom, placing {
                                RecorderHUD.shared?.endPlacement(); placing = false
                            }
                        })) {
                            ForEach(IndicatorPosition.allCases) { Text($0.label).tag($0) }
                        }
                        .pickerStyle(.segmented).labelsHidden().frame(width: 200)
                    }
                }
                .disabled(settings.value.indicatorVisibility == .never)
                if settings.value.indicatorPosition == .custom {
                    Row(title: placing ? "Arrastra a Dictator a su sitio" : "Colocar a mano",
                        detail: placing ? "Cuando esté donde no moleste, pulsa Listo." : "Llévalo a cualquier parte de la pantalla.",
                        divider: false) {
                        Button(placing ? L("Listo") : L("Colocar")) {
                            if placing { RecorderHUD.shared?.endPlacement() } else { RecorderHUD.shared?.beginPlacement() }
                            placing.toggle()
                        }
                        .buttonStyle(PillButtonStyle(primary: true))
                        .fixedSize()
                    }
                }
            }

            SectionTitle("Comportamiento")
            Card {
                Row(title: "Pulsar Enter después de pegar", detail: "Ideal para chats.") {
                    Toggle("", isOn: $settings.value.autoEnter).toggleStyle(AccentToggleStyle())
                }
                Row(title: "Sonidos") {
                    Toggle("", isOn: $settings.value.sounds).toggleStyle(AccentToggleStyle())
                }
                Row(title: "Silenciar el audio mientras grabas", detail: "Para que la música no se cuele en el dictado.") {
                    Toggle("", isOn: $settings.value.duckAudio).toggleStyle(AccentToggleStyle())
                }
                Row(title: "Restaurar portapapeles") {
                    Toggle("", isOn: $settings.value.restoreClipboard).toggleStyle(AccentToggleStyle())
                }
                Row(title: "Mostrar siempre en el Dock", detail: "Si no, solo aparece con esta ventana abierta.") {
                    Toggle("", isOn: $settings.value.showInDock).toggleStyle(AccentToggleStyle())
                }
                Row(title: "Abrir al iniciar sesión",
                    detail: LoginItem.needsApproval ? "Apruébalo en Ajustes del Sistema → General → Ítems de inicio." : nil,
                    divider: false) {
                    Toggle("", isOn: Binding(get: { launchAtLogin }, set: { on in
                        do { try LoginItem.set(on) } catch {
                            dictator.lastMessage = L("No se pudo cambiar: %@", error.localizedDescription)
                        }
                        launchAtLogin = LoginItem.isEnabled
                    })).toggleStyle(AccentToggleStyle())
                }
            }

            SectionTitle("Tu uso")
            HStack(spacing: 8) {
                Stat(value: history.averageWPM.map { "\($0)" } ?? "—", label: "ppm de media")
                Stat(value: history.wordsThisWeek.formatted(), label: "palabras esta semana")
                let m = history.minutesSaved
                Stat(value: m < 60 ? "\(Int(m.rounded())) min" : String(format: "%.1f h", m / 60),
                     label: "ahorrados vs. teclear")
            }
            Text(L("%@ palabras en total · %d dictados", history.totalWords.formatted(), history.items.count))
                .font(.system(size: 11)).foregroundStyle(Theme.faint)
                .padding(.top, 6).padding(.leading, 4)
        }
        .onAppear {
            launchAtLogin = LoginItem.isEnabled
            dictationConflict = SystemDictation.conflicts(with: settings.value.hotkey)
        }
        .onReceive(conflictTimer) { _ in
            let c = SystemDictation.conflicts(with: settings.value.hotkey)
            if c != dictationConflict { dictationConflict = c }
        }
        .onDisappear {
            if placing { RecorderHUD.shared?.endPlacement(); placing = false }
        }
    }
}

struct HowTo: View {
    var title: String? = nil
    var keycap: String? = nil
    let text: String
    var body: some View {
        VStack(alignment: .leading, spacing: 4) {
            if let title { Text(L(title)).fontWeight(.bold) }
            if let keycap { Keycap(text: keycap) }
            Text(L(text)).font(.system(size: 12)).foregroundStyle(Theme.muted)
                .fixedSize(horizontal: false, vertical: true)
        }
        .padding(.horizontal, 14).padding(.vertical, 12)
        .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .topLeading)
        .background(Theme.card)
        .clipShape(RoundedRectangle(cornerRadius: 12))
        .overlay(RoundedRectangle(cornerRadius: 12).stroke(Theme.line))
    }
}

struct Keycap: View {
    let text: String
    var body: some View {
        Text(text).font(.system(size: 12, weight: .semibold))
            .padding(.horizontal, 7).frame(minWidth: 26, minHeight: 22)
            .background(RoundedRectangle(cornerRadius: 6).fill(Theme.input))
            .overlay(RoundedRectangle(cornerRadius: 6).stroke(Theme.line))
    }
}

struct Stat: View {
    let value: String
    let label: String
    var body: some View {
        VStack(alignment: .leading, spacing: 2) {
            Text(value).font(.system(size: 17, weight: .bold)).tracking(-0.3)
                .foregroundStyle(Theme.gradient)
            Text(L(label)).font(.system(size: 11)).foregroundStyle(Theme.muted)
                .lineLimit(1).minimumScaleFactor(0.8)
        }
        .padding(.horizontal, 12).padding(.vertical, 8)
        .frame(maxWidth: .infinity, alignment: .leading)
        .background(Theme.card)
        .clipShape(RoundedRectangle(cornerRadius: 12))
        .overlay(RoundedRectangle(cornerRadius: 12).stroke(Theme.line))
    }
}

// MARK: - Modelo e idioma

struct ModelPage: View {
    @ObservedObject var dictator: DictationController
    @ObservedObject var settings: SettingsStore
    @ViewState private var refresh = 0

    var body: some View {
        VStack(alignment: .leading, spacing: 0) {
            PageHeader(title: "Modelo e idioma",
                       subtitle: "Todo se ejecuta en tu Mac. Tu voz nunca sale del ordenador.")
            SectionTitle("Modelo de voz")
            Card {
                ForEach(Array(WhisperModel.all.enumerated()), id: \.element.id) { i, m in
                    modelRow(m, recommended: i == 0, last: i == WhisperModel.all.count - 1)
                }
            }
            .id(refresh)
            modelStatus.padding(.top, 10)
            HStack(spacing: 8) {
                Text(L("Modelos en este Mac: %@", ModelStorage.format(ModelStorage.totalSize)))
                    .font(.system(size: 11)).foregroundStyle(Theme.muted)
                Button(L("Mostrar en Finder")) { ModelStorage.revealInFinder() }
                    .buttonStyle(.plain).font(.system(size: 11)).foregroundStyle(Theme.accent)
                Spacer()
            }
            .padding(.top, 6).padding(.leading, 4)
            .id(refresh)

            SectionTitle("Idioma")
            Card {
                Row(title: "Idioma de dictado", detail: "Fíjalo si siempre hablas el mismo.") {
                    Picker("", selection: $settings.value.language) {
                        ForEach(languages, id: \.name) { Text(L($0.name)).tag($0.code) }
                    }
                    .labelsHidden().frame(width: 200)
                }
                Row(title: "Traducir al inglés",
                    detail: WhisperModel.named(settings.value.model).canTranslate
                        ? "Hablas en cualquier idioma y escribe en inglés (traducción literal)."
                        : "Turbo y Parakeet no traducen. Usa Small o Base, o el modo «Inglés» (con IA, más natural).",
                    divider: false) {
                    Toggle("", isOn: Binding(get: { settings.value.translateToEnglish && WhisperModel.named(settings.value.model).canTranslate },
                                             set: { settings.value.translateToEnglish = $0 }))
                        .toggleStyle(AccentToggleStyle())
                        .disabled(!WhisperModel.named(settings.value.model).canTranslate)
                }
            }

            SectionTitle("Estilo")
            if !WhisperModel.named(settings.value.model).supportsPrompt {
                ParakeetNote(text: "Parakeet no usa la frase de estilo. Elige un modelo Whisper para usarla.")
            }
            Card {
                Row(title: "Frase de estilo",
                    detail: "Opcional. Whisper imita cómo está escrita. Añade unas décimas.",
                    divider: false) {
                    Toggle("", isOn: $settings.value.useStylePrompt).toggleStyle(AccentToggleStyle())
                }
                TextEditor(text: $settings.value.initialPrompt)
                    .scrollContentBackground(.hidden)
                    .font(.system(size: 13))
                    .frame(minHeight: 36)
                    .padding(4)
                    .background(RoundedRectangle(cornerRadius: 7).fill(Theme.input))
                    .overlay(alignment: .topLeading) {
                        if settings.value.initialPrompt.isEmpty {
                            Text("Ej.: Hola, ¿qué tal? Te escribo para…")
                                .font(.system(size: 13)).foregroundStyle(Theme.faint)
                                .padding(.horizontal, 11).padding(.vertical, 6)
                                .allowsHitTesting(false)
                        }
                    }
                    .padding(.horizontal, 14).padding(.bottom, 12)
                    .disabled(!settings.value.useStylePrompt)
                    .opacity(settings.value.useStylePrompt ? 1 : 0.45)
            }
        }
    }

    private var isDownloading: Bool {
        if case .downloading = dictator.modelState { return true }
        return false
    }

    @ViewBuilder private var modelStatus: some View {
        switch dictator.modelState {
        case .downloading(let p):
            VStack(alignment: .leading, spacing: 6) {
                Text(L("Descargando %@… %d %%", L(WhisperModel.named(settings.value.model).name), Int(p * 100)))
                    .font(.system(size: 12)).foregroundStyle(Theme.muted)
                ProgressView(value: p).tint(Theme.accent)
            }
        case .loading:
            HStack(spacing: 8) {
                ProgressView().controlSize(.small)
                Text("Preparando el modelo para el Neural Engine. La primera vez puede tardar un par de minutos.")
                    .font(.system(size: 12)).foregroundStyle(Theme.muted)
            }
        case .failed(let e):
            HStack {
                Text(L("No se pudo cargar el modelo: %@", e)).font(.system(size: 12)).foregroundStyle(Theme.red)
                Button("Reintentar") { dictator.loadModel(settings.value.model) }.buttonStyle(PillButtonStyle())
            }
        default:
            EmptyView()
        }
    }

    private func modelRow(_ m: WhisperModel, recommended: Bool, last: Bool) -> some View {
        let selected = settings.value.model == m.id
        let downloaded = Transcriber.isDownloaded(m.id)
        let present = ModelStorage.isPresent(m.id)
        let onDisk = present ? ModelStorage.size(of: m.id) : 0
        return VStack(spacing: 0) {
            HStack(spacing: 14) {
                Circle()
                    .strokeBorder(selected ? Theme.accent : Theme.faint, lineWidth: selected ? 5 : 2)
                    .frame(width: 18, height: 18)
                VStack(alignment: .leading, spacing: 2) {
                    HStack(spacing: 6) {
                        Text(L(m.name)).fontWeight(.bold).lineLimit(1).fixedSize()
                        if recommended { Tag("RECOMENDADO") }
                        if downloaded && !selected { Tag("DESCARGADO", muted: true) }
                        if present && !downloaded && !(selected && isDownloading) { Tag("INCOMPLETO", muted: true) }
                    }
                    Text(L(m.detail) + " · " + L(m.size)).font(.system(size: 12)).foregroundStyle(Theme.muted)
                }
                Spacer()
                VStack(alignment: .trailing, spacing: 4) {
                    Meter(label: "Velocidad", value: m.speed)
                    Meter(label: "Precisión", value: m.accuracy)
                }
                if present && !selected {
                    Button {
                        try? Transcriber.delete(m.id)
                        refresh += 1
                    } label: {
                        Image(systemName: "trash").font(.system(size: 12))
                    }
                    .buttonStyle(.plain).foregroundStyle(Theme.muted)
                    .help(L("Borrar del Mac (%@)", ModelStorage.format(onDisk)))
                    .frame(width: 22)
                } else {
                    Color.clear.frame(width: 22, height: 1)
                }
            }
            .padding(.horizontal, 14).padding(.vertical, 9)
            .contentShape(Rectangle())
            .onTapGesture {
                guard !selected else { return }
                settings.value.model = m.id
                dictator.lastMessage = downloaded ? L("Cargando modelo…") : L("Descargando modelo (%@)…", L(m.size))
            }
            .contextMenu {
                if present && !selected {
                    Button(L("Borrar del Mac (%@)", ModelStorage.format(onDisk))) {
                        try? Transcriber.delete(m.id)
                        refresh += 1
                    }
                }
            }
            if !last { Rectangle().fill(Theme.line).frame(height: 1) }
        }
    }
}

struct Tag: View {
    let text: String
    var muted = false
    init(_ text: String, muted: Bool = false) { self.text = text; self.muted = muted }
    var body: some View {
        Text(L(text)).font(.system(size: 10, weight: .bold)).lineLimit(1).fixedSize()
            .foregroundStyle(muted ? Theme.muted : Theme.accent)
            .padding(.horizontal, 6).padding(.vertical, 1)
            .background(RoundedRectangle(cornerRadius: 5).fill(muted ? Theme.hover : Theme.accentSoft))
    }
}

struct Meter: View {
    let label: String
    let value: Int
    var body: some View {
        HStack(spacing: 6) {
            Text(L(label)).font(.system(size: 11)).foregroundStyle(Theme.muted).lineLimit(1).fixedSize()
            HStack(spacing: 2) {
                ForEach(1...5, id: \.self) { i in
                    RoundedRectangle(cornerRadius: 2).fill(i <= value ? Theme.accent : Theme.line)
                        .frame(width: 10, height: 4)
                }
            }
        }
    }
}

// MARK: - Vocabulario

struct ParakeetNote: View {
    let text: String
    var body: some View {
        HStack(alignment: .top, spacing: 6) {
            Image(systemName: "info.circle").foregroundStyle(Theme.accent)
            Text(L(text)).font(.system(size: 11)).foregroundStyle(Theme.muted)
                .fixedSize(horizontal: false, vertical: true)
        }
        .padding(.horizontal, 4).padding(.bottom, 6)
    }
}

struct VocabularyPage: View {
    @ObservedObject var settings: SettingsStore
    @ViewState private var newWord = ""

    var body: some View {
        VStack(alignment: .leading, spacing: 0) {
            PageHeader(title: "Vocabulario", subtitle: "Palabras que Dictator debe reconocer y correcciones automáticas.")
            if !WhisperModel.named(settings.value.model).supportsPrompt {
                ParakeetNote(text: "Con Parakeet las palabras clave no se usan; los reemplazos sí. Añade aquí cómo lo escribe mal (p. ej. «clockcode» → «Claude Code»).")
                    .padding(.top, 10)
            }

            SectionTitle("Palabras clave")
            Card {
                FlowLayout(spacing: 6) {
                    ForEach(Array(settings.value.vocabulary.enumerated()), id: \.offset) { i, w in
                        HStack(spacing: 4) {
                            Text(w).fontWeight(.medium)
                            Button { settings.value.vocabulary.remove(at: i) } label: {
                                Image(systemName: "xmark").font(.system(size: 9, weight: .bold))
                            }
                            .buttonStyle(.plain).opacity(0.7)
                        }
                        .foregroundStyle(Theme.accent)
                        .padding(.leading, 10).padding(.trailing, 8).padding(.vertical, 4)
                        .background(Capsule().fill(Theme.accentSoft))
                    }
                    TextField("Añade nombres, marcas, jerga… y pulsa Enter", text: $newWord)
                        .textFieldStyle(.plain)
                        .frame(minWidth: 240)
                        .padding(4)
                        .onSubmit {
                            let w = newWord.trimmingCharacters(in: .whitespaces)
                            if !w.isEmpty, !settings.value.vocabulary.contains(w) { settings.value.vocabulary.append(w) }
                            newWord = ""
                        }
                }
                .padding(.horizontal, 16).padding(.vertical, 12)
                .frame(maxWidth: .infinity, alignment: .leading)
            }

            SectionTitle("Reemplazos")
            Card {
                if settings.value.replacements.isEmpty {
                    Text("Sin reemplazos. Ej.: «cloud code» → «Claude Code»")
                        .foregroundStyle(Theme.muted)
                        .padding(16).frame(maxWidth: .infinity, alignment: .leading)
                }
                ForEach($settings.value.replacements) { $r in
                    VStack(spacing: 0) {
                        HStack(spacing: 8) {
                            TextField("Si oye…", text: $r.from).field()
                            Text("→").foregroundStyle(Theme.faint)
                            TextField("Escribe…", text: $r.to).field()
                            Button { settings.value.replacements.removeAll { $0.id == r.id } } label: {
                                Image(systemName: "xmark").font(.system(size: 11, weight: .semibold))
                            }
                            .buttonStyle(.plain).foregroundStyle(Theme.muted).frame(width: 24)
                        }
                        .padding(.horizontal, 16).padding(.vertical, 8)
                        if r.id != settings.value.replacements.last?.id {
                            Rectangle().fill(Theme.line).frame(height: 1)
                        }
                    }
                }
            }
            Button("+ Añadir reemplazo") { settings.value.replacements.append(Replacement(from: "", to: "")) }
                .buttonStyle(PillButtonStyle())
                .padding(.top, 10)
        }
    }
}

/// Disposición en filas que saltan de línea (para las «chips» del vocabulario).
struct FlowLayout: Layout {
    var spacing: CGFloat = 6

    func sizeThatFits(proposal: ProposedViewSize, subviews: Subviews, cache: inout ()) -> CGSize {
        let maxW = proposal.width ?? .infinity
        var x: CGFloat = 0, y: CGFloat = 0, rowH: CGFloat = 0, widest: CGFloat = 0
        for s in subviews {
            let sz = s.sizeThatFits(.unspecified)
            if x > 0, x + sz.width > maxW { x = 0; y += rowH + spacing; rowH = 0 }
            x += sz.width + spacing
            rowH = max(rowH, sz.height)
            widest = max(widest, x)
        }
        return CGSize(width: min(widest, maxW), height: y + rowH)
    }

    func placeSubviews(in bounds: CGRect, proposal: ProposedViewSize, subviews: Subviews, cache: inout ()) {
        var x = bounds.minX, y = bounds.minY, rowH: CGFloat = 0
        for (i, s) in subviews.enumerated() {
            var sz = s.sizeThatFits(.unspecified)
            if x > bounds.minX, x + sz.width > bounds.maxX { x = bounds.minX; y += rowH + spacing; rowH = 0 }
            // el último (campo de texto) ocupa el resto de la fila
            if i == subviews.count - 1 { sz.width = max(sz.width, bounds.maxX - x) }
            s.place(at: CGPoint(x: x, y: y), proposal: ProposedViewSize(sz))
            x += sz.width + spacing
            rowH = max(rowH, sz.height)
        }
    }
}

// MARK: - Historial

struct HistoryPage: View {
    @ObservedObject var history: HistoryStore
    @ObservedObject var dictator: DictationController
    @ObservedObject var settings: SettingsStore
    @ObservedObject private var player = AudioPlayback.shared
    @ViewState private var dropping = false
    @ViewState private var query = ""
    @ViewState private var copiedID: String?

    private var filtered: [HistoryEntry] {
        let q = query.trimmingCharacters(in: .whitespaces).lowercased()
        return q.isEmpty ? history.items : history.items.filter { $0.text.lowercased().contains(q) }
    }

    private var grouped: [(day: String, items: [HistoryEntry])] {
        var out: [(String, [HistoryEntry])] = []
        for e in filtered {
            let d = Self.dayLabel(e.date)
            if out.last?.0 == d { out[out.count - 1].1.append(e) } else { out.append((d, [e])) }
        }
        return out.map { (day: $0.0, items: $0.1) }
    }

    static func dayLabel(_ d: Date) -> String {
        let cal = Calendar.current
        if cal.isDateInToday(d) { return L("Hoy") }
        if cal.isDateInYesterday(d) { return L("Ayer") }
        let f = DateFormatter()
        f.locale = Locale(identifier: Bundle.main.preferredLocalizations.first ?? "en")
        f.setLocalizedDateFormatFromTemplate("EEEEdMMMM")
        return f.string(from: d).capitalized(with: f.locale)
    }

    var body: some View {
        VStack(alignment: .leading, spacing: 0) {
            PageHeader(title: "Historial", subtitle: "Todo lo que has dictado, guardado solo en este Mac.")
            HStack(spacing: 8) {
                TextField("Buscar…", text: $query).field()
                Button(L("Transcribir archivo…")) { dictator.chooseFileToTranscribe() }
                    .buttonStyle(PillButtonStyle())
                Button("Borrar todo", action: confirmClear).buttonStyle(PillButtonStyle(danger: true))
                    .disabled(history.items.isEmpty)
            }
            .padding(.top, 14).padding(.bottom, 4)
            HStack(spacing: 8) {
                Toggle("", isOn: $settings.value.saveAudio).toggleStyle(AccentToggleStyle())
                Text(L("Guardar el audio %d días para escucharlo o volver a transcribirlo · %@", AudioArchive.keepDays,
                       ModelStorage.format(AudioArchive.totalSize)))
                    .font(.system(size: 11)).foregroundStyle(Theme.muted)
            }
            .padding(.top, 6)
            Text("También puedes arrastrar aquí un audio o un vídeo para transcribirlo.")
                .font(.system(size: 11)).foregroundStyle(Theme.faint).padding(.top, 4)

            if filtered.isEmpty {
                Text(query.isEmpty ? L("Aún no has dictado nada. Prueba ahora: mantén tu atajo y habla.") : L("Sin resultados"))
                    .foregroundStyle(Theme.muted)
                    .frame(maxWidth: .infinity).padding(.vertical, 40)
            }
            ForEach(grouped, id: \.day) { group in
                Text(group.day).font(.system(size: 11, weight: .semibold)).foregroundStyle(Theme.muted)
                    .padding(.leading, 4).padding(.top, 18).padding(.bottom, 6)
                Card {
                    ForEach(group.items) { e in
                        HistoryRow(entry: e, copied: copiedID == e.id,
                                   last: e.id == group.items.last?.id,
                                   playing: player.playingID == e.id,
                                   onCopy: {
                                       Paster.setClipboard(e.text)
                                       copiedID = e.id
                                   },
                                   onDelete: { history.delete(id: e.id) },
                                   onPlay: { player.toggle(e.id) },
                                   onRetranscribe: { dictator.retranscribe(e) })
                    }
                }
            }
        }
        .onDrop(of: [.fileURL], isTargeted: $dropping) { handleDrop($0) }
        .overlay {
            if dropping {
                RoundedRectangle(cornerRadius: 12)
                    .strokeBorder(Theme.accent, style: StrokeStyle(lineWidth: 2, dash: [6, 4]))
                    .background(RoundedRectangle(cornerRadius: 12).fill(Theme.accentSoft))
                    .overlay(Text("Suelta para transcribir").fontWeight(.semibold).foregroundStyle(Theme.accent))
            }
        }
    }

    private func handleDrop(_ providers: [NSItemProvider]) -> Bool {
        guard let p = providers.first else { return false }
        _ = p.loadObject(ofClass: URL.self) { url, _ in
            guard let url else { return }
            DispatchQueue.main.async { dictator.transcribeFile(url) }
        }
        return true
    }

    private func confirmClear() {
        let alert = NSAlert()
        alert.messageText = L("¿Borrar todo el historial?")
        alert.informativeText = L("No se puede deshacer.")
        alert.addButton(withTitle: L("Borrar"))
        alert.addButton(withTitle: L("Cancelar"))
        alert.buttons.first?.hasDestructiveAction = true
        if alert.runModal() == .alertFirstButtonReturn { history.clear() }
    }
}

struct HistoryRow: View {
    let entry: HistoryEntry
    let copied: Bool
    let last: Bool
    var playing = false
    let onCopy: () -> Void
    let onDelete: () -> Void
    var onPlay: () -> Void = {}
    var onRetranscribe: () -> Void = {}
    @ViewState private var showOriginal = false
    @ViewState private var hovering = false

    var body: some View {
        VStack(spacing: 0) {
            HStack(alignment: .top, spacing: 12) {
                VStack(alignment: .leading, spacing: 4) {
                    Text(entry.text).textSelection(.enabled)
                        .frame(maxWidth: .infinity, alignment: .leading)
                    HStack(spacing: 6) {
                        if let m = entry.mode { Tag(m.uppercased()) }
                        Text(meta).font(.system(size: 11)).foregroundStyle(Theme.faint)
                        if entry.original != nil {
                            Button(showOriginal ? L("Ocultar original") : L("Ver original")) { showOriginal.toggle() }
                                .buttonStyle(.plain).font(.system(size: 11)).foregroundStyle(Theme.accent)
                        }
                    }
                    if showOriginal, let o = entry.original {
                        Text(o).font(.system(size: 12)).foregroundStyle(Theme.muted).textSelection(.enabled)
                            .padding(8).frame(maxWidth: .infinity, alignment: .leading)
                            .background(RoundedRectangle(cornerRadius: 6).fill(Theme.input))
                    }
                }
                HStack(spacing: 2) {
                    if AudioArchive.exists(entry.id) {
                        Button(action: onPlay) {
                            Image(systemName: playing ? "stop.fill" : "play.fill").font(.system(size: 11))
                        }
                        .buttonStyle(.plain).foregroundStyle(Theme.accent).frame(width: 24, height: 24)
                        .help(playing ? L("Parar") : L("Escuchar"))
                        Button(action: onRetranscribe) {
                            Image(systemName: "arrow.clockwise").font(.system(size: 11, weight: .semibold))
                        }
                        .buttonStyle(.plain).foregroundStyle(Theme.muted).frame(width: 24, height: 24)
                        .help(L("Volver a transcribir con el modelo actual"))
                    }
                    Button(copied ? L("Copiado") : L("Copiar"), action: onCopy).buttonStyle(PillButtonStyle())
                    Button(action: onDelete) { Image(systemName: "xmark").font(.system(size: 11, weight: .semibold)) }
                        .buttonStyle(.plain).foregroundStyle(Theme.muted).frame(width: 24, height: 24)
                        .help("Eliminar")
                }
                .opacity(hovering || copied || playing ? 1 : 0)
            }
            .padding(.horizontal, 16).padding(.vertical, 12)
            .contentShape(Rectangle())
            .onHover { hovering = $0 }
            if !last { Rectangle().fill(Theme.line).frame(height: 1) }
        }
    }

    private var meta: String {
        let t = entry.date.formatted(date: .omitted, time: .shortened)
        var parts = [t]
        if let app = entry.app { parts.append(app) }
        parts.append(L("%.1f s de voz", entry.audioSeconds))
        parts.append(L("%.2f s en transcribir", entry.processSeconds))
        return parts.joined(separator: " · ")
    }
}

// MARK: - Permisos (onboarding guiado)

struct PermissionsPage: View {
    @ObservedObject var dictator: DictationController
    @ViewState private var tick = 0
    @ViewState private var showHelp = false
    @ViewState private var tryText = ""
    private let timer = Timer.publish(every: 0.7, on: .main, in: .common).autoconnect()

    private var current: Permission? { Permission.allCases.first { !$0.isGranted } }
    private var doneCount: Int { Permission.allCases.filter(\.isGranted).count }

    var body: some View {
        VStack(alignment: .leading, spacing: 0) {
            PageHeader(title: "Permisos", subtitle: "Tres permisos y listo. Todo se queda en tu Mac.")

            // progreso
            HStack(spacing: 8) {
                ForEach(0..<3, id: \.self) { i in
                    Capsule().fill(i < doneCount ? Theme.accent : Theme.line).frame(height: 5)
                }
                Text(L("%d de 3", doneCount)).font(.system(size: 11, weight: .medium)).foregroundStyle(Theme.muted)
                    .fixedSize()
            }
            .padding(.top, 12).padding(.bottom, 10)

            Card {
                ForEach(Array(Permission.allCases.enumerated()), id: \.element) { i, p in
                    PermissionStep(index: i + 1, permission: p, isCurrent: p == current,
                                   last: i == Permission.allCases.count - 1) {
                        PermissionGuide.shared.show(for: p) { tick += 1 }
                    }
                }
            }
            .id(tick)

            if current == nil {
                Card {
                    VStack(alignment: .leading, spacing: 8) {
                        HStack(spacing: 8) {
                            Image(systemName: "checkmark.seal.fill").foregroundStyle(Theme.green)
                            Text("¡Todo listo! Pruébalo aquí:").fontWeight(.semibold)
                        }
                        Text(L("Haz clic en el cuadro, mantén %@ y habla.", dictator.settings.value.hotkey.shortLabel))
                            .font(.system(size: 11)).foregroundStyle(Theme.muted)
                        TextField("", text: $tryText, axis: .vertical).field().lineLimit(2...4)
                    }
                    .padding(14)
                }
                .padding(.top, 12)
            }

            // ayuda plegada
            DisclosureGroup(isExpanded: $showHelp) {
                VStack(alignment: .leading, spacing: 8) {
                    Text("Si un permiso aparece activado pero no funciona (pasa al actualizar la app), repáralo: Dictator borra su registro antiguo y te lo vuelve a pedir.")
                        .font(.system(size: 11)).foregroundStyle(Theme.muted)
                        .fixedSize(horizontal: false, vertical: true)
                    Button("Reparar permisos") {
                        PermissionRepair.reset()
                        tick += 1
                        if let p = current { PermissionGuide.shared.show(for: p) { tick += 1 } }
                    }
                    .buttonStyle(PillButtonStyle())
                }
                .padding(.top, 6)
            } label: {
                Text("¿Algo no funciona?").font(.system(size: 12)).foregroundStyle(Theme.muted)
            }
            .padding(.top, 14)
        }
        .onReceive(timer) { _ in
            tick += 1
            if !dictator.hotkeyActive && Permission.inputMonitoring.isGranted { dictator.startHotkeys() }
        }
    }
}

struct PermissionStep: View {
    let index: Int
    let permission: Permission
    let isCurrent: Bool
    let last: Bool
    let action: () -> Void

    var body: some View {
        let granted = permission.isGranted
        VStack(spacing: 0) {
            HStack(spacing: 12) {
                ZStack {
                    Circle().fill(granted ? Theme.green.opacity(0.15) : isCurrent ? Theme.accentSoft : Theme.hover)
                        .frame(width: 28, height: 28)
                    if granted {
                        Image(systemName: "checkmark").font(.system(size: 12, weight: .bold)).foregroundStyle(Theme.green)
                    } else {
                        Text("\(index)").font(.system(size: 12, weight: .bold))
                            .foregroundStyle(isCurrent ? Theme.accent : Theme.faint)
                    }
                }
                VStack(alignment: .leading, spacing: 1) {
                    Text(permission.title).fontWeight(.semibold)
                    if isCurrent || !granted {
                        Text(permission.explanation).font(.system(size: 11)).foregroundStyle(Theme.muted)
                    }
                }
                Spacer()
                if granted {
                    Text("Concedido").font(.system(size: 11, weight: .medium)).foregroundStyle(Theme.green)
                } else if isCurrent {
                    Button(permission == .microphone ? L("Permitir") : L("Abrir Ajustes"), action: action)
                        .buttonStyle(PillButtonStyle(primary: true))
                }
            }
            .padding(.horizontal, 14).padding(.vertical, isCurrent ? 12 : 8)
            .opacity(granted || isCurrent ? 1 : 0.5)
            .background(isCurrent ? Theme.accentSoft.opacity(0.35) : .clear)
            if !last { Rectangle().fill(Theme.line).frame(height: 1) }
        }
    }
}

// MARK: - Acerca de

struct AboutPage: View {
    var body: some View {
        VStack(alignment: .leading, spacing: 0) {
            HStack(spacing: 18) {
                StillFaceView().frame(width: 56, height: 56)
                VStack(alignment: .leading, spacing: 4) {
                    Text("Dictator").font(.system(size: 26, weight: .bold)).tracking(-0.5)
                    Text(L("Versión %@", AppInfo.version)).foregroundStyle(Theme.muted)
                    Text("Dictado por voz local para macOS. Habla, suelta y listo.")
                        .foregroundStyle(Theme.muted)
                }
            }
            .padding(.bottom, 8)

            SectionTitle("Gratis y de código abierto")
            Card {
                Row(title: "Código fuente", detail: AppInfo.repositoryURL.absoluteString) {
                    Button("Abrir en GitHub") { NSWorkspace.shared.open(AppInfo.repositoryURL) }
                        .buttonStyle(PillButtonStyle())
                }
                Row(title: "Licencia", detail: "MIT. Úsala, modifícala y compártela libremente.") { EmptyView() }
                Row(title: "Privacidad", detail: "La voz se transcribe en tu Mac con Whisper. Sin cuentas, sin nube, sin analíticas.",
                    divider: false) { EmptyView() }
            }

            SectionTitle("¿Te ahorra tiempo?")
            Card {
                HStack(spacing: 14) {
                    Text("☕").font(.system(size: 28))
                    VStack(alignment: .leading, spacing: 2) {
                        Text("Invítame a un café").fontWeight(.semibold)
                        Text("Dictator es gratis. Si te resulta útil, un café ayuda a mantenerlo.")
                            .font(.system(size: 12)).foregroundStyle(Theme.muted)
                    }
                    Spacer()
                    Button("Invítame a un café") { NSWorkspace.shared.open(AppInfo.donationOrFallbackURL) }
                        .buttonStyle(PillButtonStyle(primary: true))
                }
                .padding(16)
            }

            Text("Transcripción con WhisperKit (Argmax, MIT) y los modelos Whisper de OpenAI (MIT), y con FluidAudio (Apache 2.0) y Parakeet Ultra (NVIDIA y Moondream, CC BY 4.0).")
                .font(.system(size: 11)).foregroundStyle(Theme.faint)
                .padding(.top, 18)
        }
    }
}
