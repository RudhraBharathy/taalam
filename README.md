# taalam

Turn your MacBook into an Indian percussion instrument.

Taalam is a native macOS two-drum prototype. A gentle tap on the **left palm rest** plays a low Bayan sound. The **right palm rest** plays a higher Dayan sound. Both sounds are synthesized approximations. The app runs locally without a microphone, network access or third-party packages.

## Play

Use Swift 6.2 or newer on macOS 14 or newer. Physical taps require a MacBook that exposes the Apple SPU accelerometer. The on-screen drums work without it.

```sh
swift run -c release Taalam
```

1. Set the MacBook on a stable surface. Click each drum to preview its sound.
2. Choose **Start listening** and wait for **Listening**. Each session resets the counters. Keep Taalam in the foreground.
3. Tap gently beside the trackpad. Raise **Sensitivity** for missed taps or lower it for extra hits. Use **Swap sides** if the drums are consistently reversed.
4. Choose **Stop listening** or quit with Command-Q. The app also stops listening when it loses focus.

Start with **Sensitivity** at 50%. While listening, Taalam ignores sensor hits for 250 ms after a key press, click, scroll or gesture in its window. It uses local event timing without reading typed text. Clicking a drum directly still plays its preview.

## Architecture

```mermaid
flowchart LR
    A[Palm rest tap] --> B[IOKit HID accelerometer]
    B --> C[Remove gravity and detect impact]
    C --> D[Estimate side and strength]
    D --> E[AVAudioEngine]
    F[SwiftUI preview buttons] --> E
    E --> G[Overlapping drum sounds]
```

| Component | Responsibility |
| --- | --- |
| `Accelerometer.swift` | Match the SPU accelerometer and read 22-byte reports. Request a 1,250 µs interval and restore the previous setting on normal shutdown if unchanged. |
| `TapDetector.swift` | Check how sharply acceleration changes to reject slow vibrations. Wait 65 ms after each detected hit. Until 250 ms, look for a fresh sideways impact above the fading vibration from the previous hit. Estimate side from lateral motion, using the Y and Z axes when X is weak. Peak acceleration sets volume. |
| `DrumAudio.swift` | Prepare two mono PCM buffers once and rotate through 12 player nodes so hits can overlap. |
| `Instrument.swift`, `TaalamApp.swift`, `DrumHead.swift` | Manage listening, route hits to audio, show counters and provide SwiftUI controls. |

The accelerometer delivers readings in batches. The detector uses 13 readings (about 15 ms at 800 Hz) to capture each attack. The analysis window is only one part of the total delay. The thresholds were calibrated on one MacBook and may vary with the surface underneath it.

## Verify

Run `swift test` with Xcode. For the standalone Command Line Tools on this Mac, supply the bundled Swift Testing paths explicitly.

```sh
frameworks="$(xcode-select -p)/Library/Developer/Frameworks"
swift test -q --disable-xctest -Xswiftc -F"$frameworks" \
  -Xlinker -rpath -Xlinker "$frameworks" \
  -Xlinker -rpath -Xlinker "$frameworks/../usr/lib"
```

The tests use synthetic motion and generated audio. For a physical check, make ten slow left taps, note both counters, then make ten right taps. Press Shift and click blank space in the window. Both counters should stay at ten. Finally try alternating taps. Desk vibrations and speaker feedback may still register as impacts. Use headphones to isolate speaker feedback.

The sensor measures the whole chassis. Simultaneous strokes cannot be separated by this detector. Side accuracy, repeat speed and tap-to-sound latency need live measurements before adding recorded tabla strokes or other instruments.

## References

- [MacTap’s detector](https://github.com/jaskirat1616/mactap-app/blob/main/MacTap/Sources/TapDetector.swift) informed the typing suppression and side detection. Taalam checks local input events and keeps individual strokes separate for rhythm playing.
- [apple-silicon-accelerometer](https://github.com/olvvier/apple-silicon-accelerometer) documents the unofficial SPU report format. Its availability may change with hardware or macOS.
- [AppleSPUAccelerometer](https://github.com/section9-lab/AppleSPUAccelerometer) illustrates Swift impact detection and filtering.
- [AVAudioPlayerNode](https://developer.apple.com/documentation/avfaudio/avaudioplayernode) describes scheduling prepared audio buffers.
