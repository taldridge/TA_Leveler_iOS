import SwiftUI
import CoreMotion
import CoreLocation

// Prototype: phone-only mode (no ruler). Simulated 19-LED compass/level
// in low-intensity red, polar elevation/alignment mode, red data line
// with local time, GMT, RA and Dec (zenith). Not yet wired into
// navigation; sensors are live where available, simulated otherwise.

struct PhoneOnlyProtoView: View {
    @StateObject private var sensors = PhoneSensors()
    @State private var mode: Mode = .level
    enum Mode: String, CaseIterable { case level = "Level", compass = "Compass", polar = "Polar" }

    private let red = Color(red: 0.55, green: 0.02, blue: 0.02)
    private let redDim = Color(red: 0.16, green: 0.01, blue: 0.01)

    var body: some View {
        ZStack {
            Color.black.ignoresSafeArea()
            VStack(spacing: 18) {
                Picker("Mode", selection: $mode) {
                    ForEach(Mode.allCases, id: \.self) { Text($0.rawValue).tag($0) }
                }
                .pickerStyle(.segmented)
                .colorMultiply(red)

                ledRing
                    .frame(width: 300, height: 300)

                Text(readout)
                    .font(.system(.title3, design: .monospaced))
                    .foregroundStyle(red)

                Divider().background(redDim)

                TimelineView(.periodic(from: .now, by: 1)) { ctx in
                    Text(dataLine(now: ctx.date))
                        .font(.system(.footnote, design: .monospaced))
                        .foregroundStyle(red)
                        .multilineTextAlignment(.center)
                }
                Spacer()
            }
            .padding()
        }
    }

    // 19 LEDs: 12 outer + 6 inner + center, mirroring the ruler.
    private var ledRing: some View {
        ZStack {
            ForEach(0..<12, id: \.self) { i in
                led(on: outerOn(i), size: 22)
                    .offset(x: 130 * sin(angle(i, 12)), y: -130 * cos(angle(i, 12)))
            }
            ForEach(0..<6, id: \.self) { i in
                led(on: innerOn(i), size: 18)
                    .offset(x: 72 * sin(angle(i, 6)), y: -72 * cos(angle(i, 6)))
            }
            led(on: centerOn, size: 20)
        }
    }

    private func led(on: Bool, size: CGFloat) -> some View {
        Circle()
            .fill(on ? red : redDim)
            .frame(width: size, height: size)
            .shadow(color: on ? red : .clear, radius: on ? 8 : 0)
    }

    private func angle(_ i: Int, _ n: Int) -> Double { Double(i) / Double(n) * 2 * .pi }

    // Level: tilt direction lights the downhill outer LED, magnitude
    // picks ring (inner < 1°, outer beyond), center = level.
    private var tiltDeg: Double { hypot(sensors.pitchDeg, sensors.rollDeg) }
    private var tiltAzimuth: Double { atan2(sensors.rollDeg, sensors.pitchDeg) } // rad, 0 = top

    private func outerOn(_ i: Int) -> Bool {
        switch mode {
        case .level:
            return tiltDeg >= 1.0 && nearest(tiltAzimuth, 12) == i
        case .compass:
            // North marker: LED nearest true north relative to phone top.
            return nearest(-sensors.headingDeg * .pi / 180, 12) == i
        case .polar:
            // Azimuth error from true north, same scale as compass.
            return nearest(-sensors.headingDeg * .pi / 180, 12) == i
        }
    }

    private func innerOn(_ i: Int) -> Bool {
        mode == .level && tiltDeg >= 0.1 && tiltDeg < 1.0 && nearest(tiltAzimuth, 6) == i
    }

    private var centerOn: Bool {
        switch mode {
        case .level: return tiltDeg < 0.1
        case .compass: return abs(sensors.headingDeg) < 1.5 || sensors.headingDeg > 358.5
        case .polar:
            let lat = sensors.latitude ?? 47.04
            return abs(sensors.pitchDeg - lat) < 0.25 &&
                   (abs(sensors.headingDeg) < 1.5 || sensors.headingDeg > 358.5)
        }
    }

    private func nearest(_ rad: Double, _ n: Int) -> Int {
        let step = 2 * Double.pi / Double(n)
        var idx = Int((rad / step).rounded()) % n
        if idx < 0 { idx += n }
        return idx
    }

