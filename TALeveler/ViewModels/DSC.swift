import Foundation

/// DSC (digital setting circles) + push-to pointer, phone or
/// ruler. Attitude + true heading -> alt/az -> RA/Dec.
/// Accuracy: tilt ~0.1 deg, heading a few degrees near steel;
/// one-star sync removes most heading/tilt bias. Finder class,
/// not encoder class.
enum DSCMath {
    /// Alt/az (deg) -> RA/Dec (deg) for latitude and LST (deg).
    static func raDec(alt: Double, az: Double, lat: Double, lstDeg: Double)
        -> (ra: Double, dec: Double) {
        let a = alt * .pi / 180, z = az * .pi / 180, p = lat * .pi / 180
        let sinDec = sin(a) * sin(p) + cos(a) * cos(p) * cos(z)
        let dec = asin(max(-1, min(1, sinDec)))
        let cosH = (sin(a) - sin(dec) * sin(p)) / (cos(dec) * cos(p))
        var h = acos(max(-1, min(1, cosH)))
        if sin(z) > 0 { h = 2 * .pi - h }
        var ra = lstDeg - h * 180 / .pi
        ra = ra.truncatingRemainder(dividingBy: 360)
        if ra < 0 { ra += 360 }
        return (ra, dec * 180 / .pi)
    }

    /// RA/Dec (deg) -> alt/az (deg).
    static func altAz(ra: Double, dec: Double, lat: Double, lstDeg: Double)
        -> (alt: Double, az: Double) {
        var h = (lstDeg - ra).truncatingRemainder(dividingBy: 360)
        if h > 180 { h -= 360 }
        if h < -180 { h += 360 }
        let hr = h * .pi / 180, d = dec * .pi / 180, p = lat * .pi / 180
        let sinAlt = sin(d) * sin(p) + cos(d) * cos(p) * cos(hr)
        let alt = asin(max(-1, min(1, sinAlt)))
        let cosA = (sin(d) - sin(alt) * sin(p)) / (cos(alt) * cos(p))
        var az = acos(max(-1, min(1, cosA)))
        if sin(hr) > 0 { az = 2 * .pi - az }
        return (alt * 180 / .pi, az * 180 / .pi)
    }

    /// Angular separation, degrees.
    static func separation(ra1: Double, dec1: Double,
                           ra2: Double, dec2: Double) -> Double {
        let d1 = dec1 * .pi / 180, d2 = dec2 * .pi / 180
        let dra = (ra1 - ra2) * .pi / 180
        let c = sin(d1) * sin(d2) + cos(d1) * cos(d2) * cos(dra)
        return acos(max(-1, min(1, c))) * 180 / .pi
    }

    static func lstDeg(now: Date, longitude: Double) -> Double {
        let jd = now.timeIntervalSince1970 / 86400.0 + 2440587.5
        let t = (jd - 2451545.0) / 36525.0
        var gmst = 280.46061837 + 360.98564736629 * (jd - 2451545.0)
            + 0.000387933 * t * t - t * t * t / 38710000.0
        gmst = gmst.truncatingRemainder(dividingBy: 360)
        var lst = (gmst + longitude).truncatingRemainder(dividingBy: 360)
        if lst < 0 { lst += 360 }
        return lst
    }

    static func raString(_ raDeg: Double) -> String {
        let h = raDeg / 15
        let hh = Int(h), mm = Int((h - Double(hh)) * 60)
        return String(format: "%02dh%02dm", hh, mm)
    }

    static func decString(_ dec: Double) -> String {
        let sign = dec < 0 ? "-" : "+"
        let a = abs(dec)
        return String(format: "%@%02d°%02d′", sign, Int(a), Int((a - Double(Int(a))) * 60))
    }
}

struct CatalogObject: Identifiable {
    let name: String
    let type: String
    let raDeg: Double
    let decDeg: Double
    let mag: Double
    var id: String { name }
}

