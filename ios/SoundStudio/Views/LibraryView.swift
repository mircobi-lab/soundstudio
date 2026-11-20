import SwiftUI

/// Libreria a sinistra e spartito a destra su Mac e iPad; navigazione a schede su iPhone.
struct LibraryView: View {
    @Environment(LibraryStore.self) private var library
    @State private var selection: UUID?
    @State private var showAdd = false
    @State private var showInfo = false
    @State private var renaming: Song?
    @State private var newTitle = ""

    var body: some View {
        NavigationSplitView {
            sidebar
                .navigationTitle("SoundStudio")
                .sidebarWidth()
                .toolbar {
                    ToolbarItem(placement: .navigation) {
                        Button { showInfo = true } label: { Image(systemName: "info.circle") }
                            .help("Informazioni")
                            .accessibilityLabel("Informazioni")
                    }
                    ToolbarItem(placement: .primaryAction) {
                        Button { showAdd = true } label: { Image(systemName: "plus") }
                            .keyboardShortcut("n", modifiers: .command)
                            .help("Aggiungi brano (⌘N)")
                            .accessibilityLabel("Aggiungi brano")
                    }
                }
        } detail: {
            if let selection, library.songs.contains(where: { $0.id == selection }) {
                ChordSheetView(songID: selection)
                    .id(selection)
            } else {
                ContentUnavailableView(
                    "Scegli un brano",
                    systemImage: "music.note",
                    description: Text("Seleziona un brano dalla libreria o aggiungine uno nuovo.")
                )
            }
        }
        .sheet(isPresented: $showAdd) {
            AddSongView { newID in selection = newID }
                .environment(library)
        }
        .sheet(isPresented: $showInfo) {
            InfoView()
        }
        .alert("Rinomina brano", isPresented: Binding(
            get: { renaming != nil },
            set: { if !$0 { renaming = nil } }
        )) {
            TextField("Titolo", text: $newTitle)
            Button("Salva") {
                if var song = renaming {
                    let title = newTitle.trimmingCharacters(in: .whitespaces)
                    if !title.isEmpty {
                        song.title = title
                        library.update(song)
                    }
                }
                renaming = nil
            }
            Button("Annulla", role: .cancel) { renaming = nil }
        }
    }

    @ViewBuilder
    private var sidebar: some View {
        if library.songs.isEmpty {
            ContentUnavailableView {
                Label("Nessun brano", systemImage: "music.note.list")
            } description: {
                Text("Aggiungi un file audio o un link per creare il primo spartito con accordi e testo.")
            } actions: {
                Button("Aggiungi brano") { showAdd = true }
                    .buttonStyle(.borderedProminent)
            }
        } else {
            List(selection: $selection) {
                ForEach(library.songs) { song in
                    VStack(alignment: .leading, spacing: 4) {
                        Text(song.title).font(.headline)
                        Text("\(ChordTheory.transpose(song.key, by: song.transpose))  ·  \(Int(song.bpm.rounded())) BPM")
                            .font(.subheadline)
                            .foregroundStyle(.secondary)
                    }
                    .padding(.vertical, 2)
                    .tag(song.id)
                    .contextMenu {
                        renameButton(song)
                        deleteButton(song)
                    }
                    .swipeActions {
                        deleteButton(song)
                        renameButton(song).tint(.orange)
                    }
                }
            }
        }
    }

    private func renameButton(_ song: Song) -> some View {
        Button {
            newTitle = song.title
            renaming = song
        } label: {
            Label("Rinomina", systemImage: "pencil")
        }
    }

    private func deleteButton(_ song: Song) -> some View {
        Button(role: .destructive) {
            if selection == song.id { selection = nil }
            library.delete(song)
        } label: {
            Label("Elimina", systemImage: "trash")
        }
    }
}

struct InfoView: View {
    @Environment(\.dismiss) private var dismiss

    var body: some View {
        NavigationStack {
            Form {
                Section("Come funziona") {
                    Text("SoundStudio analizza il brano che carichi, separa voce e accompagnamento, riconosce gli accordi e trascrive il testo. Il risultato è automatico e può contenere errori: tocca o fai clic su una parola o un accordo per correggerlo.")
                }
                Section("Uso personale") {
                    Text(CopyrightNotice.text)
                }
                Section("Privacy") {
                    Text("L'audio viene inviato al server di analisi solo per elaborarlo e viene cancellato entro 24 ore. Gli spartiti restano solo sul tuo dispositivo.")
                    Link("Informativa privacy completa", destination: AppConfig.privacyPolicyURL)
                }
            }
            .formStyle(.grouped)
            .navigationTitle("Informazioni")
            .inlineNavigationTitle()
            .toolbar {
                ToolbarItem(placement: .confirmationAction) { Button("Fine") { dismiss() } }
            }
        }
        .macSheetSize(width: 480, height: 460)
    }
}

enum CopyrightNotice {
    static let text = "Usa SoundStudio solo con brani di cui hai i diritti o per lo studio personale. Gli spartiti generati sono per uso privato: non pubblicarli né distribuirli senza l'autorizzazione dei titolari dei diritti."
}
