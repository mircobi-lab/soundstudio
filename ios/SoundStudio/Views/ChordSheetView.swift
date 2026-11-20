import SwiftUI
import UniformTypeIdentifiers

struct ExportItem: Identifiable {
    let id = UUID()
    let url: URL
}

@MainActor
struct ChordSheetView: View {
    let songID: UUID

    @Environment(LibraryStore.self) private var library
    @State private var player = PlayerController()
    @State private var undoStack: [Song] = []
    @State private var editing: TokenRef?
    @State private var showDiagrams = false
    @State private var exportItem: ExportItem?          // iOS: foglio di condivisione
    @State private var saveDocument: ExportDocument?    // Mac: pannello Salva
    @State private var saveName = ""
    @State private var saveType: UTType = .pdf
    @State private var pendingMode: ChordMode?
    @State private var busyMessage: String?
    @State private var errorMessage: String?

    private var song: Song? { library.songs.first { $0.id == songID } }

    var body: some View {
        Group {
            if let song {
                content(song)
            } else {
                ContentUnavailableView("Brano non trovato", systemImage: "questionmark.circle")
            }
        }
        .onAppear {
            if let song { player.load(url: library.audioURL(for: song)) }
        }
        .onDisappear { player.stop() }
    }

    // MARK: - Contenuto

    @ViewBuilder
    private func content(_ song: Song) -> some View {
        let currentLine = currentLineIndex(song)
        VStack(spacing: 0) {
            header(song)
            ScrollViewReader { proxy in
                ScrollView {
                    LazyVStack(alignment: .leading, spacing: 12) {
                        ForEach(Array(song.lines.enumerated()), id: \.element.id) { index, line in
                            lineView(song, index, line, isCurrent: index == currentLine)
                                .id(line.id)
                        }
                    }
                    .padding()
                }
                .background(MB.recess)
                .onChange(of: currentLine) { _, newValue in
                    guard player.isPlaying, let newValue, newValue < song.lines.count else { return }
                    withAnimation(.easeInOut(duration: 0.3)) {
                        proxy.scrollTo(song.lines[newValue].id, anchor: .center)
                    }
                }
            }
            MBEngraved()
            controls(song)
                .background(LinearGradient(colors: [Color(hex: 0x18191B), Color(hex: 0x0D0D0E)], startPoint: .top, endPoint: .bottom))
        }
        .mbChassis()
        .navigationTitle(song.title)
        .inlineNavigationTitle()
        .toolbar {
            ToolbarItemGroup(placement: .primaryAction) {
                Button { undo() } label: { Image(systemName: "arrow.uturn.backward") }
                    .disabled(undoStack.isEmpty)
                    .keyboardShortcut("z", modifiers: .command)
                    .help("Annulla modifica (⌘Z)")
                    .accessibilityLabel("Annulla modifica")
                Button { showDiagrams = true } label: { Image(systemName: "guitars") }
                    .help("Diagrammi accordi")
                    .accessibilityLabel("Diagrammi accordi")
                Menu {
                    Section("Tipo di accordi") {
                        Button("Semplici") { pendingMode = .simple }
                            .disabled(song.chordMode == .simple)
                        Button("Avanzati") { pendingMode = .advanced }
                            .disabled(song.chordMode == .advanced)
                    }
                    Section("Esporta") {
                        Button("ChordPro (.cho)") { export(song, asPDF: false) }
                        Button("PDF") { export(song, asPDF: true) }
                    }
                } label: {
                    Image(systemName: "ellipsis.circle")
                }
            }
        }
        .sheet(item: $editing) { ref in
            editor(for: ref, in: song)
        }
        .sheet(isPresented: $showDiagrams) {
            ChordDiagramsSheet(labels: displayedLabels(song))
        }
        .sheet(item: $exportItem) { item in
            ActivityView(items: [item.url])
        }
        .fileExporter(
            isPresented: Binding(get: { saveDocument != nil }, set: { if !$0 { saveDocument = nil } }),
            document: saveDocument,
            contentType: saveType,
            defaultFilename: saveName
        ) { result in
            if case .failure(let error) = result { errorMessage = error.localizedDescription }
        }
        .confirmationDialog(
            "Rianalizzare gli accordi?",
            isPresented: Binding(get: { pendingMode != nil }, set: { if !$0 { pendingMode = nil } }),
            titleVisibility: .visible,
            presenting: pendingMode
        ) { mode in
            Button("Rianalizza accordi") { rechord(mode) }
            Button("Annulla", role: .cancel) {}
        } message: { _ in
            Text("Le correzioni manuali agli accordi verranno sostituite. Le correzioni al testo restano.")
        }
        .alert("Errore", isPresented: Binding(get: { errorMessage != nil }, set: { if !$0 { errorMessage = nil } })) {
            Button("OK", role: .cancel) {}
        } message: {
            Text(errorMessage ?? "")
        }
        .overlay {
            if let busyMessage {
                HStack(spacing: 12) {
                    MBLed(color: MB.ledAmber, size: 9)
                    Text(busyMessage).font(MB.label(16)).foregroundStyle(MB.print)
                }
                .padding(22)
                .background(MB.chassis, in: RoundedRectangle(cornerRadius: 4))
                .overlay(RoundedRectangle(cornerRadius: 4).stroke(MB.keyEdge, lineWidth: 1))
                .shadow(color: .black.opacity(0.7), radius: 20)
            }
        }
    }

