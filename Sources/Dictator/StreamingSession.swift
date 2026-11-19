import Foundation

/// Transcripción especulativa mientras grabas.
///
/// Whisper tarda casi lo mismo con 2 s que con 20 s de audio en la parte fija (codificar la
/// ventana y el prompt), y además crece con lo largo que sea el texto. Para que al soltar la
/// tecla el texto aparezca casi al instante:
///
/// * En cada **pausa** al hablar se transcribe en segundo plano todo lo pendiente.
///   Si al soltar no has dicho nada nuevo desde esa pausa, el texto ya está listo.
/// * Cuando lo pendiente supera ~12 s, ese trozo se **consolida** y lo siguiente empieza de cero,
///   así que en dictados largos al soltar solo queda transcribir el último trozo.
actor StreamingSession {
    static let sampleRate = 16_000
    static let tick: UInt64 = 100_000_000          // cada cuánto mira el audio (ns)
    static let pauseSamples = 3_200                // 0,2 s de silencio = pausa
    static let commitSamples = 5 * sampleRate      // consolidar trozos de más de 5 s

    private let transcriber: Transcriber
    private let language: String?
    private let prompt: String?
    private let translate: Bool

    private var committed: [String] = []
    private var committedEnd = 0
    private var speculation: (end: Int, text: String)?
    private var loop: Task<Void, Never>?
    private(set) var speculations = 0
    private(set) var reusedSpeculation = false

    init(transcriber: Transcriber, language: String?, prompt: String?, translate: Bool = false) {
        self.transcriber = transcriber
        self.language = language
        self.prompt = prompt
        self.translate = translate
    }

    /// Empieza a vigilar el audio. `snapshot` devuelve todo lo grabado hasta ahora.
    func start(snapshot: @escaping @Sendable () -> [Float]) {
        loop = Task { [weak self] in
            while !Task.isCancelled {
                try? await Task.sleep(nanoseconds: Self.tick)
                guard !Task.isCancelled, let self else { break }
                await self.tick(snapshot())
            }
        }
    }

    func cancel() {
        loop?.cancel()
        loop = nil
    }

    /// Termina con todo el audio grabado y devuelve los trozos de texto en orden.
    func finish(_ audio: [Float]) async throws -> [String] {
        loop?.cancel()
        await loop?.value            // si hay una transcripción en curso, la esperamos (no se tira)
        loop = nil

        var pieces = committed
        let n = audio.count
        let start = committedEnd
        guard n > start else { return pieces }
        let level = Self.speechLevel(audio[start..<n])

        if let spec = speculation, Self.isSilent(audio[min(spec.end, n)..<n], level: level) {
            pieces.append(spec.text)               // nada nuevo desde la última pausa: ya estaba hecho
            reusedSpeculation = true
        } else if n - start >= Self.sampleRate / 4, !Self.isSilent(audio[start..<n], level: level) {
            pieces.append(try await transcriber.transcribe(Array(audio[start..<n]), language: language, prompt: prompt, translate: translate))
        }
        return pieces
    }

    // MARK: - Interno

    private func tick(_ audio: [Float]) async {
        let n = audio.count
        let start = committedEnd
        let lastEnd = max(start, speculation?.end ?? start)
        guard n - start >= Self.sampleRate, n - lastEnd >= Self.sampleRate / 2,
              n - Self.pauseSamples > lastEnd else { return }
        let level = Self.speechLevel(audio[start..<n])
        // ¿pausa ahora, y has dicho algo nuevo desde la última vez?
        guard Self.isSilent(audio[(n - Self.pauseSamples)..<n], level: level),
              !Self.isSilent(audio[lastEnd..<(n - Self.pauseSamples)], level: level) else { return }

        let segment = Array(audio[start..<n])
        let (transcriber, language, prompt, translate) = (self.transcriber, self.language, self.prompt, self.translate)
        // Tarea no estructurada: si se cancela el bucle, esta transcripción termina igualmente.
        let text = await Task { try? await transcriber.transcribe(segment, language: language, prompt: prompt, translate: translate) }.value
        speculations += 1
        guard let text, start == committedEnd else { return }
        if n - start >= Self.commitSamples {
            committed.append(text)
            committedEnd = n
            speculation = nil
        } else {
            speculation = (n, text)
        }
    }

    static func rms(_ a: ArraySlice<Float>) -> Float {
        guard !a.isEmpty else { return 0 }
        var sum: Float = 0
        for s in a { sum += s * s }
        return (sum / Float(a.count)).squareRoot()
    }

    /// Nivel típico de voz del tramo (para decidir qué es silencio en este micrófono).
    static func speechLevel(_ a: ArraySlice<Float>) -> Float { rms(a) }

    static func isSilent(_ a: ArraySlice<Float>, level: Float) -> Bool {
        a.count < sampleRate / 5 || rms(a) < max(0.005, 0.15 * level)
    }
}
