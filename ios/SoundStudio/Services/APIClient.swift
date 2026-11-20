import Foundation

enum APIError: LocalizedError {
    case server(String)
    case badResponse
    case notFound

    var errorDescription: String? {
        switch self {
        case .server(let message): return message
        case .badResponse: return "Risposta del server non valida."
        case .notFound: return "Analisi non più disponibile sul server."
        }
    }
}

struct APIClient {
    var baseURL: URL = AppConfig.serverURL

    private func makeDecoder() -> JSONDecoder {
        let decoder = JSONDecoder()
        decoder.keyDecodingStrategy = .convertFromSnakeCase
        return decoder
    }

    private func makeRequest(_ path: String, method: String = "GET") -> URLRequest {
        var request = URLRequest(url: baseURL.appendingPathComponent(path))
        request.httpMethod = method
        request.setValue(AppConfig.appKey, forHTTPHeaderField: "X-App-Key")
        request.timeoutInterval = 300
        return request
    }

    /// Carica il file audio e avvia l'analisi completa.
    func upload(fileURL: URL, mode: ChordMode) async throws -> JobStatus {
        var request = makeRequest("analyze", method: "POST")
        let boundary = "Boundary-\(UUID().uuidString)"
        request.setValue("multipart/form-data; boundary=\(boundary)", forHTTPHeaderField: "Content-Type")
        let body = try multipartBody(fileURL: fileURL, mode: mode, boundary: boundary)
        let (data, response) = try await URLSession.shared.upload(for: request, from: body)
        return try decodeJob(data, response)
    }

    func status(_ jobID: String) async throws -> JobStatus {
        let (data, response) = try await URLSession.shared.data(for: makeRequest("jobs/\(jobID)"))
        return try decodeJob(data, response)
    }

    /// Riprova un'analisi fallita usando il file già caricato sul server.
    func retry(_ jobID: String) async throws -> JobStatus {
        let (data, response) = try await URLSession.shared.data(for: makeRequest("jobs/\(jobID)/retry", method: "POST"))
        return try decodeJob(data, response)
    }

    /// Ricalcola solo gli accordi, riusando le tracce già separate sul server.
    func rechord(_ jobID: String, mode: ChordMode) async throws -> JobStatus {
        var request = makeRequest("jobs/\(jobID)/chords", method: "POST")
        request.setValue("application/json", forHTTPHeaderField: "Content-Type")
        request.httpBody = try JSONEncoder().encode(["mode": mode.rawValue])
        let (data, response) = try await URLSession.shared.data(for: request)
        return try decodeJob(data, response)
    }

    /// Controlla lo stato ogni 2 secondi finché l'analisi termina.
    func waitForResult(_ jobID: String, onUpdate: @escaping @MainActor (JobStatus) -> Void) async throws -> AnalysisResult {
        while true {
            try Task.checkCancellation()
            let job = try await status(jobID)
            await onUpdate(job)
            switch job.status {
            case "done":
                guard let result = job.result else { throw APIError.badResponse }
                return result
            case "error":
                throw APIError.server(job.error ?? "Analisi non riuscita.")
            default:
                try await Task.sleep(nanoseconds: 2_000_000_000)
            }
        }
    }

    private func decodeJob(_ data: Data, _ response: URLResponse) throws -> JobStatus {
        guard let http = response as? HTTPURLResponse else { throw APIError.badResponse }
        if http.statusCode == 404 { throw APIError.notFound }
        guard (200..<300).contains(http.statusCode) else {
            if let body = try? JSONDecoder().decode(ServerErrorBody.self, from: data) {
                throw APIError.server(body.detail)
            }
            throw APIError.server("Errore del server (\(http.statusCode)).")
        }
        return try makeDecoder().decode(JobStatus.self, from: data)
    }

    private func multipartBody(fileURL: URL, mode: ChordMode, boundary: String) throws -> Data {
        let fileData = try Data(contentsOf: fileURL)
        let ext = fileURL.pathExtension.lowercased()
        var body = Data()
        func append(_ string: String) { body.append(Data(string.utf8)) }

        append("--\(boundary)\r\n")
        append("Content-Disposition: form-data; name=\"mode\"\r\n\r\n")
        append("\(mode.rawValue)\r\n")
        append("--\(boundary)\r\n")
        append("Content-Disposition: form-data; name=\"file\"; filename=\"audio.\(ext)\"\r\n")
        append("Content-Type: application/octet-stream\r\n\r\n")
        body.append(fileData)
        append("\r\n--\(boundary)--\r\n")
        return body
    }
}