    private func header(_ song: Song) -> some View {
        VStack(alignment: .leading, spacing: 4) {
            Text(song.title.uppercased())
                .font(MB.display(30))
                .tracking(1.8)
                .foregroundStyle(MB.print)
                .lineLimit(1)
            HStack(spacing: 6) {
                if !song.key.isEmpty {
                    MBChip(text: "Tonalità \(ChordTheory.transpose(song.key, by: song.transpose))", size: 14)
                }
                MBTag(text: "\(Int(song.bpm.rounded())) BPM")
                if song.capo > 0 { MBTag(text: "Capo \(song.capo)") }
                MBTag(text: song.chordMode == .advanced ? "Accordi avanzati" : "Accordi semplici")
                Spacer()
            }
            if !song.hasVocals {
                notice("Nessuna voce rilevata: solo accordi.")
            } else if !song.lyricsReliable {
                notice("Lingua non supportata: il testo è indicativo e modificabile.")
            }
        }
        .padding(.horizontal)
        .padding(.top, 10)
        .padding(.bottom, 10)
    }

    private func notice(_ text: String) -> some View {
        HStack(spacing: 8) {
            MBLed(color: MB.ledAmber, size: 7)
            Text(text).font(MB.label(14)).foregroundStyle(MB.printDim)
        }
        .padding(.top, 4)
    }

    private func lineView(_ song: Song, _ lineIndex: Int, _ line: SheetLine, isCurrent: Bool) -> some View {
        let active = isCurrent ? activeTokenIndex(line) : nil
        return FlowLayout(spacing: 7, lineSpacing: 10) {
            ForEach(Array(line.tokens.enumerated()), id: \.element.id) { tokenIndex, token in
                VStack(alignment: .leading, spacing: 2) {
                    Text(token.chord.map { ChordTheory.display($0, transpose: song.transpose, capo: song.capo) } ?? " ")
                        .font(MB.bold(19))
                        .foregroundStyle(tokenIndex == active ? MB.chipText : MB.ledAmber)
                        .padding(.horizontal, tokenIndex == active ? 4 : 0)
                        .background(tokenIndex == active ? MB.ledAmber : Color.clear, in: RoundedRectangle(cornerRadius: 2))
                        .shadow(color: MB.ledAmber.opacity(0.45), radius: 6)
                    Text(token.text.isEmpty ? " " : token.text)
                        .font(MB.label(23))
                        .foregroundStyle(MB.print)
                }
                .contentShape(Rectangle())
                .onTapGesture { editing = TokenRef(line: lineIndex, token: tokenIndex) }
            }
        }
        .padding(8)
        .frame(maxWidth: .infinity, alignment: .leading)
        .background(isCurrent ? MB.ledAmber.opacity(0.09) : Color.clear,
                    in: RoundedRectangle(cornerRadius: 2))
        .overlay(alignment: .leading) {
            if isCurrent {
                Rectangle().fill(MB.ledAmber).frame(width: 3).shadow(color: MB.ledAmber, radius: 5)
            }
        }
    }

