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
    private var previous = SIMD3<Double>.zero
    private var lastTime = -Double.infinity
    private var lastImpact = -Double.infinity
    private var ignoreUntil = -Double.infinity
    private var peak = 0.0
    private var peakStep = 0.0
    private var impulse = SIMD3<Double>.zero
    private var weight = 0.0

    mutating func suppressInput(at time: Double) {
        weight = 0
        ignoreUntil = time + 0.25
    }

    mutating func read(_ sample: SIMD3<Double>, at time: Double, threshold: Double) -> Strike? {
        defer {
            lastTime = time
            previous = sample
        }
        guard let baseline, time - lastTime < 0.05 else {
            self.baseline = sample
            weight = 0
            lastImpact = -Double.infinity
            return nil
        }

        let delta = sample - baseline
        let step = sample - previous
        let magnitude = simd_length(delta)
        let change = simd_length(step)
        let elapsed = time - lastImpact
        if weight == 0 {
            self.baseline = baseline + delta * 0.04
            // The chassis can keep vibrating for 250 ms. A new tap has a sharper onset.
            let minimumStep = elapsed < 0.25 ? 0.005 : 0.002
            guard time >= ignoreUntil, elapsed >= 0.10, change >= minimumStep else { return nil }
            peak = magnitude
            peakStep = change
            impulse = step
            weight = 1
            return nil
        }

        // HID delivers reports in batches. Weight by sample order over ~15 ms at 800 Hz.
        weight *= 0.66
        impulse += step * weight
        peak = max(peak, magnitude)
        peakStep = max(peakStep, change)
        guard weight < 0.01 else { return nil }
        weight = 0
        // Even a muted impact can ring louder than its onset at low sensitivity.
        if peak >= min(threshold, 0.018) { lastImpact = time }
        guard peak >= threshold, peakStep >= (elapsed < 0.25 ? 0.008 : 0.006) else { return nil }

        // Isolated key presses had sideways motion but very little rearward travel.
        let strongX = abs(impulse.x) >= 0.002
        if elapsed >= 0.25 && strongX && -impulse.y < 0.12 * abs(impulse.z) { return nil }
        // With weak lateral motion, right taps had a larger rearward impulse relative to vertical.
        let right = strongX
            ? impulse.x > 0
            : -impulse.y > 0.08 * abs(impulse.z)
        return Strike(drum: right ? .dayan : .bayan,
                      velocity: Float(min(1, 0.25 + peak * 5)))
    }
}
