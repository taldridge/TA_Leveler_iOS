import SwiftUI

/// Scan / connect / disconnect, plus the simulated-board toggle.
struct ConnectionCard: View {
    @EnvironmentObject private var viewModel: LevelerViewModel

    var body: some View {
        NightCard {
            CardTitle(text: "Board")

            Toggle("Simulated board", isOn: $viewModel.useSimulatedBoard)
                .toggleStyle(NightToggleStyle())
                .foregroundStyle(Theme.primaryText)
                .onChange(of: viewModel.useSimulatedBoard) { _, on in
                    if on { viewModel.startScanning() }
                }
            if viewModel.useSimulatedBoard {
                Text("No hardware needed. Declination is a rough simulation, not WMM.")
                    .font(.caption)
                    .foregroundStyle(Theme.secondaryText)
            }

            Text(stateLabel)
                .font(.callout)
                .foregroundStyle(Theme.primaryText)

            if viewModel.isConnected {
                Button(role: .destructive) {
                    viewModel.disconnect()
                } label: {
                    Label("Disconnect", systemImage: "xmark.circle")
                }
                .buttonStyle(SecondaryButtonStyle())
            } else if viewModel.isScanning {
                Button {
                    viewModel.stopScanning()
                } label: {
                    Label("Stop scanning", systemImage: "stop.circle")
                }
                .buttonStyle(SecondaryButtonStyle())

                if viewModel.boards.isEmpty {
                    HStack(spacing: 8) {
                        ProgressView()
                        Text("Looking for boards…")
                            .foregroundStyle(Theme.secondaryText)
                    }
                }
                ForEach(viewModel.boards) { board in
                    Button {
                        viewModel.connect(to: board)
                    } label: {
                        HStack {
                            VStack(alignment: .leading) {
                                Text(board.name)
                                    .foregroundStyle(Theme.primaryText)
                                Text("Signal \(board.rssi) dBm")
                                    .font(.caption)
                                    .foregroundStyle(Theme.secondaryText)
                            }
                            Spacer()
                            Text("Connect")
                        }
                    }
                    .buttonStyle(SecondaryButtonStyle())
                    .disabled(viewModel.isBusy)
                }
            } else {
                Button {
                    viewModel.startScanning()
                } label: {
                    Label("Scan for boards", systemImage: "antenna.radiowaves.left.and.right")
                }
                .buttonStyle(SecondaryButtonStyle())
            }

            if let warning = viewModel.protocolWarning {
                Text(warning)
                    .font(.callout)
                    .foregroundStyle(Theme.accentRed)
            } else if let version = viewModel.protocolVersion, viewModel.isConnected {
                Text("Protocol \(version.label)")
                    .font(.caption)
                    .foregroundStyle(Theme.secondaryText)
            }
        }
    }

    private var stateLabel: String {
        switch viewModel.connectionState {
        case .idle:
            return "Not connected"
        case .scanning:
            return "Scanning…"
        case .connecting:
            return "Connecting…"
        case .connected:
            return "Connected to \(viewModel.connectedBoardName ?? "board")"
        case .disconnected(let reason):
            return reason.map { "Disconnected: \($0)" } ?? "Disconnected"
        }
    }
}
