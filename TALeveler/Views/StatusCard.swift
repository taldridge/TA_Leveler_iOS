import SwiftUI

/// Live heading / pitch / roll / battery from Status notifications.
/// Big numbers, readable at the mount in the dark.
struct StatusCard: View {
    @EnvironmentObject private var viewModel: LevelerViewModel

    var body: some View {
        NightCard {
            CardTitle(text: "Live status")

            if let status = viewModel.status {
                VStack(alignment: .leading, spacing: 4) {
                    Text("True heading")
                        .font(.caption)
                        .foregroundStyle(Theme.secondaryText)
                    if let heading = status.headingDegrees {
                        Text(headingText(heading))
                            .font(.system(size: 56, weight: .semibold, design: .rounded))
                            .foregroundStyle(Theme.primaryText)
                            .monospacedDigit()
                    } else {
                        Text("—")
                            .font(.system(size: 56, weight: .semibold, design: .rounded))
                            .foregroundStyle(Theme.secondaryText)
                        Text("Heading unavailable — set location and calibrate.")
                            .font(.caption)
                            .foregroundStyle(Theme.secondaryText)
                    }
                }

                HStack(spacing: 24) {
                    reading(label: "Pitch", degrees: status.pitchDegrees)
                    reading(label: "Roll", degrees: status.rollDegrees)
                    VStack(alignment: .leading, spacing: 4) {
                        Text("Battery")
                            .font(.caption)
                            .foregroundStyle(Theme.secondaryText)
                        Text(status.batteryPercent.map { "\($0)%" } ?? "—")
                            .font(.title2.weight(.semibold))
                            .foregroundStyle(Theme.primaryText)
                            .monospacedDigit()
                    }
                }
            } else {
                Text("Waiting for status…")
                    .foregroundStyle(Theme.secondaryText)
            }
        }
    }

    private func reading(label: String, degrees: Double) -> some View {
        VStack(alignment: .leading, spacing: 4) {
            Text(label)
                .font(.caption)
                .foregroundStyle(Theme.secondaryText)
            Text(String(format: "%+.2f°", degrees))
                .font(.title2.weight(.semibold))
                .foregroundStyle(Theme.primaryText)
                .monospacedDigit()
        }
    }

    /// Heading arrives as -180...+180; display 0...360 with cardinal.
    private func headingText(_ degrees: Double) -> String {
        var normalized = degrees.truncatingRemainder(dividingBy: 360)
        if normalized < 0 { normalized += 360 }
        let cardinals = ["N", "NE", "E", "SE", "S", "SW", "W", "NW"]
        let index = Int((normalized / 45.0).rounded()) % 8
        return String(format: "%.1f° %@", normalized, cardinals[index])
    }
}
