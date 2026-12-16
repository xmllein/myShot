<div align="center">

<img src="./assets/macos/AppIcon.png" alt="myShot" width="128" height="128" />

# myShot

**Fast, lightweight, local-first macOS screenshot, annotation, pin, scrolling capture, OCR, and screen recording tool — built in 100% native Swift.**

[![CI](https://github.com/xmllein/myShot/actions/workflows/ci.yml/badge.svg)](https://github.com/xmllein/myShot/actions/workflows/ci.yml)
[![Release](https://img.shields.io/github/v/release/xmllein/myShot)](https://github.com/xmllein/myShot/releases)
[![macOS 13+](https://img.shields.io/badge/macOS-13.0%2B-000000?logo=apple&logoColor=white)](https://www.apple.com/macos/)
[![Swift 5.10](https://img.shields.io/badge/Swift-5.10%2B-F05138?logo=swift&logoColor=white)](https://swift.org)
[![License: MIT / Apache-2.0](https://img.shields.io/badge/License-MIT%20%2F%20Apache--2.0-blue.svg)](#license)
[![Offline by default](https://img.shields.io/badge/Privacy-Offline%20by%20default-2EA44F)](#privacy--local-first)

**English** | [简体中文](./README.zh-CN.md)

</div>

---

## Why myShot?

- **Private by Default**: Offline by default — no account, no telemetry, no uploads. Screenshots, recordings, and Chinese/English OCR run entirely on your Mac. The only network request is an optional update check, off by default.
- **100% Native Apple Stack**: Built purely with `SwiftUI`, `AppKit`, `ScreenCaptureKit`, `CoreImage`, `Vision`, and `AVFoundation` — zero Electron overhead, tiny binary (~1–3 MB release build), instant startup.
- **Keyboard-Driven Workflow**: Every capture mode, annotation tool, color format, and export action is reachable via clean single-key or global shortcuts.
- **Bilingual Native UI**: Built-in English and Simplified Chinese interface switching (`Follow System` / `English` / `简体中文`) with a guided Quick Start dashboard.

---

## Features

| Category | Capabilities |
| :--- | :--- |
| **Multi-Monitor Retina Capture** | Concurrent `ScreenCaptureKit` display capture with per-screen DPI preservation, automatic window snapping, multi-window `⇧+Click` composition, last-area replay, cursor-window capture, and delayed countdown HUD. |
| **Vector Annotations & Smart Redaction** | Editable Rectangle, Ellipse, Arrow, Freehand, GPU `CoreImage` Mosaic, Highlight, native CJK IME Text, and Step Counters, plus 1-click **Local Smart Auto-Redaction (`I`)** for emails, phones, tokens, and IDs. |
| **Beautify & Device Frames** | 10 high-DPI vector hardware mockups (`MacBook Air 13"`, `MacBook Air M2`, `MacBook Pro 14"/16"`, `iMac 24"`, `Studio Display`, `iPhone 16 Pro`, `iPad Pro`, `macOS Window`, `Gradient Only`), transparent PNG or curated gradient backdrops, 1-click clipboard framing, and dedicated "Try Now" flow. |
| **Floating Pin Windows** | Borderless `NSPanel` pins floating above all macOS Spaces and full-screen apps, with direct vector annotation (`A`), translucent **UI Compare Mode (`C`)** with 16px alignment grid (`G`), 1px/10px arrow nudging, click-through, zoom (25%–400%), and opacity controls. |
| **Scrolling Long Capture** | Live vertical stitching engine with real-time preview strip, manual trackpad/wheel scrolling, and optional Auto-Scroll (via Accessibility). |
| **Pro Screen Recording & GIF** | Pre-recording floating setup bar (`MP4` / `MOV` / `GIF`, 15/30/60 fps) with **Mic + System Audio dual-track mixing**, **Camera Picture-in-Picture (PiP)** overlay, **Keystroke & Mouse Click highlights**, 3-second countdown HUD, and compact pause/stop pill. |
| **Offline OCR & QR / Barcode** | On-device Apple Vision Chinese & English text extraction (editable result window, reversible line-merging) plus instant **QR / Barcode detection** in the capture overlay with 1-click copy or URL open. |
| **Pixel Color Picker** | Crosshair + zoomed pixel loupe with single-key `#HEX`, raw `HEX`, and CSS `rgb(...)` copy before dragging a selection. |

---

## Capture Toolbar Guide

<p align="center">
  <img src="./assets/toolbar-guide-en.png" alt="myShot Capture Toolbar Guide" width="100%" />
</p>

---

## Keyboard Shortcuts

### Global Hotkeys

| Action | Shortcut |
| :--- | :--- |
| Capture | `⌥ A` |
| Capture Last Area | `⌥ L` |
| Capture Window Under Cursor | `⌥ Z` |
| Pin from Clipboard | `⌥ S` |
| Delayed Capture | `⌥ D` |
| Capture Text (OCR) | `⌥ O` |
| Start / Stop Recording | `⌥ W` |
| History | `⌥ H` |

### Inside Capture Overlay

| Context | Action | Key |
| :--- | :--- | :--- |
| **Pre-Selection** | Copy `#HEX` / raw `HEX` / `rgb(...)` | `H` (or `C`) / `⇧ H` / `R` |
| **Pre-Selection** | Multi-window selection | `⇧ + Click` |
| **Annotations** | Select / Edit / Delete drawn annotations | `V` / `Delete` |
| **Annotations** | Rect / Ellipse / Arrow / Freehand | `R` / `E` / `A` / `P` |
| **Annotations** | Mosaic / Highlight / Text / Counter | `M` / `H` / `X` / `N` |
| **Annotations** | Local Smart Auto-Redaction (auto-blur PII/tokens) | `I` |
| **Annotations** | Adjust stroke / font / mosaic size | Scroll Wheel / Two-Finger Scroll |
| **Annotations** | Undo / Redo | `⌘ Z` / `⌘ ⇧ Z` |
| **Actions** | Copy / Save / Pin / Cancel | `Enter` / `Space` (or `⌘ S`) / `T` / `Esc` |
| **Actions** | Scrolling Capture / Record / OCR | `S` / `W` / `O` |

### Floating Pin Windows

| Action | Control |
| :--- | :--- |
| Zoom (25%–400%) | Scroll Wheel / Trackpad |
| Adjust Opacity | `⌘ + Scroll` or hover top bar |
| Direct Vector Annotation | `A` (with `⌘ Z` / `⌘ ⇧ Z` Undo/Redo) |
| Translucent UI Compare Mode / Alignment Grid | `C` / `G` (presets 30%/50%/70% + click-through) |
| Pixel Nudging (1px / 10px) | `← ↑ → ↓` / `⇧ + Arrows` |
| Reset 1:1 / Copy Image | Right-Click menu |
| Close Pin | Double-Click or `Esc` |

---

## Quick Start

### Requirements

- **macOS 13.0+** (macOS 14.0+ recommended for `SCScreenshotManager`)
- **Swift 5.10+** / Xcode Command Line Tools

### Install via Homebrew Cask

```bash
brew tap xmllein/myshot https://github.com/xmllein/myShot
brew install --cask myshot
```

### Download Prebuilt Release

Download the latest **Apple Silicon (`arm64`)** or **Universal** `.dmg` / `.zip` package from [GitHub Releases](https://github.com/xmllein/myShot/releases). Starting with `v1.0.0`, official releases are **signed with an Apple Developer ID and notarized** by Apple for zero Gatekeeper warnings.

### Automation (URL Scheme / Shortcuts / Raycast)

- **URL Scheme**: `myshot://capture`, `myshot://capture-last`, `myshot://capture-window`, `myshot://ocr`, `myshot://record`, `myshot://pin`, `myshot://delayed?seconds=3`, `myshot://beautify`, and `myshot://history`.
- **macOS Shortcuts**: built-in `AppIntents` actions — search for `myShot` in the Shortcuts app or Spotlight.
- **Raycast Script Commands**: add [integrations/raycast](./integrations/raycast/README.md) in `Raycast → Extensions → Script Commands`.

### Build, Test & Run from Source

```bash
# Run unit tests
swift test

# Build, bundle, sign & launch
./scripts/dev-app.sh
```

For an optimized compact release build (~1–3 MB):

```bash
MYSHOT_BUILD_CONFIG=release ./scripts/dev-app.sh
```

The script compiles `myshot`, bundles `myShot.app` under `.build/<config>/myShot.app`, signs it (automatically using a local `"myShot Dev"` certificate if present, or ad-hoc `-` otherwise), and launches the app into your menu bar.

### macOS Permissions

1. **Screen & System Audio Recording** *(Required)*:
   Open **System Settings → Privacy & Security → Screen & System Audio Recording**, enable **myShot**, and relaunch the app. You can check and trigger this directly from **Preferences → General**.
2. **Accessibility** *(Optional)*:
   Only required if you use **Auto-Scroll** during Scrolling Capture or **Keystroke Highlights** during Screen Recording. Manual scrolling works without Accessibility permission.
3. **Microphone & Camera** *(Optional)*:
   Only required if you enable **Microphone + System Audio Mixing** or the **Camera Picture-in-Picture (PiP)** overlay during Screen Recording.

---

## Project Structure

```text
myShot/
├── Package.swift                        # SwiftPM manifest (macOS 13+, native frameworks)
├── assets/macos/Info.plist              # App bundle metadata & usage descriptions
├── scripts/dev-app.sh                   # Build, bundle, codesign & launch script
├── scripts/release.sh                   # Release packaging (DMG, ZIP & SHA256SUMS)
├── Tests/MyShotAppTests/                # XCTest unit test suite
└── Sources/MyShotApp/
    ├── MyShotApp.swift                  # App entry point, menu bar & session orchestration
    ├── Models/
    │   ├── AppConfigStore.swift         # Persistent JSON config store & presets
    │   ├── ImageExportEngine.swift      # CoreImage/CoreGraphics export, beautify & mosaic
    │   └── L10n.swift                   # Zero-dependency English / Simplified Chinese helper
    ├── Overlay/
    │   ├── CaptureOverlayWindow.swift   # Full-screen capture canvas, loupe & annotations
    │   ├── OverlayToolbarView.swift     # Floating frosted annotation & action toolbar
    │   ├── ScrollCaptureController.swift# Scrolling capture overlay & live preview strip
    │   ├── RecordSessionController.swift# Pre-record setup bar & active recording pill
    │   ├── RecordOverlays.swift         # Camera PiP, click ripple & keystroke HUD overlays
    │   └── OCRResultWindow.swift        # Editable Apple Vision OCR result window
    ├── Pin/
    │   ├── PinWindowController.swift    # Floating pin window, direct annotation & UI compare
    │   └── CountdownHUDWindow.swift     # Translucent countdown HUD
    ├── Services/
    │   ├── ScreenCaptureService.swift   # ScreenCaptureKit display & window enumeration
    │   ├── ScreenRecorderService.swift  # Hardware MP4/MOV/GIF recorder & DualAudioMixer
    │   ├── ScrollStitchEngine.swift     # Vertical image overlap & stitching engine
    │   ├── OCRService.swift             # On-device Apple Vision text recognition
    │   ├── BarcodeService.swift         # Offline Apple Vision QR / barcode scanner
    │   ├── SmartRedactService.swift     # Local PII / token auto-redaction engine
    │   ├── HotkeyManager.swift          # Carbon global hotkey registration
    │   └── ClipboardService.swift       # Retina-aware clipboard & file export
    └── Settings/
        └── PreferencesView.swift        # Native SwiftUI NavigationSplitView preferences
```

Configuration is stored locally at:
```text
~/Library/Application Support/io.myshot.myShot/config.json
```

---

## Roadmap

### v0.1.0
- [x] Multi-monitor Retina capture (`ScreenCaptureKit`), auto window snapping & `⇧+Click` multi-window composition
- [x] Vector annotations, GPU `CoreImage` mosaic, 10 vector device frames & gradient/transparent beautify export
- [x] Floating pin windows, scrolling long capture, MP4/MOV/GIF screen recording, offline Apple Vision OCR & pixel color picker
- [x] Automated GitHub Releases with dedicated **Apple Silicon (`arm64`)** and **Universal** macOS packages

### v0.2.0 — Productivity & Editing
- [x] Local screenshot history gallery (instant search, re-edit, re-pin, quick cleanup)
- [x] Selectable & editable vector annotations (move, resize, and restyle placed shapes/text)
- [x] Custom filename templates & optional local watermark presets
- [x] Homebrew Cask distribution (`brew install --cask myshot`)

### v0.3.0 — Pro Recording & Smart Local Tools
- [x] Microphone + system audio mixing, webcam overlay, and keystroke/click visualizer for recordings
- [x] On-device QR code / barcode scanning in capture overlay
- [x] Local smart redaction (one-click auto-blur for emails, phone numbers, and tokens)
- [x] Direct annotation & pixel-diff overlay mode on floating Pin windows

### v0.3.1 — Capture & Annotation Polish
- [x] Double-click inside capture selection to Copy / Pin / Save works seamlessly across all active annotation tools

### v1.0.0 — Ecosystem & Automation
- [x] Apple Developer ID code signing & notarization (Hardened Runtime + `notarytool` + `stapler`, zero Gatekeeper warnings)
- [x] Opt-in in-app update notifications via GitHub Releases (disabled by default, zero background network calls)
- [x] URL Scheme (`myshot://`), macOS Shortcuts (`AppIntents`), and Raycast Script Commands (`integrations/raycast/`) integration

### v1.0.1 — Permission UX Polish
- [x] Streamlined Screen Recording permission flow: relies directly on the native macOS system dialog instead of auto-opening Preferences, and removes redundant first-time permission banners from Quick Start & Preferences tabs

### v1.0.2 — Reliability, Performance & Privacy Hardening
- [x] Privacy-safe history storage for mosaic-redacted captures (flattened without leaking unredacted raw images) and real ImageIO-verified WebP / white-flattened JPEG exports
- [x] Background disk I/O for history, config, and manual saves; graceful single-instance handoff (safely finishing active recordings); and 1 GiB memory-bounded GIF recording with real-time frame pacing
- [x] Expanded Luhn bank-card smart redaction, hourly-evaluated update checks, URL window-capture confirmation HUD, and fixed GitHub Actions release workflow

### v1.0.3 — Resilient Update Checks *(Current Release)*
- [x] Automatic fallback to the rate-limit-free GitHub Releases web redirect when unauthenticated GitHub API update checks hit HTTP `403` / `429` on shared egress IPs

> Have a feature idea? Open a [GitHub Issue](https://github.com/xmllein/myShot/issues) to help shape the roadmap.

---

## Privacy & Local-First

myShot is **offline by default**. What that means in practice:

- **No account, no telemetry, no analytics.**
- **Everything runs on your Mac**: capture, recording, OCR, QR / barcode detection, and smart redaction all use on-device Apple frameworks.
- **One optional network request**: the update check. It is off by default, connects to GitHub only when you enable it or click *Check Now*, and sends only the app version.
- **History stays local** in `~/Library/Application Support/io.myshot.myShot/`. Redacted captures are stored flattened, without the unredacted original. Clear it anytime from *Preferences → History*.
- **Clipboard is read only when you ask** (pin or frame from clipboard); myShot never watches it in the background.
- **Microphone and camera** are used only while recording with those options turned on, and the recording bar shows when they are active.

Open *Preferences → General → Privacy* to see this summary in the app and open the data folder.

---

## Contributing & Security

- Read [CONTRIBUTING.md](./CONTRIBUTING.md) for development setup and PR guidelines.
- See [CHANGELOG.md](./CHANGELOG.md) for release history.
- Please follow our [Code of Conduct](./CODE_OF_CONDUCT.md).
- To report a security vulnerability privately, see [SECURITY.md](./SECURITY.md).

---

## License

Dual-licensed under either:

- **MIT License** ([LICENSE-MIT](./LICENSE-MIT))
- **Apache License, Version 2.0** ([LICENSE-APACHE](./LICENSE-APACHE))

at your option.