    private func controls(_ song: Song) -> some View {
        VStack(spacing: 10) {
            Slider(
                value: Binding(get: { min(player.currentTime, max(song.duration, 1)) },
                               set: { player.seek(to: $0) }),
                in: 0...max(song.duration, 1)
            )
            HStack {
                Text(timeString(player.currentTime)).monospacedDigit()
                Spacer()
                Text(timeString(song.duration)).monospacedDigit()
            }
            .font(MB.thin(15))
            .foregroundStyle(MB.printDim)

            HStack(spacing: 18) {
                Button { player.toggle() } label: {
                    Image(systemName: player.isPlaying ? "pause.fill" : "play.fill")
                        .font(.system(size: 22))
                        .frame(width: 34, height: 30)
                }
                .buttonStyle(.mbKey(led: MB.ledGreen, on: player.isPlaying))
                .keyboardShortcut(.space, modifiers: [])
                .help("Riproduci / pausa (barra spaziatrice)")
                .accessibilityLabel(player.isPlaying ? "Pausa" : "Riproduci")

                Menu {
                    ForEach([50, 60, 70, 80, 90, 100], id: \.self) { percent in
                        Button("\(percent)%") { player.setRate(Float(percent) / 100) }
                    }
                } label: {
                    Label("\(Int((player.rate * 100).rounded()))%", systemImage: "tortoise")
                        .font(MB.label(16))
                        .foregroundStyle(MB.print)
                        .padding(.horizontal, 10)
                        .padding(.vertical, 6)
                        .mbRecess()
                }
                .menuIndicator(.hidden)

                Spacer()

                stepper(title: "Tono", value: song.transpose, range: -11...11) { newValue in
                    update { $0.transpose = newValue }
                }
                stepper(title: "Capo", value: song.capo, range: 0...7) { newValue in
                    update { $0.capo = newValue }
                }
            }
        }
        .padding()
    }

    private func stepper(title: String, value: Int, range: ClosedRange<Int>, set: @escaping (Int) -> Void) -> some View {
        VStack(spacing: 2) {
            Text(title.uppercased()).font(MB.label(11)).tracking(1.5).foregroundStyle(MB.printDim)
            HStack(spacing: 6) {
                Button { set(max(range.lowerBound, value - 1)) } label: { Image(systemName: "minus").frame(width: 12, height: 14) }
                    .buttonStyle(.mbKey(led: nil, size: 14))
                    .disabled(value <= range.lowerBound)
                    .opacity(value <= range.lowerBound ? 0.35 : 1)
                Text(title == "Tono" && value > 0 ? "+\(value)" : "\(value)")
                    .font(MB.thin(24))
                    .monospacedDigit()
                    .foregroundStyle(MB.print)
                    .frame(minWidth: 28)
                Button { set(min(range.upperBound, value + 1)) } label: { Image(systemName: "plus").frame(width: 12, height: 14) }
                    .buttonStyle(.mbKey(led: nil, size: 14))
                    .disabled(value >= range.upperBound)
                    .opacity(value >= range.upperBound ? 0.35 : 1)
            }
        }
        .accessibilityElement(children: .contain)
        .accessibilityLabel(title)
    }

    @ViewBuilder
    private func editor(for ref: TokenRef, in song: Song) -> some View {
        if ref.line < song.lines.count, ref.token < song.lines[ref.line].tokens.count {
            let token = song.lines[ref.line].tokens[ref.token]
            let shift = song.transpose - song.capo
            TokenEditor(
                text: token.text,
                chord: token.chord.map { ChordTheory.transpose($0, by: shift) } ?? ""
            ) { newText, newChord in
                update(undoable: true) { s in
                    guard ref.line < s.lines.count, ref.token < s.lines[ref.line].tokens.count else { return }
                    s.lines[ref.line].tokens[ref.token].text = newText
                    // Il brano è salvato nel tono originale: si toglie la trasposizione mostrata.
                    s.lines[ref.line].tokens[ref.token].chord = newChord.map { ChordTheory.transpose($0, by: -shift) }
                }
            }
        }
    }

    // MARK: - Azioni

    private func update(undoable: Bool = false, _ change: (inout Song) -> Void) {
        guard var current = song else { return }
        if undoable { undoStack.append(current) }
        change(&current)
        library.update(current)
    }

    private func undo() {
        guard let previous = undoStack.popLast() else { return }
        library.update(previous)
    }

