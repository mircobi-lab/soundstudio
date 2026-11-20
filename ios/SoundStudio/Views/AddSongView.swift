import SwiftUI
import UniformTypeIdentifiers
import AVFoundation

@MainActor
struct AddSongView: View {
    enum Source: String, CaseIterable, Identifiable {
        case file = "File audio"
        case link = "Link"
        var id: String { rawValue }
    }

    /// Chiamato con l'identificativo del brano appena salvato.
    var onSaved: (UUID) -> Void = { _ in }

    @Environment(LibraryStore.self) private var library
    @Environment(\.dismiss) private var dismiss
    @AppStorage("copyrightAccepted") private var copyrightAccepted = false

    @State private var source: Source = .file
    @State private var linkText = ""
    @State private var mode: ChordMode = .simple
    @State private var showImporter = false
    @State private var working = false
    @State private var stage = ""
    @State private var progress = 0.0
    @State private var errorMessage: String?
    @State private var pendingJobID: String?
    @State private var pendingAudioName: String?
    @State private var pendingTitle = ""
    @State private var saved = false
    @State private var task: Task<Void, Never>?

    var body: some View {
        NavigationStack {
            Form {
                if !copyrightAccepted {
                    Section("Prima di iniziare") {
                        Text(CopyrightNotice.text)
                        Button("Ho capito") { copyrightAccepted = true }
                            .buttonStyle(.mbKey(led: MB.ledAmber))
                    }
                }

                Section("Brano") {
                    Picker("Sorgente", selection: $source) {
                        ForEach(Source.allCases) { Text($0.rawValue).tag($0) }
                    }
                    .pickerStyle(.segmented)

                    if source == .file {
                        Button {
                            showImporter = true
                        } label: {
                            Label("Scegli un file", systemImage: "doc.badge.plus")
                        }
                        .buttonStyle(.mbKey(led: MB.ledAmber))
                        Text("mp3 · wav · flac · m4a").font(MB.label(13)).foregroundStyle(MB.printDim)
                    } else {
                        TextField("https://…/brano.mp3", text: $linkText)
                            .urlInput()
                        Text("Incolla un link diretto a un file audio. I link a piattaforme di streaming non sono supportati.")
                            .font(.footnote)
                            .foregroundStyle(.secondary)
                        Button("Analizza il link") { startLink() }
                            .buttonStyle(.mbKey(led: MB.ledAmber))
                            .disabled(linkText.trimmingCharacters(in: .whitespaces).isEmpty)
                    }
                    Text("Durata massima: 10 minuti.")
                        .font(.footnote)
                        .foregroundStyle(.secondary)
                }
                .disabled(!copyrightAccepted || working)

                Section("Accordi") {
                    Picker("Tipo di accordi", selection: $mode) {
                        Text("Semplici (maggiori e minori)").tag(ChordMode.simple)
                        Text("Avanzati (settime, sus…)").tag(ChordMode.advanced)
                    }
                }
                .disabled(!copyrightAccepted || working)

                if working {
                    Section("Analisi in corso") {
                        ProgressView(value: progress)
                            .tint(MB.ledAmber)
                        HStack(spacing: 8) {
                            MBLed(color: MB.ledAmber, size: 7)
                            Text(stage).font(MB.label(15))
                        }
                    }
                }

                if let errorMessage {
                    Section {
                        Text(errorMessage).font(MB.label(15)).foregroundStyle(MB.ledRed)
                        if pendingJobID != nil {
                            Button("Riprova") { retry() }
                                .buttonStyle(.mbKey(led: MB.ledRed))
                        }
                    }
                }
            }
            .formStyle(.grouped)
            .scrollContentBackground(.hidden)
            .mbChassis()
            .navigationTitle("Nuovo brano")
            .inlineNavigationTitle()
            .toolbar {
                ToolbarItem(placement: .cancellationAction) {
                    Button("Chiudi") {
                        task?.cancel()
                        dismiss()
                    }
                }
            }
            .fileImporter(isPresented: $showImporter, allowedContentTypes: [.audio]) { result in
                switch result {
                case .success(let url): startFile(url)
                case .failure(let error): errorMessage = error.localizedDescription
                }
            }
            .interactiveDismissDisabled(working)
            .onDisappear {
                task?.cancel()
                if !saved, let name = pendingAudioName { library.removeAudio(named: name) }
            }
        }
        .macSheetSize(width: 520, height: 520)
    }

    // MARK: - Flusso

    private func startFile(_ url: URL) {
        let title = url.deletingPathExtension().lastPathComponent
        run(title: title) { try library.importAudio(from: url) }
    }

    private func startLink() {
        let text = linkText.trimmingCharacters(in: .whitespaces)
        guard let url = URL(string: text), url.host != nil else {
            errorMessage = "Link non valido."
            return
        }
        let name = url.deletingPathExtension().lastPathComponent
        run(title: name.isEmpty ? "Nuovo brano" : name) { try await library.downloadAudio(from: url) }
    }

    private func run(title: String, obtainAudio: @escaping () async throws -> String) {
        errorMessage = nil
        if let old = pendingAudioName { library.removeAudio(named: old) }
        pendingAudioName = nil
        pendingJobID = nil
        working = true
        progress = 0
        stage = "Preparazione del file…"

        task = Task {
            do {
                let audioName = try await obtainAudio()
                pendingAudioName = audioName
                pendingTitle = title
                let audioURL = library.audioURL(forFileName: audioName)

                let seconds = try await AVURLAsset(url: audioURL).load(.duration).seconds
                if seconds.isFinite && seconds > AppConfig.maxDurationSeconds {
                    throw APIError.server("Il brano dura più di 10 minuti. Scegli un file più corto.")
                }

                stage = "Caricamento sul server…"
                progress = 0.02
                let job = try await APIClient().upload(fileURL: audioURL, mode: mode)
                pendingJobID = job.jobId
                try await finish(jobID: job.jobId)
            } catch is CancellationError {
                working = false
            } catch {
                errorMessage = error.localizedDescription
                working = false
                if pendingJobID == nil, let name = pendingAudioName {
                    library.removeAudio(named: name)
                    pendingAudioName = nil
                }
            }
        }
    }

    private func retry() {
        guard let jobID = pendingJobID else { return }
        errorMessage = nil
        working = true
        stage = "Nuovo tentativo…"
        task = Task {
            do {
                _ = try await APIClient().retry(jobID)
                try await finish(jobID: jobID)
            } catch is CancellationError {
                working = false
            } catch {
                errorMessage = error.localizedDescription
                working = false
            }
        }
    }

    private func finish(jobID: String) async throws {
        let result = try await APIClient().waitForResult(jobID) { job in
            stage = Self.stageLabel(job.stage)
            if let value = job.progress { progress = value }
        }
        guard let audioName = pendingAudioName else { return }
        let song = SongFactory.make(title: pendingTitle, audioFileName: audioName, jobID: jobID, result: result)
        library.add(song)
        saved = true
        onSaved(song.id)
        working = false
        dismiss()
    }

    static func stageLabel(_ stage: String?) -> String {
        switch stage {
        case "queued": return "In coda…"
        case "converting": return "Conversione dell'audio…"
        case "separating": return "Separazione di voce e accompagnamento…"
        case "chords": return "Riconoscimento degli accordi…"
        case "lyrics": return "Trascrizione del testo…"
        case "done": return "Completato"
        default: return "Analisi in corso…"
        }
    }
}
