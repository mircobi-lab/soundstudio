import SwiftUI

struct ChordDiagramView: View {
    let label: String

    var body: some View {
        VStack(spacing: 10) {
            Text(label).font(MB.bold(26)).foregroundStyle(MB.ledAmber)
            if let voicing = GuitarChords.voicing(for: label) {
                GuitarDiagramView(voicing: voicing)
                    .frame(width: 130, height: 150)
                    .accessibilityLabel("Diteggiatura chitarra \(label)")
                if voicing.approximate {
                    Text("Diteggiatura semplificata").font(.caption).foregroundStyle(.secondary)
                }
            }
            if let parsed = ChordTheory.parse(label) {
                PianoDiagramView(notes: Set(parsed.quality.intervals.map { parsed.root + $0 }))
                    .frame(width: 230, height: 76)
                    .accessibilityLabel("Tasti pianoforte \(label)")
            }
        }
        .padding(.vertical, 8)
    }
}

/// Diagramma a 6 corde e 5 tasti.
struct GuitarDiagramView: View {
    let voicing: GuitarVoicing

    var body: some View {
        Canvas { context, size in
            let fretted = voicing.frets.filter { $0 > 0 }
            let highest = fretted.max() ?? 0
            let lowest = fretted.min() ?? 1
            let baseFret = highest > 5 ? lowest : 1

            let left: CGFloat = 26, right: CGFloat = 10, top: CGFloat = 24, bottom: CGFloat = 6
            let width = size.width - left - right
            let height = size.height - top - bottom
            let stringGap = width / 5
            let fretGap = height / 5

            var grid = Path()
            for i in 0..<6 {
                let x = left + CGFloat(i) * stringGap
                grid.move(to: CGPoint(x: x, y: top))
                grid.addLine(to: CGPoint(x: x, y: top + height))
            }
            for j in 0...5 {
                let y = top + CGFloat(j) * fretGap
                grid.move(to: CGPoint(x: left, y: y))
                grid.addLine(to: CGPoint(x: left + width, y: y))
            }
            context.stroke(grid, with: .color(MB.tick), lineWidth: 1)

            if baseFret == 1 {
                var nut = Path()
                nut.move(to: CGPoint(x: left, y: top))
                nut.addLine(to: CGPoint(x: left + width, y: top))
                context.stroke(nut, with: .color(MB.print), lineWidth: 4)
            } else {
                context.draw(Text("\(baseFret)").font(.caption2),
                             at: CGPoint(x: left - 13, y: top + fretGap / 2))
            }

            for (index, fret) in voicing.frets.enumerated() {
                let x = left + CGFloat(index) * stringGap
                if fret < 0 {
                    context.draw(Text("×").font(.caption), at: CGPoint(x: x, y: top - 11))
                } else if fret == 0 {
                    context.draw(Text("○").font(.caption2), at: CGPoint(x: x, y: top - 11))
                } else {
                    let row = CGFloat(fret - baseFret)
                    let y = top + (row + 0.5) * fretGap
                    let dot = CGRect(x: x - 7, y: y - 7, width: 14, height: 14)
                    context.fill(Path(ellipseIn: dot), with: .color(MB.ledAmber))
                }
            }
        }
    }
}

/// Due ottave di tastiera con le note dell'accordo evidenziate.
struct PianoDiagramView: View {
    /// Note come semitoni da Do della prima ottava (0…23).
    let notes: Set<Int>

    var body: some View {
        Canvas { context, size in
            let whitePitches = [0, 2, 4, 5, 7, 9, 11]
            let whiteCount = 14
            let whiteWidth = size.width / CGFloat(whiteCount)

            for k in 0..<whiteCount {
                let note = (k / 7) * 12 + whitePitches[k % 7]
                let rect = CGRect(x: CGFloat(k) * whiteWidth, y: 0, width: whiteWidth, height: size.height)
                let fill: Color = notes.contains(note) ? .accentColor : .white
                context.fill(Path(rect), with: .color(fill))
                context.stroke(Path(rect), with: .color(.gray), lineWidth: 1)
            }
            for k in 0..<whiteCount {
                let pitch = whitePitches[k % 7]
                guard [0, 2, 5, 7, 9].contains(pitch) else { continue }
                let note = (k / 7) * 12 + pitch + 1
                let rect = CGRect(x: CGFloat(k + 1) * whiteWidth - whiteWidth * 0.3, y: 0,
                                  width: whiteWidth * 0.6, height: size.height * 0.6)
                let fill: Color = notes.contains(note) ? .accentColor : .black
                context.fill(Path(rect), with: .color(fill))
                context.stroke(Path(rect), with: .color(.black), lineWidth: 1)
            }
        }
    }
}

struct ChordDiagramsSheet: View {
    let labels: [String]
    @Environment(\.dismiss) private var dismiss

    var body: some View {
        NavigationStack {
            ScrollView {
                LazyVGrid(columns: [GridItem(.adaptive(minimum: 240))], spacing: 24) {
                    ForEach(labels, id: \.self) { ChordDiagramView(label: $0) }
                }
                .padding()
            }
            .navigationTitle("Accordi del brano")
            .inlineNavigationTitle()
            .toolbar {
                ToolbarItem(placement: .confirmationAction) { Button("Fine") { dismiss() } }
            }
        }
        .macSheetSize(width: 640, height: 600)
    }
}
