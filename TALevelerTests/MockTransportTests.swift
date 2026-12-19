import XCTest
@testable import TALeveler

/// Simulated-board behaviour against the contract semantics.
final class MockTransportTests: XCTestCase {

    private func connectedMock() async throws -> MockTransport {
        let mock = MockTransport()
        let board = DiscoveredBoard(id: UUID(), name: "Sim", rssi: -50)
        try await mock.connect(to: board)
        return mock
    }

    func testProtocolVersionIsV1() async throws {
        let mock = try await connectedMock()
        let version = try await mock.readProtocolVersion()
        XCTAssertEqual(version.major, 1)
        mock.disconnect()
    }

    func testHeadingUnavailableUntilLocationStored() async throws {
        let mock = try await connectedMock()

        let before = try await mock.readStatus()
        XCTAssertNil(before.headingDegrees)
        let declinationBefore = try await mock.readDeclination()
        XCTAssertTrue(declinationBefore.hasNoCoordinates)

        try await mock.writeLocation(LocationPayload(
            latitudeDegrees: 47.04, longitudeDegrees: -122.9, altitudeMetres: 60))
        try await mock.writeDateTime(DateTimePayload(
            epochSeconds: 1_767_225_600, source: .phone))

        let after = try await mock.readStatus()
        XCTAssertNotNil(after.headingDegrees)
        let declinationAfter = try await mock.readDeclination()
        XCTAssertTrue(declinationAfter.isValid)
        // Simulated approximation lands near Olympia's +14.85°.
        XCTAssertEqual(declinationAfter.declinationDegrees, 14.85, accuracy: 0.5)

        let stored = try await mock.readLocation()
        XCTAssertEqual(stored.latitudeDegrees, 47.04, accuracy: 1e-7)
        let storedTime = try await mock.readDateTime()
        XCTAssertEqual(storedTime.source, .phone)
        mock.disconnect()
    }

    func testClearLocationRevertsToMagneticOnly() async throws {
        let mock = try await connectedMock()
        try await mock.writeLocation(LocationPayload(
            latitudeDegrees: 47.04, longitudeDegrees: -122.9, altitudeMetres: 60))
        try await mock.sendCommand(.clearStoredLocation)

        let status = try await mock.readStatus()
        XCTAssertNil(status.headingDegrees)
        let declination = try await mock.readDeclination()
        XCTAssertTrue(declination.hasNoCoordinates)
        mock.disconnect()
    }

    func testOperationsThrowWhenDisconnected() async {
        let mock = MockTransport()
        do {
            _ = try await mock.readStatus()
            XCTFail("Expected notConnected")
        } catch {
            // Expected.
        }
    }
}
