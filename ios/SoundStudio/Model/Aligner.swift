import Foundation

/// Mette ogni accordo sopra la parola cantata quando l'accordo inizia.
/// Gli accordi che cadono in parti senza voce diventano righe strumentali.
enum Aligner {
    static let earlyTolerance = 0.5   // la parola può iniziare poco prima dell'accordo
    static let maxDelay = 2.0         // oltre questo ritardo l'accordo è strumentale
    static let maxChordsPerInstrumentalLine = 8

    static func align(lines input: [SheetLine], chords: [ChordEvent]) -> [SheetLine] {
        // Riparte dal solo testo: accordi precedenti e righe strumentali vengono ricostruiti.
        var lyric: [SheetLine] = input.filter { $0.isLyric }.map { line in
            var copy = line
            copy.tokens.removeAll { $0.text.trimmingCharacters(in: .whitespaces).isEmpty }
            for i in copy.tokens.indices { copy.tokens[i].chord = nil }
            return copy
        }

        var flat: [(line: Int, token: Int)] = []
        for (li, line) in lyric.enumerated() {
            for ti in line.tokens.indices { flat.append((line: li, token: ti)) }
        }

        var instrumental: [ChordEvent] = []
        var cursor = 0
        for chord in chords where chord.label != "N" {
            while cursor < flat.count,
                  lyric[flat[cursor].line].tokens[flat[cursor].token].start < chord.start - earlyTolerance {
                cursor += 1
            }
            var placed = false
            var k = cursor
            while k < flat.count {
                let ref = flat[k]
                let token = lyric[ref.line].tokens[ref.token]
                if token.start - chord.start > maxDelay { break }
                if token.chord == nil {
                    lyric[ref.line].tokens[ref.token].chord = chord.label
                    placed = true
                    cursor = k + 1
                    break
                }
                k += 1
            }
            if !placed { instrumental.append(chord) }
        }

        var groups: [SheetLine] = []
        var current: [Token] = []
        var lastEnd = -1.0
        for chord in instrumental {
            if !current.isEmpty && (chord.start - lastEnd > 0.6 || current.count >= maxChordsPerInstrumentalLine) {
                groups.append(SheetLine(tokens: current))
                current = []
            }
            current.append(Token(text: "", start: chord.start, end: chord.end, chord: chord.label))
            lastEnd = chord.end
        }
        if !current.isEmpty { groups.append(SheetLine(tokens: current)) }

        return (lyric + groups).sorted { $0.start < $1.start }
    }
}