/// Bright-object catalog (Messier highlights + bright NGC/stars).
/// RA hours, Dec degrees, J2000.
enum Catalog {
    static let objects: [CatalogObject] = raw.map {
        CatalogObject(name: $0.0, type: $0.1, raDeg: $0.2 * 15, decDeg: $0.3, mag: $0.4)
    }
    private static let raw: [(String, String, Double, Double, Double)] = [
        ("M31 Andromeda Galaxy", "Galaxy", 0.712, 41.27, 3.4),
        ("M33 Triangulum Galaxy", "Galaxy", 1.564, 30.66, 5.7),
        ("M45 Pleiades", "Open cluster", 3.783, 24.12, 1.6),
        ("M42 Orion Nebula", "Nebula", 5.588, -5.39, 4.0),
        ("M43 De Mairan's Nebula", "Nebula", 5.596, -5.27, 9.0),
        ("M78", "Nebula", 5.776, 0.08, 8.3),
        ("M1 Crab Nebula", "Supernova remnant", 5.575, 22.01, 8.4),
        ("M35", "Open cluster", 6.148, 24.33, 5.3),
        ("M36", "Open cluster", 5.602, 34.14, 6.3),
        ("M37", "Open cluster", 5.871, 32.55, 5.9),
        ("M38", "Open cluster", 5.478, 35.85, 7.4),
        ("M41", "Open cluster", 6.767, -20.75, 4.5),
        ("M44 Beehive", "Open cluster", 8.670, 19.98, 3.7),
        ("M67", "Open cluster", 8.855, 11.82, 6.9),
        ("M81 Bode's Galaxy", "Galaxy", 9.926, 69.07, 6.9),
        ("M82 Cigar Galaxy", "Galaxy", 9.931, 69.68, 8.4),
        ("M65", "Galaxy", 11.315, 13.09, 9.3),
        ("M66", "Galaxy", 11.337, 12.99, 8.9),
        ("M95", "Galaxy", 10.732, 11.70, 9.7),
        ("M96", "Galaxy", 10.777, 11.82, 9.2),
        ("M105", "Galaxy", 10.797, 12.58, 9.3),
        ("M51 Whirlpool Galaxy", "Galaxy", 13.498, 47.20, 8.4),
        ("M101 Pinwheel Galaxy", "Galaxy", 14.054, 54.35, 7.9),
        ("M104 Sombrero Galaxy", "Galaxy", 12.667, -11.62, 8.0),
        ("M64 Black Eye Galaxy", "Galaxy", 12.945, 21.68, 8.5),
        ("M63 Sunflower Galaxy", "Galaxy", 13.264, 42.03, 8.6),
        ("M94", "Galaxy", 12.845, 41.12, 8.2),
        ("M106", "Galaxy", 12.316, 47.30, 8.4),
        ("M3", "Globular cluster", 13.703, 28.38, 6.2),
        ("M5", "Globular cluster", 15.309, 2.08, 5.6),
        ("M13 Great Hercules Cluster", "Globular cluster", 16.695, 36.46, 5.8),
        ("M92", "Globular cluster", 17.285, 43.14, 6.4),
        ("M57 Ring Nebula", "Planetary nebula", 18.893, 33.03, 8.8),
        ("M27 Dumbbell Nebula", "Planetary nebula", 19.993, 22.72, 7.5),
        ("M11 Wild Duck Cluster", "Open cluster", 18.851, -6.27, 6.3),
        ("M8 Lagoon Nebula", "Nebula", 18.061, -24.38, 6.0),
        ("M20 Trifid Nebula", "Nebula", 18.045, -23.03, 6.3),
        ("M17 Omega Nebula", "Nebula", 18.346, -16.17, 6.0),
        ("M16 Eagle Nebula", "Nebula", 18.314, -13.81, 6.4),
        ("M22", "Globular cluster", 18.606, -23.90, 5.1),
        ("M15", "Globular cluster", 21.500, 12.17, 6.2),
        ("M2", "Globular cluster", 21.560, -0.82, 6.5),
        ("M34", "Open cluster", 2.702, 42.75, 5.5),
        ("M52", "Open cluster", 23.403, 61.59, 7.3),
        ("NGC 869 Double Cluster", "Open cluster", 2.317, 57.13, 5.3),
        ("NGC 884 Double Cluster", "Open cluster", 2.371, 57.14, 6.1),
        ("NGC 7000 North America Nebula", "Nebula", 20.971, 44.53, 4.0),
        ("NGC 7293 Helix Nebula", "Planetary nebula", 22.496, -20.84, 7.6),
        ("NGC 253 Sculptor Galaxy", "Galaxy", 0.792, -25.29, 7.1),
        ("NGC 891", "Galaxy", 2.376, 42.35, 10.0),
        ("NGC 4565 Needle Galaxy", "Galaxy", 12.604, 25.99, 9.6),
        ("NGC 6888 Crescent Nebula", "Nebula", 20.201, 38.35, 7.4),
        ("NGC 6960 Veil Nebula W", "Supernova remnant", 20.761, 30.71, 7.0),
        ("NGC 7789 Caroline's Rose", "Open cluster", 23.950, 56.72, 6.7),
        ("Polaris", "Star", 2.530, 89.26, 2.0),
        ("Vega", "Star", 18.616, 38.78, 0.0),
        ("Deneb", "Star", 20.690, 45.28, 1.3),
        ("Altair", "Star", 19.846, 8.87, 0.8),
        ("Arcturus", "Star", 14.261, 19.18, -0.1),
        ("Capella", "Star", 5.278, 45.99, 0.1),
        ("Aldebaran", "Star", 4.599, 16.51, 0.9),
        ("Betelgeuse", "Star", 5.919, 7.41, 0.5),
        ("Rigel", "Star", 5.242, -8.20, 0.1),
        ("Sirius", "Star", 6.752, -16.72, -1.5),
        ("Procyon", "Star", 7.655, 5.22, 0.3),
        ("Pollux", "Star", 7.755, 28.03, 1.1),
        ("Regulus", "Star", 10.139, 11.97, 1.4),
        ("Spica", "Star", 13.420, -11.16, 1.0),
        ("Antares", "Star", 16.490, -26.43, 1.1),
        ("Dubhe", "Star", 11.062, 61.75, 1.8),
        ("Alpheratz", "Star", 0.139, 29.09, 2.1),
        ("Albireo", "Double star", 19.512, 27.96, 3.2),
    ]
}

