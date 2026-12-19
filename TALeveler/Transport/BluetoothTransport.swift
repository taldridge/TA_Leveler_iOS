import CoreBluetooth
import Foundation

/// CoreBluetooth transport for a real TA Leveler board.
///
/// Delegate callbacks arrive on the main queue. Reads/writes are
/// bridged to async/await with continuations keyed by characteristic
/// UUID (one outstanding operation per characteristic, which matches
/// how the view model uses it).
final class BluetoothTransport: NSObject, LevelerTransport {
    let discoveries: AsyncStream<[DiscoveredBoard]>
    let connectionStates: AsyncStream<TransportConnectionState>
    let statusUpdates: AsyncStream<StatusPayload>

    private let discoveriesContinuation: AsyncStream<[DiscoveredBoard]>.Continuation
    private let connectionContinuation: AsyncStream<TransportConnectionState>.Continuation
    private let statusContinuation: AsyncStream<StatusPayload>.Continuation

    private let serviceUUID = CBUUID(string: GATTConstants.serviceUUID)
    private var central: CBCentralManager!
    private var peripheral: CBPeripheral?
    private var characteristics: [String: CBCharacteristic] = [:]
    private var discoveredPeripherals: [UUID: CBPeripheral] = [:]
    private var discoveredBoards: [UUID: DiscoveredBoard] = [:]
    private var scanRequested = false
    private var isConnected = false

    private var connectContinuation: CheckedContinuation<Void, Error>?
    private var readContinuations: [String: CheckedContinuation<Data, Error>] = [:]
    private var writeContinuations: [String: CheckedContinuation<Void, Error>] = [:]

    override init() {
        var discoveriesCont: AsyncStream<[DiscoveredBoard]>.Continuation!
        discoveries = AsyncStream { discoveriesCont = $0 }
        discoveriesContinuation = discoveriesCont

        var connectionCont: AsyncStream<TransportConnectionState>.Continuation!
        connectionStates = AsyncStream { connectionCont = $0 }
        connectionContinuation = connectionCont

        var statusCont: AsyncStream<StatusPayload>.Continuation!
        statusUpdates = AsyncStream { statusCont = $0 }
        statusContinuation = statusCont

        super.init()
        central = CBCentralManager(delegate: self, queue: .main)
    }

    deinit {
        discoveriesContinuation.finish()
        connectionContinuation.finish()
        statusContinuation.finish()
    }

    // MARK: Scanning / connection

    func startScanning() {
        scanRequested = true
        discoveredBoards = [:]
        discoveredPeripherals = [:]
        discoveriesContinuation.yield([])
        connectionContinuation.yield(.scanning)
        beginScanIfReady()
    }

    func stopScanning() {
        scanRequested = false
        central.stopScan()
        if !isConnected {
            connectionContinuation.yield(.idle)
        }
    }

    func connect(to board: DiscoveredBoard) async throws {
        guard let target = discoveredPeripherals[board.id] else {
            throw LevelerError.bluetoothUnavailable("Board no longer in range; scan again.")
        }
        stopScanning()
        peripheral = target
        target.delegate = self
        characteristics = [:]
        connectionContinuation.yield(.connecting)
        try await withCheckedThrowingContinuation { (continuation: CheckedContinuation<Void, Error>) in
            connectContinuation = continuation
            central.connect(target, options: nil)
        }
        isConnected = true
        connectionContinuation.yield(.connected)
        // Status notifications at the firmware's 2 Hz rate.
        if let status = characteristics[GATTConstants.statusUUID] {
            target.setNotifyValue(true, for: status)
        }
    }

    func disconnect() {
        if let peripheral {
            central.cancelPeripheralConnection(peripheral)
        }
    }

    private func beginScanIfReady() {
        guard scanRequested, central.state == .poweredOn else { return }
        // The 128-bit service UUID is in the scan response packet;
        // CoreBluetooth merges scan response data into the
        // advertisement data, so scanning by service UUID finds it.
        central.scanForPeripherals(withServices: [serviceUUID], options: nil)
    }

    // MARK: GATT operations

    func readProtocolVersion() async throws -> ProtocolVersionPayload {
        try ProtocolVersionPayload(decoding: await read(GATTConstants.protocolVersionUUID))
    }

    func readLocation() async throws -> LocationPayload {
        try LocationPayload(decoding: await read(GATTConstants.locationUUID))
    }

    func writeLocation(_ location: LocationPayload) async throws {
        try await write(location.encoded(), to: GATTConstants.locationUUID)
    }

    func readDateTime() async throws -> DateTimePayload {
        try DateTimePayload(decoding: await read(GATTConstants.dateTimeUUID))
    }

    func writeDateTime(_ dateTime: DateTimePayload) async throws {
        try await write(dateTime.encoded(), to: GATTConstants.dateTimeUUID)
    }

    func readDeclination() async throws -> DeclinationPayload {
        try DeclinationPayload(decoding: await read(GATTConstants.declinationUUID))
    }

    func readStatus() async throws -> StatusPayload {
        try StatusPayload(decoding: await read(GATTConstants.statusUUID))
    }

    func sendCommand(_ command: CommandPayload) async throws {
        try await write(command.encoded(), to: GATTConstants.commandUUID)
    }

    private func read(_ uuid: String) async throws -> Data {
        guard let peripheral, isConnected else { throw LevelerError.notConnected }
        guard let characteristic = characteristics[uuid] else {
            throw LevelerError.characteristicMissing(uuid)
        }
        return try await withCheckedThrowingContinuation { continuation in
            readContinuations[uuid] = continuation
            peripheral.readValue(for: characteristic)
        }
    }

