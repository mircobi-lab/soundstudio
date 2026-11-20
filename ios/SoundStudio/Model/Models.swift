import Foundation

enum ChordMode: String, Codable, CaseIterable {
    case simple, advanced
}

/// Accordo rilevato dal server, con inizio e fine in secondi.
struct ChordEvent: Codable, Hashable, Identifiable {
    var id = UUID()
    var start: Double
    var end: Double
    var label: String   // es. "C", "Am", "G7"; "N" = nessun accordo

    enum CodingKeys: String, CodingKey { case start, end, label }
}

/// Una parola del testo, con l'eventuale accordo che parte su di essa.
/// Le righe strumentali usano token con testo vuoto.
struct Token: Codable, Hashable, Identifiable {
    var id = UUID()
    var text: String
    var start: Double
    var end: Double
    var chord: String?
}

struct SheetLine: Codable, Hashable, Identifiable {
    var id = UUID()
    var tokens: [Token]

    var start: Double { tokens.first?.start ?? 0 }
    var end: Double { tokens.last?.end ?? 0 }
    var isLyric: Bool {
        tokens.contains { !$0.text.trimmingCharacters(in: .whitespaces).isEmpty }
    }
}

struct Song: Codable, Hashable, Identifiable {
    var id: UUID
    var title: String
    var createdAt: Date
    var audioFileName: String
    var duration: Double
    var bpm: Double
    var key: String
    var language: String
    var lyricsReliable: Bool
    var hasVocals: Bool
    var chordMode: ChordMode
    var chords: [ChordEvent]
    var lines: [SheetLine]
    var serverJobID: String?
    var transpose: Int = 0
    var capo: Int = 0

    /// Accordi del brano nell'ordine in cui compaiono, senza ripetizioni.
    var chordLabelsInOrder: [String] {
        var seen = Set<String>()
        var out: [String] = []
        for line in lines {
            for token in line.tokens {
                if let c = token.chord, !seen.contains(c) {
                    seen.insert(c)
                    out.append(c)
                }
            }
        }
        return out
    }
}

struct TokenRef: Identifiable, Hashable {
    let line: Int
    let token: Int
    var id: String { "\(line)-\(token)" }
}

// MARK: - Risposte del server

struct ServerWord: Decodable {
    let text: String
    let start: Double
    let end: Double
}

struct ServerSegment: Decodable {
    let words: [ServerWord]
}

struct AnalysisResult: Decodable {
    let duration: Double
    let bpm: Double
    let key: String
    let language: String
    let lyricsReliable: Bool
    let hasVocals: Bool
    let chordMode: ChordMode
    let chords: [ChordEvent]
    let segments: [ServerSegment]
}

struct JobStatus: Decodable {
    let jobId: String
    let status: String      // queued, running, done, error
    let stage: String?
    let progress: Double?
    let error: String?
    let result: AnalysisResult?
}

struct ServerErrorBody: Decodable {
    let detail: String
}
