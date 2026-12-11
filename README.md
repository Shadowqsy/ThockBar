# ThockBar ⌨️

A tiny macOS menu bar app that plays **real recorded mechanical keyboard sounds** as you type, in any app.

- **11 real recordings built in:** Cherry MX Black, Red, Brown and Blue (on ABS and PBT keycaps), Topre Purple Hybrid, and Everglide Crystal Purple, Oreo and Oreo Classic. Each key plays its own recorded press on key-down and its own release on key-up.
- **Import more packs:** any [Mechvibes](https://mechvibes.com)-format sound pack (folder or ZIP, config v1 or v2) works. mechvibes.com has many community packs, including creamy and thocky ones.
- **Lightweight:** native Swift/SwiftUI with no dependencies. The app is about 5 MB, uses about 25 MB of memory, and idles at 0% CPU (the audio engine sleeps when you stop typing).
- **Private:** the app only listens for key down/up events (read-only) to pick each key's sound. It never records, stores or sends what you type.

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
- pick a sound pack (clicking a card also plays a preview)
- **Import Pack…** to add a Mechvibes pack (right-click an imported pack to remove it)
- adjust the volume
- turn on Launch at login (off by default)

Imported packs are stored in `~/Library/Application Support/ThockBar/Packs/`.

## Develop

```sh
swift build          # debug build
./test.sh            # run the tests (adds Swift Testing paths when only Command Line Tools are installed)
swift scripts/make-icon.swift "$PWD"                      # regenerate the app icon
swift scripts/compact-pack.swift <mechvibes-pack> <out>  # trim + re-encode a pack for bundling
```

- `Sources/ThockCore/`: sound pack config parsing (Mechvibes v1/v2, single/multi) and key-name mapping
- `Sources/ThockBar/`: key listener (CGEvent tap), audio engine, pack library and SwiftUI popover
- `Resources/Packs/`: the bundled packs

## Credits and license

Keyboard sounds from Mechvibes (https://mechvibes.com), recorded by Hai Nguyen, licensed
[CC BY 4.0](https://creativecommons.org/licenses/by/4.0/). ThockBar trimmed them to the
keystroke sounds and re-encoded them; see [LICENSE-SOUNDS.md](LICENSE-SOUNDS.md).

ThockBar's code is MIT licensed (see [LICENSE](LICENSE)).
