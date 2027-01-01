import AppKit
import Observation
import Carbon.HIToolbox
import IOKit.hidsystem

@MainActor @Observable
final class Instrument {
    private let audio = DrumAudio()
    @ObservationIgnored private var detector = TapDetector()
    @ObservationIgnored private var removeInputMonitor: (() -> Void)?
    private var sensor: Accelerometer?
    private(set) var hits: [Drum: Int] = [:]
    private(set) var ready = false
    private(set) var error: String?
    private(set) var trace = MotionTrace()
    private(set) var lastHit: String?
    var kit: DrumKit = .tabla {
        didSet {
            audio.kit = kit
            lastHit = nil
        }
    }
    var sensitivity = 0.5
    var threshold: Double {
        get { 0.048 * pow(0.14, sensitivity) }
        set { sensitivity = min(1, max(0, log(max(0, newValue) / 0.048) / log(0.14))) }
    }
    var swap = false
    var listening: Bool { sensor != nil }
    var sensorWarning: String? { sensor?.intervalWarning }

    func start() {
        guard !listening else { return }
        error = nil
        detector = TapDetector()
        trace = MotionTrace()
        lastHit = nil
        do {
            try audio.start()
            sensor = try Accelerometer { [weak self] sample, time in
                guard let self else { return }
                if !ready { ready = true }
                let wasPending = detector.pendingDeadline != nil
                let strike = detector.read(sample, at: time, threshold: threshold)
                trace.record(detector.magnitude, at: time)
                if let strike {
                    playSensorStrike(strike)
                } else if !wasPending, let deadline = detector.pendingDeadline {
                    // A gap between HID batches should not swallow a completed attack.
                    DispatchQueue.main.asyncAfter(deadline: .now() + (deadline - time)) { [weak self] in
                        guard let self, listening, let strike = detector.takePending(at: deadline) else { return }
                        playSensorStrike(strike)
                    }
                }
            }
            let inputs: NSEvent.EventTypeMask = [
                .keyDown, .keyUp, .flagsChanged, .leftMouseDown, .leftMouseUp,
                .rightMouseDown, .rightMouseUp, .otherMouseDown, .otherMouseUp,
                .scrollWheel, .gesture, .pressure, .magnify, .rotate, .swipe, .smartMagnify,
                .systemDefined
            ]
            if let monitor = NSEvent.addLocalMonitorForEvents(matching: inputs, handler: { [weak self] event in
                let commandKey = event.type == .flagsChanged &&
                    (event.keyCode == kVK_Command || event.keyCode == kVK_RightCommand)
                self?.detector.suppressInput(at: ProcessInfo.processInfo.systemUptime, commandKey: commandKey)
                if commandKey { self?.updateDamping(event.modifierFlags) }
                return event
            }) {
                removeInputMonitor = { NSEvent.removeMonitor(monitor) }
            }
            updateDamping(NSEvent.modifierFlags)
            detector.suppressInput(at: ProcessInfo.processInfo.systemUptime)
        } catch {
            stop()
            self.error = error.localizedDescription
        }
    }

    private func playSensorStrike(_ strike: Strike) {
        let drums = strike.drums(swapped: swap)
        for drum in drums {
            play(drum, velocity: strike.velocity, fromSensor: true)
            if error != nil { return }
        }
        lastHit = strike.both ? "Both" : kit.name(drums[0])
    }

    private func updateDamping(_ flags: NSEvent.ModifierFlags) {
        for drum in [Drum.bayan, .dayan] {
            audio.setDamped(drum, Self.commandHeld(for: drum, flags: flags))
        }
    }

    nonisolated static func commandHeld(for drum: Drum, flags: NSEvent.ModifierFlags) -> Bool {
        let mask = drum == .bayan ? NX_DEVICELCMDKEYMASK : NX_DEVICERCMDKEYMASK
        return flags.rawValue & UInt(mask) != 0
    }

    func checkStream() {
        guard let sensor else { return }
        if ProcessInfo.processInfo.systemUptime - (sensor.lastReport ?? 0) > 1 {
            stop()
            error = "No motion reports. Retry or click a drum to play."
        }
    }

    func play(_ drum: Drum, velocity: Float = 0.75, fromSensor: Bool = false) {
        do {
            if !fromSensor { updateDamping(NSEvent.modifierFlags) }
            try audio.play(Strike(drum: drum, velocity: velocity))
            hits[drum, default: 0] += 1
            error = nil
        } catch {
            if fromSensor, let sensor {
                DispatchQueue.main.async { [weak self, weak sensor] in
                    guard let self, let sensor, self.sensor === sensor, self.error != nil else { return }
                    self.stop()
                }
            } else {
                stop()
            }
            self.error = error.localizedDescription
        }
    }

    func stop() {
        removeInputMonitor?()
        removeInputMonitor = nil
        sensor = nil
        ready = false
        audio.stop()
    }
}

@MainActor @Observable
final class MotionTrace {
    private(set) var peaks = Array(repeating: 0.0, count: 120)
    private(set) var rate = 0
    @ObservationIgnored private var peak = 0.0
    @ObservationIgnored private var lastFrame = 0.0
    @ObservationIgnored private var start: Double?
    @ObservationIgnored private var reports = 0

    func record(_ magnitude: Double, at time: Double) {
        if start == nil { start = time }
        reports += 1
        if let start, time - start >= 1 {
            rate = Int((Double(reports) / (time - start)).rounded())
            self.start = time
            reports = 0
        }
        // Keep short peaks between screen updates, even for suppressed keystrokes.
        peak = max(peak, magnitude)
        guard time - lastFrame >= 1.0 / 30 else { return }
        lastFrame = time
        peaks.removeFirst()
        peaks.append(peak)
        peak = 0
    }
}
