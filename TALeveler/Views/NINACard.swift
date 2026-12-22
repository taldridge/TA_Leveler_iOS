import SwiftUI

/// NINA link for TPPA (Three Point Polar Alignment) use.
///
/// Design (not yet live — needs the NINA side pinned down):
/// NINA's Advanced API plugin exposes a local HTTP API on the
/// imaging PC (default port 1888), e.g.
///   GET /v2/api/equipment/mount/info
///   GET /v2/api/application/info
/// TPPA itself is a NINA plugin; whether it exposes alignment
/// error over that API needs checking against the installed
/// plugin version. Until verified, this card only stores the
/// host/port and probes reachability — it does not claim TPPA
/// data it cannot see.
struct NINACard: View {
    @AppStorage("ninaHost") private var host = ""
    @AppStorage("ninaPort") private var port = "1888"
    @State private var probeResult: String?
    @State private var probing = false

    var body: some View {
        NightCard {
            CardTitle(text: "NINA link (TPPA)")

            HStack {
                TextField("Imaging PC host / IP", text: $host)
                    .textFieldStyle(.roundedBorder)
                    .autocorrectionDisabled()
                    .textInputAutocapitalization(.never)
                TextField("Port", text: $port)
                    .textFieldStyle(.roundedBorder)
                    .frame(width: 76)
                    .keyboardType(.numberPad)
            }

            Button(probing ? "Checking…" : "Check connection") {
                probe()
            }
            .disabled(host.isEmpty || probing)

            if let probeResult {
                Text(probeResult)
                    .font(.caption.monospaced())
                    .foregroundStyle(Theme.secondaryText)
            }

            Text("Requires NINA's Advanced API plugin on the imaging PC, same network. TPPA error readout pending verification against the plugin's API.")
                .font(.caption)
                .foregroundStyle(Theme.secondaryText)
        }
    }

    private func probe() {
        probing = true
        probeResult = nil
        let host = self.host.trimmingCharacters(in: .whitespaces)
        let port = Int(self.port) ?? 1888
        Task {
            defer { probing = false }
            guard let url = URL(string: "http://\(host):\(port)/v2/api/application/info") else {
                probeResult = "Bad host/port."
                return
            }
            var request = URLRequest(url: url)
            request.timeoutInterval = 5
            do {
                let (data, response) = try await URLSession.shared.data(for: request)
                let code = (response as? HTTPURLResponse)?.statusCode ?? 0
                let body = String(data: data.prefix(160), encoding: .utf8) ?? ""
                probeResult = "HTTP \(code) \(body)"
            } catch {
                probeResult = "Unreachable: \(error.localizedDescription)"
            }
        }
    }
}
