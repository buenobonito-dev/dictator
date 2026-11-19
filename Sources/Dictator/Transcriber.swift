import CoreML
import FluidAudio
import Foundation
import WhisperKit

/// Envuelve WhisperKit: descarga (con progreso), carga y transcripción. Todo local.
actor Transcriber {
    private var whisper: WhisperKit?
    private var parakeet: AsrManager?
    private(set) var loadedModel: String?
    private var prefillFilter: PromptPrefillFilter?

    static let repo = "argmaxinc/whisperkit-coreml"

    /// Carpeta local del modelo, si ya está descargado por completo.
    nonisolated static func localFolder(for model: String) -> URL? {
        let folder = AppInfo.modelsDirectory
            .appendingPathComponent("models/\(repo)/\(model)", isDirectory: true)
        let needed = ["MelSpectrogram.mlmodelc", "AudioEncoder.mlmodelc", "TextDecoder.mlmodelc", "config.json"]
        let fm = FileManager.default
        return needed.allSatisfy { fm.fileExists(atPath: folder.appendingPathComponent($0).path) } ? folder : nil
    }

    nonisolated static func isDownloaded(_ model: String) -> Bool {
        if model == "parakeet-ultra" { return AsrModels.modelsExist(at: parakeetRepo, version: .ultra) }
        return localFolder(for: model) != nil
    }

    /// Carpeta del repositorio de Parakeet Ultra (FluidAudio).
    nonisolated static var parakeetRepo: URL {
        ModelStorage.parakeetFolder.appendingPathComponent(parakeetUltraFolderName, isDirectory: true)
    }

    nonisolated static func delete(_ model: String) throws { try ModelStorage.delete(model) }

    enum Phase: Sendable { case downloading(Double), loading }

    /// Descarga (si hace falta) y carga el modelo. La primera carga compila el modelo
    /// para el Neural Engine y puede tardar un par de minutos.
    func load(model: String, progress: @escaping @Sendable (Phase) -> Void) async throws {
        if loadedModel == model, whisper != nil || parakeet != nil { return }
        whisper = nil
        parakeet = nil
        loadedModel = nil

        if model == "parakeet-ultra" {
            let dir = Self.parakeetRepo
            if !Self.isDownloaded(model) {
                progress(.downloading(0))
                _ = try await AsrModels.download(to: dir, version: .ultra) { p in
                    progress(.downloading(p.fractionCompleted))
                }
                URLCache.shared.removeAllCachedResponses()
            }
            progress(.loading)
            let models = try await AsrModels.load(from: dir, version: .ultra)
            let manager = AsrManager()
            try await manager.loadModels(models)
            var state = try TdtDecoderState()
            _ = try? await manager.transcribe([Float](repeating: 0, count: 16_000), decoderState: &state)
            parakeet = manager
            loadedModel = model
            return
        }

        var folder = Self.localFolder(for: model)
        if folder == nil {
            progress(.downloading(0))
            folder = try await WhisperKit.download(
                variant: model, downloadBase: AppInfo.modelsDirectory, from: Self.repo
            ) { p in progress(.downloading(p.fractionCompleted)) }
            URLCache.shared.removeAllCachedResponses()
        }
        progress(.loading)
        let config = WhisperKitConfig(
            model: model,
            downloadBase: AppInfo.modelsDirectory,
            modelRepo: Self.repo,
            modelFolder: folder!.path,
            tokenizerFolder: AppInfo.modelsDirectory,
            verbose: false,
            logLevel: .error,
            prewarm: true,
            load: true,
            download: false
        )
        let w = try await WhisperKit(config)
        if let tok = w.tokenizer {
            let filter = PromptPrefillFilter(startOfPrevious: tok.specialTokens.startOfPreviousToken,
                                             endOfText: tok.specialTokens.endToken)
            w.textDecoder.logitsFilters = [filter]
            prefillFilter = filter
        }
        // Calentamiento: la primera inferencia es la más lenta.
        _ = try? await w.transcribe(audioArray: [Float](repeating: 0, count: 16_000))
        whisper = w
        loadedModel = model
    }

    func transcribe(_ audio: [Float], language: String?, prompt: String?, translate: Bool = false) async throws -> String {
        if let parakeet {
            // Parakeet necesita al menos ~1 s de audio.
            let samples = audio.count < 16_000 ? audio + [Float](repeating: 0, count: 16_000 - audio.count) : audio
            var state = try TdtDecoderState()
            let lang = language.flatMap { ParakeetLanguage(rawValue: $0) }
            let result = try await parakeet.transcribe(samples, decoderState: &state, language: lang)
            return result.text.trimmingCharacters(in: .whitespacesAndNewlines)
        }
        guard let w = whisper else { throw NSError(domain: "Dictator", code: 1,
            userInfo: [NSLocalizedDescriptionKey: L("El modelo aún no está cargado")]) }
        var options = DecodingOptions(
            task: translate ? .translate : .transcribe,
            language: language,
            temperature: 0,
            temperatureFallbackCount: 2,   // menos reintentos: evita picos de varios segundos
            usePrefillPrompt: true,
            detectLanguage: language == nil,
            skipSpecialTokens: true,
            withoutTimestamps: true
        )
        if let prompt, !prompt.isEmpty, let tok = w.tokenizer {
            options.promptTokens = tok.encode(text: " " + prompt)
                .filter { $0 < tok.specialTokens.specialTokenBegin }
            // La «primera» predicción comprobada por WhisperKit cae dentro del prefill del prompt:
            // su probabilidad no significa nada, así que no la usamos para descartar la ventana.
            options.firstTokenLogProbThreshold = nil
        }
        prefillFilter?.reset()
        let results = try await w.transcribe(audioArray: audio, decodeOptions: options)
        return results.map(\.text).joined(separator: " ")
            .trimmingCharacters(in: .whitespacesAndNewlines)
    }
}

/// Sortea un fallo de WhisperKit: mientras «rellena» los tokens del prompt (vocabulario y frase
/// de estilo), si el modelo predice fin de texto, WhisperKit da la ventana por terminada y devuelve
/// un texto vacío. Con large-v3-turbo pasa siempre. Este filtro suprime el fin de texto solo en
/// esos pasos de prefill, cuyas predicciones se descartan de todos modos.
final class PromptPrefillFilter: LogitsFiltering, @unchecked Sendable {
    private let startOfPrevious: Int
    private let endOfText: Int
    private var calls = 0
    private var promptLength = 0
    private var lastCount = 0

    init(startOfPrevious: Int, endOfText: Int) {
        self.startOfPrevious = startOfPrevious
        self.endOfText = endOfText
    }

    /// Llamar antes de cada transcripción.
    func reset() { calls = 0; promptLength = 0; lastCount = 0 }

    func filterLogits(_ logits: MLMultiArray, withTokens tokens: [Int]) -> MLMultiArray {
        // Solo con prompt: la secuencia inicial empieza por <|startofprev|>. Durante el prefill
        // `tokens` es exactamente esa secuencia (N tokens) y hay N-1 pasos de prefill antes de
        // la primera predicción real.
        guard tokens.first == startOfPrevious else { return logits }
        let n = tokens.count
        // ¿Empieza una ventana nueva? (la secuencia vuelve a ser solo el prompt)
        if promptLength == 0 || n < lastCount || (n == promptLength && calls >= promptLength) {
            promptLength = n
            calls = 0
        }
        lastCount = n
        calls += 1
        if n == promptLength && calls < promptLength {
            logits[[0, 0, NSNumber(value: endOfText)]] = NSNumber(value: -Float.infinity)
        }
        return logits
    }
}
