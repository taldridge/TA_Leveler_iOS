import SwiftUI

/// Set location & time from the phone, show what the board stored,
/// and the calibration / clear-location commands.
struct SetupCard: View {
    @EnvironmentObject private var viewModel: LevelerViewModel
    @State private var confirmingClear = false

    var body: some View {
        NightCard {
            CardTitle(text: "Setup")

            Button {
                viewModel.setLocationAndTimeFromPhone()
            } label: {
                Label("Set location & time from phone", systemImage: "location.fill")
            }
            .buttonStyle(SecondaryButtonStyle())
            .disabled(!viewModel.setupWritesAllowed || viewModel.isBusy)

            storedValues

            Divider()
                .background(Theme.secondaryText.opacity(0.4))

            Button {
                viewModel.startCalibration()
            } label: {
                Label("Start magnetometer calibration", systemImage: "compass.drawing")
            }
            .buttonStyle(SecondaryButtonStyle())
            .disabled(!viewModel.setupWritesAllowed || viewModel.isBusy)
            Text("Follow the board's LED ring during the rotate/tilt routine.")
                .font(.caption)
                .foregroundStyle(Theme.secondaryText)

            Button(role: .destructive) {
                confirmingClear = true
            } label: {
                Label("Clear stored location", systemImage: "trash")
            }
            .buttonStyle(SecondaryButtonStyle())
            .disabled(!viewModel.setupWritesAllowed || viewModel.isBusy)
            .confirmationDialog(
                "Clear the board's stored location and time? It will revert to magnetic-only heading.",
                isPresented: $confirmingClear,
                titleVisibility: .visible
            ) {
                Button("Clear stored location", role: .destructive) {
                    viewModel.clearStoredLocation()
                }
                Button("Cancel", role: .cancel) {}
            }
        }
    }

    @ViewBuilder
    private var storedValues: some View {
        if let declination = viewModel.declination, declination.hasNoCoordinates {
            Text("No location stored on the board (magnetic-only).")
                .font(.callout)
                .foregroundStyle(Theme.secondaryText)
        } else if let location = viewModel.storedLocation {
            VStack(alignment: .leading, spacing: 4) {
                row("Stored latitude", String(format: "%.7f°", location.latitudeDegrees))
                row("Stored longitude", String(format: "%.7f°", location.longitudeDegrees))
                row("Stored altitude",
                    location.altitudeMetres == 0
                        ? "unknown"
                        : "\(location.altitudeMetres) m")
                if let dateTime = viewModel.storedDateTime {
                    row("Stored time",
                        "\(dateTime.date.formatted(date: .abbreviated, time: .standard)) "
                            + "(source: \(dateTime.sourceLabel))")
                }
                if let declination = viewModel.declination {
                    row("Declination", declinationText(declination))
                }
            }
        }
    }

    private func row(_ label: String, _ value: String) -> some View {
        HStack(alignment: .firstTextBaseline) {
            Text(label)
                .font(.caption)
                .foregroundStyle(Theme.secondaryText)
            Spacer()
            Text(value)
                .font(.callout)
                .foregroundStyle(Theme.primaryText)
                .monospacedDigit()
        }
    }

    private func declinationText(_ declination: DeclinationPayload) -> String {
        var text = String(format: "%+.2f°", declination.declinationDegrees)
        text += declination.declinationDegrees >= 0 ? " E" : " W"
        if viewModel.useSimulatedBoard {
            text += " (simulated)"
        }
        if declination.isModelStale {
            text += " — model stale, update coefficients"
        } else if !declination.isValid {
            text += " — not valid"
        }
        return text
    }
}