    private func write(_ data: Data, to uuid: String) async throws {
        guard let peripheral, isConnected else { throw LevelerError.notConnected }
        guard let characteristic = characteristics[uuid] else {
            throw LevelerError.characteristicMissing(uuid)
        }
        // Setup writes are write-with-response per the contract.
        try await withCheckedThrowingContinuation { (continuation: CheckedContinuation<Void, Error>) in
            writeContinuations[uuid] = continuation
            peripheral.writeValue(data, for: characteristic, type: .withResponse)
        }
    }

    private func failPendingOperations(with error: Error) {
        connectContinuation?.resume(throwing: error)
        connectContinuation = nil
        for continuation in readContinuations.values {
            continuation.resume(throwing: error)
        }
        readContinuations = [:]
        for continuation in writeContinuations.values {
            continuation.resume(throwing: error)
        }
        writeContinuations = [:]
    }
}

// MARK: - CBCentralManagerDelegate

extension BluetoothTransport: CBCentralManagerDelegate {
    func centralManagerDidUpdateState(_ central: CBCentralManager) {
        switch central.state {
        case .poweredOn:
            beginScanIfReady()
        case .poweredOff:
            connectionContinuation.yield(.disconnected(reason: "Bluetooth is off."))
        case .unauthorized:
            connectionContinuation.yield(
                .disconnected(reason: "Bluetooth permission denied. Allow it in Settings."))
        case .unsupported:
            connectionContinuation.yield(
                .disconnected(reason: "Bluetooth LE is not supported on this device."))
        default:
            break
        }
    }

    func centralManager(_ central: CBCentralManager,
                        didDiscover peripheral: CBPeripheral,
                        advertisementData: [String: Any],
                        rssi RSSI: NSNumber) {
        let advertisedName = advertisementData[CBAdvertisementDataLocalNameKey] as? String
        let name = advertisedName ?? peripheral.name ?? "TA Leveler"
        let board = DiscoveredBoard(id: peripheral.identifier, name: name, rssi: RSSI.intValue)
        discoveredPeripherals[peripheral.identifier] = peripheral
        discoveredBoards[peripheral.identifier] = board
        let sorted = discoveredBoards.values.sorted { $0.rssi > $1.rssi }
        discoveriesContinuation.yield(sorted)
    }

    func centralManager(_ central: CBCentralManager, didConnect peripheral: CBPeripheral) {
        peripheral.discoverServices([serviceUUID])
    }

    func centralManager(_ central: CBCentralManager,
                        didFailToConnect peripheral: CBPeripheral,
                        error: Error?) {
        let failure = error ?? LevelerError.bluetoothUnavailable("Connection failed.")
        connectContinuation?.resume(throwing: failure)
        connectContinuation = nil
        connectionContinuation.yield(.disconnected(reason: failure.localizedDescription))
    }

    func centralManager(_ central: CBCentralManager,
                        didDisconnectPeripheral peripheral: CBPeripheral,
                        error: Error?) {
        let wasConnected = isConnected
        isConnected = false
        characteristics = [:]
        if self.peripheral?.identifier == peripheral.identifier {
            self.peripheral = nil
        }
        failPendingOperations(with: error ?? LevelerError.notConnected)
        if wasConnected || error != nil {
            connectionContinuation.yield(
                .disconnected(reason: error?.localizedDescription))
        } else {
            connectionContinuation.yield(.idle)
        }
    }
}

// MARK: - CBPeripheralDelegate

extension BluetoothTransport: CBPeripheralDelegate {
    func peripheral(_ peripheral: CBPeripheral, didDiscoverServices error: Error?) {
        if let error {
            connectContinuation?.resume(throwing: error)
            connectContinuation = nil
            return
        }
        guard let service = peripheral.services?.first(where: { $0.uuid == serviceUUID }) else {
            let failure = LevelerError.characteristicMissing(GATTConstants.serviceUUID)
            connectContinuation?.resume(throwing: failure)
            connectContinuation = nil
            return
        }
        peripheral.discoverCharacteristics(nil, for: service)
    }

    func peripheral(_ peripheral: CBPeripheral,
                    didDiscoverCharacteristicsFor service: CBService,
                    error: Error?) {
        if let error {
            connectContinuation?.resume(throwing: error)
            connectContinuation = nil
            return
        }
        for characteristic in service.characteristics ?? [] {
            characteristics[characteristic.uuid.uuidString] = characteristic
        }
        connectContinuation?.resume()
        connectContinuation = nil
    }

    func peripheral(_ peripheral: CBPeripheral,
                    didUpdateValueFor characteristic: CBCharacteristic,
                    error: Error?) {
        let uuid = characteristic.uuid.uuidString
        if let error {
            readContinuations[uuid]?.resume(throwing: error)
            readContinuations[uuid] = nil
            return
        }
        guard let data = characteristic.value else { return }
        // A pending read takes the value; otherwise it is a
        // notification (Status at 2 Hz).
        if let continuation = readContinuations[uuid] {
            readContinuations[uuid] = nil
            continuation.resume(returning: data)
        } else if uuid == GATTConstants.statusUUID,
                  let status = try? StatusPayload(decoding: data) {
            statusContinuation.yield(status)
        }
    }

    func peripheral(_ peripheral: CBPeripheral,
                    didWriteValueFor characteristic: CBCharacteristic,
                    error: Error?) {
        let uuid = characteristic.uuid.uuidString
        guard let continuation = writeContinuations[uuid] else { return }
        writeContinuations[uuid] = nil
        if let error {
            continuation.resume(throwing: error)
        } else {
            continuation.resume()
        }
    }
}
