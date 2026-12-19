import Foundation

/// A board seen while scanning.
struct DiscoveredBoard: Identifiable, Equatable {
    let id: UUID
    var name: String
    var rssi: Int
}

enum TransportConnectionState: Equatable {
    case idle
    case scanning
    case connecting
    case connected
    case disconnected(reason: String?)
}

enum LevelerError: Error, LocalizedError {
    case bluetoothUnavailable(String)
    case notConnected
    case characteristicMissing(String)
    case timedOut
    case unsupportedProtocolVersion(String)

    var errorDescription: String? {
        switch self {
        case .bluetoothUnavailable(let detail):
            return "Bluetooth unavailable: \(detail)"
        case .notConnected:
            return "Not connected to a board."
        case .characteristicMissing(let uuid):
            return "Board is missing characteristic \(uuid)."
        case .timedOut:
            return "The board did not respond in time."
        case .unsupportedProtocolVersion(let version):
            return "Board protocol \(version) is not supported by this app. Update the app."
        }
    }
}

/// Transport abstraction over the TA Leveler GATT service.
///
/// Two implementations: `BluetoothTransport` (CoreBluetooth, real
/// hardware) and `MockTransport` (simulated board, no hardware).
/// Streams are single-consumer; the view model subscribes once per
/// transport instance.
protocol LevelerTransport: AnyObject {
    /// Full list of boards seen so far in the current scan.
    var discoveries: AsyncStream<[DiscoveredBoard]> { get }
    var connectionStates: AsyncStream<TransportConnectionState> { get }
    /// Status notifications (2 Hz from real firmware).
    var statusUpdates: AsyncStream<StatusPayload> { get }

    func startScanning()
    func stopScanning()
    func connect(to board: DiscoveredBoard) async throws
    func disconnect()

    func readProtocolVersion() async throws -> ProtocolVersionPayload
    func readLocation() async throws -> LocationPayload
    func writeLocation(_ location: LocationPayload) async throws
    func readDateTime() async throws -> DateTimePayload
    func writeDateTime(_ dateTime: DateTimePayload) async throws
    func readDeclination() async throws -> DeclinationPayload
    func readStatus() async throws -> StatusPayload
    func sendCommand(_ command: CommandPayload) async throws
}
