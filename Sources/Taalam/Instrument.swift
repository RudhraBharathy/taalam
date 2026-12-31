import Foundation
import Observation

@MainActor @Observable
final class Instrument {
    private let audio = DrumAudio()
    @ObservationIgnored private var detector = TapDetector()
    private var sensor: Accelerometer?
    private(set) var ready = false
    private(set) var error: String?
    private(set) var hits: [Drum: Int] = [:]
    var sensitivity = 0.5
    var swap = false
    var listening: Bool { sensor != nil }

    func start() {
        guard !listening else { return }
        error = nil
        detector = TapDetector()
        do {
            try audio.start()
            sensor = try Accelerometer { [weak self] sample, time in
                guard let self else { return }
                if !ready { ready = true }
                let threshold = 0.048 * pow(0.14, sensitivity)
                if let strike = detector.read(sample, at: time, threshold: threshold) {
                    play(swap ? strike.drum.opposite : strike.drum, velocity: strike.velocity)
                }
            }
            hits = [:]
        } catch {
            stop()
            self.error = error.localizedDescription
        }
    }

    func checkStream() {
        guard let sensor else { return }
        if ProcessInfo.processInfo.systemUptime - (sensor.lastReport ?? 0) > 1 {
            stop()
            error = "No motion reports. Retry or click a drum to play."
        }
    }

    func play(_ drum: Drum, velocity: Float = 0.75) {
        do {
            try audio.play(Strike(drum: drum, velocity: velocity))
            hits[drum, default: 0] += 1
        } catch {
            stop()
            self.error = error.localizedDescription
        }
    }

    func stop() {
        sensor = nil
        ready = false
        audio.stop()
    }
}
