import Foundation

/// Tasti per corda, dalla sesta (Mi grave) alla prima (Mi cantino). -1 = corda non suonata.
struct GuitarVoicing {
    let frets: [Int]
    let approximate: Bool
}

enum GuitarChords {
    static let openShapes: [String: [Int]] = [
        "C": [-1, 3, 2, 0, 1, 0], "D": [-1, -1, 0, 2, 3, 2], "E": [0, 2, 2, 1, 0, 0],
        "G": [3, 2, 0, 0, 0, 3], "A": [-1, 0, 2, 2, 2, 0],
        "Am": [-1, 0, 2, 2, 1, 0], "Dm": [-1, -1, 0, 2, 3, 1], "Em": [0, 2, 2, 0, 0, 0],
        "A7": [-1, 0, 2, 0, 2, 0], "B7": [-1, 2, 1, 2, 0, 2], "C7": [-1, 3, 2, 3, 1, 0],
        "D7": [-1, -1, 0, 2, 1, 2], "E7": [0, 2, 0, 1, 0, 0], "G7": [3, 2, 0, 0, 0, 1],
        "Am7": [-1, 0, 2, 0, 1, 0], "Em7": [0, 2, 0, 0, 0, 0], "Dm7": [-1, -1, 0, 2, 1, 1],
        "Cmaj7": [-1, 3, 2, 0, 0, 0], "Fmaj7": [-1, -1, 3, 2, 1, 0], "Amaj7": [-1, 0, 2, 1, 2, 0],
        "Dmaj7": [-1, -1, 0, 2, 2, 2], "Gmaj7": [3, 2, 0, 0, 0, 2], "Emaj7": [0, 2, 1, 1, 0, 0],
        "Asus4": [-1, 0, 2, 2, 3, 0], "Dsus4": [-1, -1, 0, 2, 3, 3], "Esus4": [0, 2, 2, 2, 0, 0],
        "Asus2": [-1, 0, 2, 2, 0, 0], "Dsus2": [-1, -1, 0, 2, 3, 0]
    ]

    /// Forme mobili (barré) relative al tasto della fondamentale.
    static let eShapes: [ChordQuality: [Int]] = [
        .major: [0, 2, 2, 1, 0, 0], .minor: [0, 2, 2, 0, 0, 0], .dom7: [0, 2, 0, 1, 0, 0],
        .min7: [0, 2, 0, 0, 0, 0], .maj7: [0, -1, 1, 1, 0, -1], .sus4: [0, 2, 2, 2, 0, 0]
    ]
    static let aShapes: [ChordQuality: [Int]] = [
        .major: [-1, 0, 2, 2, 2, 0], .minor: [-1, 0, 2, 2, 1, 0], .dom7: [-1, 0, 2, 0, 2, 0],
        .min7: [-1, 0, 2, 0, 1, 0], .maj7: [-1, 0, 2, 1, 2, 0], .sus4: [-1, 0, 2, 2, 3, 0],
        .sus2: [-1, 0, 2, 2, 0, 0], .dim: [-1, 0, 1, 2, 1, -1], .aug: [-1, 0, 3, 2, 2, 1],
        .halfDim: [-1, 0, 1, 0, 1, -1], .dim7: [-1, 0, 1, 2, 1, 2], .six: [-1, 0, 2, 2, 2, 2],
        .minSix: [-1, 0, 2, 2, 1, 2]
    ]

    static func voicing(for label: String) -> GuitarVoicing? {
        guard let p = ChordTheory.parse(label) else { return nil }
        var quality = p.quality
        var approximate = !p.isKnownQuality || p.bass != nil

        if let open = openShapes[ChordTheory.names[p.root] + quality.rawValue] {
            return GuitarVoicing(frets: open, approximate: approximate)
        }
        if eShapes[quality] == nil && aShapes[quality] == nil {
            quality = quality == .nine ? .dom7 : .major
            approximate = true
        }

        var candidates: [[Int]] = []
        if let t = eShapes[quality] { candidates.append(shift(t, by: ChordTheory.mod12(p.root - 4))) }
        if let t = aShapes[quality] { candidates.append(shift(t, by: ChordTheory.mod12(p.root - 9))) }
        guard let best = candidates.min(by: { highestFret($0) < highestFret($1) }) else { return nil }
        return GuitarVoicing(frets: best, approximate: approximate)
    }

    private static func shift(_ template: [Int], by fret: Int) -> [Int] {
        template.map { $0 < 0 ? -1 : $0 + fret }
    }

    private static func highestFret(_ frets: [Int]) -> Int { frets.max() ?? 0 }
}
