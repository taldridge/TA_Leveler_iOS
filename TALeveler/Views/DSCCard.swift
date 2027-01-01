import SwiftUI
// ci-retrigger Dec 23: runner starvation, no code change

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
    @AppStorage("dscHandheld") private var handheld = false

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
        if handheld && !usingRuler {
            var az = (sensors.backAzDeg + syncAz).truncatingRemainder(dividingBy: 360)
            if az < 0 { az += 360 }
            return (sensors.backAltDeg + syncAlt, az)
        }
        guard let h = heading else { return nil }
        var az = (h + syncAz).truncatingRemainder(dividingBy: 360)
        if az < 0 { az += 360 }
        return (pitch + syncAlt, az)
    }

    var body: some View {
        NightCard {
            CardTitle(text: "DSC / push-to (\(usingRuler ? "ruler" : "phone"))")

            if !usingRuler {
                HStack {
                    Text("Pointing surface")
                        .foregroundStyle(Theme.primaryText)
                    Spacer()
                    HStack(spacing: 0) {
                        ForEach([false, true], id: \.self) { value in
                            Button(value ? "Back" : "Top") { handheld = value }
                                .font(.body.weight(.semibold))
                                .foregroundStyle(handheld == value
                                    ? (Theme.night ? Color.black : Color.white)
                                    : Theme.secondaryText)
                                .frame(width: 75, height: 44)
                                .background(handheld == value
                                    ? Theme.accentRed : Theme.controlBackground)
                        }
                    }
                    .clipShape(Capsule())
                }
                    .foregroundStyle(Theme.primaryText)
                    .onChange(of: handheld) { _, _ in
                        syncAz = 0; syncAlt = 0; synced = false
                    }
            }
            TimelineView(.periodic(from: .now, by: 0.5)) { ctx in
                content(now: ctx.date)
            }
        }
        .sheet(isPresented: $showPicker) {
            NavigationStack {
                List(Catalog.objects) { obj in
                    Button {
                        target = obj
                        lastBeepBand = -1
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

    private func content(now: Date) -> some View {
        let lst = DSCMath.lstDeg(now: now, longitude: lon)
        return VStack(alignment: .leading, spacing: 12) {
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
                targetView(target: target, pointing: p, ra: rd.ra, dec: rd.dec, lst: lst)
            }

            VStack(alignment: .leading, spacing: 12) {
                Button(target == nil ? "Pick target" : "Change target") {
                    showPicker = true
                }
                .buttonStyle(PrimaryButtonStyle())
                if target != nil {
                    Button("Sync") {
                        sync(now: now)
                    }
                    .buttonStyle(SecondaryButtonStyle())
                    Button("Clear") { target = nil; lastBeepBand = -1 }
                        .buttonStyle(SecondaryButtonStyle())
                }
            }
            if synced {
                Button("Clear sync") { syncAz = 0; syncAlt = 0; synced = false }
                    .buttonStyle(SecondaryButtonStyle())
            }
            Text(handheld && !usingRuler
                 ? "Hold phone up, back facing the sky/object. Center a known object, pick it, Sync."
                 : "Align phone/ruler with scope axis, top edge toward objective. Center a known object, pick it, Sync — removes heading bias. Finder accuracy, not encoder class.")
                .font(.callout)
                .foregroundStyle(Theme.secondaryText)
        } else {
            Text("Acquiring heading… (set location / calibrate if this persists)")
                .font(.callout)
                .foregroundStyle(Theme.secondaryText)
        }
        }
    }

    private func targetView(target: CatalogObject, pointing p: (alt: Double, az: Double),
                            ra: Double, dec: Double, lst: Double) -> some View {
        let t = DSCMath.altAz(ra: target.raDeg, dec: target.decDeg,
                              lat: lat, lstDeg: lst)
        var dAz = (t.az - p.az).truncatingRemainder(dividingBy: 360)
        if dAz > 180 { dAz -= 360 }
        if dAz < -180 { dAz += 360 }
        let dAlt = t.alt - p.alt
        let sep = DSCMath.separation(ra1: ra, dec1: dec,
                                     ra2: target.raDeg, dec2: target.decDeg)
        return VStack(alignment: .leading, spacing: 4) {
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
        guard let target else { return }
        let h: Double
        let rawPitch: Double
        if handheld && !usingRuler {
            h = sensors.backAzDeg; rawPitch = sensors.backAltDeg
        } else {
            guard let hh = heading else { return }
            h = hh; rawPitch = pitch
        }
        let lst = DSCMath.lstDeg(now: now, longitude: lon)
        let t = DSCMath.altAz(ra: target.raDeg, dec: target.decDeg,
                              lat: lat, lstDeg: lst)
        var dAz = (t.az - h).truncatingRemainder(dividingBy: 360)
        if dAz > 180 { dAz -= 360 }
        if dAz < -180 { dAz += 360 }
        syncAz = dAz
        syncAlt = t.alt - rawPitch
        synced = true
        BeepPlayer.shared.successTone()
    }
}
