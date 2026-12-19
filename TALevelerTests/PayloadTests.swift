import XCTest
@testable import TALeveler

/// Payload codec tests against the worked example in the GATT
/// contract (gatt-definition-proposal.md v1.0).
final class PayloadTests: XCTestCase {

    // MARK: Location — worked example (Olympia)

    func testLocationWorkedExampleEncoding() {
        // 47.0400000°, -122.9000000°, 60 m
        let location = LocationPayload(
            latitudeE7: 470_400_000,
            longitudeE7: -1_229_000_000,
            altitudeMetres: 60
        )
        // NOTE: the byte string in the contract's worked example
        // (00 6A 08 1C / C0 4D 8B B6) does not decode to its own
        // decimal values; the correct little-endian bytes for
        // 470400000 / -1229000000 are asserted here.
        XCTAssertEqual(
            [UInt8](location.encoded()),
            [0x00, 0xBC, 0x09, 0x1C,   // 470400000 LE
             0xC0, 0xF2, 0xBE, 0xB6,   // -1229000000 LE
             0x3C, 0x00]               // 60 LE
        )
    }

    func testLocationWorkedExampleDecoding() throws {
        let data = Data([0x00, 0xBC, 0x09, 0x1C,
                         0xC0, 0xF2, 0xBE, 0xB6,
                         0x3C, 0x00])
        let location = try LocationPayload(decoding: data)
        XCTAssertEqual(location.latitudeE7, 470_400_000)
        XCTAssertEqual(location.longitudeE7, -1_229_000_000)
        XCTAssertEqual(location.altitudeMetres, 60)
        XCTAssertEqual(location.latitudeDegrees, 47.04, accuracy: 1e-9)
        XCTAssertEqual(location.longitudeDegrees, -122.9, accuracy: 1e-9)
    }

    func testLocationDegreesRoundTrip() throws {
        let location = LocationPayload(
            latitudeDegrees: 47.0401234,
            longitudeDegrees: -122.9005678,
            altitudeMetres: 0 // unknown
        )
        let decoded = try LocationPayload(decoding: location.encoded())
        XCTAssertEqual(decoded, location)
        XCTAssertEqual(decoded.latitudeDegrees, 47.0401234, accuracy: 1e-7)
        XCTAssertEqual(decoded.longitudeDegrees, -122.9005678, accuracy: 1e-7)
    }

    func testLocationWrongLengthThrows() {
        XCTAssertThrowsError(try LocationPayload(decoding: Data([0x01, 0x02]))) { error in
            XCTAssertEqual(error as? PayloadError,
                           .wrongLength(expected: 10, actual: 2))
        }
    }

    // MARK: Date/Time

    func testDateTimeEncoding() throws {
        // Epoch 1_767_225_600 = 2026-01-01T00:00:00Z, source phone.
        let dateTime = DateTimePayload(epochSeconds: 1_767_225_600, source: .phone)
        let bytes = [UInt8](dateTime.encoded())
        XCTAssertEqual(bytes.count, 5)
        XCTAssertEqual(bytes[4], 0x01)

        let decoded = try DateTimePayload(decoding: dateTime.encoded())
        XCTAssertEqual(decoded, dateTime)
        XCTAssertEqual(decoded.source, .phone)
        XCTAssertEqual(decoded.sourceLabel, "phone")
    }

    func testDateTimeUnknownSourcePreserved() throws {
        let data = Data([0x00, 0x00, 0x00, 0x00, 0x07])
        let decoded = try DateTimePayload(decoding: data)
        XCTAssertNil(decoded.source)
        XCTAssertEqual(decoded.sourceRawValue, 7)
        XCTAssertEqual(decoded.encoded(), data)
    }

    // MARK: Declination — worked example (+14.85°, valid)

    func testDeclinationWorkedExample() throws {
        let data = Data([0xCD, 0x05, 0x01]) // +1485 LE, flags valid
        let declination = try DeclinationPayload(decoding: data)
        XCTAssertEqual(declination.declinationHundredths, 1485)
        XCTAssertEqual(declination.declinationDegrees, 14.85, accuracy: 1e-9)
        XCTAssertTrue(declination.isValid)
        XCTAssertFalse(declination.isModelStale)
        XCTAssertFalse(declination.hasNoCoordinates)
        XCTAssertEqual(declination.encoded(), data)
    }

