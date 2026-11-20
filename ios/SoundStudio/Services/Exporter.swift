import Foundation
import CoreGraphics
import CoreText

/// Esportazione in ChordPro e PDF, con trasposizione e capo applicati.
/// Il PDF usa CoreGraphics e CoreText, disponibili sia su iOS sia su macOS.
enum Exporter {
    static func label(_ chord: String, _ song: Song) -> String {
        ChordTheory.display(chord, transpose: song.transpose, capo: song.capo)
    }

    static func fileName(_ song: Song, ext: String) -> String {
        let allowed = CharacterSet.alphanumerics.union(CharacterSet(charactersIn: " -_"))
        let cleaned = String(song.title.unicodeScalars.filter { allowed.contains($0) })
            .trimmingCharacters(in: .whitespaces)
        return (cleaned.isEmpty ? "SoundStudio" : cleaned) + "." + ext
    }

    static func writeTemporary(_ data: Data, name: String) throws -> URL {
        let url = FileManager.default.temporaryDirectory.appendingPathComponent(name)
        try data.write(to: url, options: .atomic)
        return url
    }

    // MARK: ChordPro

    static func chordProText(_ song: Song) -> String {
        var out = "{title: \(song.title)}\n"
        if !song.key.isEmpty { out += "{key: \(ChordTheory.transpose(song.key, by: song.transpose))}\n" }
        out += "{tempo: \(Int(song.bpm.rounded()))}\n"
        if song.capo > 0 { out += "{capo: \(song.capo)}\n" }
        out += "\n"
        for line in song.lines {
            let parts = line.tokens.map { token -> String in
                let chord = token.chord.map { "[\(label($0, song))]" } ?? ""
                return chord + token.text
            }
            out += parts.joined(separator: " ").trimmingCharacters(in: .whitespaces) + "\n"
        }
        return out
    }

    static func chordProData(_ song: Song) -> Data {
        Data(chordProText(song).utf8)
    }

    // MARK: PDF

    /// Due righe allineate a caratteri fissi: accordi sopra, testo sotto.
    static func twoRows(_ line: SheetLine, _ song: Song) -> (chords: String, lyrics: String) {
        var chordRow = ""
        var lyricRow = ""
        for token in line.tokens {
            if let chord = token.chord {
                if chordRow.count < lyricRow.count {
                    chordRow += String(repeating: " ", count: lyricRow.count - chordRow.count)
                } else if chordRow.count > lyricRow.count {
                    lyricRow += String(repeating: " ", count: chordRow.count - lyricRow.count)
                }
                chordRow += label(chord, song) + " "
            }
            lyricRow += token.text + " "
        }
        return (chordRow, lyricRow)
    }

    static func pdfData(_ song: Song) -> Data {
        let output = NSMutableData()
        var page = CGRect(x: 0, y: 0, width: 595, height: 842)   // A4
        guard let consumer = CGDataConsumer(data: output as CFMutableData),
              let context = CGContext(consumer: consumer, mediaBox: &page, nil) else { return Data() }

        let margin: CGFloat = 40
        let titleFont = CTFontCreateWithName("Helvetica-Bold" as CFString, 20, nil)
        let infoFont = CTFontCreateWithName("Helvetica" as CFString, 11, nil)
        let chordFont = CTFontCreateWithName("Menlo-Bold" as CFString, 12, nil)
        let lyricFont = CTFontCreateWithName("Menlo-Regular" as CFString, 12, nil)
        let black = CGColor(red: 0, green: 0, blue: 0, alpha: 1)
        let gray = CGColor(red: 0.35, green: 0.35, blue: 0.35, alpha: 1)
        let amber = CGColor(red: 0.75, green: 0.42, blue: 0.0, alpha: 1)

        /// y è misurato dall'alto della pagina, come nel resto dell'app.
        func draw(_ text: String, font: CTFont, color: CGColor, y: CGFloat) {
            let attributes: [NSAttributedString.Key: Any] = [
                NSAttributedString.Key(kCTFontAttributeName as String): font,
                NSAttributedString.Key(kCTForegroundColorAttributeName as String): color
            ]
            let line = CTLineCreateWithAttributedString(NSAttributedString(string: text, attributes: attributes))
            context.textMatrix = .identity
            context.textPosition = CGPoint(x: margin, y: page.height - y - CTFontGetAscent(font))
            CTLineDraw(line, context)
        }

        var info = "Tonalità: \(ChordTheory.transpose(song.key, by: song.transpose))   \(Int(song.bpm.rounded())) BPM"
        if song.capo > 0 { info += "   Capo \(song.capo)" }

        context.beginPDFPage(nil)
        var y = margin
        draw(song.title, font: titleFont, color: black, y: y)
        y += 28
        draw(info, font: infoFont, color: gray, y: y)
        y += 30

        for line in song.lines {
            if y + 40 > page.height - margin {
                context.endPDFPage()
                context.beginPDFPage(nil)
                y = margin
            }
            let rows = twoRows(line, song)
            if !rows.chords.trimmingCharacters(in: .whitespaces).isEmpty {
                draw(rows.chords, font: chordFont, color: amber, y: y)
                y += 15
            }
            if !rows.lyrics.trimmingCharacters(in: .whitespaces).isEmpty {
                draw(rows.lyrics, font: lyricFont, color: black, y: y)
                y += 15
            }
            y += 8
        }
        context.endPDFPage()
        context.closePDF()
        return output as Data
    }
}
