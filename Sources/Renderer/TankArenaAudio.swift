import AVFoundation
import Foundation

/// Original synthesized effects; voices have real gain, pan, and a bounded lifetime.
@MainActor
final class TankArenaAudio {
    enum Cue: CaseIterable { case shot, impact, explosion, pickup, ready, mine }
    private var clips: [Cue: Data] = [:]
    private var voices: [AVAudioPlayer] = []

    init() {
        for cue in Cue.allCases { clips[cue] = Self.makeClip(cue) }
    }

    func play(_ cue: Cue, position: TankArenaVector2? = nil, listener: TankArenaVector2? = nil) {
        let volume = TankArenaRuntimeSettings.shared.effectsVolume
        guard volume > 0, let data = clips[cue] else { return }
        voices.removeAll { !$0.isPlaying }
        if voices.count >= 18 { voices.removeFirst().stop() }
        guard let voice = try? AVAudioPlayer(data: data) else { return }
        var gain = 1.0
        if let position, let listener {
            let offset = position - listener
            gain = max(0, 1 - offset.length / 18)
            voice.pan = Float(max(-1, min(1, offset.x / 9)))
        }
        guard gain > 0.01 else { return }
        voice.volume = Float(volume * gain * (cue == .explosion ? 0.9 : 0.65))
        voice.prepareToPlay()
        voice.play()
        voices.append(voice)
    }

    func stop() { voices.forEach { $0.stop() }; voices.removeAll() }

    private static func makeClip(_ cue: Cue) -> Data {
        let sampleRate = 22_050
        let duration: Double
        switch cue {
        case .shot: duration = 0.30
        case .impact: duration = 0.20
        case .explosion: duration = 0.85
        case .pickup: duration = 0.28
        case .ready: duration = 0.12
        case .mine: duration = 0.15
        }
        let count = Int(duration * Double(sampleRate))
        var pcm = Data(capacity: count * 2)
        var seed: UInt64 = 0xA1C0
        var filtered = 0.0
        for i in 0..<count {
            let t = Double(i) / Double(sampleRate)
            seed = seed &* 6_364_136_223_846_793_005 &+ 1
            let noise = Double(seed >> 33) / Double(UInt32.max >> 1) * 2 - 1
            filtered += (noise - filtered) * 0.15
            let attack = min(1, t * 900)
            let signal: Double
            switch cue {
            case .shot:
                signal = (sin(2 * .pi * (95 * t - 75 * t * t)) * 0.7 + filtered * 1.6 + noise * exp(-t * 85) * 0.6) * exp(-t * 15)
            case .impact:
                signal = (noise * 0.5 + sin(t * 2 * .pi * 620) * 0.25) * exp(-t * 28)
            case .explosion:
                signal = (filtered * 2 + sin(t * 2 * .pi * 47) * 0.45) * exp(-t * 5)
            case .pickup:
                let frequency = t < 0.10 ? 660.0 : (t < 0.19 ? 880.0 : 1320.0)
                signal = sin(2 * .pi * frequency * t) * 0.28 * exp(-t * 4)
            case .ready:
                signal = (sin(t * 2 * .pi * 980) * 0.16 + noise * exp(-t * 140) * 0.2) * exp(-t * 28)
            case .mine:
                signal = (sin(t * 2 * .pi * 340) * 0.25 + filtered * 0.5) * exp(-t * 24)
            }
            var sample = Int16(max(-1, min(1, signal * attack)) * 28_000).littleEndian
            withUnsafeBytes(of: &sample) { pcm.append(contentsOf: $0) }
        }
        var data = Data()
        func text(_ string: String) { data.append(contentsOf: string.utf8) }
        func u32(_ value: UInt32) { var value = value.littleEndian; withUnsafeBytes(of: &value) { data.append(contentsOf: $0) } }
        func u16(_ value: UInt16) { var value = value.littleEndian; withUnsafeBytes(of: &value) { data.append(contentsOf: $0) } }
        text("RIFF"); u32(UInt32(36 + pcm.count)); text("WAVEfmt "); u32(16)
        u16(1); u16(1); u32(UInt32(sampleRate)); u32(UInt32(sampleRate * 2)); u16(2); u16(16)
        text("data"); u32(UInt32(pcm.count)); data.append(pcm)
        return data
    }
}
