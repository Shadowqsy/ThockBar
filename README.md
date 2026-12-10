# ThockBar ⌨️

A tiny macOS menu bar app that plays mechanical keyboard switch sounds as you type, in any app.

- **20 switch profiles** grouped by feel: Creamy & Thocky, Marbly & Poppy, Tactile, Clicky. The default is a creamy *Gateron Oil King*–style thock.
- **Realistic behavior:** a press sound on key-down and a softer release on key-up. Space, Return, Backspace and Shift sound deeper, with a little stabilizer rattle. Each keystroke varies slightly, and holding a key doesn't spam sounds.
- **Lightweight:** native Swift/SwiftUI with no dependencies. The app is about 250 KB, uses about 20 MB of memory, and idles at 0% CPU (the audio engine sleeps when you stop typing).
- **Private:** the app only listens for key *down/up* events (read-only). It never records, stores or sends what you type.

## Switch lineup

| Creamy & Thocky | Marbly & Poppy | Tactile | Clicky |
|---|---|---|---|
| Gateron Oil King | Gateron Yellow | Holy Panda style | Kailh Box Jade |
| **Buttercream** (ThockBar original, extra creamy) | Cherry MX Red | Boba U4T | Kailh Box White |
| **Abyss** (ThockBar original, the deepest thock) | Akko Lavender Purple | Gateron Brown | Cherry MX Blue |
| Gateron Ink Black V2 | Kailh Box Red | Cherry MX Brown | |
| Gateron Milky Yellow Pro | | Zealios V2 | |
| Cherry MX Black (lubed) | | | |
| Novelkeys Cream | | | |
| Durock Alpaca | | | |

> The sounds are **synthesized** in code: an impact excites keycap/plate resonances, plus a plastic tick, housing noise, tactile bump or click jacket. To tune them, an offline fitter matched each sound's measured profile (energy per frequency band, spectral centroid, decay time):
> - **Cherry MX Black, Red, Brown and Blue** were fitted to measurements of real recordings (the MIT-licensed [Mechvibes](https://github.com/hainguyents13/mechvibes) packs, used for analysis only and not included).
> - **The other switches** were fitted to target profiles shifted from the nearest Cherry recording by each switch's known character (creamy = darker and fuller, marbly = brighter, and so on).
>
> Each profile is *inspired by* the real switch it's named after. They aren't recordings, and the app isn't affiliated with any of these manufacturers.

## Install

Requires macOS 26 and the Swift toolchain (Xcode or Command Line Tools).

```sh
git clone https://github.com/Shadowqsy/ThockBar.git
cd ThockBar
./build.sh          # builds, signs it for this Mac, installs to /Applications
open /Applications/ThockBar.app
```

On first launch, click the keyboard icon in the menu bar, then click **Grant Access**. Turn on ThockBar under *System Settings › Privacy & Security › Input Monitoring*. Sounds start automatically once access is granted. If they don't, click **Relaunch**.

> Each rebuild produces a new local signature, so macOS may ask you to grant Input Monitoring again. If so, remove the old ThockBar entry and add it again.

## Use

Click the menu bar icon to:
- turn sounds on or off
- pick a switch (clicking a card also plays a preview)
- adjust the volume
- turn on Launch at login (off by default)

## Develop

```sh
swift build          # debug build
./test.sh            # run the tests (adds Swift Testing paths when only Command Line Tools are installed)
```

- `Sources/ThockCore/Synth.swift`: the procedural switch synthesizer
- `Sources/ThockCore/Switches.swift`: the switch recipes. Add a switch by appending a `SwitchRecipe`.
- `Sources/ThockBar/`: key listener (CGEvent tap), audio engine and SwiftUI popover

## License

MIT
