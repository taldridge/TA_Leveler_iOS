import SwiftUI

/// NINA link for TPPA (Three Point Polar Alignment) use, via the
/// Advanced API (ninaAPI) WebSocket ws://<PC>:1888/v2/tppa
/// (TPPA plugin >= 2.2.4.1). Error units are not stated in the
/// spec; values shown raw until confirmed against the NINA screen.
struct NINACard: View {
    @AppStorage("ninaHost") private var host = ""
    @AppStorage("ninaPort") private var port = "1888"
    @EnvironmentObject private var tppa: TPPAClient
    @FocusState private var fieldFocused: Bool

    var body: some View {
        NightCard {
            CardTitle(text: "NINA link (TPPA)")

            HStack {
                TextField("Imaging PC host / IP", text: $host)
                    .focused($fieldFocused)
                    .nightField()
                    .autocorrectionDisabled()
                    .textInputAutocapitalization(.never)
                TextField("Port", text: $port)
                    .focused($fieldFocused)
                    .nightField()
                    .frame(width: 76)
                    .keyboardType(.numberPad)
            }

            HStack(spacing: 12) {
                Button(tppa.connected ? "Disconnect" : "Connect") {
                    fieldFocused = false
                    if tppa.connected {
                        tppa.disconnect()
                    } else {
                        tppa.connect(host: host.trimmingCharacters(in: .whitespaces),
                                     port: Int(port) ?? 1888)
                    }
                }
                .buttonStyle(PrimaryButtonStyle())
                .disabled(host.isEmpty)

                if tppa.connected {
                    Button("Start") { tppa.send(action: "start-alignment") }
                    Button("Stop") { tppa.send(action: "stop-alignment") }
                }
            }

            if let a = tppa.alignment {
                VStack(alignment: .leading, spacing: 2) {
                    errorLine("Azimuth error", a.AzimuthError)
                    errorLine("Altitude error", a.AltitudeError)
                    errorLine("Total error", a.TotalError)
                }
                if !tppa.phase.isEmpty {
                    Text(tppa.phase)
                        .font(.headline.monospaced())
                        .foregroundStyle(Theme.accentRed)
                }
                Text("Units unconfirmed — compare with NINA screen on first run.")
                    .font(.caption)
                    .foregroundStyle(Theme.secondaryText)
            } else if tppa.connected {
                Text(tppa.phase.isEmpty ? "Connected. Waiting for TPPA data…" : tppa.phase)
                    .font(.caption)
                    .foregroundStyle(Theme.secondaryText)
            }

            if let lastError = tppa.lastError {
                Text(lastError)
                    .font(.caption.monospaced())
                    .foregroundStyle(Theme.accentRed)
            }

            Text("Requires NINA's Advanced API plugin and TPPA ≥ 2.2.4.1 on the imaging PC, same network.")
                .font(.caption)
                .foregroundStyle(Theme.secondaryText)
        }
        .toolbar {
            ToolbarItemGroup(placement: .keyboard) {
                Spacer()
                Button("Done") { fieldFocused = false }
            }
        }
    }

    private func errorLine(_ label: String, _ value: Double?) -> some View {
        HStack {
            Text(label).foregroundStyle(Theme.secondaryText)
            Spacer()
            Text(value.map { String(format: "%+.3f", $0) } ?? "—")
                .font(.title3.weight(.semibold).monospacedDigit())
                .foregroundStyle(Theme.primaryText)
        }
    }
}
