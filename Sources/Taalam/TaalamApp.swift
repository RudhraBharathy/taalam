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
    @State private var customizing = false
    @AppStorage("dockIcon") private var dockIcon = "Tabla"
    private let ink = Color(red: 0, green: 0.27, blue: 0.27)
    private let paper = Color(red: 0.99, green: 0.94, blue: 0.87)
    private let rust = Color(red: 0.68, green: 0.23, blue: 0.11)

    var body: some View {
        VStack(spacing: 6) {
            HStack(alignment: .top) {
                VStack(spacing: 0) {
                    Text("Taalam").font(.system(size: 86, weight: .bold, design: .serif))
                    Text("TABLA / TWO DRUMS").font(.system(size: 15, weight: .bold, design: .serif)).tracking(3)
                }
                .padding(.leading, 48)
                .padding(.top, 24)
                Spacer()
                Button { customizing.toggle() } label: {
                    Image(systemName: "music.note")
                        .font(.system(size: 23, weight: .bold))
                        .frame(width: 42, height: 42)
                        .background(ink.opacity(0.12), in: Circle())
                }
                .buttonStyle(.plain)
                .help("Customize Taalam")
                .accessibilityLabel("Customize Taalam")
                .popover(isPresented: $customizing, arrowEdge: .bottom) { customization }
                .padding(.trailing, 18)
            }
            .frame(height: 190, alignment: .top)
            HStack(spacing: -16) {
                pad(.bayan, side: instrument.swap ? "Right" : "Left")
                pad(.dayan, side: instrument.swap ? "Left" : "Right")
            }
            Button {
                if instrument.listening { instrument.stop() } else { instrument.start() }
            } label: {
                HStack(spacing: 14) {
                    Text(instrument.listening ? "Stop tapping" : "Start tapping")
                        .font(.system(size: 22, weight: .semibold, design: .serif))
                    Text("Space").font(.headline).foregroundStyle(ink)
                        .padding(.horizontal, 10).padding(.vertical, 3)
                        .background(paper, in: RoundedRectangle(cornerRadius: 5))
                        .accessibilityHidden(true)
                }
                .padding(.horizontal, 32).frame(height: 42)
                .foregroundStyle(paper)
                .background(instrument.listening ? rust : ink, in: Capsule())
                .contentShape(Capsule())
            }
            .buttonStyle(.plain)
            .keyboardShortcut(.space, modifiers: [])
            Text(instruction)
                .font(.callout)
                .foregroundStyle(instrument.error == nil && instrument.sensorWarning == nil ? ink : rust)
                .multilineTextAlignment(.center)
                .frame(minHeight: 20)
                .padding(.horizontal)
        }
        .padding(.vertical, 10)
        .frame(width: 790)
        .background(alignment: .topLeading) {
            Image(nsImage: artwork("Lotus")).resizable()
                .frame(width: 248, height: 133).offset(y: 138)
        }
        .background(paper.ignoresSafeArea())
        .foregroundStyle(ink)
        .tint(ink)
        .preferredColorScheme(.light)
        .onChange(of: dockIcon, initial: true) {
            NSApp.applicationIconImage = artwork(dockIcon)
        }
        .task(id: instrument.listening) {
            while instrument.listening {
                do { try await Task.sleep(for: .seconds(1)) } catch { return }
                instrument.checkStream()
            }
        }
    }

    private func artwork(_ name: String) -> NSImage {
        guard let url = Bundle.module.url(forResource: name, withExtension: "png"),
              let image = NSImage(contentsOf: url) else {
            assertionFailure("Missing artwork: \(name)")
            return NSImage()
        }
        return image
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
            VStack(spacing: 0) {
                Image(nsImage: artwork(drum.name)).resizable()
                    .frame(width: drum == .bayan ? 297.5 : 254, height: 258)
                    .keyframeAnimator(initialValue: 1.0, trigger: count) { view, scale in
                        view.scaleEffect(scale)
                    } keyframes: { _ in
                        LinearKeyframe(count == 0 ? 1 : 0.96, duration: 0.035)
                        CubicKeyframe(1, duration: 0.14)
                    }
                Text(drum.name).font(.system(size: 25, weight: .semibold, design: .serif))
                Text("\(side) · \(drum == .bayan ? "Bass" : "Treble")   /   \(tally)")
                    .font(.caption)
                    .monospacedDigit()
            }

            .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .accessibilityLabel("Play \(drum.name), \(side) palm rest")
        .accessibilityValue(tally)
    }

    private var customization: some View {
        VStack(alignment: .leading, spacing: 16) {
            Text("Customize Taalam").font(.system(size: 20, weight: .semibold, design: .serif))
            HStack(spacing: 16) {
                ForEach(["Tabla", "Mridangam", "Minimal"], id: \.self) { name in
                    Button {
                        dockIcon = name
                    } label: {
                        VStack {
                            Image(nsImage: artwork(name)).resizable().frame(width: 76, height: 76)
                                .overlay {
                                    if dockIcon == name {
                                        RoundedRectangle(cornerRadius: 18).stroke(lineWidth: 2).padding(-3)
                                        Image(systemName: "checkmark.circle.fill")
                                            .symbolRenderingMode(.palette)
                                            .foregroundStyle(.white, ink)
                                            .font(.title2)
                                            .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .topTrailing)
                                            .offset(x: 5, y: -5)
                                    }
                                }
                            Text(name).font(.system(size: 14, design: .serif))
                        }
                    }
                    .buttonStyle(.plain)
                    .help("Use \(name) as the Dock icon")
                    .accessibilityAddTraits(dockIcon == name ? .isSelected : [])
                }
            }
            Divider()
            HStack {
                Slider(value: $instrument.sensitivity) { Text("Sensitivity") }
                Text("\(Int((instrument.sensitivity * 100).rounded()))%").monospacedDigit()
            }
            Toggle("Swap sides", isOn: $instrument.swap).toggleStyle(.switch)
        }
        .padding(20)
        .frame(width: 316)
        .background(paper)
        .foregroundStyle(ink)
    }
}
