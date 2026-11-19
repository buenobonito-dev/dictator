import Combine
import Foundation

struct HistoryEntry: Codable, Identifiable, Hashable {
    var id: String
    var ts: Double
    var text: String
    var app: String?
    var audioSeconds: Double
    var processSeconds: Double
    /// Modo usado (si no es el normal) y el texto antes de que la IA lo reescribiera.
    var mode: String?
    var original: String?

    enum CodingKeys: String, CodingKey {
        case id, ts, text, app, mode, original
        case audioSeconds = "audio_s"
        case processSeconds = "proc_s"
    }

    init(text: String, app: String?, audioSeconds: Double, processSeconds: Double) {
        id = String(UUID().uuidString.replacingOccurrences(of: "-", with: "").prefix(12)).lowercased()
        ts = Date().timeIntervalSince1970
        self.text = text
        self.app = app
        self.audioSeconds = audioSeconds
        self.processSeconds = processSeconds
    }

    init(from decoder: Decoder) throws {
        let c = try decoder.container(keyedBy: CodingKeys.self)
        id = try c.decode(String.self, forKey: .id)
        ts = try c.decode(Double.self, forKey: .ts)
        text = try c.decode(String.self, forKey: .text)
        app = try c.decodeIfPresent(String.self, forKey: .app)
        audioSeconds = (try? c.decode(Double.self, forKey: .audioSeconds)) ?? 0
        processSeconds = (try? c.decode(Double.self, forKey: .processSeconds)) ?? 0
        mode = try? c.decodeIfPresent(String.self, forKey: .mode)
        original = try? c.decodeIfPresent(String.self, forKey: .original)
    }

    var date: Date { Date(timeIntervalSince1970: ts) }
    var wordCount: Int { text.split(whereSeparator: \.isWhitespace).count }
}

@MainActor
final class HistoryStore: ObservableObject {
    @Published private(set) var items: [HistoryEntry] = []
    private let url = AppInfo.dataDirectory.appendingPathComponent("history.json")
    private let maxItems = 1000

    init(importLegacy: Bool) {
        if let data = try? Data(contentsOf: url),
           let list = try? JSONDecoder().decode([HistoryEntry].self, from: data) {
            items = list
        } else if importLegacy {
            items = LegacyImport.legacyHistory()
            if !items.isEmpty { save() }
        }
    }

    func add(_ e: HistoryEntry) {
        items.insert(e, at: 0)
        if items.count > maxItems { items.removeLast(items.count - maxItems) }
        save()
    }

    func delete(id: String) {
        items.removeAll { $0.id == id }
        AudioArchive.delete(id)
        save()
    }

    func clear() {
        items = []
        AudioArchive.deleteAll()
        save()
    }

    func update(id: String, text: String) {
        guard let i = items.firstIndex(where: { $0.id == id }) else { return }
        items[i].text = text
        save()
    }

    private func save() {
        let snapshot = items
        let url = url
        DispatchQueue.global(qos: .utility).async {
            let enc = JSONEncoder()
            enc.outputFormatting = [.prettyPrinted]
            if let data = try? enc.encode(snapshot) { try? data.write(to: url, options: .atomic) }
        }
    }

    // MARK: estadísticas

    var totalWords: Int { items.reduce(0) { $0 + $1.wordCount } }

    /// Velocidad media al hablar, en palabras por minuto (nil si aún no hay datos).
    var averageWPM: Int? {
        let minutes = items.reduce(0) { $0 + $1.audioSeconds } / 60
        guard minutes > 0.05, totalWords > 0 else { return nil }
        return Int((Double(totalWords) / minutes).rounded())
    }

    /// Palabras dictadas desde el inicio de esta semana.
    var wordsThisWeek: Int {
        guard let start = Calendar.current.dateInterval(of: .weekOfYear, for: Date())?.start else { return 0 }
        return items.filter { $0.date >= start }.reduce(0) { $0 + $1.wordCount }
    }

    /// Minutos ahorrados frente a teclear (~40 palabras/min) descontando lo que hablaste.
    var minutesSaved: Double {
        let speak = items.reduce(0) { $0 + $1.audioSeconds } / 60
        return max(0, Double(totalWords) / 40 - speak)
    }
}
