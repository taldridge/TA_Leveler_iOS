# TA Leveler — iPhone app (v1)

Companion app for the TA Astro Mount Leveler board. SwiftUI +
CoreBluetooth, iOS 17+. Dark, night-friendly UI for use at the
telescope mount.

The app speaks the custom GATT service defined in
`gatt-definition-proposal.md` v1.0 (Dec 10, 2026): frozen UUIDs,
little-endian payloads ≤ 20 bytes, Status notifications at 2 Hz,
no bonding. The contract is implemented in `TALeveler/GATT/`
(constants + payload codecs, pure Swift) and
`TALeveler/Transport/` (CoreBluetooth and simulated-board
implementations of one protocol).

## What v1 does

1. **Scan & connect** — scans for the TA Leveler service UUID
   (firmware puts it in the scan response packet; CoreBluetooth
   surfaces it in advertisement data), lists boards with RSSI,
   connect/disconnect.
2. **Live status** — true heading (0–360° with cardinal), pitch,
   roll, battery, from Status notifications. Heading shows "—"
   until the board has a stored location and calibration.
3. **Set location & time** — one tap takes a phone GPS fix and
   writes Location (lat/lon ×1e7, altitude metres, 0 = unknown)
   and Date/Time (epoch + source = phone) with response, then
   reads back the stored values and the board-computed
   declination (with valid / stale-model / no-coordinates flags
   and the source stamp).
4. **Commands** — start magnetometer calibration; clear stored
   location (with confirmation). Declination/Status are re-read
   afterwards to confirm the effect.
5. **Protocol check** — on connect the app reads Protocol
   Version and refuses setup writes if the major version is not
   1, telling the user to update the app.
6. **Simulated board** — a mock transport with drifting
   heading/pitch/roll/battery, stored location/time, and a rough
   declination approximation (labelled simulated; not WMM). The
   whole UI works with no hardware. Toggle is at the top of the
   screen; it defaults **on in the simulator** (no Bluetooth
   hardware there) and **off on a real device**.

Out of scope for v1: vibration/resonance UI, coefficient-table
transfer UI (the characteristics are frozen in the contract; the
UI comes later), NUS debug terminal, Android.

## Building

There is no checked-in `.xcodeproj` — it is generated from
`project.yml` with [XcodeGen](https://github.com/yonaskolb/XcodeGen),
so the project file never drifts from the spec.

On a Mac:

```sh
brew install xcodegen
xcodegen generate
open TALeveler.xcodeproj
```

Then run the `TALeveler` scheme in the simulator (simulated
board is on by default there) or on a device.

### Bundle identifier

The placeholder bundle id is `com.taastro.taleveler`. If that
prefix is not registered to your Apple Developer team, change
`PRODUCT_BUNDLE_IDENTIFIER` (and the test target's) in
`project.yml` to your team prefix before archiving for
TestFlight. Simulator builds don't care.

## CI (GitHub Actions)

`.github/workflows/ios.yml` runs on a macOS runner — no local
Mac needed:

- **`build-test`** (push / pull request / manual): installs
  XcodeGen, generates the project, then
  `xcodebuild test` for the iOS Simulator with
  `CODE_SIGNING_ALLOWED=NO`. This is the default gate; it needs
  no secrets and no signing.
- **`testflight`** (manual dispatch only, with the
  `upload_testflight` input checked): archives with automatic
  signing and uploads to TestFlight. This job is a stub until
  the secrets below exist.

### TestFlight secrets

Add these as GitHub Actions repository secrets (Settings →
Secrets and variables → Actions). Nothing is hardcoded in the
repo.

| Secret | What it is |
|---|---|
| `APPLE_TEAM_ID` | Your 10-character Apple Developer Team ID |
| `ASC_KEY_ID` | App Store Connect API key ID |
| `ASC_ISSUER_ID` | App Store Connect API issuer ID |
| `ASC_PRIVATE_KEY_BASE64` | The `.p8` API private key, base64-encoded (`base64 -i AuthKey_XXXX.p8`) |

Create the API key in App Store Connect → Users and Access →
Integrations → App Store Connect API, with the **App Manager**
role (needed for provisioning + upload). The app record for the
bundle id must also exist in App Store Connect before the first
upload.

## Tests

`TALevelerTests/` covers the payload codecs against the worked
example in the GATT contract (Olympia location bytes, declination
+14.85°), Status parsing including the unavailable-heading
(0x7FFF) and unknown-battery (0xFF) sentinels, command opcodes,
protocol version, contract UUIDs, and simulated-board behaviour
(heading unavailable until location stored, clear reverts to
magnetic-only). Tests run in CI on the simulator and locally
with ⌘U.

## Layout

```
project.yml                  XcodeGen spec (source of truth)
TALeveler/
  App/                       @main entry point
  GATT/                      UUID constants + payload codecs (pure Swift)
  Transport/                 LevelerTransport protocol,
                             BluetoothTransport (CoreBluetooth),
                             MockTransport (simulated board)
  ViewModels/                LevelerViewModel, LocationProvider
  Views/                     SwiftUI screens, night theme
TALevelerTests/              Payload + mock-transport unit tests
.github/workflows/ios.yml    CI: simulator build/test + TestFlight stub
```
