import Foundation
import Observation

enum LibraryError: LocalizedError {
    case unsupportedFormat
    case notAudio
    case downloadFailed
    case insecureLink

    var errorDescription: String? {
        switch self {
        case .unsupportedFormat: return "Formato non supportato. Usa mp3, wav, flac o m4a."
        case .notAudio: return "Il link non punta a un file audio. Servono link diretti a file mp3, wav, flac o m4a; le piattaforme di streaming non sono supportate."
        case .downloadFailed: return "Scaricamento non riuscito. Prova a caricare il file dal telefono."
        case .insecureLink: return "Il link deve iniziare con https://."
        }
    }
}

/// Libreria personale: brani salvati in Documents/Library con un indice JSON.
@Observable
final class LibraryStore {
    var songs: [Song] = []

    private let folder: URL

    init() {
        let documents = FileManager.default.urls(for: .documentDirectory, in: .userDomainMask)[0]
        folder = documents.appendingPathComponent("Library", isDirectory: true)
        try? FileManager.default.createDirectory(at: folder, withIntermediateDirectories: true)
        load()
    }

    private var indexURL: URL { folder.appendingPathComponent("library.json") }

    func audioURL(for song: Song) -> URL { audioURL(forFileName: song.audioFileName) }
    func audioURL(forFileName name: String) -> URL { folder.appendingPathComponent(name) }

    private func load() {
        guard let data = try? Data(contentsOf: indexURL),
              let decoded = try? JSONDecoder().decode([Song].self, from: data) else { return }
        songs = decoded.sorted { $0.createdAt > $1.createdAt }
    }

    private func save() {
        guard let data = try? JSONEncoder().encode(songs) else { return }
        try? data.write(to: indexURL, options: .atomic)
    }

    func add(_ song: Song) {
        songs.insert(song, at: 0)
        save()
    }

    func update(_ song: Song) {
        guard let index = songs.firstIndex(where: { $0.id == song.id }) else { return }
        songs[index] = song
        save()
    }

    func delete(_ song: Song) {
        removeAudio(named: song.audioFileName)
        songs.removeAll { $0.id == song.id }
        save()
    }

    func removeAudio(named name: String) {
        try? FileManager.default.removeItem(at: audioURL(forFileName: name))
    }

    /// Copia nella libreria un file scelto dall'utente. Restituisce il nome del file salvato.
    func importAudio(from source: URL) throws -> String {
        let ext = source.pathExtension.lowercased()
        guard AppConfig.supportedExtensions.contains(ext) else { throw LibraryError.unsupportedFormat }
        let accessing = source.startAccessingSecurityScopedResource()
        defer { if accessing { source.stopAccessingSecurityScopedResource() } }
        let name = "\(UUID().uuidString).\(ext)"
        try FileManager.default.copyItem(at: source, to: audioURL(forFileName: name))
        return name
    }

    /// Scarica un file audio da un link diretto. Restituisce il nome del file salvato.
    func downloadAudio(from url: URL) async throws -> String {
        guard url.scheme?.lowercased() == "https" else { throw LibraryError.insecureLink }
        let (tempURL, response) = try await URLSession.shared.download(from: url)
        guard let http = response as? HTTPURLResponse, (200..<300).contains(http.statusCode) else {
            throw LibraryError.downloadFailed
        }
        let mime = http.mimeType?.lowercased() ?? ""
        if mime.hasPrefix("text/") || mime.hasPrefix("video/") { throw LibraryError.notAudio }

        var ext = url.pathExtension.lowercased()
        if !AppConfig.supportedExtensions.contains(ext) {
            switch mime {
            case "audio/mpeg", "audio/mp3": ext = "mp3"
            case "audio/wav", "audio/x-wav", "audio/wave": ext = "wav"
            case "audio/flac", "audio/x-flac": ext = "flac"
            case "audio/mp4", "audio/x-m4a", "audio/m4a", "audio/aac": ext = "m4a"
            default: throw LibraryError.notAudio
            }
        }
        let name = "\(UUID().uuidString).\(ext)"
        try FileManager.default.moveItem(at: tempURL, to: audioURL(forFileName: name))
        return name
    }
}
