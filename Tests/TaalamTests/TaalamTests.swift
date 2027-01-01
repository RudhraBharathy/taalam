import AppKit
import AVFAudio
import Testing
@testable import Taalam

private func replay(_ samples: [Double], threshold: Double = 0.018) -> [Strike] {
    var detector = TapDetector()
    return samples.enumerated().compactMap { index, x in
        detector.read(SIMD3(x - 0.02, 0.08, -0.99), at: Double(index) / 800, threshold: threshold)
    }
}

@Test func alternatingTapsWithBounce() {
    var samples = Array(repeating: 0.0, count: 800)
    for i in stride(from: 20, to: 800, by: 100) {
        samples[i] = i % 200 == 20 ? -0.045 : 0.2
        samples[i + 2] = -samples[i] / 2
        samples[i + 16] = -samples[i]
    }
    let strikes = replay(samples)
    #expect(strikes.map(\.drum) == [.bayan, .dayan, .bayan, .dayan, .bayan, .dayan, .bayan, .dayan])
    #expect(strikes.first?.velocity == 0.475)
    #expect(strikes.last?.velocity == 1)
}

@Test func fastStrokesCanAlternateOrRepeatWhileTheChassisRings() {
    var samples = Array(repeating: 0.0, count: 500)
    for (index, side) in [-1.0, 1, -1, -1, 1, 1].enumerated() {
        let start = 20 + index * 72
        samples[start] = side * 0.04
        samples[start + 1] = side * 0.07
        samples[start + 16] = -side * 0.02
    }
    #expect(replay(samples).map(\.drum) == [.bayan, .dayan, .bayan, .bayan, .dayan, .dayan])
}

@Test func repeatedTapsResistOneWeakReversalButAllowSwitches() {
    for sign in [-1.0, 1.0] {
        let first: Drum = sign < 0 ? .bayan : .dayan
        let clear = SIMD3(sign * 0.02, -0.015, 0.025)
        let opposite = SIMD3(-sign * 0.02, -0.015, 0.025)
        let weak = SIMD3(-sign * 0.003, -0.024, 0.003)
        for (third, expected) in [(weak, first), (opposite, first.opposite)] {
            var detector = TapDetector()
            let taps = [clear, clear, third, weak]
            let hits = (0..<800).compactMap { index in
                let sample = index % 200 == 20 ? taps[index / 200] : .zero
                return detector.read(sample, at: Double(index) / 800, threshold: 0.018)
            }
            #expect(hits.flatMap { $0.drums(swapped: false) } == [first, first, expected, first.opposite])
        }
    }
}

@Test func lateReboundDoesNotTriggerTheOtherDrum() {
    var samples = Array(repeating: 0.0, count: 280)
    samples[20] = -0.08
    samples[76] = 0.03
    for i in 0...10 {
        samples[130 + i] = Double(i) * 0.004
        samples[150 - i] = Double(i) * 0.004
    }
    samples[220] = 0.04
    #expect(replay(samples).map(\.drum) == [.bayan, .dayan])
}

@Test func weakEarlyReboundIsRejectedButSharpFastTapIsAccepted() {
    for (second, expected) in [(0.012, [Drum.dayan]), (0.03, [.dayan, .dayan])] {
        var detector = TapDetector()
        let hits = (0..<160).compactMap { index in
            let x = index == 20 ? 0.03 : (index == 84 ? second : 0)
            return detector.read(SIMD3(x, -x, x), at: Double(index) / 800, threshold: 0.018)
        }
        #expect(hits.map(\.drum) == expected)
    }
}

@Test func oppositeDirectionKeyboardPulseDoesNotPlayOtherDrum() {
    var detector = TapDetector()
    let hits = (0..<160).compactMap { index in
        let sample: SIMD3<Double> = switch index {
        case 20: SIMD3(-0.03, -0.03, 0.03)
        case 84: SIMD3(0.015, 0.01, -0.04)
        default: .zero
        }
        return detector.read(sample, at: Double(index) / 800, threshold: 0.018)
    }
    #expect(hits.map(\.drum) == [.bayan])
}

