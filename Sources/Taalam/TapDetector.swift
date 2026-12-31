import Foundation
import simd

enum Drum {
    case bayan, dayan

    var name: String { self == .bayan ? "Bayan" : "Dayan" }
    var opposite: Drum { self == .bayan ? .dayan : .bayan }
}

struct Strike {
    let drum: Drum
    let velocity: Float
}

struct TapDetector {
    private var baseline: SIMD3<Double>?
    private var lastTime = -Double.infinity
    private var onset = -Double.infinity
    private var peak = 0.0
    private var lateral = 0.0

    mutating func read(_ sample: SIMD3<Double>, at time: Double, threshold: Double) -> Strike? {
        defer { lastTime = time }
        guard let baseline, time - lastTime < 0.05 else {
            self.baseline = sample
            peak = 0
            onset = -Double.infinity
            return nil
        }

        let delta = sample - baseline
        let magnitude = simd_length(delta)
        let elapsed = time - onset
        if peak == 0 {
            self.baseline = baseline + delta * 0.04
            guard elapsed >= 0.065, magnitude >= threshold else { return nil }
            onset = time
            peak = magnitude
            lateral = delta.x
            return nil
        }

        // Favor the first sideways impulse over the vibration that follows it.
        peak = max(peak, magnitude)
        lateral += delta.x * exp(-elapsed / 0.003)
        guard elapsed >= 0.008 else { return nil }
        defer { peak = 0 }
        guard abs(lateral) > 0.002 else { return nil }
        return Strike(drum: lateral < 0 ? .bayan : .dayan,
                      velocity: Float(min(1, 0.25 + peak * 5)))
    }
}
