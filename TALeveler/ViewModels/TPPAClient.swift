import Foundation

/// NINA TPPA (Three Point Polar Alignment) over the Advanced API
/// (ninaAPI) WebSocket: ws://<imaging-PC>:1888/v2/tppa
/// Requires TPPA plugin >= 2.2.4.1. Broadcasts alignment errors
/// and progress; accepts start/stop/pause/resume actions.
/// Error units are not stated in the ninaAPI spec — display raw
/// values unlabeled until confirmed against the NINA screen.
@MainActor
final class TPPAClient: ObservableObject {
    struct Alignment: Decodable {
        var AzimuthError: Double?
        var AltitudeError: Double?
        var TotalError: Double?
    }
    struct Message: Decodable {
        var Response: Alignment?
        var Success: Bool?
        var Error: String?
    }

    @Published private(set) var alignment: Alignment?
    /// TPPA cycle phase legend: each knob move needs a 3-5 s
    /// exposure + plate solve before errors update. Inferred
    /// from message timing (ninaAPI spec has no phase field):
    /// fresh alignment -> "Solved", then "Exposing…" while
    /// waiting for the next update, "Solving…" after exposure
    /// window. Confirm against NINA screen on first live run.
    @Published private(set) var phase = ""
    private var phaseTask: Task<Void, Never>?
    @Published private(set) var connected = false
    @Published private(set) var lastError: String?

    private var task: URLSessionWebSocketTask?
    private var receiveTask: Task<Void, Never>?

    func connect(host: String, port: Int) {
        disconnect()
        guard let url = URL(string: "ws://\(host):\(port)/v2/tppa") else {
            lastError = "Bad host/port."
            return
        }
        let task = URLSession.shared.webSocketTask(with: url)
        self.task = task
        task.resume()
        connected = true
        lastError = nil
        receiveTask = Task { [weak self] in
            while !Task.isCancelled {
                do {
                    let message = try await task.receive()
                    self?.handle(message)
                } catch {
                    self?.connected = false
                    self?.lastError = "Disconnected: \(error.localizedDescription)"
                    break
                }
            }
        }
    }

    func disconnect() {
        receiveTask?.cancel()
        receiveTask = nil
        task?.cancel(with: .goingAway, reason: nil)
        task = nil
        connected = false
    }

    /// Actions per ninaAPI websocket spec.
    func send(action: String) {
        let payload = "{\"Action\":\"\(action)\"}"
        task?.send(.string(payload)) { [weak self] error in
            if let error {
                Task { @MainActor in
                    self?.lastError = "Send failed: \(error.localizedDescription)"
                }
            }
        }
    }

    private func handle(_ message: URLSessionWebSocketTask.Message) {
        let data: Data?
        switch message {
        case .string(let text): data = text.data(using: .utf8)
        case .data(let d): data = d
        @unknown default: data = nil
        }
        guard let data,
              let decoded = try? JSONDecoder().decode(Message.self, from: data) else {
            return
        }
        if let response = decoded.Response {
            alignment = response
            phase = "Solved — adjust, then wait"
            phaseTask?.cancel()
            phaseTask = Task { [weak self] in
                try? await Task.sleep(nanoseconds: 2_000_000_000)
                guard !Task.isCancelled else { return }
                self?.phase = "Exposing…"
                try? await Task.sleep(nanoseconds: 4_000_000_000)
                guard !Task.isCancelled else { return }
                self?.phase = "Solving…"
            }
        }
        if let error = decoded.Error, !error.isEmpty {
            lastError = error
        }
    }
}
