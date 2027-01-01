# taalam

Turn your MacBook into an Indian percussion instrument.

Taalam is a native macOS percussion app. Choose **Tabla** or **Mridangam** in **Customize Taalam**. Tap the **left palm rest** for bass (Bayan or Thoppi) and the **right palm rest** for treble (Dayan or Valanthalai). Tabla cycles through three strikes per head. Mridangam selects a soft, medium or firm strike based on tap strength. Both use velocity-controlled volume and subtle stereo placement. The app runs locally without a microphone, network access or third-party packages.

## Play

Use Swift 6.2 or newer on macOS 14 or newer. Physical taps require a MacBook that exposes the Apple SPU accelerometer. The on-screen drums work without it.

```sh
swift run -c release Taalam
```

1. Set the MacBook on a stable surface. Click each drum to preview its sound.
2. Choose **Start tapping** and wait for **Listening**. Keep Taalam in the foreground.
3. Tap gently beside the trackpad. Raise **Sensitivity** for missed taps or lower it for extra hits. Use **Swap sides** if the drums are consistently reversed.
4. Choose **Stop tapping** or quit with Command-Q. The app also stops listening when it loses focus.

Press Space to start or stop tapping. Open **Customize Taalam** with the music note to choose an instrument by clicking its picture, adjust sensitivity or swap sides.

**Tap strength** shows recent motion peaks while listening. Start at 50% sensitivity (about 0.018 g). Drag the dashed line above ordinary typing vibrations and below your gentle taps. Dragging up reduces sensitivity. The graph includes movement rejected by the typing and rebound filters. **Last hit** shows the most recent sensor sound.

Tap both palm rests together to try a combined strike. **Swap sides** reverses the palm-rest assignments. The pictures and damping keys stay in place. Hold **left ⌘** for a muted bass strike or **right ⌘** for a muted treble strike. Hold both for two muted heads. Release to play open strokes. While listening, press the corresponding key after a hit to shorten its ring. You can also hold the key while clicking a drum to preview its muted sound. Taalam ignores sensor hits for 50 ms on Command press and release and 250 ms for other keyboard, mouse and gesture events. It checks Command key state without reading typed text. Clicking a drum directly still plays its preview.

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
| `DrumAudio.swift` | Select strikes and rotate through 12 player nodes so hits can overlap. |
| `Instrument.swift`, `TaalamApp.swift`, `Art/` | Manage listening, route hits to audio, provide SwiftUI controls. |

The accelerometer delivers readings in batches. The detector uses 13 readings (about 15 ms at 800 Hz) to capture each attack, then waits 8–12 ms for delayed keyboard events before playback. The thresholds were calibrated on one MacBook and may vary with the surface underneath it.

## Verify

Run `swift test` with Xcode. For the standalone Command Line Tools on this Mac, supply the bundled Swift Testing paths explicitly.

```sh
frameworks="$(xcode-select -p)/Library/Developer/Frameworks"
swift test -q --disable-xctest -Xswiftc -F"$frameworks" \
  -Xlinker -rpath -Xlinker "$frameworks" \
  -Xlinker -rpath -Xlinker "$frameworks/../usr/lib"
```

The tests use synthetic motion and bundled recordings. For a physical check, make ten slow left taps, then ten right taps. Listen for one bass sound per left tap and one treble sound per right tap with Swap sides off. Press Shift and click blank space in the window. Both drums should stay silent. Finally try alternating taps. Desk vibrations and speaker feedback may still register as impacts. Use headphones to isolate speaker feedback.

For a two-hand check, tap both sides together and look for **Both** under **Last hit**. The sensor measures the whole chassis. The detector estimates a combined strike when the vertical attack is strong and sideways motion largely cancels. The drums share one velocity. Uneven or staggered taps can still register as one drum. Check side accuracy, repeat speed and latency on each MacBook model.

## Mridangam samples

Sound generated three open and three muted strikes per head. Each was trimmed, high-pass filtered, level matched and faded at the edges in 48 kHz mono PCM. The samples retain their original pitch and natural decay.

## Tabla recordings

[mmiron’s tabla bols](https://freesound.org/people/mmiron/packs/8162/) on Freesound, [CC0](https://creativecommons.org/publicdomain/zero/1.0/). Bayan uses ghe, ghe_2 and ghe_5 (130404, 130405, 130408). Dayan uses tun, tun_2 and tun_3 (130416, 130419, 130420). Muted Bayan uses ke, ke_2 and ke_3 (130413, 130424, 130423). Muted Dayan uses te_middlefinger, te and re (130415, 130429, 130427). High-quality previews were trimmed, peak normalized, faded at the edges and converted to 48 kHz mono PCM.
