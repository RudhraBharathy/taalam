# Taalam

Play **Tabla** or **Mridangam** on your MacBook’s palm rests. Taalam uses the built-in accelerometer and runs offline without a microphone.

[![Taalam showing the tabla drums and where to tap beside the trackpad](docs/taalam-preview.jpg)](docs/taalam-demo.mp4?raw=true)

[Watch the 16-second demo with sound](docs/taalam-demo.mp4?raw=true)

## Install Taalam

1. Download the [latest release](https://github.com/RudhraBharathy/taalam/releases/latest). Open `Taalam-macOS-arm64.dmg` and drag **Taalam.app** into **Applications**.
2. Eject the disk image and open **Taalam** from **Applications**.
3. If macOS says Apple couldn’t verify Taalam, click **Done**. Taalam uses ad hoc signing and hasn’t been notarized by Apple.
4. Only if you trust the download, go to **System Settings → Privacy & Security**, scroll to **Security**, and click **Open Anyway** beside Taalam. Authenticate if prompted, then click **Open**.

If **Open Anyway** is missing, try opening Taalam again and return to Privacy & Security within an hour. [Apple’s instructions](https://support.apple.com/en-us/102445)

## Start playing

1. Click the music note (♪) to open **Customize Taalam**. Choose an instrument by clicking its picture.
2. Click either drum to hear it. You can preview both heads even without a compatible accelerometer.
3. Place your MacBook on a stable surface. Press **Space** or click **Start tapping**, wait for **Listening**, then tap gently beside the trackpad.

Press **Space** again to stop. Switching to another app also stops listening.

## Play different strokes

| Stroke | How to play |
| --- | --- |
| Open | Tap or click a head and let it ring. |
| Muted | Hold **left ⌘** for bass or **right ⌘** for treble before you tap or click. Release for open strokes. |
| Shortened | While listening, press the matching ⌘ key after a hit to cut the ring short. |
| Both heads | Tap both palm rests together. Hold one ⌘ key to mute just that head, or both keys to mute both. |

**Try it.** Tap the bass side and let it ring. Hold left ⌘ and tap the same spot again. Keep holding it and tap both sides together to hear muted bass under ringing treble.

## Instruments

| Instrument | Bass (left by default) | Treble (right by default) | How the sound varies |
| --- | --- | --- | --- |
| Tabla | Bayan | Dayan | Cycles through three takes per stroke. |
| Mridangam | Thoppi | Valanthalai | Tap strength selects a soft, medium or firm strike. |

Both instruments have separate open and muted samples. Stronger taps play louder. Hits can overlap, and each head sits slightly to its own side in stereo.

## Adjust the response

Open **Customize Taalam** to fine-tune how the palm rests respond.

- **Sensitivity** starts at 50%. Raise it for missed taps or lower it for extra hits. You can also drag the line on **Tap strength** above typing vibrations and below your lightest taps.
- **Last hit** shows which head sounded. Look for **Both** when tapping together. Uneven hits can register as a single stroke because one sensor measures the whole MacBook.
- **Swap sides** reverses the palm rests. The on-screen heads and their ⌘ keys stay in place.

Taalam filters typing and rebounds, so a peak above the line can stay silent. If the speakers trigger extra hits, try headphones.

## Run from source

Requires macOS 14 or later and Swift 6.2 or later. Palm-rest input requires a MacBook with an accessible Apple SPU accelerometer.

```sh
swift run -c release Taalam
```

<details>
<summary>Developer notes and tests</summary>

SwiftUI handles previews and controls. IOKit reads motion, the tap detector estimates side and strength, and AVAudioEngine plays overlapping strikes. The app checks modifier keys without reading typed text.

Run `swift test` with Xcode. For the standalone Command Line Tools on this Mac, supply the bundled Swift Testing paths explicitly.

```sh
frameworks="$(xcode-select -p)/Library/Developer/Frameworks"
swift test -q --disable-xctest -Xswiftc -F"$frameworks" \
  -Xlinker -rpath -Xlinker "$frameworks" \
  -Xlinker -rpath -Xlinker "$frameworks/../usr/lib"
```

</details>

## Sound credits and usage

**Tabla** · [mmiron’s tabla bols](https://freesound.org/people/mmiron/packs/8162/) on Freesound. [CC0](https://creativecommons.org/publicdomain/zero/1.0/) allows copying, editing and redistribution, including commercial use, without attribution.

| Head | Open | Muted |
| --- | --- | --- |
| Bayan | ghe_3, ghe_2, ghe_7 (130404, 130405, 130408) | ke, ke_2, ke_3 (130413, 130424, 130423) |
| Dayan | tun, tun_2, tun_3 (130416, 130419, 130420) | te_middlefinger, te, re (130415, 130429, 130427) |

**Mridangam** · Generated with [OpenAI Sound](https://help.openai.com/en/articles/20001764-generating-sound-in-chatgpt-and-codex). [OpenAI’s terms](https://openai.com/policies/terms-of-use/) allow the creator to distribute these samples with Taalam, including in paid releases.

## License

Taalam’s source code is licensed under the [MIT License](LICENSE).
