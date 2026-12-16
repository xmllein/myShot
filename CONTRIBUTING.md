# Contributing to myShot

Thank you for your interest in contributing to **myShot**! We welcome bug reports, feature suggestions, documentation improvements, localization updates, and pull requests.

## Development Environment

- **macOS 13.0+** (macOS 14.0+ recommended)
- **Swift 5.10+** / Xcode Command Line Tools

### Build, Run & Test

```bash
# Run unit tests
swift test

# List compiler warnings, once each (CI runs the same check)
swift build --build-tests 2>&1 | tee build.log
./scripts/check-warnings.sh build.log

# Build, bundle, sign, and launch myShot.app
./scripts/dev-app.sh

# Build a compact release app bundle
MYSHOT_BUILD_CONFIG=release ./scripts/dev-app.sh
```

> **Note on macOS permissions**: Running the app locally requires granting **Screen & System Audio Recording** permission in **System Settings → Privacy & Security**.

## Project Principles

1. **100% Native Apple Stack**: Keep dependencies zero/minimal and rely on native frameworks (`AppKit`, `SwiftUI`, `ScreenCaptureKit`, `CoreImage`, `Vision`, `AVFoundation`).
2. **Local-First & Private**: Never introduce network telemetry, analytics, or external cloud uploads.
3. **Bilingual UI**: Any user-facing strings should provide both Simplified Chinese and English via `L10n.t(...)`.
4. **Performance & Footprint**: Keep capture latency low and binary size small.

## Pull Request Guidelines

1. Fork the repository and create a topic branch from `main` (e.g., `feat/custom-filename` or `fix/scroll-stitch-offset`).
2. Keep changes focused and well-scoped.
3. Add or update unit tests in `Tests/MyShotAppTests/` when changing models, configuration, stitching, or export logic.
4. Run `swift test` and `./scripts/dev-app.sh` locally before opening a PR, and do not add compiler warnings: CI marks each one on its line.
5. Fill out the pull request template clearly, including screenshots or recordings for UI changes.

## Reporting Issues

- Use the [Bug Report](https://github.com/xmllein/myShot/issues/new?template=bug_report.yml) template for bugs.
- Use the [Feature Request](https://github.com/xmllein/myShot/issues/new?template=feature_request.yml) template for enhancements.
- For security vulnerabilities, please follow [SECURITY.md](./SECURITY.md) instead of opening a public issue.

## Licensing

By contributing to myShot, you agree that your contributions will be dual-licensed under the **MIT License** ([LICENSE-MIT](./LICENSE-MIT)) and the **Apache License, Version 2.0** ([LICENSE-APACHE](./LICENSE-APACHE)).