/// Approximate planet RA/Dec (Keplerian elements, J2000 + rates
/// per century; arcminute-class, finder accuracy).
enum Planets {
    // name, a(AU), e, I, L, long.peri, long.node, rates...
    private static let el: [(String, [Double], [Double])] = [
        ("Mercury", [0.38709927,0.20563593,7.00497902,252.25032350,77.45779628,48.33076593],
                    [0.00000037,0.00001906,-0.00594749,149472.67411175,0.16047689,-0.12534081]),
        ("Venus", [0.72333566,0.00677672,3.39467605,181.97909950,131.60246718,76.67984255],
                  [0.00000390,-0.00004107,-0.00078890,58517.81538729,0.00268329,-0.27769418]),
        ("Mars", [1.52371034,0.09339410,1.84969142,-4.55343205,-23.94362959,49.55953891],
                 [0.00001847,0.00007882,-0.00813131,19140.30268499,0.44441088,-0.29257343]),
        ("Jupiter", [5.20288700,0.04838624,1.30439695,34.39644051,14.72847983,100.47390909],
                    [-0.00011607,-0.00013253,-0.00183714,3034.74612775,0.21252668,0.20469106]),
        ("Saturn", [9.53667594,0.05386179,2.48599187,49.95424423,92.59887831,113.66242448],
                   [-0.00125060,-0.00050991,0.00193609,1222.49362201,-0.41897216,-0.28867794]),
        ("Uranus", [19.18916464,0.04725744,0.77263783,313.23810451,170.95427630,74.01692503],
                   [-0.00196176,-0.00004397,-0.00242939,428.48202785,0.40805281,0.04240589]),
        ("Neptune", [30.06992276,0.00859048,1.77004347,-55.12002969,44.96476227,131.78422574],
                    [0.00026291,0.00005105,0.00035372,218.45945325,-0.32241464,-0.00508664]),
    ]
    private static let earth: ([Double],[Double]) =
        ([1.00000261,0.01671123,-0.00001531,100.46457166,102.93768193,0],
         [0.00000562,-0.00004392,-0.01294668,35999.37244981,0.32327364,0])

    static func objects(now: Date) -> [CatalogObject] {
        let jd = now.timeIntervalSince1970 / 86400.0 + 2440587.5
        let t = (jd - 2451545.0) / 36525.0
        let e = helio(earth.0, earth.1, t)
        return el.map { name, base, rate in
            let p = helio(base, rate, t)
            let x = p.0 - e.0, y = p.1 - e.1, z = p.2 - e.2
            let eps = 23.43928 * .pi / 180
            let ye = y * cos(eps) - z * sin(eps)
            let ze = y * sin(eps) + z * cos(eps)
            var ra = atan2(ye, x) * 180 / .pi
            if ra < 0 { ra += 360 }
            let dec = atan2(ze, sqrt(x*x + ye*ye)) * 180 / .pi
            return CatalogObject(name: name, type: "Planet",
                                 raDeg: ra, decDeg: dec, mag: 0)
        }
    }

    private static func helio(_ b: [Double], _ r: [Double], _ t: Double)
        -> (Double, Double, Double) {
        let a = b[0] + r[0]*t, e = b[1] + r[1]*t
        let inc = (b[2] + r[2]*t) * .pi / 180
        let L = (b[3] + r[3]*t) * .pi / 180
        let peri = (b[4] + r[4]*t) * .pi / 180
        let node = (b[5] + r[5]*t) * .pi / 180
        let w = peri - node
        var M = L - peri
        M = M.truncatingRemainder(dividingBy: 2 * .pi)
        var E = M + e * sin(M)
        for _ in 0..<8 { E = E - (E - e * sin(E) - M) / (1 - e * cos(E)) }
        let xp = a * (cos(E) - e), yp = a * sqrt(1 - e*e) * sin(E)
        let cw = cos(w), sw = sin(w), cn = cos(node), sn = sin(node)
        let ci = cos(inc), si = sin(inc)
        return ((cw*cn - sw*sn*ci) * xp + (-sw*cn - cw*sn*ci) * yp,
                (cw*sn + sw*cn*ci) * xp + (-sw*sn + cw*cn*ci) * yp,
                (sw*si) * xp + (cw*si) * yp)
    }
}