    private var readout: String {
        switch mode {
        case .level:
            return String(format: "pitch %+.2f°  roll %+.2f°", sensors.pitchDeg, sensors.rollDeg)
        case .compass:
            return String(format: "heading %.1f° true", sensors.headingDeg)
        case .polar:
            let lat = sensors.latitude ?? 47.04
            return String(format: "elev %.2f° (target %.2f°)  az err %+.1f°",
                          sensors.pitchDeg, lat, azimuthError)
        }
    }

    private var azimuthError: Double {
        var e = sensors.headingDeg
        if e > 180 { e -= 360 }
        return e
    }

    private func dataLine(now: Date) -> String {
        let local = fmt(now, tz: .current)
        let gmt = fmt(now, tz: TimeZone(secondsFromGMT: 0)!)
        let (ra, dec) = zenithRAdec(now: now)
        return "LCL \(local)  GMT \(gmt)\nRA \(ra)  Dec \(dec)"
    }

    private func fmt(_ d: Date, tz: TimeZone) -> String {
        let f = DateFormatter()
        f.dateFormat = "HH:mm:ss"
        f.timeZone = tz
        return f.string(from: d)
    }

    // Zenith RA/Dec from GMST + longitude; Dec = latitude.
    private func zenithRAdec(now: Date) -> (String, String) {
        let jd = now.timeIntervalSince1970 / 86400.0 + 2440587.5
        let t = (jd - 2451545.0) / 36525.0
        var gmst = 280.46061837 + 360.98564736629 * (jd - 2451545.0)
            + 0.000387933 * t * t - t * t * t / 38710000.0
        gmst = gmst.truncatingRemainder(dividingBy: 360)
        if gmst < 0 { gmst += 360 }
        let lon = sensors.longitude ?? -122.90
        var lst = (gmst + lon).truncatingRemainder(dividingBy: 360)
        if lst < 0 { lst += 360 }
        let raH = lst / 15.0
        let h = Int(raH), m = Int((raH - Double(h)) * 60)
        let s = Int(((raH - Double(h)) * 60 - Double(m)) * 60)
        let lat = sensors.latitude ?? 47.04
        let sign = lat < 0 ? "-" : "+"
        let alat = abs(lat)
        let dd = Int(alat), dm = Int((alat - Double(dd)) * 60)
        return (String(format: "%02dh%02dm%02ds", h, m, s),
                String(format: "%@%02d°%02d′", sign, dd, dm))
    }
}

// Live phone sensors: attitude (pitch/roll), true heading, location.
// Falls back to simulated values in the simulator / no permission.
final class PhoneSensors: NSObject, ObservableObject, CLLocationManagerDelegate {
    @Published var pitchDeg = 0.0
    @Published var rollDeg = 0.0
    @Published var headingDeg = 0.0
    @Published var latitude: Double?
    @Published var longitude: Double?

    private let motion = CMMotionManager()
    private let location = CLLocationManager()

    override init() {
        super.init()
        location.delegate = self
        location.requestWhenInUseAuthorization()
        location.startUpdatingLocation()
        location.startUpdatingHeading()
        if motion.isDeviceMotionAvailable {
            motion.deviceMotionUpdateInterval = 1.0 / 20.0
            motion.startDeviceMotionUpdates(using: .xMagneticNorthZVertical,
                                            to: .main) { [weak self] data, _ in
                guard let self, let a = data?.attitude else { return }
                self.pitchDeg = a.pitch * 180 / .pi
                self.rollDeg = a.roll * 180 / .pi
            }
        } else {
            // Simulator: gentle simulated tilt/heading drift.
            Timer.scheduledTimer(withTimeInterval: 0.1, repeats: true) { [weak self] _ in
                guard let self else { return }
                let t = Date().timeIntervalSince1970
                self.pitchDeg = 0.6 * sin(t / 3)
                self.rollDeg = 0.6 * cos(t / 4)
                self.headingDeg = (t.truncatingRemainder(dividingBy: 360))
            }
        }
    }

    func locationManager(_ manager: CLLocationManager, didUpdateLocations locations: [CLLocation]) {
        latitude = locations.last?.coordinate.latitude
        longitude = locations.last?.coordinate.longitude
    }

    func locationManager(_ manager: CLLocationManager, didUpdateHeading newHeading: CLHeading) {
        if newHeading.trueHeading >= 0 { headingDeg = newHeading.trueHeading }
    }
}

#Preview {
    PhoneOnlyProtoView()
}
