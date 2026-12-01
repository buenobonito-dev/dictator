import Foundation

/// Datos públicos de la app. **Edita aquí** los enlaces antes de publicar.
enum AppInfo {
    static let name = "Dictator"

    /// Repositorio del proyecto (cámbialo por el tuyo al publicar).
    static let repositoryURL = URL(string: "https://github.com/buenobonito-dev/dictator")!

    /// Página de donaciones «Invítame a un café».
    /// TODO: pon aquí tu enlace (Ko-fi, Buy Me a Coffee, GitHub Sponsors…).
    /// Mientras sea `nil`, el botón lleva a la sección de donaciones del README.
    static let donationURL: URL? = nil

    static var donationOrFallbackURL: URL {
        donationURL ?? URL(string: repositoryURL.absoluteString + "#donaciones")!
    }

    static var version: String {
        let v = Bundle.main.object(forInfoDictionaryKey: "CFBundleShortVersionString") as? String
        let b = Bundle.main.object(forInfoDictionaryKey: "CFBundleVersion") as? String
        switch (v, b) {
        case let (v?, b?) where v != b: return "\(v) (\(b))"
        case let (v?, _): return v
        default: return "dev"
        }
    }

    /// Carpeta de datos: ~/Library/Application Support/<bundle id>
    static let dataDirectory: URL = {
        let base = FileManager.default.urls(for: .applicationSupportDirectory, in: .userDomainMask)[0]
        let id = Bundle.main.bundleIdentifier ?? "io.github.dictator.Dictator"
        let dir = base.appendingPathComponent(id, isDirectory: true)
        // La app se llamaba «Dictador»: trae ajustes, historial y modelos de su carpeta antigua.
        let old = base.appendingPathComponent("io.github.dictador.Dictador", isDirectory: true)
        let fm = FileManager.default
        if !fm.fileExists(atPath: dir.path), fm.fileExists(atPath: old.path) {
            try? fm.moveItem(at: old, to: dir)
        }
        try? FileManager.default.createDirectory(at: dir, withIntermediateDirectories: true)
        return dir
    }()

    static let modelsDirectory: URL = {
        let dir = dataDirectory.appendingPathComponent("Models", isDirectory: true)
        try? FileManager.default.createDirectory(at: dir, withIntermediateDirectories: true)
        return dir
    }()
}
