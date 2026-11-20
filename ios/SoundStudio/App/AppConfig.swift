import Foundation

/// Impostazioni da completare prima della pubblicazione (vedi README).
enum AppConfig {
    /// Indirizzo HTTPS del server di analisi.
    static let serverURL = URL(string: "https://api.example.com")!
    /// Chiave condivisa con il server (variabile APP_KEY nel file .env del server).
    static let appKey = "CAMBIAMI"
    /// Pagina pubblica con l'informativa privacy (obbligatoria per l'App Store).
    static let privacyPolicyURL = URL(string: "https://example.com/soundstudio/privacy")!
    /// Durata massima accettata, in secondi.
    static let maxDurationSeconds: Double = 600
    static let supportedExtensions: Set<String> = ["mp3", "wav", "flac", "m4a"]
}
