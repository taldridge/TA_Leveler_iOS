import Foundation

/// Simulated TA Leveler board implementing the same transport
/// interface as the CoreBluetooth transport, so the whole UI is
/// exercisable in the simulator (or on device) with no hardware.
///
/// Behaviour mirrors the contract: heading is unavailable until a
/// location is stored, declination flags report no-coordinates until
/// then, and clearing the location reverts to magnetic-only. The
/// declination value is a rough longitude approximation, NOT WMM —
/// it is labelled simulated in the UI.
final class MockTransport: LevelerTransport {
    let discoveries: AsyncStream<[DiscoveredBoard]>
    let connectionStates: AsyncStream<TransportConnectionState>
    let statusUpdates: AsyncStream<StatusPayload>

    private let discoveriesContinuation: AsyncStream<[DiscoveredBoard]>.Continuation
    private let connectionContinuation: AsyncStream<TransportConnectionState>.Continuation
    private let statusContinuation: AsyncStream<StatusPayload>.Continuation

    private let board = DiscoveredBoard(
        id: UUID(uuidString: "00000000-0000-4000-8000-000000000001")!,
        name: "TA Leveler (Simulated)",
        rssi: -52
    )

    private var connected = false
    private var storedLocation: LocationPayload?
    private var storedDateTime: DateTimePayload?
    private var statusTask: Task<Void, Never>?
    private let startTime = Date()

    init() {
        var discoveriesCont: AsyncStream<[DiscoveredBoard]>.Continuation!
        discoveries = AsyncStream { discoveriesCont = $0 }
        discoveriesContinuation = discoveriesCont

        var connectionCont: AsyncStream<TransportConnectionState>.Continuation!
        connectionStates = AsyncStream { connectionCont = $0 }
        connectionContinuation = connectionCont

        var statusCont: AsyncStream<StatusPayload>.Continuation!
        statusUpdates = AsyncStream { statusCont = $0 }
        statusContinuation = statusCont
    }

    deinit {
        statusTask?.cancel()
        discoveriesContinuation.finish()
        connectionContinuation.finish()
        statusContinuation.finish()
    }

    // MARK: Scanning / connection

    func startScanning() {
        connectionContinuation.yield(.scanning)
        // Appear after a short delay, like a real advertisement.
        Task { [weak self] in
            try? await Task.sleep(nanoseconds: 400_000_000)
            guard let self else { return }
            self.discoveriesContinuation.yield([self.board])
        }
    }

    func stopScanning() {
        if !connected {
            connectionContinuation.yield(.idle)
        }
    }

    func connect(to board: DiscoveredBoard) async throws {
        connectionContinuation.yield(.connecting)
        try await Task.sleep(nanoseconds: 500_000_000)
        connected = true
        connectionContinuation.yield(.connected)
        startStatusLoop()
    }

    func disconnect() {
        connected = false
        statusTask?.cancel()
        statusTask = nil
        connectionContinuation.yield(.disconnected(reason: nil))
    }

    // MARK: GATT operations

    func readProtocolVersion() async throws -> ProtocolVersionPayload {
        try requireConnected()
        return ProtocolVersionPayload(rawValue: 0x0100)
    }

    func readLocation() async throws -> LocationPayload {
        try requireConnected()
        // A board with nothing stored reads back zeros.
        return storedLocation ?? LocationPayload(latitudeE7: 0, longitudeE7: 0, altitudeMetres: 0)
    }

    func writeLocation(_ location: LocationPayload) async throws {
        try requireConnected()
        storedLocation = location
    }

    func readDateTime() async throws -> DateTimePayload {
        try requireConnected()
        return storedDateTime ?? DateTimePayload(epochSeconds: 0, source: .unknown)
    }

    func writeDateTime(_ dateTime: DateTimePayload) async throws {
        try requireConnected()
        storedDateTime = dateTime
    }

    func readDeclination() async throws -> DeclinationPayload {
        try requireConnected()
        guard let location = storedLocation else {
            // Flags bit 2: no coordinates stored, magnetic-only.
            return DeclinationPayload(declinationHundredths: 0, flags: 0x04)
        }
        // Rough longitude-only approximation for simulation only:
        // +14.85° near Olympia (lon -122.9). Not a WMM evaluation.
        let approx = (location.longitudeDegrees + 100.0) * -0.648
        let clamped = min(30.0, max(-30.0, approx))
        return DeclinationPayload(
            declinationHundredths: Int16((clamped * 100).rounded()),
            flags: 0x01 // valid
        )
    }

    func readStatus() async throws -> StatusPayload {
        try requireConnected()
        return currentStatus()
    }

    func sendCommand(_ command: CommandPayload) async throws {
        try requireConnected()
        switch command.opcode {
        case CommandPayload.clearStoredLocation.opcode:
            storedLocation = nil
            storedDateTime = nil
        default:
            // Calibration start (0x01) and unknown opcodes: accepted,
            // no visible state change in the simulation.
            break
        }
    }

    // MARK: Simulation internals

    private func requireConnected() throws {
        if !connected { throw LevelerError.notConnected }
    }

    private func startStatusLoop() {
        statusTask?.cancel()
        statusTask = Task { [weak self] in
            while !Task.isCancelled {
                guard let self, self.connected else { return }
                self.statusContinuation.yield(self.currentStatus())
                // 2 Hz, matching the firmware notify rate.
                try? await Task.sleep(nanoseconds: 500_000_000)
            }
        }
    }

    /// Plausible slowly-drifting heading/pitch/roll and battery.
    private func currentStatus() -> StatusPayload {
        let t = Date().timeIntervalSince(startTime)
        let pitch = 0.35 * sin(t / 9.0) + 0.08 * sin(t / 2.7)
        let roll = 0.28 * cos(t / 11.0) + 0.06 * cos(t / 3.1)
        let battery = max(5, 87 - Int(t / 600.0)) // drains ~1%/10 min

        let headingHundredths: Int16
        if storedLocation != nil {
            // Slow drift around north, wrapped to -180...+180.
            var heading = 12.0 * sin(t / 45.0)
            if heading > 180 { heading -= 360 }
            if heading < -180 { heading += 360 }
            headingHundredths = Int16((heading * 100).rounded())
        } else {
            headingHundredths = StatusPayload.headingUnavailableRaw
        }

        return StatusPayload(
            headingHundredths: headingHundredths,
            pitchHundredths: Int16((pitch * 100).rounded()),
            rollHundredths: Int16((roll * 100).rounded()),
            batteryRawValue: UInt8(battery)
        )
    }
}
