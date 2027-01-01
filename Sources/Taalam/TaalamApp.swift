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
                    Text("\(instrument.kit.rawValue.uppercased()) / \(instrument.kit == .tabla ? "TWO DRUMS" : "TWO HEADS")").font(.system(size: 15, weight: .bold, design: .serif)).tracking(3)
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
                .taalamButton()
                .help("Customize Taalam")
                .accessibilityLabel("Customize Taalam")
                .popover(isPresented: $customizing, arrowEdge: .bottom) { customization }
                .padding(.trailing, 18)
            }
            .frame(height: 190, alignment: .top)
            HStack(spacing: instrument.kit == .tabla ? -16 : 24) {
                pad(.bayan, side: instrument.swap ? "Right" : "Left")
                pad(.dayan, side: instrument.swap ? "Left" : "Right")
            }
            .padding(.bottom, 16)
            Button {
                if instrument.listening { instrument.stop() } else { instrument.start() }
            } label: {
                HStack(spacing: 14) {
                    Text(instrument.listening ? "Stop tapping" : "Start tapping")
                        .font(.system(size: 22, weight: .semibold, design: .serif))
                    HStack(spacing: 4) {
                        Text("Space")
                        Text("␣").offset(y: -5.5)
                    }
                        .font(.headline).foregroundStyle(ink)
                        .padding(.horizontal, 10).padding(.vertical, 3)
                        .background(paper, in: RoundedRectangle(cornerRadius: 5))
                        .accessibilityHidden(true)
                }
                .padding(.horizontal, 32).frame(height: 42)
                .foregroundStyle(paper)
                .background(instrument.listening ? rust : ink, in: Capsule())
                .contentShape(Capsule())
            }
            .taalamButton()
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
        let bundle = Bundle.main.bundleURL.pathExtension == "app" ? Bundle.main : Bundle.module
        guard let url = bundle.url(forResource: name, withExtension: "png"),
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
        Button {
            instrument.play(drum)
        } label: {
            VStack(spacing: 0) {
                Image(nsImage: artwork(instrument.kit.name(drum))).resizable()
                    .frame(width: instrument.kit == .mridangam ? 258 : (drum == .bayan ? 297.5 : 254), height: 258)
                    .keyframeAnimator(initialValue: 0.0, trigger: instrument.hits[drum, default: 0]) { view, amount in
                        view.scaleEffect(1 - 0.01 * amount)
                            .brightness(0.04 * amount)
                    } keyframes: { _ in
                        LinearKeyframe(1, duration: 0.04)
                        CubicKeyframe(0, duration: 0.13)
                    }
                Text(instrument.kit.name(drum)).font(.system(size: 25, weight: .semibold, design: .serif))
            }
            .contentShape(Rectangle())
        }
        .taalamButton()
        .accessibilityLabel("Play \(instrument.kit.name(drum)), \(side) palm rest")
    }

    private var customization: some View {
        VStack(alignment: .leading, spacing: 12) {
            Text("Customize Taalam").font(.system(size: 20, weight: .semibold, design: .serif))
            Picker("Instrument", selection: $instrument.kit) {
                ForEach(DrumKit.allCases, id: \.self) { kit in
                    Text(kit.rawValue).tag(kit)
                }
            }
            .pickerStyle(.segmented)
            Text("Dock icon").font(.headline)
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
                    .taalamButton()
                    .help("Use \(name) as the Dock icon")
                    .accessibilityAddTraits(dockIcon == name ? .isSelected : [])
                }
            }
            Divider()
            MotionView(instrument: instrument, ink: ink, rust: rust)
            HStack {
                Slider(value: $instrument.sensitivity) { Text("Sensitivity") }
                    .accessibilityValue("\(instrument.threshold, specifier: "%.3f") g threshold")
                Text("\(Int((instrument.sensitivity * 100).rounded()))%").monospacedDigit()
            }
            Divider()
            HStack {
                Toggle("Swap sides", isOn: $instrument.swap).toggleStyle(.switch)
                Spacer()
                let left = instrument.swap ? Drum.dayan : .bayan
                Text("Left \(instrument.kit.name(left)) · Right \(instrument.kit.name(left.opposite))")
                    .font(.caption)
            }
        }
        .padding(20)
        .frame(width: 350)
        .background(paper)
        .foregroundStyle(ink)
    }
}

private struct MotionView: View {
    @Bindable var instrument: Instrument
    let ink: Color
    let rust: Color
    private let height = 104.0
    private let maximum = 0.16

    var body: some View {
        let peaks = instrument.trace.peaks
        let threshold = instrument.threshold
        VStack(alignment: .leading, spacing: 8) {
            HStack {
                Text("Tap strength").font(.headline)
                Spacer()
                if instrument.ready {
                    if instrument.trace.rate > 0 {
                        Text("\(instrument.trace.rate) Hz").monospacedDigit()
                    }
                } else if instrument.listening {
                    Text("Connecting…")
                } else {
                    Button("Start tapping") { instrument.start() }
                }
            }
            Canvas { context, size in
                func y(_ value: Double) -> Double {
                    height * (1 - sqrt(min(1, value / maximum)))
                }
                var wave = Path()
                wave.move(to: CGPoint(x: 0, y: y(peaks[0])))
                for index in peaks.indices.dropFirst() {
                    let x = size.width * Double(index) / Double(peaks.count - 1)
                    wave.addLine(to: CGPoint(x: x, y: y(peaks[index])))
                }
                context.stroke(wave, with: .color(ink), lineWidth: 1.5)
                wave.addLine(to: CGPoint(x: size.width, y: height))
                wave.addLine(to: CGPoint(x: 0, y: height))
                context.fill(wave, with: .color(ink.opacity(0.12)))
                var line = Path()
                line.move(to: CGPoint(x: 0, y: y(threshold)))
                line.addLine(to: CGPoint(x: size.width, y: y(threshold)))
                context.stroke(line, with: .color(rust), style: StrokeStyle(lineWidth: 1.5, dash: [5, 4]))
                context.fill(Path(ellipseIn: CGRect(x: size.width - 14, y: y(threshold) - 4, width: 8, height: 8)),
                             with: .color(rust))
            }
            .frame(height: height)
            .background(ink.opacity(0.05))
            .clipShape(RoundedRectangle(cornerRadius: 8))
            .contentShape(Rectangle())
            .gesture(DragGesture(minimumDistance: 0).onChanged { drag in
                let level = max(0, 1 - drag.location.y / height)
                instrument.threshold = maximum * level * level
            })
            .accessibilityHidden(true)
            HStack {
                Text("Threshold \(threshold, specifier: "%.3f") g").foregroundStyle(rust)
                Spacer()
                Text("Last hit  \(instrument.lastHit ?? "—")")
            }
            .monospacedDigit()
            Text("Drag the line up to ignore lighter taps. Typing and rebounds can cross it without playing.")
                .font(.caption).fixedSize(horizontal: false, vertical: true)
        }
    }
}

private extension View {
    func taalamButton() -> some View {
        buttonStyle(.plain)
            .focusEffectDisabled()
            .onHover { hovering in
                if hovering {
                    NSCursor.pointingHand.push()
                } else {
                    NSCursor.pop()
                }
            }
    }
}
