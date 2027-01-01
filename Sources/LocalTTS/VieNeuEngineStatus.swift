import Foundation

// Purpose: honest VieNeu Nano model state shown in Settings.
enum VieNeuEngineStatus: Equatable, Sendable {
    case notInstalled
    case downloading(percent: Int)
    case ready
    case error(String)

    // Purpose: user-facing status text.
    var label: String {
        switch self {
        case .notInstalled: "Not installed — download the VieNeu Nano model (~350 MB)"
        case .downloading(let percent): "Downloading VieNeu model... \(percent)%"
        case .ready: "Ready (Done) — VieNeu Nano model downloaded"
        case .error(let message): "Error — \(message)"
        }
    }

    // Purpose: status icon matching the state.
    var iconSystemName: String {
        switch self {
        case .notInstalled: "arrow.down.circle"
        case .downloading: "arrow.down.circle.fill"
        case .ready: "checkmark.circle.fill"
        case .error: "exclamationmark.triangle.fill"
        }
    }
}
