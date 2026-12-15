import AppKit

/// Centralized provider for myShot's unified application icon across the menu bar and in-app UI.
enum AppBrandIcon {
    /// Loads the app's macOS bundle icon (`AppIcon.icns`), falling back to `NSApp.applicationIconImage` when bundled.
    static func appIcon() -> NSImage? {
        if let url = Bundle.main.url(forResource: "AppIcon", withExtension: "icns"),
           let image = NSImage(contentsOf: url) {
            return image
        }
        if Bundle.main.bundlePath.hasSuffix(".app"),
           let image = NSApplication.shared.applicationIconImage {
            return image
        }
        return nil
    }

    /// Renders the app icon at crisp Retina resolution for the macOS menu bar (`NSStatusItem`).
    /// Note: macOS app icons include ~8% transparent grid padding around the squircle, so a 21pt
    /// canvas produces a ~17.7pt visible squircle matching standard 18pt menu bar icons.
    static func menuBarIcon(pointSize: CGFloat = 21) -> NSImage {
        if let source = appIcon() {
            let size = NSSize(width: pointSize, height: pointSize)
            let rendered = NSImage(size: size, flipped: false) { rect in
                NSGraphicsContext.current?.imageInterpolation = .high
                source.draw(
                    in: rect,
                    from: .zero,
                    operation: .sourceOver,
                    fraction: 1.0
                )
                return true
            }
            rendered.isTemplate = false
            rendered.accessibilityDescription = "myShot"
            return rendered
        }
        let fallback = NSImage(systemSymbolName: "viewfinder", accessibilityDescription: "myShot") ?? NSImage()
        fallback.isTemplate = true
        return fallback
    }
}
