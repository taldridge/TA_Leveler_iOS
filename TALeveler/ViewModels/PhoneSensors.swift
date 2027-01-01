import Foundation
import CoreMotion
import CoreLocation

/// Live phone sensors for standalone (no ruler) mode: attitude
/// pitch/roll, true heading, location. Simulated drift in the
/// simulator / when motion hardware is unavailable.
@MainActor
final class PhoneSensors: NSObject, ObservableObject, CLLocationManagerDelegate {
    @Published var pitchDeg = 0.0
    @Published var rollDeg = 0.0
    @Published var headingDeg = 0.0   // true heading, 0...360
    @Published var declinationDeg: Double?  // true - magnetic, +E signed
    @Published var headingAccuracyDeg: Double?  // CLHeading accuracy; <0 invalid
    @Published var backAltDeg = 0.0   // back-normal altitude
    @Published var backAzDeg = 0.0    // back-normal azimuth (true)
    @Published var latitude: Double?
    @Published var longitude: Double?
    @Published var altitudeFt: Double?
    @Published var cityState: String?
    private var lastGeocode = Date.distantPast

    private let motion = CMMotionManager()
    private let location = CLLocationManager()
    private var simTimer: Timer?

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
                // Back-normal pointing: rotate device -Z (out the
                // back) into world frame via attitude quaternion.
                // Reference frame xMagneticNorthZVertical:
                // x=north, y=west... use rotation matrix columns.
                let m = a.rotationMatrix
                // device -Z in world = -(third row); bench-verified
                // Jan 1, 2027: column form gave Az 107 at Polaris.
                let wx = -m.m31, wy = -m.m32, wz = -m.m33
                self.backAltDeg = asin(max(-1, min(1, wz))) * 180 / .pi
                // Frame xMagneticNorthZVertical: X=north, Z=up,
                // so Y=west (right-hand rule) -> atan2(-wy, wx).
                // Azimuth is magnetic; true = magnetic + declination.
                var az = atan2(-wy, wx) * 180 / .pi
                az += (self.declinationDeg ?? 0)
                az = az.truncatingRemainder(dividingBy: 360)
                if az < 0 { az += 360 }
                self.backAzDeg = az
            }
        } else {
            simTimer = Timer.scheduledTimer(withTimeInterval: 0.1, repeats: true) { [weak self] _ in
                Task { @MainActor in
                    guard let self else { return }
                    let t = Date().timeIntervalSince1970
                    self.pitchDeg = 0.6 * sin(t / 3)
                    self.rollDeg = 0.6 * cos(t / 4)
                    self.headingDeg = t.truncatingRemainder(dividingBy: 360)
                }
            }
        }
    }

    nonisolated func locationManager(_ manager: CLLocationManager,
                                     didUpdateLocations locations: [CLLocation]) {
        guard let loc = locations.last else { return }
        let coord = loc.coordinate
        let altFt = loc.altitude * 3.28084
        Task { @MainActor in
            self.latitude = coord.latitude
            self.longitude = coord.longitude
            self.altitudeFt = altFt
            // Reverse geocode at most every 5 min.
            if Date().timeIntervalSince(self.lastGeocode) > 300 {
                self.lastGeocode = Date()
                CLGeocoder().reverseGeocodeLocation(loc) { marks, _ in
                    guard let m = marks?.first else { return }
                    let s = [m.locality, m.administrativeArea]
                        .compactMap { $0 }.joined(separator: ", ")
                    Task { @MainActor in self.cityState = s.isEmpty ? nil : s }
                }
            }
        }
    }

    nonisolated func locationManager(_ manager: CLLocationManager,
                                     didUpdateHeading newHeading: CLHeading) {
        let heading = newHeading.trueHeading
        guard heading >= 0 else { return }
        var dec = heading - newHeading.magneticHeading // +E declination
        if dec > 180 { dec -= 360 }
        if dec < -180 { dec += 360 }
        let acc = newHeading.headingAccuracy
        Task { @MainActor in
            self.headingDeg = heading
            self.declinationDeg = dec
            self.headingAccuracyDeg = acc
        }
    }
}

/// Zenith RA/Dec and clock strings for the red data line.
enum AstroClock {
    static func dataLine(now: Date, latitude: Double?, longitude: Double?) -> String {
        let local = fmt(now, tz: .current)
        let gmt = fmt(now, tz: TimeZone(secondsFromGMT: 0)!)
        let (ra, dec) = zenithRAdec(now: now, latitude: latitude, longitude: longitude)
        return "LCL \(local)  GMT \(gmt)\nRA \(ra)  Dec \(dec)"
    }

    private static func fmt(_ d: Date, tz: TimeZone) -> String {
        let f = DateFormatter()
        f.dateFormat = "HH:mm:ss"
        f.timeZone = tz
        return f.string(from: d)
    }

    /// Zenith RA = local sidereal time; Dec = latitude.
    /// Defaults to Olympia, WA until a GPS fix arrives.
    static func zenithRAdec(now: Date, latitude: Double?,
                            longitude: Double?) -> (String, String) {
        let jd = now.timeIntervalSince1970 / 86400.0 + 2440587.5
        let t = (jd - 2451545.0) / 36525.0
        var gmst = 280.46061837 + 360.98564736629 * (jd - 2451545.0)
            + 0.000387933 * t * t - t * t * t / 38710000.0
        gmst = gmst.truncatingRemainder(dividingBy: 360)
        if gmst < 0 { gmst += 360 }
        let lon = longitude ?? -122.90
        var lst = (gmst + lon).truncatingRemainder(dividingBy: 360)
        if lst < 0 { lst += 360 }
        let raH = lst / 15.0
        let h = Int(raH), m = Int((raH - Double(h)) * 60)
        let s = Int(((raH - Double(h)) * 60 - Double(m)) * 60)
        let lat = latitude ?? 47.04
        let sign = lat < 0 ? "-" : "+"
        let alat = abs(lat)
        let dd = Int(alat), dm = Int((alat - Double(dd)) * 60)
        return (String(format: "%02dh%02dm%02ds", h, m, s),
                String(format: "%@%02d°%02d′", sign, dd, dm))
    }
}


/// Maidenhead grid square (6-char) from lat/lon.
func maidenhead(lat: Double, lon: Double) -> String {
    var lo = lon + 180, la = lat + 90
    let f1 = Int(lo / 20), f2 = Int(la / 10)
    lo -= Double(f1) * 20; la -= Double(f2) * 10
    let s1 = Int(lo / 2), s2 = Int(la / 1)
    lo -= Double(s1) * 2; la -= Double(s2) * 1
    let t1 = Int(lo / (2.0/24)), t2 = Int(la / (1.0/24))
    let A = Array("ABCDEFGHIJKLMNOPQR")
    return "\(A[f1])\(A[f2])\(s1)\(s2)\(String(UnicodeScalar(97+t1)!))\(String(UnicodeScalar(97+t2)!))"
}
