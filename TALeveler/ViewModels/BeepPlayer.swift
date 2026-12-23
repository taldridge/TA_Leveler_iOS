import AVFoundation
import Foundation

/// Short sine beeps for polar-alignment feedback. Generated, no
/// audio assets. Low volume, night-friendly.
@MainActor
final class BeepPlayer {
    static let shared = BeepPlayer()
    private let engine = AVAudioEngine()
    private var started = false

    func beep(frequency: Double = 880, duration: Double = 0.12) {
        let format = AVAudioFormat(standardFormatWithSampleRate: 44100, channels: 1)!
        let frames = AVAudioFrameCount(44100 * duration)
        guard let buffer = AVAudioPCMBuffer(pcmFormat: format, frameCapacity: frames) else { return }
        buffer.frameLength = frames
        let samples = buffer.floatChannelData![0]
        for i in 0..<Int(frames) {
            let t = Double(i) / 44100
            let envelope = sin(.pi * Double(i) / Double(frames))  // fade in/out
            samples[i] = Float(0.25 * envelope * sin(2 * .pi * frequency * t))
        }
        let player = AVAudioPlayerNode()
        engine.attach(player)
        engine.connect(player, to: engine.mainMixerNode, format: format)
        if !started {
            try? AVAudioSession.sharedInstance().setCategory(.playback, options: [.mixWithOthers])
            try? AVAudioSession.sharedInstance().setActive(true)
            try? engine.start()
            started = true
        }
        player.scheduleBuffer(buffer) { [weak self] in
            Task { @MainActor in self?.engine.detach(player) }
        }
        player.play()
    }

    /// Two rising tones: within final tolerance.
    func successTone() {
        beep(frequency: 880, duration: 0.12)
        Task {
            try? await Task.sleep(nanoseconds: 160_000_000)
            beep(frequency: 1320, duration: 0.20)
        }
    }
}
