import AppKit
import Combine
import Foundation

/// Estado y lógica central: tecla → grabar → transcribir → pegar.
@MainActor
final class DictationController: ObservableObject {
    enum ModelState: Equatable {
        case idle
        case downloading(Double)
        case loading
        case ready
        case failed(String)
    }

    enum RecMode { case hold, toggle }

    static let tapSeconds = 0.30
    static let minSeconds = 0.40
    static let silenceRMS: Float = 0.004
    static let escKey: Int64 = 53

    let settings: SettingsStore
    let history: HistoryStore
    let recorder = Recorder()
    let transcriber = Transcriber()
    let hotkeys: HotkeyMonitor

    @Published private(set) var modelState: ModelState = .idle
    @Published private(set) var recording = false
    @Published private(set) var busy = false
    @Published private(set) var hotkeyActive = false
    @Published var lastMessage: String?

    private var recMode: RecMode = .hold
    private var session: StreamingSession?
    private var keyHeld = false
    private var ignoreRelease = false
    private var keyDownAt = Date.distantPast
    private var cancellables = Set<AnyCancellable>()
    private var loadTask: Task<Void, Never>?

    init(settings: SettingsStore, history: HistoryStore) {
        self.settings = settings
        self.history = history
        hotkeys = HotkeyMonitor(hotkey: settings.value.hotkey)
        hotkeys.onHotkey = { [weak self] down in self?.onHotkey(down) }
        hotkeys.onKeyDown = { [weak self] code in self?.onKeyDown(code) }

        settings.$value
            .map(\.hotkey).removeDuplicates()
            .sink { [weak self] hk in self?.hotkeys.hotkey = hk }
            .store(in: &cancellables)
        settings.$value
            .map(\.model).removeDuplicates().dropFirst()
            .sink { [weak self] m in self?.loadModel(m) }
            .store(in: &cancellables)
    }

    // MARK: - Estado

    var isReady: Bool { modelState == .ready }

    var statusText: String {
        if recording { return L("Grabando…") }
        if busy { return L("Transcribiendo…") }
        switch modelState {
        case .idle: return L("Preparando…")
        case .downloading(let p): return L("Descargando modelo… %d %%", Int(p * 100))
        case .loading: return L("Cargando modelo…")
        case .failed(let e): return L("Error: %@", e)
        case .ready:
            return hotkeyActive ? L("Listo · %@", settings.value.hotkey.shortLabel) : L("Falta permiso de teclado")
        }
    }

    // MARK: - Arranque

    func start() {
        startHotkeys()
        loadModel(settings.value.model)
    }

    /// Intenta (re)activar la escucha de la tecla. Útil tras conceder el permiso.
    func startHotkeys() {
        hotkeyActive = hotkeys.start()
    }

    func loadModel(_ model: String) {
        loadTask?.cancel()
        modelState = .idle
        loadTask = Task {
            do {
                try await transcriber.load(model: model) { phase in
                    Task { @MainActor [weak self] in
                        guard let self, self.settings.value.model == model else { return }
                        switch phase {
                        case .downloading(let p): self.modelState = .downloading(p)
                        case .loading: self.modelState = .loading
                        }
                    }
                }
                guard settings.value.model == model else { return }
                modelState = .ready
            } catch is CancellationError {
            } catch {
                guard settings.value.model == model else { return }
                modelState = .failed(error.localizedDescription)
                NSLog("Dictator: error cargando modelo: \(error)")
            }
        }
    }

    // MARK: - Teclado

    private func onHotkey(_ down: Bool) {
        let now = Date()
        if down {
            keyHeld = true
            if recording && recMode == .toggle {
                stopRecording()
                ignoreRelease = true
                return
            }
            ignoreRelease = false
            if !recording && !busy {
                guard isReady else {
                    sound("Funk")
                    return
                }
                keyDownAt = now
                startRecording(.hold)
            }
        } else {
            keyHeld = false
            guard !ignoreRelease, recording else { return }
            if now.timeIntervalSince(keyDownAt) < Self.tapSeconds {
                recMode = .toggle          // toque corto → manos libres
            } else {
                stopRecording()
            }
        }
    }

    private func onKeyDown(_ code: Int64) {
        guard recording else { return }
        if code == Self.escKey {
            cancelRecording()
        } else if keyHeld && recMode == .hold {
            cancelRecording()              // la tecla se usó como atajo (⌘C…)
        }
    }

    // MARK: - Grabación

    func startRecording(_ mode: RecMode) {
        recMode = mode
        recording = true
        let s = settings.value
        // Transcribir mientras hablas solo compensa con Whisper: Parakeet transcribe
        // 20 s de voz en ~0,15 s y da mejor resultado con el audio entero.
        if WhisperModel.named(s.model).engine == .whisper {
            let session = StreamingSession(transcriber: transcriber, language: s.language,
                                           prompt: TextTools.prompt(initial: s.activeStylePrompt, vocabulary: s.vocabulary))
            self.session = session
            let recorder = recorder
            Task { await session.start(snapshot: { recorder.snapshot() }) }
        } else {
            session = nil
        }
        recorder.start { [weak self] msg in
            MainActor.assumeIsolated {
                guard let self else { return }
                self.recording = false
                self.lastMessage = msg
                if !Permission.microphone.isGranted { Permission.microphone.request() }
            }
        }
        sound("Tink")
    }

    func cancelRecording() {
        guard recording else { return }
        recording = false
        recorder.stop()
        if let session { Task { await session.cancel() } }
        session = nil
        sound("Funk")
    }

    func stopRecording() {
        guard recording else { return }
        recording = false
        let audio = recorder.stop()
        let t0 = Date()
        sound("Pop")
        let app = NSWorkspace.shared.frontmostApplication?.localizedName
        let session = self.session
        self.session = nil
        process(audio, app: app, session: session, releasedAt: t0)
    }

    private func process(_ audio: [Float], app: String?, session: StreamingSession?, releasedAt t0: Date) {
        let seconds = Double(audio.count) / Recorder.sampleRate
        guard seconds >= Self.minSeconds, audio.rms >= Self.silenceRMS else {
            if let session { Task { await session.cancel() } }
            return
        }
        busy = true
        let s = settings.value
        let prompt = TextTools.prompt(initial: s.activeStylePrompt, vocabulary: s.vocabulary)
        Task {
            defer { busy = false }
            do {
                let pieces: [String]
                if let session {
                    pieces = try await session.finish(audio)
                } else {
                    pieces = [try await transcriber.transcribe(audio, language: s.language, prompt: prompt)]
                }
                let text = TextTools.clean(pieces, settings: s)
                guard !text.isEmpty else { return }
                let pasted = Paster.paste(text, restoreClipboard: s.restoreClipboard, pressEnter: s.autoEnter)
                if !pasted {
                    sound("Glass")
                    lastMessage = L("Texto copiado: pulsa ⌘V (falta el permiso de Accesibilidad)")
                }
                history.add(HistoryEntry(text: text, app: app, audioSeconds: (seconds * 100).rounded() / 100,
                                         processSeconds: (Date().timeIntervalSince(t0) * 100).rounded() / 100))
            } catch {
                lastMessage = L("Error al transcribir: %@", error.localizedDescription)
            }
        }
    }

    private func sound(_ name: String) {
        guard settings.value.sounds, let s = NSSound(named: name) else { return }
        s.stop()
        s.play()
    }
}
