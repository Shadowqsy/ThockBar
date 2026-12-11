# ThockBar ⌨️

A tiny app for **Windows** and **macOS** that plays **real recorded mechanical keyboard sounds** as you type, in any app.

- **11 real recordings built in:** Cherry MX Black, Red, Brown and Blue (on ABS and PBT keycaps), Topre Purple Hybrid, and Everglide Crystal Purple, Oreo and Oreo Classic.
- **Every key sounds right:** each key plays its own recorded press when it goes down and its own release when it comes up, never twice, and every pack is levelled to the same loudness.
- **Import more packs:** any [Mechvibes](https://mechvibes.com/sound-packs) sound pack works (ZIP or folder, config v1 or v2), including the many creamy and thocky community packs.
- **Lightweight:** no browser engine inside. The audio device is released when you stop typing, so an idle ThockBar uses no CPU.
- **Private:** ThockBar only notices *that* a key went down or up, to pick its sound. It never records, stores or sends what you type, and it works fully offline.

**Jump to:** [Windows](#windows) · [macOS](#macos) · [Importing sound packs](#importing-sound-packs) · [Troubleshooting](#troubleshooting) · [Building from source](#building-from-source)

---

## Windows

Works on Windows 10 (version 1903 or later) and Windows 11. Nothing else to install: ThockBar runs on the .NET Framework that comes with Windows. It doesn't need admin rights.

### Install

1. Go to the [**latest release**](https://github.com/Shadowqsy/ThockBar/releases/latest) and download **`ThockBar-Windows.zip`**.
2. Right-click the downloaded zip and choose **Extract All…**. Pick a permanent place for it, for example your `Documents` folder or `C:\Users\<you>\Apps`. Don't run it from inside the zip.
3. Open the extracted **`ThockBar`** folder and double-click **`ThockBar.exe`**.
4. Windows may show **"Windows protected your PC"**, because ThockBar isn't signed with a paid certificate. Click **More info**, then **Run anyway**. You only need to do this once.

ThockBar opens its window and adds a ⌨️ keyboard icon to the right end of the taskbar, next to the clock. Start typing in any app and you'll hear it.

> **Can't see the icon?** Windows 11 hides new tray icons. Click the **^** arrow next to the clock to find it. To keep it visible, drag it onto the taskbar, or go to *Settings › Personalization › Taskbar › Other system tray icons* and turn **ThockBar** on.

### Use

**Left-click** the tray icon to open ThockBar:

<img src="docs/windows.png" width="300" alt="The ThockBar window on Windows: on/off switch, pack list, Import Pack, volume, Start with Windows">

| | |
|---|---|
| **Switch** (top right) | Turn the sounds on or off. |
| **Pack list** | Click a pack to use it. It plays a short preview. Right-click a pack to preview it, open its folder, or remove it (imported packs only). |
| **Import Pack…** | Add a sound pack from mechvibes.com. You can also drag a pack's `.zip` onto the window. |
| **Volume** | Release the slider to hear a preview at the new volume. |
| **Start with Windows** | Off by default. Tick it to have ThockBar start when you sign in. |
| **Quit** | Close ThockBar completely. |

**Right-click** the tray icon for quick options: turn sounds on or off, open the packs folder, see the troubleshooting log, get help, or quit.

ThockBar remembers your pack, volume and on/off setting. If you start `ThockBar.exe` again while it's running, the open copy shows its window instead of starting a second one.

### Update

Quit ThockBar (right-click the tray icon › **Quit**), download the new zip, and extract it over the old folder. Your settings and imported packs are kept, since they're stored separately.

### Uninstall

1. Right-click the tray icon › **Quit**. If you ticked *Start with Windows*, untick it first.
2. Delete the `ThockBar` folder.
3. Optional: to remove your imported packs and settings too, delete `%APPDATA%\ThockBar` and `%LOCALAPPDATA%\ThockBar` (paste each into File Explorer's address bar), and the registry key `HKEY_CURRENT_USER\Software\ThockBar`.

### Where things are kept

| What | Where |
|---|---|
| Imported packs | `%APPDATA%\ThockBar\Packs` (right-click the tray icon › **Open Packs Folder**) |
| Settings | `HKEY_CURRENT_USER\Software\ThockBar` |
| Troubleshooting log | `%LOCALAPPDATA%\ThockBar\ThockBar.log` (startup, packs loaded, errors; **never** your keystrokes) |

---

## macOS

Requires macOS 26 and the Swift toolchain (Xcode or the Command Line Tools: `xcode-select --install`).

```sh
git clone https://github.com/Shadowqsy/ThockBar.git
cd ThockBar
./build.sh          # builds, signs it for this Mac, installs to /Applications
open /Applications/ThockBar.app
```

On first launch, click the keyboard icon in the menu bar, then click **Grant Access**. Turn on ThockBar under *System Settings › Privacy & Security › Input Monitoring*. Sounds start automatically once access is granted. If they don't, click **Relaunch**.

> Each rebuild produces a new local signature, so macOS may ask you to grant Input Monitoring again. If so, remove the old ThockBar entry and add it again.

Click the menu bar icon to turn sounds on or off, pick a pack (a click also plays a preview), **Import Pack…**, change the volume, or turn on *Launch at login* (off by default). Imported packs are stored in `~/Library/Application Support/ThockBar/Packs/`.

---

## Importing sound packs

1. Browse [mechvibes.com/sound-packs](https://mechvibes.com/sound-packs). Filter by sound (creamy, thocky, clacky, clicky…) and prefer packs marked as *recorded*.
2. Download a pack. You'll get a `.zip`.
3. In ThockBar, click **Import Pack…** and pick the `.zip`. On Windows you can also drag it onto the window. A folder works too: on Windows pick the `config.json` inside it.

The pack appears under **Imported** and starts playing right away. ThockBar automatically:
- gives every key a release sound, even when the pack only recorded presses;
- cuts out extra sounds that some recordings caught, so a key never plays twice;
- matches the pack's loudness to the others.

Most community packs are licensed for **personal use only**. Keep them on your own computer, and don't redistribute them.

---

## Troubleshooting

**No sound when I type**
- Make sure the switch in ThockBar's window is on, and the volume isn't at zero.
- Check that your sound output isn't muted, and that ThockBar isn't turned down in the *Volume mixer* (Windows: right-click the speaker icon › *Volume mixer*).
- **macOS:** ThockBar needs *Input Monitoring* permission (see [macOS](#macos)).
- **Windows:** keys typed into apps running **as administrator** (for example an admin Terminal or Task Manager) don't reach ThockBar. That's a Windows security rule, and other apps work normally.

**Sound stopped after I changed speakers or headphones (Windows)**
Type a few keys: ThockBar switches to the new default output when it next plays a sound. If it doesn't, quit and start it again.

**A pack won't import, or won't play**
The window shows the reason. On Windows, *Troubleshooting Log* in the tray menu has more detail. Packs need a `config.json` and their audio files (OGG, WAV, MP3, M4A or FLAC).

**Windows "N" editions** (Windows 10/11 N, KN)
The built-in packs use M4A audio, which needs Windows' Media Feature Pack. Install it from *Settings › Apps › Optional features › Add a feature › Media Feature Pack*. Packs using OGG, WAV or MP3 work without it.

**My antivirus flags ThockBar.exe**
ThockBar listens to the keyboard (read-only) to know when to play a sound, which some antivirus tools treat as suspicious in an unsigned app. The full source is here, and every release is built from it by GitHub Actions (see the *Actions* tab). Add an exception if you trust it.

---

## Building from source

**Windows app** (needs the [.NET 8 SDK](https://dotnet.microsoft.com/download). It builds an app for the .NET Framework 4.8 that ships with Windows):

```powershell
dotnet test windows/ThockCore.Tests/ThockCore.Tests.csproj          # core tests
dotnet publish windows/ThockBar/ThockBar.csproj -c Release -o out/ThockBar
out/ThockBar/ThockBar.exe
```

Every push is built and tested by [GitHub Actions](.github/workflows/windows.yml), which also checks that every bundled pack decodes and loads in `ThockBar.exe`. Pushing a `v*` tag publishes `ThockBar-Windows.zip` as a release.

**macOS app:**

```sh
swift build          # debug build
./test.sh            # run the tests (adds Swift Testing paths when only Command Line Tools are installed)
swift scripts/make-icon.swift "$PWD"                      # regenerate the app icon
swift scripts/compact-pack.swift <mechvibes-pack> <out>  # trim + re-encode a pack for bundling
```

**Layout:**
- `Sources/ThockCore/`, `windows/ThockCore/`: pack parsing (Mechvibes v1/v2, single/multi), key names, release splitting and loudness levelling, in Swift and C#. Both are covered by the same tests.
- `Sources/ThockBar/`: the macOS app (CGEvent tap, AVAudioEngine, SwiftUI menu bar popover).
- `windows/ThockBar/`: the Windows app (low-level keyboard hook, WASAPI mixer via NAudio, WinForms tray popup).
- `Resources/Packs/`: the bundled packs, shared by both apps.

## Credits and license

Keyboard sounds from Mechvibes (https://mechvibes.com), recorded by Hai Nguyen, licensed
[CC BY 4.0](https://creativecommons.org/licenses/by/4.0/). ThockBar trimmed them to the
keystroke sounds and re-encoded them; see [LICENSE-SOUNDS.md](LICENSE-SOUNDS.md).

The Windows app uses [NAudio](https://github.com/naudio/NAudio) and
[NVorbis](https://github.com/NVorbis/NVorbis) (MIT) and [Json.NET](https://www.newtonsoft.com/json) (MIT).

ThockBar's code is MIT licensed (see [LICENSE](LICENSE)).