    func testDeclinationFlags() throws {
        let noCoords = try DeclinationPayload(decoding: Data([0x00, 0x00, 0x04]))
        XCTAssertTrue(noCoords.hasNoCoordinates)
        XCTAssertFalse(noCoords.isValid)

        let stale = try DeclinationPayload(decoding: Data([0xCD, 0x05, 0x03]))
        XCTAssertTrue(stale.isValid)
        XCTAssertTrue(stale.isModelStale)

        // Negative declination (west): -5.25° = -525 = 0xFDF3 LE.
        let west = try DeclinationPayload(decoding: Data([0xF3, 0xFD, 0x01]))
        XCTAssertEqual(west.declinationHundredths, -525)
        XCTAssertEqual(west.declinationDegrees, -5.25, accuracy: 1e-9)
    }

    // MARK: Status incl. sentinels

    func testStatusDecoding() throws {
        // Heading +14.85°, pitch -1.25°, roll +0.50°, battery 87%.
        let status = StatusPayload(
            headingHundredths: 1485,
            pitchHundredths: -125,
            rollHundredths: 50,
            batteryRawValue: 87
        )
        let decoded = try StatusPayload(decoding: status.encoded())
        XCTAssertEqual(decoded, status)
        XCTAssertEqual(decoded.headingDegrees ?? 0, 14.85, accuracy: 1e-9)
        XCTAssertEqual(decoded.pitchDegrees, -1.25, accuracy: 1e-9)
        XCTAssertEqual(decoded.rollDegrees, 0.50, accuracy: 1e-9)
        XCTAssertEqual(decoded.batteryPercent, 87)
    }

    func testStatusSentinels() throws {
        // Heading 0x7FFF = unavailable, battery 0xFF = unknown.
        let data = Data([0xFF, 0x7F,   // heading unavailable
                         0x00, 0x00,   // pitch 0
                         0x00, 0x00,   // roll 0
                         0xFF])        // battery unknown
        let status = try StatusPayload(decoding: data)
        XCTAssertNil(status.headingDegrees)
        XCTAssertNil(status.batteryPercent)
        XCTAssertEqual(status.pitchDegrees, 0, accuracy: 1e-9)
        XCTAssertEqual(status.encoded(), data)
    }

    func testStatusHeadingRange() throws {
        // -180.00° and +180.00° are the contract extremes.
        let south = StatusPayload(headingHundredths: -18000, pitchHundredths: 0,
                                  rollHundredths: 0, batteryRawValue: 100)
        XCTAssertEqual(try StatusPayload(decoding: south.encoded()).headingDegrees ?? 0,
                       -180.0, accuracy: 1e-9)
        let north = StatusPayload(headingHundredths: 18000, pitchHundredths: 0,
                                  rollHundredths: 0, batteryRawValue: 0)
        XCTAssertEqual(try StatusPayload(decoding: north.encoded()).headingDegrees ?? 0,
                       180.0, accuracy: 1e-9)
    }

    // MARK: Command

    func testCommandOpcodes() {
        XCTAssertEqual([UInt8](CommandPayload.startMagnetometerCalibration.encoded()),
                       [0x01, 0x00])
        XCTAssertEqual([UInt8](CommandPayload.clearStoredLocation.encoded()),
                       [0x02, 0x00])
    }

    // MARK: Protocol Version

    func testProtocolVersion() throws {
        // 0x0100 = v1.0, little-endian bytes 00 01.
        let version = try ProtocolVersionPayload(decoding: Data([0x00, 0x01]))
        XCTAssertEqual(version.rawValue, 0x0100)
        XCTAssertEqual(version.major, 1)
        XCTAssertEqual(version.minor, 0)
        XCTAssertEqual(version.label, "v1.0")
        XCTAssertEqual(version.encoded(), Data([0x00, 0x01]))
    }

    // MARK: Contract constants

    func testContractUUIDs() {
        XCTAssertEqual(GATTConstants.serviceUUID,
                       "20395D45-2CF0-4389-8DB1-1C99C74A43D5")
        XCTAssertEqual(GATTConstants.locationUUID,
                       "848ED504-BB6D-4F9E-AE6D-6C1FB696B607")
        XCTAssertEqual(GATTConstants.dateTimeUUID,
                       "8A1806B1-7E08-4736-B51E-8D72DB9A9905")
        XCTAssertEqual(GATTConstants.declinationUUID,
                       "ECABC1DB-E17C-4384-9D6C-E86F6331914B")
        XCTAssertEqual(GATTConstants.statusUUID,
                       "E50AFD31-876A-4227-8665-818EFC68DAE9")
        XCTAssertEqual(GATTConstants.commandUUID,
                       "88BDADA3-3130-413F-9873-1D9AB086E59D")
        XCTAssertEqual(GATTConstants.protocolVersionUUID,
                       "46BF8F18-4FC0-4CF1-8B9C-EF8A57D96273")
    }
}
