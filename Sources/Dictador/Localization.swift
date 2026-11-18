import Foundation

/// Traducción: las claves son los textos en español del código; `en.lproj/Localizable.strings`
/// los traduce al inglés. El sistema elige español si es uno de tus idiomas preferidos y,
/// si no, inglés. Los `Text("…")` literales de SwiftUI se traducen solos con el mismo archivo.
func L(_ key: String) -> String {
    Bundle.main.localizedString(forKey: key, value: key, table: nil)
}

func L(_ key: String, _ args: CVarArg...) -> String {
    String(format: L(key), locale: Locale.current, arguments: args)
}
