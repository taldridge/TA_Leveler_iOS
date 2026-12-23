import SwiftUI

/// Simulated 19-LED ring (12 outer + 6 inner + center) mirroring the
/// ruler display, low-intensity red. Shared by phone-only and ruler
/// modes; the caller decides which LEDs are lit.
struct LEDRingView: View {
    var outerOn: Set<Int> = []
    var innerOn: Set<Int> = []
    var centerOn = false
    /// Per-LED brightness 0...1 (index 0-11 outer, 12-17 inner,
    /// 18 center). When set, overrides the on/off sets — used for
    /// the level bubble's log-scale fade.
    var brightness: [Double]? = nil
    /// Analog pointer bearing in radians (0 = top/N, clockwise),
    /// drawn as a smooth red needle between the dots. Compass mode.
    var pointerRadians: Double? = nil
    /// Magnetic-north hash bearing in radians (0 = top/N rel. to
    /// device), drawn as a short radial tick outside the outer ring.
    var declinationHashRadians: Double? = nil
    /// Analog level bubble: (x, y) in ring units (outer ring = 1,
    /// y up), radius in same units. Drawn as a translucent red
    /// disc; LED brightness should be computed from bubble
    /// coverage of each LED.
    var bubble: (x: Double, y: Double, radius: Double)? = nil
    var showNorthMarker = true

    private let red = Color(red: 0.55, green: 0.02, blue: 0.02)
    private let redDim = Color(red: 0.16, green: 0.01, blue: 0.01)

    var body: some View {
        GeometryReader { geo in
            let side = min(geo.size.width, geo.size.height)
            let c = side / 2
            ZStack {
                if showNorthMarker {
                    Text("N")
                        .font(.system(size: side * 0.055, weight: .semibold, design: .monospaced))
                        .foregroundStyle(red)
                        .position(x: c, y: side * 0.035)
                }
                ForEach(0..<12, id: \.self) { i in
                    led(level: level(i, on: outerOn.contains(i)), size: side * 0.073)
                        .position(x: c + side * 0.42 * sin(angle(i, 12)),
                                  y: c - side * 0.42 * cos(angle(i, 12)))
                }
                ForEach(0..<6, id: \.self) { i in
                    led(level: level(12 + i, on: innerOn.contains(i)), size: side * 0.06)
                        .position(x: c + side * 0.24 * sin(angle(i, 6)),
                                  y: c - side * 0.24 * cos(angle(i, 6)))
                }
                if let bubble {
                    Circle()
                        .fill(red.opacity(0.22))
                        .overlay(Circle().stroke(red.opacity(0.7), lineWidth: 1.5))
                        .frame(width: side * 0.84 * bubble.radius * 2,
                               height: side * 0.84 * bubble.radius * 2)
                        .position(x: c + side * 0.42 * bubble.x,
                                  y: c - side * 0.42 * bubble.y)
                        .animation(.easeOut(duration: 0.12), value: bubble.x)
                        .animation(.easeOut(duration: 0.12), value: bubble.y)
                }
                if let declinationHashRadians {
                    Capsule()
                        .fill(red)
                        .frame(width: side * 0.014, height: side * 0.055)
                        .position(x: c + side * 0.485 * sin(declinationHashRadians),
                                  y: c - side * 0.485 * cos(declinationHashRadians))
                        .rotationEffect(.radians(declinationHashRadians))
                        .animation(.easeOut(duration: 0.2), value: declinationHashRadians)
                }
                if let pointerRadians {
                    // Needle pivots at ring center: capsule in a
                    // full-size frame, top-aligned, rotated about
                    // the frame center.
                    Capsule()
                        .fill(red)
                        .frame(width: side * 0.012, height: side * 0.42)
                        .shadow(color: red, radius: 6)
                        .frame(width: side, height: side, alignment: .top)
                        .padding(.top, side * 0.08)
                        .rotationEffect(.radians(pointerRadians))
                        .position(x: c, y: c)
                        .animation(.easeOut(duration: 0.2), value: pointerRadians)
                }
                led(level: level(18, on: centerOn), size: side * 0.067)
                    .position(x: c, y: c)
            }
            .frame(width: side, height: side)
            .position(x: geo.size.width / 2, y: geo.size.height / 2)
        }
        .aspectRatio(1, contentMode: .fit)
    }

    private func level(_ idx: Int, on: Bool) -> Double {
        if let brightness, idx < brightness.count {
            return min(max(brightness[idx], 0), 1)
        }
        return on ? 1 : 0
    }

    private func led(level: Double, size: CGFloat) -> some View {
        Circle()
            .fill(Color(red: 0.16 + 0.39 * level,
                        green: 0.01 + 0.01 * level,
                        blue: 0.01 + 0.01 * level))
            .frame(width: size, height: size)
            .shadow(color: red.opacity(level), radius: 8 * level)
            .animation(.easeOut(duration: 0.15), value: level)
    }

    private func angle(_ i: Int, _ n: Int) -> Double {
        Double(i) / Double(n) * 2 * .pi
    }

    /// Index of the LED nearest a bearing in radians (0 = top/N,
    /// clockwise positive), for a ring of n LEDs.
    static func nearestIndex(bearingRadians rad: Double, count n: Int) -> Int {
        let step = 2 * Double.pi / Double(n)
        var idx = Int((rad / step).rounded()) % n
        if idx < 0 { idx += n }
        return idx
    }
}
