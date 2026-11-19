import AppKit
import Foundation

/// Lo que ocupan los modelos en disco, y borrarlos sin dejar restos.
enum ModelStorage {
    static var repoFolder: URL {
        AppInfo.modelsDirectory.appendingPathComponent("models/\(Transcriber.repo)", isDirectory: true)
    }

    /// Carpeta de Parakeet (FluidAudio), dentro de la de Dictator para poder borrarla entera.
    static var parakeetFolder: URL {
        AppInfo.modelsDirectory.appendingPathComponent("parakeet", isDirectory: true)
    }

    static func folder(for model: String) -> URL {
        WhisperModel.named(model).engine == .parakeet && model == "parakeet-ultra"
            ? parakeetFolder
            : repoFolder.appendingPathComponent(model, isDirectory: true)
    }

    /// ¿Hay algo del modelo en disco (completo o a medias)?
    static func isPresent(_ model: String) -> Bool { FileManager.default.fileExists(atPath: folder(for: model).path) }

    /// Bytes que ocupa en disco una carpeta (0 si no existe).
    static func size(of url: URL) -> Int64 {
        guard let e = FileManager.default.enumerator(at: url, includingPropertiesForKeys: [.totalFileAllocatedSizeKey, .isRegularFileKey]) else { return 0 }
        var total: Int64 = 0
        for case let f as URL in e {
            let v = try? f.resourceValues(forKeys: [.totalFileAllocatedSizeKey, .isRegularFileKey])
            if v?.isRegularFile == true { total += Int64(v?.totalFileAllocatedSize ?? 0) }
        }
        return total
    }

    static func size(of model: String) -> Int64 { size(of: folder(for: model)) }

    /// Todo lo de la carpeta de modelos (modelos, tokenizadores y metadatos de descarga).
    static var totalSize: Int64 { size(of: AppInfo.modelsDirectory) }

    static func format(_ bytes: Int64) -> String {
        ByteCountFormatter.string(fromByteCount: bytes, countStyle: .file)
    }

    /// Tokenizador que usa cada modelo (se descarga aparte, de openai/…).
    private static func tokenizer(for model: String) -> String {
        if model.contains("large-v3") { return "whisper-large-v3" }
        if model.contains("small") { return "whisper-small" }
        if model.contains("base") { return "whisper-base" }
        return "whisper-large-v3"
    }

    /// Borra el modelo, sus metadatos de descarga y su tokenizador si ningún otro modelo lo usa.
    static func delete(_ model: String) throws {
        let fm = FileManager.default
        if model == "parakeet-ultra" {
            try? fm.removeItem(at: parakeetFolder)
            URLCache.shared.removeAllCachedResponses()
            return
        }
        try? fm.removeItem(at: repoFolder.appendingPathComponent(".cache/huggingface/download/\(model)"))
        if fm.fileExists(atPath: folder(for: model).path) { try fm.removeItem(at: folder(for: model)) }
        let tok = tokenizer(for: model)
        let stillUsed = WhisperModel.all.contains { $0.id != model && isPresent($0.id) && tokenizer(for: $0.id) == tok }
        if !stillUsed {
            try? fm.removeItem(at: AppInfo.modelsDirectory.appendingPathComponent("models/openai/\(tok)"))
        }
        URLCache.shared.removeAllCachedResponses()
    }

    static func revealInFinder() {
        NSWorkspace.shared.activateFileViewerSelecting([repoFolder])
    }

    /// Restos de cuando la app se llamaba «Dictador».
    static func cleanLegacyCaches() {
        let caches = FileManager.default.urls(for: .cachesDirectory, in: .userDomainMask)[0]
        try? FileManager.default.removeItem(at: caches.appendingPathComponent("io.github.dictador.Dictador"))
    }
}
