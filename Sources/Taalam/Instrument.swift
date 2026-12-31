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
    var sensitivity = 0.5
    var swap = false
    var listening: Bool { sensor != nil }
    var sensorWarning: String? { sensor?.intervalWarning }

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
                    play(swap ? strike.drum.opposite : strike.drum, velocity: strike.velocity, fromSensor: true)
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