@Test func fastZDominantTapsRepeatOnSameSide() {
    for second in [92, 100] {
        var detector = TapDetector()
        let hits = (0..<170).compactMap { index in
            let sample = index == 20 || index == second ? SIMD3(0.02, -0.01, 0.05) : .zero
            return detector.read(sample, at: Double(index) / 800, threshold: 0.018)
        }
        #expect(hits.map(\.drum) == [.dayan, .dayan])
    }
}

@Test func earlyOppositeSideTapIsAccepted() {
    var detector = TapDetector()
    let hits = (0..<160).compactMap { index in
        let sample: SIMD3<Double> = switch index {
        case 20: SIMD3(-0.03, -0.03, 0.03)
        case 84: SIMD3(0.015, -0.01, 0.04)
        default: .zero
        }
        return detector.read(sample, at: Double(index) / 800, threshold: 0.018)
    }
    #expect(hits.map(\.drum) == [.bayan, .dayan])
}

@Test func newStrikeDirectionSurvivesOppositeChassisMotion() {
    for (side, drum) in [(-1.0, Drum.bayan), (1.0, Drum.dayan)] {
        var detector = TapDetector()
        let hits = (0..<220).compactMap { index in
            let sample: SIMD3<Double> = switch index {
            case 20: SIMD3(-0.03, -0.03, 0.03)
            case 120...124: SIMD3(-side * 0.003 * Double(index - 119), -0.006, 0.008)
            case 125...128: SIMD3(side * 0.012, -0.022, 0.046)
            default: .zero
            }
            return detector.read(sample, at: Double(index) / 800, threshold: 0.018)
        }
        #expect(hits.map(\.drum) == [.bayan, drum])
    }
}

@Test func reportGapDoesNotEraseRecentImpact() {
    var detector = TapDetector()
    var hits: [Strike] = []
    for index in 0..<40 {
        if let strike = detector.read(SIMD3(index == 20 ? 0.03 : 0, index == 20 ? -0.03 : 0, index == 20 ? 0.03 : 0),
                                      at: Double(index) / 800, threshold: 0.018) {
            hits.append(strike)
        }
    }
    for index in 0..<30 {
        let x = index == 1 ? 0.012 : 0
        if let strike = detector.read(SIMD3(x, -x, x), at: 0.11 + Double(index) / 800, threshold: 0.018) {
            hits.append(strike)
        }
    }
    #expect(hits.map(\.drum) == [.dayan])
}

@Test func weakLateralMotionInBatchedReports() {
    for (y, drum) in [(0.0, Drum.bayan), (-0.004, Drum.dayan)] {
        var detector = TapDetector()
        let hits = (0..<32).compactMap { index in
            let sample = index == 8 ? SIMD3(0.0001, y, 0.03) : .zero
            return detector.read(sample, at: Double(index / 8) * 0.01, threshold: 0.018)
        }
        #expect(hits.map(\.drum) == [drum])
    }
}

@Test func weakAttackUsesTheDirectionOfTheReturnSwing() {
    for (direction, drum) in [(1.0, Drum.bayan), (-1.0, Drum.dayan)] {
        var detector = TapDetector()
        let attack = SIMD3(0.0, drum == .bayan ? -0.004 : 0, 0.003)
        let swing = SIMD3(direction * 0.008, 0.005, -0.01)
        let hits = (0..<80).compactMap { index in
            let sample: SIMD3<Double> = switch index {
            case 8...12: attack * Double(index - 7)
            case 13...16: attack * 5
            case 17...20: attack * 5 + swing * Double(index - 16)
            default: .zero
            }
            return detector.read(sample, at: Double(index / 8) * 0.01, threshold: 0.018)
        }
        #expect(hits.map(\.drum) == [drum])
    }
}

