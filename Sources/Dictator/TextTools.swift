import AppKit
import ApplicationServices
import Foundation

enum TextTools {
    /// Frases que Whisper «se inventa» con silencio o ruido.
    private static let hallucination = try! NSRegularExpression(
        pattern: #"^(gracias( por ver( el v[ií]deo)?)?|subt[ií]tulos .*|¡?suscr[ií]bete.*|thank you\.?|thanks for watching.*|you|\.+)[.!¡ ]*$"#,
        options: [.caseInsensitive])

    static func isHallucination(_ text: String) -> Bool {
        let r = NSRange(text.startIndex..., in: text)
        return hallucination.firstMatch(in: text, range: r) != nil
    }

    private static func words(_ s: String) -> [String] {
        s.lowercased().components(separatedBy: CharacterSet.alphanumerics.inverted).filter { !$0.isEmpty }
    }

    /// Whisper a veces repite el vocabulario de la pista cuando no oye nada.
    static func onlyVocabulary(_ text: String, vocabulary: [String]) -> Bool {
        let w = words(text)
        let vocab = Set(vocabulary.flatMap(words))
        return !w.isEmpty && !vocab.isEmpty && w.allSatisfy(vocab.contains)
    }

    static func applyReplacements(_ text: String, _ reps: [Replacement]) -> String {
        var out = text
        for r in reps where !r.from.trimmingCharacters(in: .whitespaces).isEmpty {
            let pattern = "\\b" + NSRegularExpression.escapedPattern(for: r.from) + "\\b"
            guard let re = try? NSRegularExpression(pattern: pattern, options: [.caseInsensitive]) else { continue }
            out = re.stringByReplacingMatches(in: out, range: NSRange(out.startIndex..., in: out),
                                              withTemplate: NSRegularExpression.escapedTemplate(for: r.to))
        }
        return out
    }

    /// Une los trozos transcritos, quitando alucinaciones, y aplica los reemplazos.
    static func clean(_ pieces: [String], settings s: Settings) -> String {
        let kept = pieces
            .map { $0.trimmingCharacters(in: .whitespacesAndNewlines) }
            .filter { !$0.isEmpty && !isHallucination($0) && !onlyVocabulary($0, vocabulary: s.vocabulary) }
        return applyReplacements(join(kept, vocabulary: s.vocabulary), s.replacements)
    }

    /// Une trozos transcritos por separado. Whisper empieza cada trozo con mayúscula; si el
    /// anterior no acababa en punto, la frase sigue, así que se pasa a minúscula (salvo nombres
    /// del vocabulario, siglas o «I»).
    static func join(_ pieces: [String], vocabulary: [String]) -> String {
        var out = ""
        for p in pieces {
            guard !out.isEmpty else { out = p; continue }
            var next = p
            // El corte entre trozos cae a veces en mitad de una palabra y Whisper la oye en los
            // dos («haciendo. haciendo.»): si el trozo nuevo empieza repitiendo la última palabra,
            // se quita la repetición.
            let lastWord = out.split(separator: " ").last.map { $0.filter { $0.isLetter || $0.isNumber } } ?? ""
            let nextWords = next.split(separator: " ", maxSplits: 1)
            if let head = nextWords.first, nextWords.count == 2, lastWord.count > 1,
               head.filter({ $0.isLetter || $0.isNumber }).lowercased() == lastWord.lowercased() {
                if out.last.map({ ".?!…:;,".contains($0) }) == true { out.removeLast() }
                if let tailPunct = head.last, ".?!…:;,".contains(tailPunct) { out += String(tailPunct) }
                next = String(nextWords[1])
            }
            let ended = out.last.map { ".?!…:;\"»)".contains($0) } ?? true
            let firstWord = String(next.prefix { $0.isLetter || $0.isNumber })
            let keep = firstWord.count > 1 && firstWord == firstWord.uppercased()   // sigla
                || firstWord == "I"
                || vocabulary.contains { $0.split(separator: " ").first.map(String.init)?.caseInsensitiveCompare(firstWord) == .orderedSame }
            if !ended, !keep, let f = next.first, f.isUppercase {
                next = f.lowercased() + next.dropFirst()
            }
            out += " " + next
        }
        return out
    }

    static func prompt(initial: String, vocabulary: [String]) -> String? {
        var p = initial.trimmingCharacters(in: .whitespacesAndNewlines)
        let vocab = vocabulary.map { $0.trimmingCharacters(in: .whitespaces) }.filter { !$0.isEmpty }
        if !vocab.isEmpty { p = (p + " " + vocab.joined(separator: ", ") + ".").trimmingCharacters(in: .whitespaces) }
        return p.isEmpty ? nil : p
    }
}

// MARK: - Portapapeles y pegado

enum Paster {
    static func setClipboard(_ text: String) {
        let pb = NSPasteboard.general
        pb.clearContents()
        pb.setString(text, forType: .string)
    }

    /// Copia de todo el contenido del portapapeles (texto, imágenes, archivos…).
    private static func snapshot() -> [NSPasteboardItem] {
        (NSPasteboard.general.pasteboardItems ?? []).map { item in
            let copy = NSPasteboardItem()
            for t in item.types {
                if let d = item.data(forType: t) { copy.setData(d, forType: t) }
            }
            return copy
        }
    }

    private static func restore(_ items: [NSPasteboardItem]) {
        let pb = NSPasteboard.general
        pb.clearContents()
        if !items.isEmpty { pb.writeObjects(items) }
    }

    static func press(_ key: CGKeyCode, flags: CGEventFlags = []) {
        let src = CGEventSource(stateID: .hidSystemState)
        for down in [true, false] {
            guard let ev = CGEvent(keyboardEventSource: src, virtualKey: key, keyDown: down) else { continue }
            ev.flags = flags
            ev.post(tap: .cghidEventTap)
            usleep(10_000)
        }
    }

    static var canPaste: Bool { CGPreflightPostEventAccess() || AXIsProcessTrusted() }

    /// Pega en la app activa. Sin Accesibilidad deja el texto copiado y devuelve `false`.
    @discardableResult
    static func paste(_ text: String, restoreClipboard: Bool, pressEnter: Bool) -> Bool {
        guard canPaste else {
            setClipboard(text)
            return false
        }
        let previous = restoreClipboard ? snapshot() : nil
        setClipboard(text)
        usleep(25_000)
        press(9, flags: .maskCommand)          // ⌘V
        if pressEnter {
            usleep(80_000)
            press(36)                          // Return
        }
        if let previous {
            DispatchQueue.main.asyncAfter(deadline: .now() + 0.6) { restore(previous) }
        }
        return true
    }
}
