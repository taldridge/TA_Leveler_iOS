import Foundation
import CoreBluetooth

/// Phone-as-sensor: advertise the board-to-board broadcast payload
/// so a paired ruler renders phone attitude on its LED ring.
/// Foreground only on iOS (background advertising cannot carry
/// custom payload). Payload = StatusPayload layout (heading,
/// pitch, roll int16 hundredths LE + battery u8) in service data
/// under the TA Leveler service UUID; firmware accepts phone or
/// board as paired broadcast source.
@MainActor
final class PhoneSensorAdvertiser: NSObject, ObservableObject, CBPeripheralManagerDelegate {
    @Published var advertising = false
    @Published var stateText = "Off"

    private var manager: CBPeripheralManager?
    private var timer: Timer?
    private let sensors = PhoneSensors()
    static let serviceUUID = CBUUID(string: "20395D45-2CF0-4389-8DB1-1C99C74A43D5")

    func start() {
        if manager == nil {
            manager = CBPeripheralManager(delegate: self, queue: .main)
        }
        stateText = "Starting…"
        timer?.invalidate()
        timer = Timer.scheduledTimer(withTimeInterval: 0.5, repeats: true) { [weak self] _ in
            Task { @MainActor in self?.advertise() }
        }
        advertise()
    }

    func stop() {
        timer?.invalidate()
        timer = nil
        manager?.stopAdvertising()
        advertising = false
        stateText = "Off"
    }

    private func payload() -> Data {
        func i16(_ deg: Double) -> [UInt8] {
            let v = Int16(max(-32768, min(32767, (deg * 100).rounded())))
            return [UInt8(UInt16(bitPattern: v) & 0xFF),
                    UInt8(UInt16(bitPattern: v) >> 8)]
        }
        var h = sensors.headingDeg
        if h > 180 { h -= 360 }
        return Data(i16(h) + i16(sensors.pitchDeg) + i16(sensors.rollDeg) + [0xFF])
    }

    private func advertise() {
        guard let manager, manager.state == .poweredOn else { return }
        manager.stopAdvertising()
        manager.startAdvertising([
            CBAdvertisementDataServiceUUIDsKey: [Self.serviceUUID],
            CBAdvertisementDataServiceDataKey: [Self.serviceUUID: payload()],
            CBAdvertisementDataLocalNameKey: "TA Leveler Phone",
        ])
        advertising = true
        stateText = "Advertising phone attitude — pair ruler with SW1 hold"
    }

    nonisolated func peripheralManagerDidUpdateState(_ peripheral: CBPeripheralManager) {
        Task { @MainActor in
            switch peripheral.state {
            case .poweredOn:
                if self.timer != nil { self.advertise() }
            case .unauthorized:
                self.stateText = "Bluetooth permission denied"
            case .poweredOff:
                self.stateText = "Bluetooth off"
            default:
                self.stateText = "Bluetooth unavailable"
            }
        }
    }
}