    private func export(_ song: Song, asPDF: Bool) {
        let data = asPDF ? Exporter.pdfData(song) : Exporter.chordProData(song)
        let name = Exporter.fileName(song, ext: asPDF ? "pdf" : "cho")
        #if os(macOS)
        saveType = asPDF ? .pdf : .chordPro
        saveName = name
        saveDocument = ExportDocument(data: data)
        #else
        do {
            exportItem = ExportItem(url: try Exporter.writeTemporary(data, name: name))
        } catch {
            errorMessage = error.localizedDescription
        }
        #endif
    }

    private func rechord(_ mode: ChordMode) {
        guard let current = song else { return }
        busyMessage = "Rianalisi degli accordi…"
        Task {
            do {
                let api = APIClient()
                let result: AnalysisResult
                var newJobID: String?
                do {
                    guard let jobID = current.serverJobID else { throw APIError.notFound }
                    let job = try await api.rechord(jobID, mode: mode)
                    result = try await api.waitForResult(job.jobId) { _ in }
                } catch APIError.notFound {
                    // Le tracce separate sono scadute sul server: si ricarica il file.
                    let job = try await api.upload(fileURL: library.audioURL(for: current), mode: mode)
                    newJobID = job.jobId
                    result = try await api.waitForResult(job.jobId) { _ in }
                }
                update(undoable: true) { s in
                    s.chords = result.chords
                    s.chordMode = mode
                    s.lines = Aligner.align(lines: s.lines, chords: result.chords)
                    if let newJobID { s.serverJobID = newJobID }
                }
            } catch {
                errorMessage = error.localizedDescription
            }
            busyMessage = nil
        }
    }

    // MARK: - Calcoli

    private func currentLineIndex(_ song: Song) -> Int? {
        let t = player.currentTime
        guard t > 0 else { return nil }
        var result: Int?
        for (index, line) in song.lines.enumerated() where line.start <= t + 0.2 {
            result = index
        }
        return result
    }

    private func activeTokenIndex(_ line: SheetLine) -> Int? {
        let t = player.currentTime
        var result: Int?
        for (index, token) in line.tokens.enumerated() where token.chord != nil && token.start <= t + 0.1 {
            result = index
        }
        return result
    }

    private func displayedLabels(_ song: Song) -> [String] {
        var seen = Set<String>()
        return song.chordLabelsInOrder
            .map { ChordTheory.display($0, transpose: song.transpose, capo: song.capo) }
            .filter { seen.insert($0).inserted }
    }

    private func timeString(_ seconds: Double) -> String {
        let total = Int(max(0, seconds.isFinite ? seconds : 0))
        return String(format: "%d:%02d", total / 60, total % 60)
    }
}

struct TokenEditor: View {
    @Environment(\.dismiss) private var dismiss
    @State var text: String
    @State var chord: String
    let onSave: (String, String?) -> Void

    private var trimmedChord: String { chord.trimmingCharacters(in: .whitespaces) }
    private var chordIsValid: Bool { trimmedChord.isEmpty || ChordTheory.parse(trimmedChord) != nil }

    var body: some View {
        NavigationStack {
            Form {
                Section("Parola") {
                    TextField("Parola", text: $text)
                }
                Section {
                    TextField("es. Am, G7, F#m", text: $chord)
                        .plainTextInput()
                    if !trimmedChord.isEmpty {
                        if chordIsValid {
                            ChordDiagramView(label: trimmedChord)
                                .frame(maxWidth: .infinity)
                        } else {
                            Text("Accordo non riconosciuto. Esempi validi: C, Am, G7, Fmaj7, Dsus4, Bb/D.")
                                .foregroundStyle(.red)
                        }
                    }
                } header: {
                    Text("Accordo")
                } footer: {
                    Text("Lascia vuoto per togliere l'accordo da questa parola.")
                }
            }
            .formStyle(.grouped)
            .scrollContentBackground(.hidden)
            .mbChassis()
            .navigationTitle("Correggi")
            .inlineNavigationTitle()
            .toolbar {
                ToolbarItem(placement: .cancellationAction) {
                    Button("Annulla") { dismiss() }
                }
                ToolbarItem(placement: .confirmationAction) {
                    Button("Salva") {
                        onSave(text.trimmingCharacters(in: .whitespaces), trimmedChord.isEmpty ? nil : trimmedChord)
                        dismiss()
                    }
                    .disabled(!chordIsValid)
                }
            }
        }
        .halfSheet()
        .macSheetSize(width: 440, height: 520)
    }
}
