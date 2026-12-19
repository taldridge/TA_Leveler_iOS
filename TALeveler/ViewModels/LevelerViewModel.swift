import Foundation

/// View model driving the single-screen UI over either transport.
@MainActor
final class LevelerViewModel: ObservableObject {
    @Published private(set) var boards: [DiscoveredBoard] = []
    @Published private(set) var connectionState: TransportConnectionState = .idle
    @Published private(set) var connectedBoardName: String?
    @Published private(set) var status: StatusPayload?
    @Published private(set) var protocolVersion: ProtocolVersionPayload?
    @Published private(set) var storedLocation: LocationPayload?
    @Published private(set) var storedDateTime: DateTimePayload?
    @Published private(set) var declination: DeclinationPayload?
    @Published private(set) var isBusy = false
    @Published var errorMessage: String?

    /// Simulated-board toggle. Defaults to mock in the simulator
    /// (no Bluetooth hardware there), real Bluetooth on device.
    @Published var useSimulatedBoard: Bool {
        didSet {
            if useSimulatedBoard != oldValue {
                installTransport()
            }
        }
    }

    let locationProvider = LocationProvider()

    private var transport: LevelerTransport
    private var streamTasks: [Task<Void, Never>] = []

    init() {
        #if targetEnvironment(simulator)
        useSimulatedBoard = true
        transport = MockTransport()
        #else
        useSimulatedBoard = false
        transport = BluetoothTransport()
        #endif
        subscribeToTransport()
    }

    var isConnected: Bool { connectionState == .connected }
    var isScanning: Bool { connectionState == .scanning }

    /// Setup writes are allowed only when connected to a board whose
    /// protocol major version this app understands.
    var setupWritesAllowed: Bool {
        guard isConnected, let protocolVersion else { return false }
        return protocolVersion.major == GATTConstants.supportedProtocolMajor
    }

    var protocolWarning: String? {
        guard let protocolVersion,
              protocolVersion.major != GATTConstants.supportedProtocolMajor else {
            return nil
        }
        return "Board protocol \(protocolVersion.label) is not supported by this app. "
            + "Update the app to set up this board."
    }

    // MARK: Transport lifecycle

    private func installTransport() {
        streamTasks.forEach { $0.cancel() }
        streamTasks = []
        transport.disconnect()
        transport = useSimulatedBoard ? MockTransport() : BluetoothTransport()
        boards = []
        status = nil
        protocolVersion = nil
        storedLocation = nil
        storedDateTime = nil
        declination = nil
        connectedBoardName = nil
        connectionState = .idle
        subscribeToTransport()
    }

    private func subscribeToTransport() {
        let transport = self.transport
        streamTasks.append(Task { [weak self] in
            for await boards in transport.discoveries {
                self?.boards = boards
            }
        })
        streamTasks.append(Task { [weak self] in
            for await state in transport.connectionStates {
                guard let self else { return }
                self.connectionState = state
                if case .disconnected = state {
                    self.connectedBoardName = nil
                    self.status = nil
                }
            }
        })
        streamTasks.append(Task { [weak self] in
            for await status in transport.statusUpdates {
                self?.status = status
            }
        })
    }

    // MARK: Actions

    func startScanning() {
        errorMessage = nil
        transport.startScanning()
    }

    func stopScanning() {
        transport.stopScanning()
    }

    func connect(to board: DiscoveredBoard) {
        run {
            try await self.transport.connect(to: board)
            self.connectedBoardName = board.name
            // Protocol check first: refuse setup writes on a major
            // version this app does not understand.
            self.protocolVersion = try await self.transport.readProtocolVersion()
            try await self.refreshStoredValues()
            self.status = try await self.transport.readStatus()
        }
    }

    func disconnect() {
        transport.disconnect()
    }

    /// One tap: phone GPS + clock → Location and Date/Time writes
    /// (with response), then read back what the board stored.
    func setLocationAndTimeFromPhone() {
        guard setupWritesAllowed else {
            errorMessage = protocolWarning ?? "Connect to a board first."
            return
        }
        run {
            let fix = try await self.locationProvider.currentLocation()
            // Altitude 0 = unknown when the fix has no valid altitude.
            let altitude: Int16 = fix.verticalAccuracy >= 0
                ? Int16(clamping: Int(fix.altitude.rounded()))
                : 0
            let location = LocationPayload(
                latitudeDegrees: fix.coordinate.latitude,
                longitudeDegrees: fix.coordinate.longitude,
                altitudeMetres: altitude
            )
            try await self.transport.writeLocation(location)
            try await self.transport.writeDateTime(
                DateTimePayload(date: Date(), source: .phone))
            try await self.refreshStoredValues()
        }
    }

    func startCalibration() {
        guard setupWritesAllowed else {
            errorMessage = protocolWarning ?? "Connect to a board first."
            return
        }
        run {
            try await self.transport.sendCommand(.startMagnetometerCalibration)
            try await self.refreshStoredValues()
        }
    }

    func clearStoredLocation() {
        guard setupWritesAllowed else {
            errorMessage = protocolWarning ?? "Connect to a board first."
            return
        }
        run {
            try await self.transport.sendCommand(.clearStoredLocation)
            // Re-read to confirm the board reverted to magnetic-only.
            try await self.refreshStoredValues()
            self.status = try await self.transport.readStatus()
        }
    }

    func refreshStoredValues() async throws {
        storedLocation = try await transport.readLocation()
        storedDateTime = try await transport.readDateTime()
        declination = try await transport.readDeclination()
    }

    // MARK: Helpers

    private func run(_ operation: @escaping () async throws -> Void) {
        isBusy = true
        errorMessage = nil
        Task {
            defer { isBusy = false }
            do {
                try await operation()
            } catch {
                errorMessage = error.localizedDescription
            }
        }
    }
}
