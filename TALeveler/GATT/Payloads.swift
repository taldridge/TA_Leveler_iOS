import Foundation

/// Payload encode/decode for the TA Leveler GATT contract.
///
/// Pure Swift, no CoreBluetooth dependency, so it is unit-testable.
/// All multi-byte values are little-endian; all payloads are ≤ 20 bytes.

enum PayloadError: Error, Equatable {
    case wrongLength(expected: Int, actual: Int)
}

// MARK: - Little-endian helpers

enum LittleEndian {
    static func appendInt16(_ value: Int16, to data: inout Data) {
        appendUInt16(UInt16(bitPattern: value), to: &data)
    }

    static func appendUInt16(_ value: UInt16, to data: inout Data) {
        data.append(UInt8(value & 0xFF))
        data.append(UInt8((value >> 8) & 0xFF))
    }

    static func appendInt32(_ value: Int32, to data: inout Data) {
        appendUInt32(UInt32(bitPattern: value), to: &data)
    }

    static func appendUInt32(_ value: UInt32, to data: inout Data) {
        data.append(UInt8(value & 0xFF))
        data.append(UInt8((value >> 8) & 0xFF))
        data.append(UInt8((value >> 16) & 0xFF))
        data.append(UInt8((value >> 24) & 0xFF))
    }

    static func readInt16(_ bytes: [UInt8], at offset: Int) -> Int16 {
        Int16(bitPattern: readUInt16(bytes, at: offset))
    }

    static func readUInt16(_ bytes: [UInt8], at offset: Int) -> UInt16 {
        UInt16(bytes[offset]) | (UInt16(bytes[offset + 1]) << 8)
    }

    static func readInt32(_ bytes: [UInt8], at offset: Int) -> Int32 {
        Int32(bitPattern: readUInt32(bytes, at: offset))
    }

    static func readUInt32(_ bytes: [UInt8], at offset: Int) -> UInt32 {
        UInt32(bytes[offset])
            | (UInt32(bytes[offset + 1]) << 8)
            | (UInt32(bytes[offset + 2]) << 16)
            | (UInt32(bytes[offset + 3]) << 24)
    }
}

// MARK: - Location (10 bytes)

/// Latitude/longitude as degrees × 1e7 (int32 LE), altitude metres
/// above sea level (int16 LE, 0 = unknown).
struct LocationPayload: Equatable {
    var latitudeE7: Int32
    var longitudeE7: Int32
    var altitudeMetres: Int16

    var latitudeDegrees: Double { Double(latitudeE7) / 1e7 }
    var longitudeDegrees: Double { Double(longitudeE7) / 1e7 }

    init(latitudeE7: Int32, longitudeE7: Int32, altitudeMetres: Int16) {
        self.latitudeE7 = latitudeE7
        self.longitudeE7 = longitudeE7
        self.altitudeMetres = altitudeMetres
    }

    init(latitudeDegrees: Double, longitudeDegrees: Double, altitudeMetres: Int16) {
        self.latitudeE7 = Int32((latitudeDegrees * 1e7).rounded())
        self.longitudeE7 = Int32((longitudeDegrees * 1e7).rounded())
        self.altitudeMetres = altitudeMetres
    }

    func encoded() -> Data {
        var data = Data()
        LittleEndian.appendInt32(latitudeE7, to: &data)
        LittleEndian.appendInt32(longitudeE7, to: &data)
        LittleEndian.appendInt16(altitudeMetres, to: &data)
        return data
    }

    init(decoding data: Data) throws {
        let bytes = [UInt8](data)
        guard bytes.count == 10 else {
            throw PayloadError.wrongLength(expected: 10, actual: bytes.count)
        }
        latitudeE7 = LittleEndian.readInt32(bytes, at: 0)
        longitudeE7 = LittleEndian.readInt32(bytes, at: 4)
        altitudeMetres = LittleEndian.readInt16(bytes, at: 8)
    }
}

// MARK: - Date/Time (5 bytes)

/// Unix epoch seconds (uint32 LE) + source stamp (uint8).
struct DateTimePayload: Equatable {
    enum Source: UInt8, Equatable {
        case unknown = 0
        case phone = 1       // phone GPS/clock
        case manual = 2      // manual entry
        case ninaPC = 3      // NINA/PC

        var label: String {
            switch self {
            case .unknown: return "unknown"
            case .phone: return "phone"
            case .manual: return "manual entry"
            case .ninaPC: return "NINA/PC"
            }
        }
    }

    var epochSeconds: UInt32
    /// Raw source byte; values outside the known set are preserved.
    var sourceRawValue: UInt8

    var source: Source? { Source(rawValue: sourceRawValue) }
    var sourceLabel: String { source?.label ?? "source \(sourceRawValue)" }
    var date: Date { Date(timeIntervalSince1970: TimeInterval(epochSeconds)) }

    init(epochSeconds: UInt32, source: Source) {
        self.epochSeconds = epochSeconds
        self.sourceRawValue = source.rawValue
    }

    init(date: Date, source: Source) {
        self.epochSeconds = UInt32(max(0, date.timeIntervalSince1970.rounded()))
        self.sourceRawValue = source.rawValue
    }

    func encoded() -> Data {
        var data = Data()
        LittleEndian.appendUInt32(epochSeconds, to: &data)
        data.append(sourceRawValue)
        return data
    }

    init(decoding data: Data) throws {
        let bytes = [UInt8](data)
        guard bytes.count == 5 else {
            throw PayloadError.wrongLength(expected: 5, actual: bytes.count)
        }
        epochSeconds = LittleEndian.readUInt32(bytes, at: 0)
        sourceRawValue = bytes[4]
    }
}

