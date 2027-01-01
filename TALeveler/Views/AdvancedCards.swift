import SwiftUI

/// Vibration / resonance from the phone accelerometer (premium).
/// Rigidly couple the phone to the mount (saddle/clamp); tap the
/// mount and read dominant frequency + damping from the decay.
/// Saved vibration snapshot for before/after comparison.
private struct SavedVibration: Codable {
    var date: Date
    var rmsMG: Double
    var peakMG: Double
    var dominantHz: Double?
    var dampingRatio: Double?
    var spectrum: [Double]
}

struct VibrationCard: View {
    @StateObject private var analyzer = VibrationAnalyzer()
    @AppStorage("savedVibrationJSON") private var savedJSON = ""

    private var saved: SavedVibration? {
        guard let data = savedJSON.data(using: .utf8) else { return nil }
        return try? JSONDecoder().decode(SavedVibration.self, from: data)
    }

    var body: some View {
        NightCard {
            CardTitle(text: "Vibration / resonance (phone)")

            HStack(spacing: 16) {
                stat("RMS", String(format: "%.1f mg", analyzer.rmsMG))
                stat("Peak", String(format: "%.1f mg", analyzer.peakMG))
                stat("Dominant", analyzer.dominantHz.map { String(format: "%.1f Hz", $0) } ?? "—")
                stat("Damping ζ", analyzer.dampingRatio.map { String(format: "%.3f", $0) } ?? "—")
            }

            if analyzer.analyzing {
                Text(String(format: "Analyzing… %.0f%% (first FFT needs ~10 s)",
                            analyzer.fillProgress * 100))
                    .font(.callout.weight(.semibold))
                    .foregroundStyle(Theme.primaryText)
                ProgressView(value: analyzer.fillProgress)
            }

            if !analyzer.spectrum.isEmpty {
                ZStack(alignment: .bottom) {
                    if let saved {
                        SpectrumBars(db: saved.spectrum, outline: true)
                    }
                    SpectrumBars(db: analyzer.spectrum)
                }
                .frame(height: 180)
                Text(saved == nil
                     ? "0.5–50 Hz, dB rel. peak. Tap the mount; ζ from decay envelope."
                     : "0.5–50 Hz, dB rel. peak. Outlined bars = saved snapshot.")
                    .font(.caption)
                    .foregroundStyle(Theme.secondaryText)
            }

            if let saved {
                Text(String(format: "Saved %@: RMS %.1f mg, Peak %.1f mg, Dominant %@, ζ %@",
                            saved.date.formatted(date: .abbreviated, time: .shortened),
                            saved.rmsMG, saved.peakMG,
                            saved.dominantHz.map { String(format: "%.1f Hz", $0) } ?? "—",
                            saved.dampingRatio.map { String(format: "%.3f", $0) } ?? "—"))
                    .font(.callout.monospacedDigit())
                    .foregroundStyle(Theme.primaryText)
            }

            HStack {
                Button(analyzer.running ? "Stop" : "Start measuring") {
                    analyzer.running ? analyzer.stop() : analyzer.start()
                }
                .buttonStyle(PrimaryButtonStyle())
                if !analyzer.spectrum.isEmpty {
                    Button("Save for comparison") {
                        let snap = SavedVibration(date: Date(),
                                                  rmsMG: analyzer.rmsMG,
                                                  peakMG: analyzer.peakMG,
                                                  dominantHz: analyzer.dominantHz,
                                                  dampingRatio: analyzer.dampingRatio,
                                                  spectrum: analyzer.spectrum)
                        if let data = try? JSONEncoder().encode(snap) {
                            savedJSON = String(decoding: data, as: UTF8.self)
                        }
                    }
                    .buttonStyle(SecondaryButtonStyle())
                }
                if saved != nil {
                    Button("Clear saved") { savedJSON = "" }
                        .buttonStyle(SecondaryButtonStyle())
                }
            }

            Text("Phone must be rigidly coupled to the mount, not hand-held. Mount-scale motion only; ruler covers high-frequency vibration.")
                .font(.caption)
                .foregroundStyle(Theme.secondaryText)
        }
        .onDisappear { analyzer.stop() }
    }

    private func stat(_ label: String, _ value: String) -> some View {
        VStack(alignment: .leading, spacing: 2) {
            Text(label).font(.caption).foregroundStyle(Theme.secondaryText)
            Text(value)
                .font(.callout.weight(.semibold).monospacedDigit())
                .foregroundStyle(Theme.primaryText)
        }
    }
}

