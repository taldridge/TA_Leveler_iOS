import SwiftUI

/// DSC + push-to (premium). Source auto-senses ruler vs phone,
/// same as the instrument screen. Mount the phone/ruler aligned
/// with the scope axis; one-star sync removes heading bias.
struct DSCCard: View {
    @EnvironmentObject private var viewModel: LevelerViewModel
    @StateObject private var sensors = PhoneSensors()
    @AppStorage("levelZeroPitch") private var zeroPitch = 0.0
    @AppStorage("levelZeroRoll") private var zeroRoll = 0.0
    @State private var target: CatalogObject?
    @State private var showPicker = false
    @State private var syncAz = 0.0
    @State private var syncAlt = 0.0
    @State private var synced = false
    @State private var lastBeepBand = -1

    private var usingRuler: Bool { viewModel.isConnected && viewModel.status != nil }
    private var heading: Double? {
        if usingRuler { return viewModel.status?.headingDegrees }
        return sensors.headingDeg
    }
    private var pitch: Double {
        usingRuler ? (viewModel.status?.pitchDegrees ?? 0)
                   : sensors.pitchDeg - zeroPitch
    }
    private var lat: Double { sensors.latitude ?? 47.04 }
    private var lon: Double { sensors.longitude ?? -122.90 }

    /// Current pointing alt/az with sync offsets applied.
    private var pointing: (alt: Double, az: Double)? {
        guard let h = heading else { return nil }
        var az = (h + syncAz).truncatingRemainder(dividingBy: 360)
        if az < 0 { az += 360 }
        return (pitch + syncAlt, az)
    }

    var body: some View {
        NightCard {
            CardTitle(text: "DSC / push-to (\(usingRuler ? "ruler" : "phone"))")

            TimelineView(.periodic(from: .now, by: 0.5)) { ctx in
                content(now: ctx.date)
            }
        }
        .sheet(isPresented: $showPicker) {
            NavigationStack {
                List(Catalog.objects) { obj in
                    Button {
                        target = obj
                        showPicker = false
                    } label: {
                        HStack {
                            VStack(alignment: .leading) {
                                Text(obj.name)
                                Text("\(obj.type) · mag \(String(format: "%.1f", obj.mag))")
                                    .font(.caption).foregroundStyle(.secondary)
                            }
                            Spacer()
                            Text("\(DSCMath.raString(obj.raDeg)) \(DSCMath.decString(obj.decDeg))")
                                .font(.caption.monospaced())
                        }
                    }
                }
                .navigationTitle("Target")
            }
            .preferredColorScheme(.dark)
        }
    }

    @ViewBuilder
    private func content(now: Date) -> some View {
        let lst = DSCMath.lstDeg(now: now, longitude: lon)
        if let p = pointing {
            let rd = DSCMath.raDec(alt: p.alt, az: p.az, lat: lat, lstDeg: lst)
            Text(String(format: "Alt %+.1f°  Az %.1f°", p.alt, p.az))
                .font(.title3.monospacedDigit())
                .foregroundStyle(Theme.primaryText)
            Text("RA \(DSCMath.raString(rd.ra))  Dec \(DSCMath.decString(rd.dec))\(synced ? "  (synced)" : "")")
                .font(.callout.monospacedDigit())
                .foregroundStyle(Theme.primaryText)

            if let near = nearest(ra: rd.ra, dec: rd.dec) {
                Text("Nearest: \(near.obj.name) — \(String(format: "%.1f°", near.sep)) away")
                    .font(.callout)
                    .foregroundStyle(Theme.secondaryText)
            }

            if let target {
                let t = DSCMath.altAz(ra: target.raDeg, dec: target.decDeg,
                                      lat: lat, lstDeg: lst)
                var dAz = (t.az - p.az).truncatingRemainder(dividingBy: 360)
                if dAz > 180 { dAz -= 360 }
                if dAz < -180 { dAz += 360 }
                let dAlt = t.alt - p.alt
                let sep = DSCMath.separation(ra1: rd.ra, dec1: rd.dec,
                                             ra2: target.raDeg, dec2: target.decDeg)
                Text(target.name)
                    .font(.headline)
                    .foregroundStyle(Theme.primaryText)
                Text(String(format: "Move %@ %.1f°   %@ %.1f°   (%.1f° to go)",
                            dAz >= 0 ? "→ E" : "← W", abs(dAz),
                            dAlt >= 0 ? "↑ up" : "↓ down", abs(dAlt), sep))
                    .font(.title3.monospacedDigit())
                    .foregroundStyle(sep < 1 ? Theme.accentRed : Theme.primaryText)
                    .onChange(of: beepBand(sep)) { _, band in
                        guard band != lastBeepBand else { return }
                        lastBeepBand = band
                        if band == 0 { BeepPlayer.shared.successTone() }
                        else if band > 0 { BeepPlayer.shared.beep() }
                    }
                if t.alt < 0 {
                    Text("Target below horizon.")
                        .font(.caption).foregroundStyle(Theme.secondaryText)
                }
            }

            HStack(spacing: 12) {
                Button(target == nil ? "Pick target" : "Change target") {
                    showPicker = true
                }
                .buttonStyle(.borderedProminent)
                if target != nil {
                    Button("Sync on target") {
                        sync(now: now)
                    }
                    .buttonStyle(.bordered)
                    Button("Clear") { target = nil }
                        .buttonStyle(.bordered)
                }
            }
            if synced {
                Button("Clear sync") { syncAz = 0; syncAlt = 0; synced = false }
                    .buttonStyle(.bordered)
            }
            Text("Align phone/ruler with scope axis. Center a known object, pick it, Sync — removes heading bias. Finder accuracy, not encoder class.")
                .font(.caption)
                .foregroundStyle(Theme.secondaryText)
        } else {
            Text("Heading unavailable — set location / calibrate.")
                .font(.callout)
                .foregroundStyle(Theme.secondaryText)
        }
    }

    private func beepBand(_ sep: Double) -> Int {
        if sep < 1 { return 0 }
        if sep < 3 { return 1 }
        if sep < 10 { return 2 }
        return 3
    }

    private func nearest(ra: Double, dec: Double)
        -> (obj: CatalogObject, sep: Double)? {
        Catalog.objects
            .map { ($0, DSCMath.separation(ra1: ra, dec1: dec,
                                           ra2: $0.raDeg, dec2: $0.decDeg)) }
            .min { $0.1 < $1.1 }
            .map { (obj: $0.0, sep: $0.1) }
    }

    /// One-star sync: offsets so current pointing = target alt/az.
    private func sync(now: Date) {
        guard let target, let h = heading else { return }
        let lst = DSCMath.lstDeg(now: now, longitude: lon)
        let t = DSCMath.altAz(ra: target.raDeg, dec: target.decDeg,
                              lat: lat, lstDeg: lst)
        var dAz = (t.az - h).truncatingRemainder(dividingBy: 360)
        if dAz > 180 { dAz -= 360 }
        if dAz < -180 { dAz += 360 }
        syncAz = dAz
        syncAlt = t.alt - pitch
        synced = true
        BeepPlayer.shared.successTone()
    }
}
