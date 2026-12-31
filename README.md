# taalam

Turn your MacBook into an Indian percussion instrument.

Taalam is a native macOS two-drum prototype. A gentle tap on the **left palm rest** plays a low Bayan sound. The **right palm rest** plays a higher Dayan sound. Each drum cycles through three recorded strikes with velocity-controlled volume and subtle stereo placement. The app runs locally without a microphone, network access or third-party packages.

## Play

Use Swift 6.2 or newer on macOS 14 or newer. Physical taps require a MacBook that exposes the Apple SPU accelerometer. The on-screen drums work without it.

```sh
swift run -c release Taalam
```

1. Set the MacBook on a stable surface. Click each drum to preview its sound.
2. Choose **Start tapping** and wait for **Listening**. Keep Taalam in the foreground.
3. Tap gently beside the trackpad. Raise **Sensitivity** for missed taps or lower it for extra hits. Use **Swap sides** if the drums are consistently reversed.
4. Choose **Stop tapping** or quit with Command-Q. The app also stops listening when it loses focus.

Press Space to start or stop tapping. Open **Customize Taalam** with the music note to change the running app’s Dock icon, adjust sensitivity or swap sides. Start with **Sensitivity** at 50%. While listening, hold **left ⌘** to damp the Bayan or **right ⌘** to damp the Dayan. Hold both to damp both drums. Press after a strike to shorten the ring, or keep holding for short strokes. Swap sides changes tap locations. The keys follow the drum names. Taalam ignores sensor hits for 50 ms on Command press and release and 250 ms for other keyboard, mouse and gesture events. It checks Command key state without reading typed text. Clicking a drum directly still plays its preview.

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
| `Accelerometer.swift` | Match the SPU accelerometer and read 22-byte reports. Request a 1,250 µs interval and restore the previous setting on shutdown, including Ctrl+C and SIGTERM, if unchanged. |
| `TapDetector.swift` | Check how sharply acceleration changes to reject slow vibrations. Wait 65 ms after each detected hit. Reject weaker same-side rebounds in the first 110 ms, and until 250 ms look for a fresh sideways impact above the fading vibration. Estimate side from lateral motion, using the Y and Z axes when X is weak. Peak acceleration sets volume. |
| `DrumAudio.swift` | Prepare two mono PCM buffers once and rotate through 12 player nodes so hits can overlap. |
| `Instrument.swift`, `TaalamApp.swift`, `Art/` | Manage listening, route hits to audio, provide SwiftUI controls. |

The accelerometer delivers readings in batches. The detector uses 13 readings (about 15 ms at 800 Hz) to capture each attack. The analysis window is only one part of the total delay. The thresholds were calibrated on one MacBook and may vary with the surface underneath it.

## Verify

Run `swift test` with Xcode. For the standalone Command Line Tools on this Mac, supply the bundled Swift Testing paths explicitly.

```sh
frameworks="$(xcode-select -p)/Library/Developer/Frameworks"
swift test -q --disable-xctest -Xswiftc -F"$frameworks" \
  -Xlinker -rpath -Xlinker "$frameworks" \
  -Xlinker -rpath -Xlinker "$frameworks/../usr/lib"
```

The tests use synthetic motion and bundled recordings. For a physical check, make ten slow left taps, then ten right taps. Listen for one bass sound per left tap and one treble sound per right tap with Swap sides off. Press Shift and click blank space in the window. Both drums should stay silent. Finally try alternating taps. Desk vibrations and speaker feedback may still register as impacts. Use headphones to isolate speaker feedback.

The sensor measures the whole chassis. Simultaneous strokes cannot be separated by this detector. Side accuracy, repeat speed and tap-to-sound latency need live measurements on each MacBook model.

## Tabla recordings

[mmiron’s tabla bols](https://freesound.org/people/mmiron/packs/8162/) on Freesound, [CC0](https://creativecommons.org/publicdomain/zero/1.0/). Bayan uses ghe, ghe_2 and ghe_5 (130404, 130405, 130408). Dayan uses tun, tun_2 and tun_3 (130416, 130419, 130420). High-quality previews were trimmed, peak normalized, faded at the edges and converted to 48 kHz mono PCM.
