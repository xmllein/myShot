# Changelog

All notable changes to **myShot** will be documented in this file.

The format is based on [Keep a Changelog](https://keepachangelog.com/en/1.1.0/),
and this project adheres to [Semantic Versioning](https://semver.org/spec/v2.0.0.html).

## [Unreleased]

### Added
- Automated CI workflow (`swift build` and `swift test` on macOS) and initial unit test suite (`MyShotAppTests`).
- Open-source governance and community documentation (`CONTRIBUTING.md`, `SECURITY.md`, `CODE_OF_CONDUCT.md`, `CHANGELOG.md`, issue forms, and PR template).

## [0.1.0] - 2026-12-15

### Added
- Multi-monitor Retina capture powered by `ScreenCaptureKit` with auto window snapping, `⇧+Click` multi-window composition, last-area replay, cursor-window capture, and delayed countdown HUD.
- Vector annotation suite (Rectangle, Ellipse, Arrow, Freehand, GPU `CoreImage` Mosaic, Highlight, CJK IME Text, Step Counters) with Undo/Redo and live scroll-wheel sizing.
- Beautify & Device Frame export with 10 high-DPI vector hardware mockups and curated gradient or transparent backdrops.
- Floating borderless `NSPanel` pin windows across macOS Spaces and full-screen apps with zoom and opacity controls.
- Vertical scrolling long capture with coarse-to-fine grayscale stitching and optional Auto-Scroll.
- Area screen recording (`MP4` / `MOV` / `GIF`, 15/30/60 fps, system audio, cursor toggle).
- Offline Apple Vision OCR (Chinese & English) with editable result window and reversible line-merging.
- Pixel loupe and color picker (`#HEX`, raw `HEX`, `rgb(...)`).
- Bilingual native UI (`Follow System` / `English` / `简体中文`) and automated GitHub Releases (`arm64` + `universal`).