@Test func slowReboundAndTrackpadPulseStaySilent() {
    var samples = Array(repeating: 0.0, count: 600)
    samples[20] = -0.08
    for i in 0...10 {
        samples[135 + i] = Double(i) * 0.007
        samples[155 - i] = Double(i) * 0.007
        samples[450 + i] = Double(i) * 0.005
        samples[470 - i] = Double(i) * 0.005
    }
    #expect(replay(samples).map(\.drum) == [.bayan])
}

@Test func keyboardImpactWithLittleRearwardMotion() {
    var detector = TapDetector()
    let hits = (0..<130).compactMap { index in
        let sample = [8, 88].contains(index) ? SIMD3(0.03, -0.001, 0.05) : .zero
        return detector.read(sample, at: Double(index) / 800, threshold: 0.018)
    }
    #expect(hits.isEmpty)
}

@Test func slowBumpDoesNotBlockFollowingTap() {
    var detector = TapDetector()
    let hits = (0..<100).compactMap { index in
        let x = index < 8 ? 0 : min(Double(index - 7) * 0.0025, 0.0325)
        let sample = index == 43 ? SIMD3(x + 0.05, -0.02, 0.05) : SIMD3(x, 0, 0)
        return detector.read(sample, at: Double(index) / 800, threshold: 0.018)
    }
    #expect(hits.map(\.drum) == [.dayan])
}

@Test func returnEventCanArriveAfterTheImpactWindow() {
    // Approximate the captured Return attack in two batches of sensor reports.
    let steps = [SIMD3(0.0025, -0.0007, 0.0034), SIMD3(0.0031, -0.001, 0.0045),
                 SIMD3(0.0037, -0.0014, 0.0056), SIMD3(0.0042, -0.0017, 0.0064),
                 SIMD3(0.0045, -0.002, 0.0069), SIMD3(0.0044, -0.0022, 0.0068)]
    for pressingReturn in [true, false] {
        var detector = TapDetector()
        var sample = SIMD3<Double>.zero
        let hits = (0..<320).compactMap { index in
            let time = Double(index / 8) * 0.01
            if (13...18).contains(index) { sample += steps[index - 13] }
            if index == 27 && pressingReturn { detector.suppressInput(at: 0.0364) }
            if index == 48 { sample = .zero }
            if index == 280 { sample = SIMD3(-0.04, -0.03, 0.04) }
            return detector.read(sample, at: time, threshold: 0.018)
        }
        #expect(hits.map(\.drum) == (pressingReturn ? [.bayan] : [.dayan, .bayan]))
    }
}

@Test func localInputCancelsPendingHitAndExtendsQuietTime() {
    var detector = TapDetector()
    let hits = (0..<400).compactMap { index in
        let time = Double(index) / 800
        if index == 15 || index == 100 { detector.suppressInput(at: time) }
        let x = [10, 50, 250, 330].contains(index) ? 0.05 : 0
        return detector.read(SIMD3(x, 0, 1), at: time, threshold: 0.018)
    }
    #expect(hits.map(\.drum) == [.dayan])
}

@Test func noiseAndSensitivity() {
    let samples = (0..<100).map { $0 == 25 ? 0.01 : 0.0 }
    #expect(replay(samples).isEmpty)
    #expect(replay(samples, threshold: 0.008).map(\.drum) == [.dayan])
    #expect(replay((0..<800).map { Double($0) / 8000 }).isEmpty)
}

@Test func twoHandedAttackPlaysBothOnceWithoutDoublingSingleTaps() {
    let left = SIMD3(-0.008, -0.004, 0.010)
    let right = SIMD3(0.010, -0.007, 0.015)
    for (step, drums) in [(left, [Drum.bayan]), (right, [.dayan]), (left + right, [.bayan, .dayan])] {
        var detector = TapDetector()
        let hits = (0..<100).compactMap { index in
            let sample = step * Double(min(5, max(0, index - 8)))
            return detector.read(sample, at: Double(index) / 800, threshold: 0.018)
        }
        #expect(hits.count == 1)
        #expect(hits.flatMap { $0.drums(swapped: false) } == drums)
        #expect(hits.flatMap { $0.drums(swapped: true) } == (drums.count == 2 ? drums : drums.map(\.opposite)))
    }
}

