import SwiftUI

/// Simulated 19-LED ring (12 outer + 6 inner + center) mirroring the
/// ruler display, low-intensity red. Shared by phone-only and ruler
/// modes; the caller decides which LEDs are lit.
struct LEDRingView: View {
    var outerOn: Set<Int> = []
    var innerOn: Set<Int> = []
    var centerOn = false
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
                    led(on: outerOn.contains(i), size: side * 0.073)
                        .position(x: c + side * 0.42 * sin(angle(i, 12)),
                                  y: c - side * 0.42 * cos(angle(i, 12)))
                }
                ForEach(0..<6, id: \.self) { i in
                    led(on: innerOn.contains(i), size: side * 0.06)
                        .position(x: c + side * 0.24 * sin(angle(i, 6)),
                                  y: c - side * 0.24 * cos(angle(i, 6)))
                }
                led(on: centerOn, size: side * 0.067)
                    .position(x: c, y: c)
            }
            .frame(width: side, height: side)
            .position(x: geo.size.width / 2, y: geo.size.height / 2)
        }
        .aspectRatio(1, contentMode: .fit)
    }

    private func led(on: Bool, size: CGFloat) -> some View {
        Circle()
            .fill(on ? red : redDim)
            .frame(width: size, height: size)
            .shadow(color: on ? red : .clear, radius: on ? 8 : 0)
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
