import SwiftUI

/// The instrument screen: simulated 19-LED compass/level in
/// low-intensity red, Level / Compass / Polar modes, red data line
/// (local, GMT, zenith RA/Dec).
///
/// Source auto-senses: when a ruler board is connected its status
/// drives the display; otherwise the phone's own sensors do.
/// Polar mode reads pitch as polar-axis elevation — placement of
/// phone/ruler along the polar axis is assumed (see readout target).
struct InstrumentView: View {
    @EnvironmentObject private var viewModel: LevelerViewModel
    @StateObject private var sensors = PhoneSensors()
    @State private var mode: Mode = .level

    enum Mode: String, CaseIterable {
        case level = "Level", compass = "Compass", polar = "Polar"
    }

    private let red = Color(red: 0.55, green: 0.02, blue: 0.02)
    private let redDim = Color(red: 0.16, green: 0.01, blue: 0.01)

    // MARK: Source (ruler when connected, else phone)

    private var usingRuler: Bool { viewModel.isConnected && viewModel.status != nil }

    private var pitchDeg: Double {
        usingRuler ? (viewModel.status?.pitchDegrees ?? 0) : sensors.pitchDeg
    }
    private var rollDeg: Double {
        usingRuler ? (viewModel.status?.rollDegrees ?? 0) : sensors.rollDeg
    }
    /// True heading 0...360, nil when the ruler has none yet.
    private var headingDeg: Double? {
        if usingRuler {
            guard let h = viewModel.status?.headingDegrees else { return nil }
            var n = h.truncatingRemainder(dividingBy: 360)
            if n < 0 { n += 360 }
            return n
        }
        return sensors.headingDeg
    }
    private var latitude: Double {
        sensors.latitude ?? viewModel.storedLocation?.latitudeDegrees ?? 47.04
    }

    var body: some View {
        VStack(spacing: 16) {
            HStack {
                Text(usingRuler ? "RULER" : "PHONE ONLY")
                    .font(.caption.weight(.semibold))
                    .foregroundStyle(red)
                Spacer()
                if usingRuler, let batt = viewModel.status?.batteryPercent {
                    Text("batt \(batt)%")
                        .font(.caption.monospaced())
                        .foregroundStyle(red)
                }
            }

            Picker("Mode", selection: $mode) {
                ForEach(Mode.allCases, id: \.self) { Text($0.rawValue).tag($0) }
            }
            .pickerStyle(.segmented)
            .colorMultiply(red)

            LEDRingView(outerOn: outerOn, innerOn: innerOn, centerOn: centerOn)
                .frame(maxWidth: 320)

            Text(readout)
                .font(.system(.title3, design: .monospaced))
                .foregroundStyle(red)
                .multilineTextAlignment(.center)

            Divider().background(redDim)

            TimelineView(.periodic(from: .now, by: 1)) { ctx in
                Text(AstroClock.dataLine(now: ctx.date,
                                         latitude: sensors.latitude,
                                         longitude: sensors.longitude))
                    .font(.system(.footnote, design: .monospaced))
                    .foregroundStyle(red)
                    .multilineTextAlignment(.center)
            }
        }
        .padding()
        .background(Color.black)
    }

    // MARK: LED logic

    private var tiltDeg: Double { hypot(pitchDeg, rollDeg) }
    private var tiltAzimuth: Double { atan2(rollDeg, pitchDeg) }

    private var outerOn: Set<Int> {
        switch mode {
        case .level:
            guard tiltDeg >= 1.0 else { return [] }
            return [LEDRingView.nearestIndex(bearingRadians: tiltAzimuth, count: 12)]
        case .compass, .polar:
            guard let h = headingDeg else { return [] }
            // North marker: LED nearest true north rel. to device top.
            return [LEDRingView.nearestIndex(bearingRadians: -h * .pi / 180, count: 12)]
        }
    }

    private var innerOn: Set<Int> {
        guard mode == .level, tiltDeg >= 0.1, tiltDeg < 1.0 else { return [] }
        return [LEDRingView.nearestIndex(bearingRadians: tiltAzimuth, count: 6)]
    }

    private var centerOn: Bool {
        switch mode {
        case .level:
            return tiltDeg < 0.1
        case .compass:
            guard let h = headingDeg else { return false }
            return h < 1.5 || h > 358.5
        case .polar:
            guard let h = headingDeg else { return false }
            return abs(pitchDeg - latitude) < 0.25 && (h < 1.5 || h > 358.5)
        }
    }

    private var azimuthError: Double {
        guard let h = headingDeg else { return 0 }
        return h > 180 ? h - 360 : h
    }

    private var readout: String {
        switch mode {
        case .level:
            return String(format: "pitch %+.2f°  roll %+.2f°", pitchDeg, rollDeg)
        case .compass:
            guard let h = headingDeg else {
                return "heading — (set location / calibrate)"
            }
            return String(format: "heading %.1f° true", h)
        case .polar:
            return String(format: "elev %.2f° (target %.2f°)\naz err %+.1f°",
                          pitchDeg, latitude, azimuthError)
        }
    }
}