// MARK: - Declination (3 bytes, read-only)

/// Declination degrees × 100 (int16 LE, + = east) + flags (uint8):
/// bit 0 valid, bit 1 model stale (past 2030.0), bit 2 no coordinates.
struct DeclinationPayload: Equatable {
    var declinationHundredths: Int16
    var flags: UInt8

    var declinationDegrees: Double { Double(declinationHundredths) / 100.0 }
    var isValid: Bool { flags & 0x01 != 0 }
    var isModelStale: Bool { flags & 0x02 != 0 }
    var hasNoCoordinates: Bool { flags & 0x04 != 0 }

    init(declinationHundredths: Int16, flags: UInt8) {
        self.declinationHundredths = declinationHundredths
        self.flags = flags
    }

    func encoded() -> Data {
        var data = Data()
        LittleEndian.appendInt16(declinationHundredths, to: &data)
        data.append(flags)
        return data
    }

    init(decoding data: Data) throws {
        let bytes = [UInt8](data)
        guard bytes.count == 3 else {
            throw PayloadError.wrongLength(expected: 3, actual: bytes.count)
        }
        declinationHundredths = LittleEndian.readInt16(bytes, at: 0)
        flags = bytes[2]
    }
}

// MARK: - Status (7 bytes, read + notify at 2 Hz)

/// True heading, pitch, roll as degrees × 100 (int16 LE); heading
/// 0x7FFF = unavailable. Battery percent (uint8), 0xFF = unknown.
struct StatusPayload: Equatable {
    static let headingUnavailableRaw: Int16 = 0x7FFF
    static let batteryUnknownRaw: UInt8 = 0xFF

    var headingHundredths: Int16
    var pitchHundredths: Int16
    var rollHundredths: Int16
    var batteryRawValue: UInt8

    /// True heading in degrees, -180...+180, or nil when unavailable
    /// (no calibration / no coordinates on the board).
    var headingDegrees: Double? {
        headingHundredths == Self.headingUnavailableRaw
            ? nil
            : Double(headingHundredths) / 100.0
    }

    var pitchDegrees: Double { Double(pitchHundredths) / 100.0 }
    var rollDegrees: Double { Double(rollHundredths) / 100.0 }

    /// Battery percent 0...100, or nil when unknown.
    var batteryPercent: Int? {
        batteryRawValue == Self.batteryUnknownRaw ? nil : Int(batteryRawValue)
    }

    init(headingHundredths: Int16, pitchHundredths: Int16,
         rollHundredths: Int16, batteryRawValue: UInt8) {
        self.headingHundredths = headingHundredths
        self.pitchHundredths = pitchHundredths
        self.rollHundredths = rollHundredths
        self.batteryRawValue = batteryRawValue
    }

    func encoded() -> Data {
        var data = Data()
        LittleEndian.appendInt16(headingHundredths, to: &data)
        LittleEndian.appendInt16(pitchHundredths, to: &data)
        LittleEndian.appendInt16(rollHundredths, to: &data)
        data.append(batteryRawValue)
        return data
    }

    init(decoding data: Data) throws {
        let bytes = [UInt8](data)
        guard bytes.count == 7 else {
            throw PayloadError.wrongLength(expected: 7, actual: bytes.count)
        }
        headingHundredths = LittleEndian.readInt16(bytes, at: 0)
        pitchHundredths = LittleEndian.readInt16(bytes, at: 2)
        rollHundredths = LittleEndian.readInt16(bytes, at: 4)
        batteryRawValue = bytes[6]
    }
}

// MARK: - Command (2 bytes, write with response)

/// Opcode + parameter. v1 opcodes only.
struct CommandPayload: Equatable {
    var opcode: UInt8
    var parameter: UInt8

    /// Start magnetometer calibration (on-mount rotate/tilt routine;
    /// the board signals progress on its LED ring).
    static let startMagnetometerCalibration = CommandPayload(opcode: 0x01, parameter: 0)
    /// Clear stored location/time (revert to magnetic-only).
    static let clearStoredLocation = CommandPayload(opcode: 0x02, parameter: 0)

    func encoded() -> Data {
        Data([opcode, parameter])
    }

    init(opcode: UInt8, parameter: UInt8) {
        self.opcode = opcode
        self.parameter = parameter
    }

    init(decoding data: Data) throws {
        let bytes = [UInt8](data)
        guard bytes.count == 2 else {
            throw PayloadError.wrongLength(expected: 2, actual: bytes.count)
        }
        opcode = bytes[0]
        parameter = bytes[1]
    }
}

// MARK: - Protocol Version (2 bytes, read-only)

/// uint16 LE, 0x0100 = v1.0 (major in the high byte).
struct ProtocolVersionPayload: Equatable {
    var rawValue: UInt16

    var major: UInt16 { rawValue >> 8 }
    var minor: UInt16 { rawValue & 0xFF }
    var label: String { "v\(major).\(minor)" }

    init(rawValue: UInt16) {
        self.rawValue = rawValue
    }

    func encoded() -> Data {
        var data = Data()
        LittleEndian.appendUInt16(rawValue, to: &data)
        return data
    }

    init(decoding data: Data) throws {
        let bytes = [UInt8](data)
        guard bytes.count == 2 else {
            throw PayloadError.wrongLength(expected: 2, actual: bytes.count)
        }
        rawValue = LittleEndian.readUInt16(bytes, at: 0)
    }
}
