import Foundation
import simd

enum DrumKit: String, CaseIterable {
    case tabla = "Tabla"
    case mridangam = "Mridangam"

    func name(_ drum: Drum) -> String {
        switch self {
        case .tabla: drum == .bayan ? "Bayan" : "Dayan"
        case .mridangam: drum == .bayan ? "Thoppi" : "Valanthalai"
        }
    }
}

enum Drum {
    case bayan, dayan

    var opposite: Drum { self == .bayan ? .dayan : .bayan }
}

struct Strike {
    let drum: Drum
    let velocity: Float
    var both = false

    func drums(swapped: Bool) -> [Drum] {
        both ? [.bayan, .dayan] : [swapped ? drum.opposite : drum]
    }
}

struct TapDetector {
    private(set) var magnitude = 0.0
    private var baseline: SIMD3<Double>?
    private var previous = SIMD3<Double>.zero
    private var lastTime = -Double.infinity
    private var lastImpact = -Double.infinity
    private var lastImpactPlanarStep = 0.0
    private var lastImpactDrum: Drum?
    private var lastPlayedDrum: Drum?
    private var lastPlayedTime = -Double.infinity
    private var repeated = false
    private var ignoreUntil = -Double.infinity
    private var pending: (strike: Strike, deadline: Double)?
    var pendingDeadline: Double? { pending?.deadline }
    private var peak = 0.0
    private var peakStep = 0.0
    private var peakPlanarStep = 0.0
    private var peakRise = SIMD3<Double>.zero
    private var peakFall = SIMD3<Double>.zero
    private var attackStart = SIMD3<Double>.zero
    private var lateralMotion = 0.0
    private var minimumY = 0.0
    private var leftAttack = 0.0
    private var rightAttack = 0.0

    private var impulse = SIMD3<Double>.zero
    private var recentLateralPeak = 0.0
    private var weight = 0.0

    // A rebound reverses sideways travel as the chassis rises. Count only downward attacks.
    private mutating func measureAttack(_ step: SIMD3<Double>) {
        minimumY = min(minimumY, step.y)
        let strength = min(step.z, -step.y * 2)
        leftAttack = max(leftAttack, min(-step.x, strength))
        rightAttack = max(rightAttack, min(step.x, strength))
    }

    private var combined: Bool {
        let weaker = min(leftAttack, rightAttack)
        return peakFall.z > -peakRise.z && minimumY <= -0.009
            && weaker >= 0.006 && weaker >= 0.25 * max(leftAttack, rightAttack)
    }

    mutating func suppressInput(at time: Double, commandKey: Bool = false) {
        pending = nil
        lastPlayedDrum = nil
        repeated = false
        weight = 0
        ignoreUntil = max(ignoreUntil, time + (commandKey ? 0.05 : 0.25))
    }

    mutating func takePending(at time: Double) -> Strike? {
        guard let pending, time >= pending.deadline else { return nil }
        self.pending = nil
        let strike = pending.strike
        let continuing = time - lastPlayedTime < 0.45
        lastPlayedTime = time

        // A clear change of side has matching onset and rise, then an opposite return swing.
        let clearSwing = abs(peakRise.x) >= 0.004 && impulse.x * peakRise.x > 0 && impulse.x * peakFall.x < 0
        let weakAttack = max(leftAttack, rightAttack) < 0.004 && peakRise.z - peakFall.z >= 0.001
        if continuing, repeated, let lastPlayedDrum, !strike.both, strike.drum != lastPlayedDrum,
           weakAttack, !clearSwing {
            // Correct one ambiguous reversal. A second stroke can switch sides immediately.
            repeated = false
            return Strike(drum: lastPlayedDrum, velocity: strike.velocity)
        }
        repeated = continuing && lastPlayedDrum == strike.drum && !strike.both
        lastPlayedDrum = strike.both ? nil : strike.drum
        return strike
    }

