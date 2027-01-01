import AVFAudio

@MainActor
final class DrumAudio {
    private let engine = AVAudioEngine()
    private let players = (0..<12).map { _ in AVAudioPlayerNode() }
    private var next = 0
    private var active: [AVAudioPlayerNode: Drum] = [:]
    private var fades: [AVAudioPlayerNode: Task<Void, Never>] = [:]
    private var damped: Set<Drum> = []
    private var sounds: [DrumKit: [Drum: [AVAudioPCMBuffer]]] = [:]
    var kit: DrumKit = .tabla
    private var variation: [Drum: Int] = [:]

    init() {
        for kit in DrumKit.allCases {
            for drum in [Drum.bayan, .dayan] {
                let buffers = (0..<3).compactMap { Self.sound(kit.name(drum), variation: $0) }
                if buffers.count == 3 { sounds[kit, default: [:]][drum] = buffers }
            }
        }
        guard let format = sounds.values.compactMap({ $0[.bayan]?.first?.format }).first else { return }
        for player in players {
            engine.attach(player)
            engine.connect(player, to: engine.mainMixerNode, format: format)
        }
    }

    func start() throws {
        guard sounds[kit]?.count == 2 else { throw AudioError.bufferSetup }
        guard !engine.isRunning else { return }
        try engine.start()
        for player in players { player.play() }
    }

    func play(_ strike: Strike) throws {
        try start()
        let buffer = try nextSound(strike)
        let player = players[next]
        next = (next + 1) % players.count
        fades.removeValue(forKey: player)?.cancel()
        active[player] = strike.drum
        player.pan = strike.drum == .bayan ? -0.18 : 0.18
        player.volume = strike.velocity
        player.scheduleBuffer(buffer, at: nil, options: .interrupts)
        if damped.contains(strike.drum) { fade(player, after: 35) }
    }

    func setDamped(_ drum: Drum, _ held: Bool) {
        guard held else {
            damped.remove(drum)
            return
        }
        guard damped.insert(drum).inserted else { return }
        for (player, side) in active where side == drum && fades[player] == nil {
            fade(player, after: 0)
        }
    }

    private func fade(_ player: AVAudioPlayerNode, after milliseconds: Int) {
        let volume = player.volume
        fades[player] = Task {
            if milliseconds > 0 { try? await Task.sleep(for: .milliseconds(milliseconds)) }
            for step in (0..<10).reversed() {
                guard !Task.isCancelled else { return }
                let gain = Float(step) / 10
                player.volume = volume * gain * gain
                try? await Task.sleep(for: .milliseconds(3))
            }
        }
    }

    func stop() {
        for task in fades.values { task.cancel() }
        fades.removeAll()
        active.removeAll()
        damped.removeAll()
        for player in players { player.stop() }
        engine.stop()
    }

    func nextSound(_ strike: Strike) throws -> AVAudioPCMBuffer {
        let drum = strike.drum
        guard let buffers = sounds[kit]?[drum] else { throw AudioError.bufferSetup }
        if kit == .mridangam {
            if strike.velocity < 0.5 { return buffers[0] }
            if strike.velocity < 0.8 { return buffers[1] }
            return buffers[2]
        }
        let index = variation[drum, default: 0]
        variation[drum] = (index + 1) % buffers.count
        return buffers[index]
    }

    private static func sound(_ head: String, variation: Int) -> AVAudioPCMBuffer? {
        let bundle = Bundle.main.bundleURL.pathExtension == "app" ? Bundle.main : Bundle.module
        let name = head.lowercased() + String(variation)
        guard let url = bundle.url(forResource: name, withExtension: "wav"),
              let file = try? AVAudioFile(forReading: url),
              file.length > 0, file.length <= 144_000,
              file.processingFormat.sampleRate == 48_000, file.processingFormat.channelCount == 1,
              let buffer = AVAudioPCMBuffer(pcmFormat: file.processingFormat,
                                            frameCapacity: AVAudioFrameCount(file.length)) else { return nil }
        do {
            try file.read(into: buffer)
            return buffer
        } catch {
            return nil
        }
    }

    private enum AudioError: LocalizedError {
        case bufferSetup

        var errorDescription: String? { "Could not prepare drum audio." }
    }
}
