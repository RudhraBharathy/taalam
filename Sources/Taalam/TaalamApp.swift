import SwiftUI

@main
struct TaalamApp: App {
    @State private var instrument = Instrument()
    private let signals: [DispatchSourceSignal]

    init() {
        signals = [SIGINT, SIGTERM].map { signalNumber in
            signal(signalNumber, SIG_IGN)
            let source = DispatchSource.makeSignalSource(signal: signalNumber, queue: .main)
            source.setEventHandler { NSApp?.terminate(nil) }
            source.resume()
            return source
        }
    }

    var body: some Scene {
        Window("Taalam", id: "taalam") {
            InstrumentView(instrument: instrument)
                .onAppear {
                    NSApp.setActivationPolicy(.regular)
                    NSApp.activate()
                }
                .onReceive(NotificationCenter.default.publisher(for: NSApplication.willResignActiveNotification)) { _ in
                    instrument.stop()
                }
                .onReceive(NotificationCenter.default.publisher(for: NSApplication.willTerminateNotification)) { _ in
                    instrument.stop()
                }
                .onDisappear { instrument.stop() }
        }
        .windowResizability(.contentSize)
        .windowStyle(.hiddenTitleBar)
    }
}

struct InstrumentView: View {
    @Bindable var instrument: Instrument
    private let ink = Color(red: 0.10, green: 0.21, blue: 0.20)
    private let rust = Color(red: 0.68, green: 0.23, blue: 0.11)

    var body: some View {
        VStack(spacing: 24) {
            HStack {
                VStack(alignment: .leading, spacing: 4) {
                    Text("Taalam").font(.system(size: 40, weight: .semibold, design: .serif))
                    Text("TABLA   /   TWO DRUMS").font(.caption.bold()).tracking(2)
                }
                Spacer()
                Button {
                    if instrument.listening { instrument.stop() } else { instrument.start() }
                } label: {
                    Label(instrument.listening ? "Stop listening" : "Start listening",
                          systemImage: instrument.listening ? "stop.fill" : "waveform")
                        .font(.headline)
                        .padding(.horizontal, 18).padding(.vertical, 12)
                        .foregroundStyle(.white)
                        .background(instrument.listening ? rust : ink, in: Capsule())
                        .contentShape(Capsule())
                }
                .buttonStyle(.plain)
            }
            Divider()
            HStack(spacing: 40) {
                pad(.bayan, side: instrument.swap ? "Right" : "Left")
                pad(.dayan, side: instrument.swap ? "Left" : "Right")
            }
            Text(instruction)
                .foregroundStyle(instrument.error == nil && instrument.sensorWarning == nil ? ink : rust)
                .multilineTextAlignment(.center)
                .frame(minHeight: 34)
            Divider()
            HStack(spacing: 14) {
                Slider(value: $instrument.sensitivity) { Text("Sensitivity") }
                    .frame(width: 270)
                Text("\(Int((instrument.sensitivity * 100).rounded()))%")
                    .monospacedDigit()
                Spacer()
                Toggle("Swap sides", isOn: $instrument.swap)
                    .toggleStyle(.switch)
            }
        }
        .padding(36)
        .frame(width: 650)
        .background(Color(red: 0.98, green: 0.96, blue: 0.91))
        .foregroundStyle(ink)
        .tint(rust)
        .preferredColorScheme(.light)
        .task(id: instrument.listening) {
            while instrument.listening {
                do { try await Task.sleep(for: .seconds(1)) } catch { return }
                instrument.checkStream()
            }
        }
    }

    private var instruction: String {
        if let error = instrument.error { return error }
        if let warning = instrument.sensorWarning { return warning }
        if instrument.ready { return "Listening. Tap gently on either side of the trackpad." }
        if instrument.listening { return "Waiting for the accelerometer…" }
        return "Click a drum to preview it, or start listening to play on the palm rests."
    }

    private func pad(_ drum: Drum, side: String) -> some View {
        let count = instrument.hits[drum, default: 0]
        let tally = count == 1 ? "1 hit" : "\(count) hits"
        return Button {
            instrument.play(drum)
        } label: {
            VStack(spacing: 7) {
                DrumHead(bass: drum == .bayan)
                    .frame(width: 225, height: 225)
                    .keyframeAnimator(initialValue: 1.0, trigger: count) { view, scale in
                        view.scaleEffect(scale)
                    } keyframes: { _ in
                        LinearKeyframe(count == 0 ? 1 : 0.96, duration: 0.035)
                        CubicKeyframe(1, duration: 0.14)
                    }
                Text(drum.name).font(.system(size: 25, weight: .semibold, design: .serif))
                Text("\(side) · \(drum == .bayan ? "Bass" : "Treble")   /   \(tally)")
                    .monospacedDigit()
            }
            .frame(maxWidth: .infinity)
            .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .accessibilityLabel("Play \(drum.name), \(side) palm rest")
        .accessibilityValue(tally)
    }
}
