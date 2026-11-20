import Foundation

enum ChordQuality: String, CaseIterable {
    case major = ""
    case minor = "m"
    case dom7 = "7"
    case min7 = "m7"
    case maj7 = "maj7"
    case sus4 = "sus4"
    case sus2 = "sus2"
    case dim = "dim"
    case aug = "aug"
    case halfDim = "m7b5"
    case dim7 = "dim7"
    case six = "6"
    case minSix = "m6"
    case nine = "9"

    /// Intervalli in semitoni dalla fondamentale.
    var intervals: [Int] {
        switch self {
        case .major: return [0, 4, 7]
        case .minor: return [0, 3, 7]
        case .dom7: return [0, 4, 7, 10]
        case .min7: return [0, 3, 7, 10]
        case .maj7: return [0, 4, 7, 11]
        case .sus4: return [0, 5, 7]
        case .sus2: return [0, 2, 7]
        case .dim: return [0, 3, 6]
        case .aug: return [0, 4, 8]
        case .halfDim: return [0, 3, 6, 10]
        case .dim7: return [0, 3, 6, 9]
        case .six: return [0, 4, 7, 9]
        case .minSix: return [0, 3, 7, 9]
        case .nine: return [0, 4, 7, 10, 14]
        }
    }
}

struct ParsedChord {
    var root: Int        // 0 = C … 11 = B
    var suffix: String
    var bass: Int?

    var isKnownQuality: Bool { ChordQuality(rawValue: suffix) != nil }

    var quality: ChordQuality {
        if let q = ChordQuality(rawValue: suffix) { return q }
        return suffix.hasPrefix("m") && !suffix.hasPrefix("maj") ? .minor : .major
    }
}

enum ChordTheory {
    /// Nomi più usati da chitarristi e pianisti.
    static let names = ["C", "C#", "D", "Eb", "E", "F", "F#", "G", "Ab", "A", "Bb", "B"]
    private static let naturals: [Character: Int] = ["C": 0, "D": 2, "E": 4, "F": 5, "G": 7, "A": 9, "B": 11]

    static func mod12(_ x: Int) -> Int { ((x % 12) + 12) % 12 }

    static func noteIndex(_ name: String) -> Int? {
        guard let letter = name.first?.uppercased().first, let base = naturals[letter] else { return nil }
        var value = base
        for ch in name.dropFirst() {
            if ch == "#" || ch == "♯" { value += 1 }
            else if ch == "b" || ch == "♭" { value -= 1 }
            else { return nil }
        }
        return mod12(value)
    }

    static func parse(_ label: String) -> ParsedChord? {
        let s = label.trimmingCharacters(in: .whitespaces)
        guard let letter = s.first?.uppercased().first, naturals[letter] != nil else { return nil }
        var rootEnd = s.index(after: s.startIndex)
        if rootEnd < s.endIndex, "#b♯♭".contains(s[rootEnd]) {
            rootEnd = s.index(after: rootEnd)
        }
        guard let root = noteIndex(String(s[s.startIndex..<rootEnd])) else { return nil }
        var rest = String(s[rootEnd...])
        var bass: Int?
        if let slash = rest.firstIndex(of: "/") {
            let bassName = String(rest[rest.index(after: slash)...])
            guard let b = noteIndex(bassName) else { return nil }
            bass = b
            rest = String(rest[..<slash])
        }
        return ParsedChord(root: root, suffix: rest, bass: bass)
    }

    static func transpose(_ label: String, by semitones: Int) -> String {
        guard mod12(semitones) != 0, let p = parse(label) else { return label }
        var out = names[mod12(p.root + semitones)] + p.suffix
        if let b = p.bass { out += "/" + names[mod12(b + semitones)] }
        return out
    }

    /// Accordo da mostrare: trasposizione del tono meno il capotasto
    /// (con il capo cambia la forma da suonare, non il tono che si sente).
    static func display(_ label: String, transpose: Int, capo: Int) -> String {
        self.transpose(label, by: transpose - capo)
    }
}
