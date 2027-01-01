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
    @EnvironmentObject private var tppa: TPPAClient
    @State private var lastPAState: PAState = .outside
    @StateObject private var sensors = PhoneSensors()
    @AppStorage("instrumentMode") private var mode: Mode = .level
    /// Unwrapped (continuous) needle angle, degrees; tracks
    /// heading without 0/360 wrap so motion never flips.
    @State private var blinkDate = Date()
    @State private var needleDeg: Double? = nil

    enum Mode: String, CaseIterable {
        case level = "Level", compass = "Compass", polar = "Polar"
    }

    private let red = Color(red: 0.55, green: 0.02, blue: 0.02)
    private let redDim = Color(red: 0.16, green: 0.01, blue: 0.01)

    // MARK: Source (ruler when connected, else phone)

    private var usingRuler: Bool { viewModel.isConnected && viewModel.status != nil }

    @AppStorage("levelZeroPitch") private var zeroPitch = 0.0
    @AppStorage("levelZeroRoll") private var zeroRoll = 0.0

    private var pitchDeg: Double {
        // Phone level zero (reversal calibration) applied here;
        // ruler carries its own calibration on-board.
        usingRuler ? (viewModel.status?.pitchDegrees ?? 0)
                   : sensors.pitchDeg - zeroPitch
    }
    private var rollDeg: Double {
        usingRuler ? (viewModel.status?.rollDegrees ?? 0)
                   : sensors.rollDeg - zeroRoll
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
            if PremiumGate.isTestFlight {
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
            }

            Picker("Mode", selection: $mode) {
                ForEach(Mode.allCases, id: \.self) { Text($0.rawValue).tag($0) }
            }
            .pickerStyle(.segmented)
            .colorMultiply(red)
            .onChange(of: mode) { _, _ in
                needleDeg = nil
                lastPAState = .outside
            }

            LEDRingView(outerOn: outerOn, innerOn: innerOn,
                        centerOn: polarCenterOn(at: blinkDate),
                        brightness: mode == .level ? levelBrightness : nil,
                        pointerRadians: mode == .compass ? needleDeg.map { $0 * .pi / 180 } : nil,
                        declinationHashRadians: mode == .compass ? declinationHashRadians : nil,
                        bubble: mode == .level ? (bubbleXY.x, bubbleXY.y, bubbleRadius) : nil)
                .frame(maxWidth: 320)
                .onReceive(Timer.publish(every: 0.25, on: .main, in: .common).autoconnect()) { blinkDate = $0 }

            Text(readout)
                .font(.system(.title3, design: .monospaced))
                .foregroundStyle(red)
                .multilineTextAlignment(.center)
                .lineLimit(3)
                .minimumScaleFactor(0.5)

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
        .background(Theme.background)
        .onChange(of: headingDeg) { _, new in
            guard let h = new else { return }
            let target = -h
            if let cur = needleDeg {
                var delta = (target - cur).truncatingRemainder(dividingBy: 360)
                if delta > 180 { delta -= 360 }
                if delta < -180 { delta += 360 }
                needleDeg = cur + delta
            } else {
                needleDeg = target
            }
        }
        .onChange(of: paState) { _, new in
            guard mode == .polar, new != lastPAState else { return }
            lastPAState = new
            switch new {
            case .coarse: BeepPlayer.shared.beep()
            case .final: BeepPlayer.shared.successTone()
            case .outside: break
            }
        }
    }

    // MARK: LED logic

    private var tiltDeg: Double { hypot(pitchDeg, rollDeg) }
    private var tiltAzimuth: Double { atan2(-rollDeg, pitchDeg) }  // E-W sign per bench test Dec 22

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

    /// Analog level bubble on a log tilt scale: radius fraction
    /// f = log10(1 + tilt/0.05°) / log10(1 + 5°/0.05°), so 0.05°
    /// is just off center, ~0.5° mid-ring, 5° pegs the outer
    /// ring. Leveling is coarse; fine near level, lazy far out.
    private var bubbleFraction: Double {
        min(log10(1 + tiltDeg / 0.05) / log10(1 + 5.0 / 0.05), 1)
    }
    private var bubbleXY: (x: Double, y: Double) {
        (bubbleFraction * sin(tiltAzimuth), bubbleFraction * cos(tiltAzimuth))
    }
    /// Bubble radius in ring units (outer = 1): encloses one LED.
    private let bubbleRadius = 0.16

    /// LED brightness from bubble coverage: full when the bubble
    /// center is within (radius - LED radius) of the LED center,
    /// fading to zero at (radius + LED radius) — so an enclosed
    /// LED lights alone, between LEDs they share by distance.
    private var levelBrightness: [Double] {
        let (bx, by) = bubbleXY
        func coverage(ledX: Double, ledY: Double, ledR: Double) -> Double {
            let d = hypot(bx - ledX, by - ledY)
            let full = bubbleRadius - ledR
            let zero = bubbleRadius + ledR
            if d <= full { return 1 }
            if d >= zero { return 0 }
            return (zero - d) / (zero - full)
        }
        var b = [Double](repeating: 0, count: 19)
        for i in 0..<12 {
            let a = Double(i) / 12 * 2 * .pi
            b[i] = coverage(ledX: sin(a), ledY: cos(a), ledR: 0.087)
        }
        for i in 0..<6 {
            let a = Double(i) / 6 * 2 * .pi
            b[12 + i] = coverage(ledX: 0.571 * sin(a), ledY: 0.571 * cos(a), ledR: 0.071)
        }
        b[18] = coverage(ledX: 0, ledY: 0, ledR: 0.080)
        return b
    }

    /// Polar-alignment proximity, from phone/ruler sensors or,
    /// when connected, TPPA total error (units unconfirmed —
    /// assumed arcminutes until checked against NINA).
    enum PAState: Equatable { case outside, coarse, final }
    private var paState: PAState {
        if tppa.connected, let total = tppa.alignment?.TotalError {
            if abs(total) <= 1 { return .final }
            if abs(total) <= 10 { return .coarse }
            return .outside
        }
        guard let h = headingDeg else { return .outside }
        let az = min(h, 360 - h)
        let alt = abs(pitchDeg - latitude)
        if alt < 0.25 && az < 1.5 { return .final }
        if alt < 2 && az < 5 { return .coarse }
        return .outside
    }

    /// Polar center: flashing in coarse (TPPA can begin), solid
    /// in final tolerance, off outside. Other modes: centerOn.
    private func polarCenterOn(at date: Date) -> Bool {
        guard mode == .polar else { return centerOn }
        switch paState {
        case .final: return true
        case .coarse:
            return Int(date.timeIntervalSince1970 * 2) % 2 == 0
        case .outside: return false
        }
    }

    /// Magnetic interference: phone heading accuracy degraded
    /// (steel nearby / uncalibrated). Ruler flag comes from
    /// firmware later (raw field vs WMM magnitude).
    private var magneticInterference: Bool {
        guard !usingRuler, let acc = sensors.headingAccuracyDeg else { return false }
        return acc < 0 || acc > 15
    }

    /// Declination: ruler's WMM value when connected, else phone's
    /// magnetic-true difference. Signed, +E / -W.
    private var declinationDeg: Double? {
        if usingRuler { return viewModel.declination?.declinationDegrees }
        return sensors.declinationDeg
    }
    /// Bearing of magnetic north relative to device top: needle
    /// angle plus declination (constant offset, tracks needle).
    private var declinationHashRadians: Double? {
        guard let h = headingDeg, let d = declinationDeg else { return nil }
        return (-h + d) * .pi / 180
    }

    private var azimuthError: Double {
        guard let h = headingDeg else { return 0 }
        return h > 180 ? h - 360 : h
    }

    private var placeLine: String {
        var parts: [String] = []
        if let c = sensors.cityState { parts.append(c) }
        if let a = sensors.altitudeFt { parts.append(String(format: "%.0f ft", a)) }
        if let la = sensors.latitude, let lo = sensors.longitude {
            parts.append(maidenhead(lat: la, lon: lo))
        }
        return parts.isEmpty ? "" : "\n" + parts.joined(separator: "  ")
    }

    private var readout: String {
        switch mode {
        case .level:
            return String(format: "pitch %+.2f°  roll %+.2f°", pitchDeg, rollDeg)
        case .compass:
            guard let h = headingDeg else {
                return "heading — (set location / calibrate)"
            }
            if magneticInterference {
                return String(format: "heading %.1f° true ±%.0f°\n⚠ magnetic interference — move from steel / recalibrate",
                              h, max(sensors.headingAccuracyDeg ?? 0, 0))
            }
            var s = String(format: "heading %.1f° true", h)
            if let d = declinationDeg {
                s += String(format: "\nM DEC = %+.0f°", d)
            }
            s += placeLine
            return s
        case .polar:
            return String(format: "elev %.2f°→%.2f°\naz err %+.1f°",
                          pitchDeg, latitude, azimuthError)
        }
    }
}