@Test func lateTypingCancelsEitherSideAndCombinedAttacks() {
    for x in [-0.02, 0, 0.02] {
        var detector = TapDetector()
        let hits = (0..<100).compactMap { index in
            let time = Double(index) / 800
            if index == 25 { detector.suppressInput(at: time) }
            let sample = index < 10 ? .zero : SIMD3(x, -0.014, 0.025)
            return detector.read(sample, at: time, threshold: 0.018)
        }
        #expect(hits.isEmpty)
    }
}

@Test func completedAttackCanFinishOnceBetweenSensorBatches() throws {
    var detector = TapDetector()
    for index in 0..<20 {
        let sample = index < 5 ? .zero : SIMD3(-0.02, -0.014, 0.025)
        #expect(detector.read(sample, at: Double(index) / 800, threshold: 0.018) == nil)
    }
    let deadline = try #require(detector.pendingDeadline)
    var typing = detector
    typing.suppressInput(at: deadline - 0.001)
    #expect(typing.takePending(at: deadline) == nil)
    #expect(detector.takePending(at: deadline - 0.001) == nil)
    #expect(detector.takePending(at: deadline)?.drum == .bayan)
    #expect(detector.read(.zero, at: deadline + 0.01, threshold: 0.018) == nil)
    #expect(detector.takePending(at: deadline + 0.02) == nil)
}

@MainActor @Test func thresholdAndSensitivityStayInSync() {
    let instrument = Instrument()
    #expect(abs(instrument.threshold - 0.018) < 0.0001)
    instrument.threshold = 0
    #expect(instrument.sensitivity == 1)
    instrument.threshold = 0.16
    #expect(instrument.sensitivity == 0)
    instrument.threshold = 0.03
    #expect(abs(instrument.threshold - 0.03) < 0.000001)
}

@MainActor @Test func graphKeepsSuppressedPeaksAndBoundsHistory() {
    let trace = MotionTrace()
    var detector = TapDetector()
    detector.suppressInput(at: 0)
    for index in 0...40 {
        let time = Double(index) / 800
        let sample = index == 4 ? SIMD3(0.03, 0.04, 1) : SIMD3(0, 0, 1)
        #expect(detector.read(sample, at: time, threshold: 0.018) == nil)
        trace.record(detector.magnitude, at: time)
    }
    #expect(trace.peaks.last == 0.05)
    for index in 41...4000 { trace.record(0, at: Double(index) / 800) }
    #expect(trace.rate == 800)
    #expect(trace.peaks.count == 120)
    #expect(trace.peaks.allSatisfy { $0 == 0 })
}

@Test func interruptedAttack() {
    var detector = TapDetector()
    for (time, x) in [(0.0, 0.0), (0.002, -0.05), (1.0, 0.0), (1.01, 0.0)] {
        #expect(detector.read(SIMD3(x, 0, 1), at: time, threshold: 0.02) == nil)
    }
    let hits = (0..<30).compactMap { index in
        detector.read(SIMD3(index == 3 ? 0.05 : 0, 0, 1),
                      at: 1.011 + Double(index) / 800, threshold: 0.02)
    }
    #expect(hits.map(\.drum) == [.dayan])
}

@MainActor @Test(arguments: DrumKit.allCases) func distinctDrumBuffers(kit: DrumKit) throws {
    let audio = DrumAudio()
    audio.kit = kit
    var attacks = Set<[Float]>()
    for muted in [false, true] {
        audio.setDamped(.bayan, muted)
        audio.setDamped(.dayan, muted)
        let sounds = try [Float(0.35), 0.65, 1].flatMap { velocity in
            try [Drum.bayan, .dayan].map { drum in
                let buffer = try audio.nextSound(Strike(drum: drum, velocity: velocity))
                let data = try #require(buffer.floatChannelData)
                let samples = UnsafeBufferPointer(start: data[0], count: Int(buffer.frameLength))
                #expect(samples.allSatisfy { abs($0) < 1 })
                #expect(samples.contains { abs($0) > 0.1 })
                #expect(abs(try #require(samples.last)) < 0.001)
                return Array(samples.prefix(512))
            }
        }
        attacks.formUnion(sounds)
        for (index, drum) in [Drum.bayan, .dayan].enumerated() {
            let buffer = try audio.nextSound(Strike(drum: drum, velocity: kit == .tabla ? 1 : 0.35))
            let data = try #require(buffer.floatChannelData)
            #expect(Array(UnsafeBufferPointer(start: data[0], count: 512)) == sounds[index])
        }
    }
    #expect(attacks.count == 12)
}

