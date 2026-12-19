<div align="center">

<img src="./assets/macos/AppIcon.png" alt="myShot" width="128" height="128" />

# myShot

**A fast, private screenshot and screen recording tool for macOS.**
Native Swift, about a 4 MB download, and offline by default.

[![CI](https://github.com/xmllein/myShot/actions/workflows/ci.yml/badge.svg)](https://github.com/xmllein/myShot/actions/workflows/ci.yml)
[![Release](https://img.shields.io/github/v/release/xmllein/myShot)](https://github.com/xmllein/myShot/releases)
[![macOS 13+](https://img.shields.io/badge/macOS-13.0%2B-000000?logo=apple&logoColor=white)](https://www.apple.com/macos/)
[![Swift 5.10](https://img.shields.io/badge/Swift-5.10%2B-F05138?logo=swift&logoColor=white)](https://swift.org)
[![License: MIT / Apache-2.0](https://img.shields.io/badge/License-MIT%20%2F%20Apache--2.0-blue.svg)](#license)
[![Offline by default](https://img.shields.io/badge/Privacy-Offline%20by%20default-2EA44F)](#privacy)

**English** | [简体中文](./README.zh-CN.md) | [繁體中文](./README.zh-TW.md)

</div>

---

## Install

**Homebrew**

```bash
brew tap xmllein/myshot https://github.com/xmllein/myShot
brew install --cask myshot
```

**Download**: get the Apple Silicon (`arm64`) or Universal `.dmg` from [GitHub Releases](https://github.com/xmllein/myShot/releases). Releases are signed with an Apple Developer ID and notarized, so macOS opens them without warnings.

Requires **macOS 13** or later (macOS 14+ recommended).

---

## Why myShot?

- **Private by default**: no account, no telemetry, no uploads. Capturing, recording, and text recognition all run on your Mac. The only network request is an optional update check, and it is off by default. [Details](#privacy)
- **Native and tiny**: built with SwiftUI, AppKit, ScreenCaptureKit, Vision, and AVFoundation. No Electron, instant startup.
- **Keyboard first**: every capture mode, annotation tool, and output action has a global hotkey or a single key.
- **Three languages**: English, Simplified Chinese, and Traditional Chinese. Follows your system language or switch anytime in Settings.

---

## Features

| Feature | What it does |
| :--- | :--- |
| **Capture** | Area or window capture across multiple Retina displays, with window snapping, `⇧ + Click` multi-window capture, last-area replay, window under cursor, and delayed capture. |
| **Annotate** | Rectangle and ellipse (outlined or filled), arrow, line, pen, mosaic, highlight, text (with CJK input, four fonts, and an outline), step numbers, a pixel ruler, spotlight, magnifier, and emoji stamps. Each tool keeps its own color and width (and can have its own default), and unused tools can be moved off the toolbar. Everything stays editable. Open any image file to annotate it too. |
| **Auto-redact** | Press `I` to cover emails, phone numbers, tokens, passwords, ID and bank card numbers, detected on your Mac. |
| **Frames** | Wrap captures in a MacBook, iMac, Studio Display, iPhone, iPad, or macOS window frame on a transparent or gradient backdrop. |
| **Pin** | Keep any capture on top of all Spaces and full-screen apps. Zoom, adjust opacity, annotate, compare with a translucent overlay and grid, or click through. |
| **Scrolling capture** | Scroll a page manually or with Auto-Scroll and get one stitched image with a live preview. |
| **Recording** | MP4 or MOV up to 60 fps and GIF up to 30 fps, with system audio, microphone, camera picture-in-picture, and keystroke and click highlights. |
| **Text and QR codes** | Recognize Chinese, English, Japanese, and Korean text from any area, and read QR codes and barcodes while capturing. |
| **Color picker** | Copy any pixel as `#HEX`, `HEX`, or `rgb()` with a single key. |
| **History** | Search past captures, edit their annotations again, or pin them again. |
| **Automation** | URL scheme, macOS Shortcuts, and Raycast. |

<p align="center">
  <img src="./assets/toolbar-guide-en.png" alt="myShot capture toolbar guide" width="100%" />
</p>

---

## Keyboard Shortcuts

### Global hotkeys

Change any of them in *Settings → Hotkeys*: click the hotkey, then press a new combination.

| Action | Shortcut |
| :--- | :--- |
| Capture | `⌃ ⇧ A` |
| Recognize Text | `⌃ ⇧ O` |
| Start / Stop Recording | `⌃ ⇧ W` |
| Pin from Clipboard | `⌃ ⇧ S` |
| Capture Last Area, Capture Window Under Cursor, Delayed Capture, History, Capture Full Screen, Scrolling Capture, Frame Clipboard Image | Unset; set them in Settings |

The defaults use `⌃ ⇧` because `⌥` and a letter types a character (å, ß, ø…) that a global hotkey would take away. Before 1.0.7 the defaults were `⌥` and a letter; updating keeps the hotkeys you have.

### While capturing

| When | Action | Key |
| :--- | :--- | :--- |
| Before selecting | Copy color as `#HEX` / `HEX` / `rgb()` (the capture stays open; `Esc` leaves) | `H` (or `C`) / `⇧ H` / `R` |
| Before selecting | Select several windows | `⇧ + Click` |
| Annotating | Select / delete an annotation | `V` / `Delete` |
| Annotating | Rectangle / ellipse / arrow / pen | `R` / `E` / `A` / `P` |
| Annotating | Mosaic / highlight / text / step number | `M` / `H` / `X` / `N` |
| Annotating | Line / ruler | `L` / `U` |
| Annotating | Spotlight / magnifier / emoji stamp | `F` / `Z` / `K` |
| Annotating | Auto-redact | `I` |
| Annotating | Change width, font size, or mosaic size | Scroll |
| Annotating | Undo / redo | `⌘ Z` / `⌘ ⇧ Z` |
| Finishing | Copy / save / pin / cancel | `Enter` / `Space` (or `⌘ S`) / `T` / `Esc` |
| Finishing | Save As (choose folder, name, and format) | `⌘ ⇧ S` |
| Finishing | Scrolling capture / record / recognize text | `S` / `W` / `O` |

### Pinned images

| Action | Control |
| :--- | :--- |
| Zoom (25%–400%) | Scroll |
| Opacity | `⌘ + Scroll`, or the slider at the top |
| Annotate | `A` (`⌘ Z` / `⌘ ⇧ Z` to undo / redo) |
| Compare overlay / grid | `C` / `G` |
| Move by 1px / 10px | Arrow keys / `⇧ + Arrow keys` |
| Reset size / copy | Right-click |
| Drag the image into another app | `⌥ + Drag` |
| Close | Double-click (can be turned off) or `Esc`; *Reopen Closed Pin* in the menu bar brings it back |

### History

| Action | Control |
| :--- | :--- |
| Preview | `Space` (Quick Look) |
| Edit again | Double-click or `Enter` |
| Select | Click, `⌘ + Click`, `⇧ + Click`, arrow keys, `⌘ A` |
| Delete / undo | `⌫` / `⌘ Z` (for a few seconds) |
| Use in another app | Drag the thumbnail |
| Export to a folder | `⌘ E` or *Export…* (the selected captures) |

---

## Privacy

myShot is **offline by default**:

- **No account, no telemetry, no analytics.**
- **Everything runs on your Mac**: capture, recording, OCR, QR and barcode reading, and auto-redaction use on-device Apple frameworks.
- **One optional network request**: the update check. It is off by default, connects to GitHub only when you turn it on or click *Check Now*, and sends only the app version.
- **History stays on your Mac** in `~/Library/Application Support/io.myshot.myShot/`. Redacted captures are stored without the original. Clear it anytime in the History window.
- **The clipboard is read only when you ask** (pinning or framing from the clipboard). myShot never watches it in the background.
- **Microphone and camera** are used only while recording with those options on, and the recording bar shows when they are active.

The same summary is in *Settings → General → Privacy*, with a button to open the data folder.

---

## Permissions

| Permission | Needed for |
| :--- | :--- |
| **Screen & System Audio Recording** (required) | Capturing and recording. Enable myShot in *System Settings → Privacy & Security*, then relaunch. *Settings → General* shows the current status. |
| **Accessibility** (optional) | Auto-Scroll in scrolling capture. Manual scrolling works without it. |
| **Input Monitoring** (optional) | Keystroke highlights in recordings. |
| **Microphone / Camera** (optional) | Recording with the microphone or camera picture-in-picture turned on. |

---

## Automation

- **URL scheme**: `myshot://capture`, `capture-last`, `capture-window`, `capture-fullscreen`, `ocr`, `record`, `pin`, `delayed?seconds=3`, `beautify`, `history`, `preferences?tab=record`
- **macOS Shortcuts**: search for `myShot` in the Shortcuts app.
- **Raycast**: add [integrations/raycast](./integrations/raycast/README.md) under *Raycast → Extensions → Script Commands*.

---

## Build from Source

Requires Swift 5.10+ (Xcode Command Line Tools).

```bash
# Run the tests
swift test

# Build, bundle, sign, and launch
./scripts/dev-app.sh

# Optimized release build (~1–3 MB)
MYSHOT_BUILD_CONFIG=release ./scripts/dev-app.sh
```

`dev-app.sh` bundles `.build/<config>/myShot.app`, signs it with a local `myShot Dev` certificate if you have one (ad-hoc otherwise), and launches it in the menu bar.

<details>
<summary>Project structure</summary>

```text
myShot/
├── Package.swift                         # SwiftPM manifest (macOS 13+)
├── assets/macos/                         # Info.plist, icon, entitlements, permission prompt translations
├── scripts/                              # dev-app.sh, release.sh, update-homebrew-cask.sh
├── integrations/raycast/                 # Raycast script commands
├── Tests/MyShotAppTests/                 # XCTest suite
└── Sources/MyShotApp/
    ├── MyShotApp.swift                   # App entry, menu bar, capture orchestration
    ├── Models/                           # Config, history, export engine, L10n, hotkey display
    ├── Overlay/                          # Capture canvas, toolbar, scrolling capture, recording, OCR window
    ├── Pin/                              # Pinned image windows, countdown and toast HUDs
    ├── Services/                         # ScreenCaptureKit, recorder, OCR, barcode, redaction, hotkeys, updates
    └── Settings/                         # SwiftUI settings and history
```

Settings are stored in `~/Library/Application Support/io.myshot.myShot/config.json`.

</details>

---

## Release History

See [CHANGELOG.md](./CHANGELOG.md). Have an idea? Open a [GitHub Issue](https://github.com/xmllein/myShot/issues).

---

## Contributing & Security

- Development setup and pull requests: [CONTRIBUTING.md](./CONTRIBUTING.md)
- Community guidelines: [CODE_OF_CONDUCT.md](./CODE_OF_CONDUCT.md)
- Report a vulnerability privately: [SECURITY.md](./SECURITY.md)

---

## License

Dual-licensed under your choice of the [MIT License](./LICENSE-MIT) or the [Apache License, Version 2.0](./LICENSE-APACHE).
