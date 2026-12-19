import Foundation

/// TA Leveler GATT contract constants.
///
/// Source of truth: `gatt-definition-proposal.md` v1.0 (Dec 10, 2026).
/// These UUIDs are frozen once shipped — firmware and apps hardcode them.
/// Do not change a value here without changing the contract.
enum GATTConstants {
    /// TA Leveler Service. Firmware puts this 128-bit UUID in the scan
    /// response packet (the advertising packet budget is spent on the
    /// board-to-board broadcast payload). CoreBluetooth surfaces scan
    /// response data in the advertisement data, so scanning by service
    /// UUID works as usual.
    static let serviceUUID = "20395D45-2CF0-4389-8DB1-1C99C74A43D5"

    /// Location — Write (with response) + Read, 10 bytes.
    static let locationUUID = "848ED504-BB6D-4F9E-AE6D-6C1FB696B607"
    /// Date/Time — Write (with response) + Read, 5 bytes.
    static let dateTimeUUID = "8A1806B1-7E08-4736-B51E-8D72DB9A9905"
    /// Declination — Read, 3 bytes.
    static let declinationUUID = "ECABC1DB-E17C-4384-9D6C-E86F6331914B"
    /// Status — Read + Notify (2 Hz), 7 bytes.
    static let statusUUID = "E50AFD31-876A-4227-8665-818EFC68DAE9"
    /// Command — Write (with response), 2 bytes.
    static let commandUUID = "88BDADA3-3130-413F-9873-1D9AB086E59D"
    /// Protocol Version — Read, 2 bytes.
    static let protocolVersionUUID = "46BF8F18-4FC0-4CF1-8B9C-EF8A57D96273"

    // Coefficient-table transfer characteristics exist in the contract
    // (frozen in v1 so old boards can receive a table later) but the v1
    // app has no UI for them. Listed here only so nobody reassigns them:
    //   Table Data    9B8D905F-3A40-48B0-821A-89B169C1CE16
    //   Table Control B257C672-1468-4ADA-80D7-5C68BA572D0B
    //   Table Info    A7B61855-7378-4A84-8AFF-BEAD2FE84592

    /// Protocol major version this app understands. Setup writes are
    /// refused when the board reports a different major version.
    static let supportedProtocolMajor: UInt16 = 1
}