    mutating func read(_ sample: SIMD3<Double>, at time: Double, threshold: Double) -> Strike? {
        defer {
            lastTime = time
            previous = sample
        }
        guard let baseline, time - lastTime < 0.05 else {
            self.baseline = sample
            magnitude = 0
            pending = nil
            lastPlayedDrum = nil
            repeated = false
            weight = 0
            lateralMotion = 0
            leftAttack = 0
            rightAttack = 0
            recentLateralPeak = 0
            return nil
        }

        let delta = sample - baseline
        let step = sample - previous
        magnitude = simd_length(delta)
        let change = simd_length(step)
        let elapsed = time - lastImpact
        let ringing = elapsed < 0.25
        // At 800 Hz the previous sideways peak halves in about 43 ms.
        let lateral = abs(step.x)
        // Correlate sideways and vertical motion across the attack and its inverted rebound.
        lateralMotion = lateralMotion * 0.92 + step.x * (step.z - step.y)
        let onset = ringing ? lateral : change
        let minimumStep = ringing ? max(0.002, recentLateralPeak * 0.6) : 0.002
        recentLateralPeak = max(lateral, recentLateralPeak * 0.98)

        // Vertical vibration can persist into the next stroke and obscure its direction.
        let planarStep = hypot(step.x, step.y)
        let sharpness = ringing ? planarStep : change
        if weight == 0 {
            self.baseline = baseline + delta * 0.04
            if pending != nil {
                measureAttack(step)
                if combined { pending?.strike.both = true }
            }
            if let strike = takePending(at: time) { return strike }
            guard time >= ignoreUntil, elapsed >= 0.065, onset >= minimumStep else { return nil }
            peak = magnitude
            peakStep = sharpness
            peakPlanarStep = planarStep
            peakRise = step
            peakFall = step
            attackStart = previous
            minimumY = step.y
            leftAttack = 0
            rightAttack = 0
            measureAttack(step)
            impulse = step
            weight = 1
            return nil
        }

        // HID delivers reports in batches. Weight by sample order over ~15 ms at 800 Hz.
        measureAttack(step)
        weight *= 0.66
        impulse += step * weight
        if step.z > peakRise.z { peakRise = step }
        if step.z < peakFall.z { peakFall = step }
        peak = max(peak, magnitude)
        peakStep = max(peakStep, sharpness)
        peakPlanarStep = max(peakPlanarStep, planarStep)
        guard weight < 0.01 else { return nil }
        weight = 0
        guard peakStep >= (ringing ? 0.0075 : 0.006) else { return nil }

        // Two hands can reinforce the vertical attack while their sideways motion cancels.
        let crossing = delta.z > abs(delta.x) && peakRise.z > 0.015 && minimumY < -0.012
            && peakFall.y < -abs(peakFall.x) && peakFall.z > -0.5 * peakRise.z
            && peakFall.x * peakRise.x < 0 && abs(peakFall.x) > 0.003
        let attack = sample - attackStart
        let centered = peakRise.z >= 0.01 && -peakRise.y > 0.25 * peakRise.z
            && abs(peakRise.x) < 0.25 * peakRise.z && peakFall.z > -0.8 * peakRise.z
            && abs(attack.x) < 0.4 * attack.z
        let both = crossing || combined || centered

        // A previous stroke can move the chassis the other way just before the new impact.
        if ringing && peakRise.z >= 0.006 && abs(peakRise.x) >= 0.002 && -peakRise.y >= 0.12 * peakRise.z {
            impulse = peakRise
        }
        if abs(impulse.x) >= 0.002 {
            // Key presses had sideways motion but very little rearward travel.
            guard -impulse.y >= 0.12 * abs(impulse.z) else { return nil }
        }

        let right: Bool
        let weakOnset = peakRise.z < 0.006 && abs(impulse.x) < 0.002
        if (weakOnset || ringing) && abs(lateralMotion) > 0.00001 && abs(impulse.x) < 0.012 {
            right = lateralMotion > 0
        } else if abs(rightAttack - leftAttack) >= 0.004 {
            right = rightAttack > leftAttack
        } else if abs(impulse.x) >= 0.002 {
            right = impulse.x > 0
        } else if peakFall.z <= -0.006 && peakFall.y > 0 && abs(peakFall.x) >= 0.002 {
            // The return swing moves opposite the strike when the initial sideways motion is weak.
            right = peakFall.x < 0
        } else {
            right = -impulse.y > 0.08 * abs(impulse.z)
        }
        let drum: Drum = right ? .dayan : .bayan
        // Early, weaker same-side pulses are often chassis rebounds.
        guard elapsed >= 0.11 || drum != lastImpactDrum || peakPlanarStep >= lastImpactPlanarStep * 0.5 else { return nil }
        // Even a muted impact can ring louder than its onset at low sensitivity.
        if peak >= min(threshold, 0.018) {
            lateralMotion = 0
            lastImpact = time
            lastImpactPlanarStep = peakPlanarStep
            lastImpactDrum = drum
        }
        guard peak >= threshold else { return nil }
        // AppKit can deliver a keystroke after the sensor batch, especially for Return.
        let resemblesReturn = impulse.x >= 0.002 && -impulse.y < 0.5 * abs(impulse.z)
        let strike = Strike(drum: drum, velocity: Float(min(1, 0.25 + peak * 5)), both: both)
        pending = (strike, time + (resemblesReturn ? 0.012 : 0.008))
        return nil
    }
}
