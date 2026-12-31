import AVFAudio

@MainActor
final class DrumAudio {
    private let engine = AVAudioEngine()
    private let players = (0..<12).map { _ in AVAudioPlayerNode() }
    private var next = 0
    private let bass = sound(.bayan)
    private let treble = sound(.dayan)

    init() {
        guard let bass else { return }
        for player in players {
            engine.attach(player)
            engine.connect(player, to: engine.mainMixerNode, format: bass.format)
        }
    }

    func start() throws {
        guard bass != nil, treble != nil else { throw AudioError.bufferSetup }
        guard !engine.isRunning else { return }
        try engine.start()
        for player in players { player.play() }
    }

    func play(_ strike: Strike) throws {
        try start()
        guard let buffer = strike.drum == .bayan ? bass : treble else { throw AudioError.bufferSetup }
        let player = players[next]
        next = (next + 1) % players.count
        player.volume = strike.velocity
        player.scheduleBuffer(buffer, at: nil, options: .interrupts)
    }

    func stop() {
        for player in players { player.stop() }
        engine.stop()
    }

    static func sound(_ drum: Drum) -> AVAudioPCMBuffer? {
        guard let format = AVAudioFormat(standardFormatWithSampleRate: 48_000, channels: 1),
              let buffer = AVAudioPCMBuffer(pcmFormat: format, frameCapacity: 36_000),
              let samples = buffer.floatChannelData?[0] else { return nil }
        buffer.frameLength = buffer.frameCapacity
        let bass = drum == .bayan
        let frequency = bass ? 108.0 : 294.0
        for index in 0..<Int(buffer.frameLength) {
            let t = Double(index) / format.sampleRate
            let bend = (bass ? 1.2 : 0.35) * (1 - exp(-60 * t))
            let phase = 2 * Double.pi * (frequency * t + bend)
            let body = sin(phase) * exp(-9 * t)
            let ring = sin(phase * 2.01) * exp(-13 * t) * (bass ? 0.32 : 0.72)
            let attack = (sin(phase * 3.05) + sin(phase * 5.21)) * exp(-85 * t)
            samples[index] = Float(0.21 * (body + ring + 0.36 * attack))
        }
        return buffer
    }

    private enum AudioError: LocalizedError {
        case bufferSetup

        var errorDescription: String? { "Could not prepare drum audio." }
    }
}
