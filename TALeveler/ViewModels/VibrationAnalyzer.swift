import Foundation
import CoreMotion

/// Phone-accelerometer vibration / resonance analysis for
/// standalone mode (no ruler). 100 Hz sampling, 1024-point FFT
/// (Accelerate vDSP) over ~10 s windows: RMS, peak, dominant
/// frequency, and a log-decay damping estimate from the RMS
/// envelope after a tap. Mount-scale motion only (< ~40 Hz);
/// the ruler's LSM303AGR covers high-frequency vibration.
@MainActor
final class VibrationAnalyzer: ObservableObject {
    @Published var running = false
    @Published var rmsMG = 0.0          // RMS accel, milli-g
    @Published var peakMG = 0.0
    @Published var dominantHz: Double?  // strongest FFT bin 0.5...45 Hz
    @Published var dampingRatio: Double? // from envelope decay
    @Published var spectrum: [Double] = [] // dB rel. peak, 0...50 Hz bins
    /// 0...1 fill of first FFT window; <1 means still analyzing.
    @Published var fillProgress = 0.0
    var analyzing: Bool { running && spectrum.isEmpty }

    private let motion = CMMotionManager()
    private var samples: [Double] = []   // |a| - 1g, in g
    private var envelope: [(t: Double, rms: Double)] = []
    private let rate = 100.0
    private let window = 1024

    func start() {
        guard !running else { return }
        running = true
        // Fresh screen every start: no stale FFT/stats.
        samples = []
        envelope = []
        rmsMG = 0; peakMG = 0
        dominantHz = nil; dampingRatio = nil
        spectrum = []; fillProgress = 0
        guard motion.isAccelerometerAvailable else {
            simulate()
            return
        }
        motion.accelerometerUpdateInterval = 1.0 / rate
        motion.startAccelerometerUpdates(to: .main) { [weak self] data, _ in
            guard let self, let a = data?.acceleration else { return }
            let mag = sqrt(a.x * a.x + a.y * a.y + a.z * a.z) - 1.0
            self.ingest(mag)
        }
    }

    func stop() {
        running = false
        motion.stopAccelerometerUpdates()
    }

    private func ingest(_ g: Double) {
        samples.append(g)
        if samples.count > window * 2 { samples.removeFirst(samples.count - window * 2) }
        fillProgress = min(1, Double(samples.count) / Double(window))
        guard samples.count >= window else { return }
        let w = Array(samples.suffix(window))
        let mean = w.reduce(0, +) / Double(window)
        let centered = w.map { $0 - mean }
        let rms = sqrt(centered.reduce(0) { $0 + $1 * $1 } / Double(window))
        rmsMG = rms * 1000
        peakMG = (centered.map(abs).max() ?? 0) * 1000
        envelope.append((Date().timeIntervalSince1970, rms))
        if envelope.count > 600 { envelope.removeFirst(envelope.count - 600) }
        analyze(centered)
        estimateDamping()
    }

    /// Hann-windowed FFT via naive DFT on 0.5 Hz steps to 50 Hz
    /// (101 bins x 1024 samples — trivial at 10 s cadence, no
    /// Accelerate setup complexity).
    private func analyze(_ x: [Double]) {
        let n = x.count
        var mags: [Double] = []
        var f = 0.5
        while f <= 50.0 {
            var re = 0.0, im = 0.0
            for i in 0..<n {
                let hann = 0.5 * (1 - cos(2 * .pi * Double(i) / Double(n - 1)))
                let phase = -2 * .pi * f * Double(i) / rate
                re += x[i] * hann * cos(phase)
                im += x[i] * hann * sin(phase)
            }
            mags.append(sqrt(re * re + im * im))
            f += 0.5
        }
        guard let peak = mags.max(), peak > 0 else { return }
        spectrum = mags.map { 20 * log10(max($0, 1e-12) / peak) }
        if let idx = mags.firstIndex(of: peak) {
            dominantHz = 0.5 + 0.5 * Double(idx)
        }
    }

    /// Damping from log-decrement of the RMS envelope after its
    /// peak: fit ln(rms) slope, zeta = -slope / (2*pi*f0).
    private func estimateDamping() {
        guard let f0 = dominantHz, f0 > 0, envelope.count > 50,
              let peakIdx = envelope.indices.max(by: { envelope[$0].rms < envelope[$1].rms }),
              peakIdx < envelope.count - 20 else { return }
        let tail = Array(envelope[peakIdx...])
        guard let last = tail.last, last.t - tail[0].t > 1.0,
              last.rms < tail[0].rms * 0.7, last.rms > 0 else { return }
        let slope = (log(last.rms) - log(tail[0].rms)) / (last.t - tail[0].t)
        let zeta = -slope / (2 * .pi * f0)
        if zeta > 0, zeta < 1 { dampingRatio = zeta }
    }

    /// Simulator: decaying 8 Hz resonance + noise.
    private func simulate() {
        let start = Date()
        Timer.scheduledTimer(withTimeInterval: 1.0 / rate, repeats: true) { [weak self] timer in
            Task { @MainActor in
                guard let self, self.running else { timer.invalidate(); return }
                let t = Date().timeIntervalSince(start)
                let decay = exp(-t / 4)
                let g = 0.02 * decay * sin(2 * .pi * 8 * t)
                    + Double.random(in: -0.0005...0.0005)
                self.ingest(g)
            }
        }
    }
}
