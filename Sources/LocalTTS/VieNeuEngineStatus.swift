import Foundation

// VieNeu engine status for Settings (Manh 2026-12-21, relayed from
// Windows): shared states Not installed / Downloading % / Done /
// Error + retry. Mac has no in-app model download yet — preview
// clips are bundled and Speak/Read call the local VieNeu server —
// so the honest Mac mapping is server state, never a faked download
// percentage. True Downloading % arrives with the in-app model
// route. Spec: docs/FEATURES/SPEECH_ENGINE.md §3.
// Branch CI runs with the 40-minute Tests timeout from main.
enum VieNeuEngineStatus: Equatable, Sendable {
    // Server unreachable: not installed or not started yet.
    case notInstalled
    // Health check in flight.
    case checking
    // Server answered; modelInfo is what it reported, if anything.
    case ready(modelInfo: String?)
    // Server answered with an error, or the URL is invalid.
    case error(String)

    // Status line shown in Settings, Windows wording kept where it
    // maps honestly: Done is the Ready state.
    var label: String {
        switch self {
        case .notInstalled:
            "Not installed — VieNeu server not running"
        case .checking:
            "Checking VieNeu server…"
        case .ready(let modelInfo):
            modelInfo.map { "Ready (Done) — \($0)" } ?? "Ready (Done)"
        case .error(let message):
            "Error — \(message)"
        }
    }

    // SF Symbol beside the status line.
    var iconSystemName: String {
        switch self {
        case .notInstalled: "arrow.down.circle"
        case .checking: "arrow.triangle.2.circlepath"
        case .ready: "checkmark.circle.fill"
        case .error: "exclamationmark.triangle.fill"
        }
    }

    // Models endpoint for a server base URL, trailing slash trimmed.
    static func modelsURL(baseURL: String) -> URL? {
        let trimmed = baseURL.hasSuffix("/") ? String(baseURL.dropLast()) : baseURL
        return URL(string: trimmed + "/models")
    }

    // Pure mapping from a health-check outcome to a status, kept
    // separate from the network call so tests pin every state.
    static func from(httpStatus: Int?, data: Data?, transportFailed: Bool) -> VieNeuEngineStatus {
        // No answer at all: server not installed or not started.
        if transportFailed { return .notInstalled }
        guard let httpStatus else { return .error("no response from VieNeu server") }
        guard httpStatus == 200 else {
            return .error("VieNeu server answered HTTP \(httpStatus)")
        }
        return .ready(modelInfo: modelInfo(from: data))
    }

    // Model ids from an OpenAI-compatible /models answer, if present.
    static func modelInfo(from data: Data?) -> String? {
        guard let data,
              let object = try? JSONSerialization.jsonObject(with: data) as? [String: Any],
              let models = object["data"] as? [[String: Any]]
        else { return nil }
        let ids = models.compactMap { $0["id"] as? String }
        return ids.isEmpty ? nil : ids.joined(separator: ", ")
    }

    // Live check against the local server's /models endpoint.
    static func check(baseURL: String) async -> VieNeuEngineStatus {
        guard let url = modelsURL(baseURL: baseURL) else {
            return .error("VieNeu server URL is invalid: \(baseURL)")
        }
        var request = URLRequest(url: url)
        request.timeoutInterval = 5
        do {
            let (data, response) = try await URLSession.shared.data(for: request)
            let status = (response as? HTTPURLResponse)?.statusCode
            return from(httpStatus: status, data: data, transportFailed: false)
        } catch {
            return from(httpStatus: nil, data: nil, transportFailed: true)
        }
    }
}