private struct SpectrumBars: View {
    let db: [Double]  // 0 dB at peak, negative below
    var outline = false

    var body: some View {
        GeometryReader { geo in
            HStack(alignment: .bottom, spacing: 1) {
                ForEach(Array(db.enumerated()), id: \.offset) { _, v in
                    Rectangle()
                        .fill(outline ? Color.clear : Theme.accentRed)
                        .overlay(Rectangle().stroke(
                            outline ? Theme.primaryText : Color.clear,
                            lineWidth: 1))
                        .frame(width: max(1, geo.size.width / CGFloat(db.count) - 1),
                               height: max(1, geo.size.height * CGFloat(max(0, (v + 60) / 60))))
                }
            }
        }
    }
}

/// Calibration tools (premium): phone level zero (reversal
/// method), compass interference check, declination readout.
struct CalibrationCard: View {
    @StateObject private var sensors = PhoneSensors()
    @AppStorage("levelZeroPitch") private var zeroPitch = 0.0
    @AppStorage("levelZeroRoll") private var zeroRoll = 0.0
    @State private var firstPitch: Double?
    @State private var firstRoll: Double?

    var body: some View {
        NightCard {
            CardTitle(text: "Calibration (phone)")

            Text(String(format: "Pitch %+.2f°  Roll %+.2f°  (zero %+.2f / %+.2f)",
                        sensors.pitchDeg, sensors.rollDeg, zeroPitch, zeroRoll))
                .font(.callout.monospacedDigit())
                .foregroundStyle(Theme.primaryText)

            if firstPitch == nil {
                Button("Level zero: capture position 1") {
                    firstPitch = sensors.pitchDeg
                    firstRoll = sensors.rollDeg
                }
                .buttonStyle(SecondaryButtonStyle())
                Text("Place phone on the surface, capture, rotate 180° in place, capture again. Zero = mean of the two.")
                    .font(.caption)
                    .foregroundStyle(Theme.secondaryText)
            } else {
                Button("Capture position 2 (rotated 180°)") {
                    zeroPitch = ((firstPitch ?? 0) + sensors.pitchDeg) / 2
                    zeroRoll = ((firstRoll ?? 0) + sensors.rollDeg) / 2
                    firstPitch = nil
                    firstRoll = nil
                }
                .buttonStyle(SecondaryButtonStyle())
                Button("Cancel") { firstPitch = nil; firstRoll = nil }
                    .buttonStyle(SecondaryButtonStyle())
            }

            if zeroPitch != 0 || zeroRoll != 0 {
                Button("Clear level zero") { zeroPitch = 0; zeroRoll = 0 }
                    .buttonStyle(SecondaryButtonStyle())
            }

            Divider().background(Theme.secondaryText.opacity(0.3))

            if let acc = sensors.headingAccuracyDeg {
                Text(acc < 0 || acc > 15
                     ? "⚠ Compass accuracy poor (±\(Int(acc))°) — move from steel, figure-8 recalibrate."
                     : "Compass accuracy ±\(Int(acc))° — OK.")
                    .font(.callout)
                    .foregroundStyle(acc < 0 || acc > 15 ? Theme.accentRed : Theme.primaryText)
            }
            if sensors.headingAccuracyDeg == nil {
                Text("Acquiring compass…")
                    .font(.callout)
                    .foregroundStyle(Theme.secondaryText)
            }
            if let dec = sensors.declinationDeg {
                Text(String(format: "Magnetic declination %+.1f° (phone)", dec))
                    .font(.callout.monospacedDigit())
                    .foregroundStyle(Theme.primaryText)
            }
        }
    }
}

/// Phone-as-sensor, ruler-as-display (premium).
struct PhoneSensorCard: View {
    @StateObject private var advertiser = PhoneSensorAdvertiser()

    var body: some View {
        NightCard {
            CardTitle(text: "Phone sensor → ruler display")
            Text(advertiser.stateText)
                .font(.callout)
                .foregroundStyle(Theme.primaryText)
            Button(advertiser.advertising ? "Stop advertising" : "Start advertising") {
                advertiser.advertising ? advertiser.stop() : advertiser.start()
            }
            .buttonStyle(SecondaryButtonStyle())
            Text("Clamp phone at the saddle, keep app open (iOS foreground only), pair ruler with SW1 hold. Ruler LEDs mirror phone attitude.")
                .font(.caption)
                .foregroundStyle(Theme.secondaryText)
        }
        .onDisappear { advertiser.stop() }
    }
}
