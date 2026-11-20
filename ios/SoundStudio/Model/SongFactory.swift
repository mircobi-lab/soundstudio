import Foundation

enum SongFactory {
    /// Righe di testo lunghe vengono spezzate per restare leggibili sul telefono.
    static let maxWordsPerLine = 10

    static func make(title: String, audioFileName: String, jobID: String, result: AnalysisResult) -> Song {
        var lyricLines: [SheetLine] = []
        for segment in result.segments {
            let tokens = segment.words.map { Token(text: $0.text, start: $0.start, end: $0.end, chord: nil) }
            var index = 0
            while index < tokens.count {
                let upper = min(index + maxWordsPerLine, tokens.count)
                lyricLines.append(SheetLine(tokens: Array(tokens[index..<upper])))
                index = upper
            }
        }
        let lines = Aligner.align(lines: lyricLines, chords: result.chords)
        return Song(
            id: UUID(),
            title: title,
            createdAt: Date(),
            audioFileName: audioFileName,
            duration: result.duration,
            bpm: result.bpm,
            key: result.key,
            language: result.language,
            lyricsReliable: result.lyricsReliable,
            hasVocals: result.hasVocals,
            chordMode: result.chordMode,
            chords: result.chords,
            lines: lines,
            serverJobID: jobID
        )
    }
}