@MainActor @Test(arguments: DrumKit.allCases) func dampingIsIndependentPerHead(kit: DrumKit) throws {
    let audio = DrumAudio()
    audio.kit = kit
    func cycle(_ drum: Drum) throws -> AVAudioPCMBuffer {
        let strike = Strike(drum: drum, velocity: 0.75)
        let first = try audio.nextSound(strike)
        _ = try audio.nextSound(strike)
        _ = try audio.nextSound(strike)
        return first
    }
    let bass = try cycle(.bayan)
    let treble = try cycle(.dayan)
    audio.setDamped(.bayan, true)
    #expect(try cycle(.bayan) !== bass)
    #expect(try cycle(.dayan) === treble)
    audio.setDamped(.dayan, true)
    audio.setDamped(.bayan, false)
    #expect(try cycle(.bayan) === bass)
    #expect(try cycle(.dayan) !== treble)
}

@Test func commandTransitionsRejectKeyMotionButAllowHeldTaps() {
    var detector = TapDetector()
    let hits = (0..<400).compactMap { index in
        let time = Double(index) / 800
        if index == 15 || index == 160 { detector.suppressInput(at: time, commandKey: true) }
        let x = switch index {
        case 10, 18, 165, 230: 0.05
        case 80: -0.05
        default: 0.0
        }
        return detector.read(SIMD3(x, 0, 1), at: time, threshold: 0.018)
    }
    #expect(hits.map(\.drum) == [.bayan, .dayan])
}

@Test func commandFlagsTrackEachDrumIndependently() {
    for (raw, expected) in [(0x100010, [Drum.dayan]), (0x100018, [.bayan, .dayan]),
                            (0x100008, [.bayan]), (0, [])] {
        let flags = NSEvent.ModifierFlags(rawValue: UInt(raw))
        let held = [Drum.bayan, .dayan].filter { Instrument.commandHeld(for: $0, flags: flags) }
        #expect(held == expected)
    }
}

@Test func secondHandDuringPendingWindowJoinsStrikeButReboundDoesNot() {
    for rearward in [true, false] {
        var detector = TapDetector()
        var sample = SIMD3<Double>.zero
        let hits = (0..<100).compactMap { index in
            switch index {
            case 8...12: sample += SIMD3(-0.012, -0.010, 0.013)
            case 22...24: sample += SIMD3(0.014, rearward ? -0.009 : 0.009, rearward ? 0.011 : -0.011)
            default: break
            }
            return detector.read(sample, at: Double(index) / 800, threshold: 0.018)
        }
        #expect(hits.count == 1)
        #expect(hits.first?.both == rearward)
        #expect(hits.first?.drum == .bayan)
    }
}

@Test func fastRightStrokeWithLittleSidewaysTravelStaysSingle() {
    var detector = TapDetector()
    let hits = (0..<160).compactMap { index in
        let sample: SIMD3<Double> = switch index {
        case 8: SIMD3(0.03, -0.02, 0.04)
        case 90...94: SIMD3(0.005, -0.005, 0.016) * Double(index - 89)
        default: .zero
        }
        return detector.read(sample, at: Double(index) / 800, threshold: 0.018)
    }
    #expect(hits.count == 2)
    #expect(hits.flatMap { $0.drums(swapped: false) } == [.dayan, .dayan])
}
