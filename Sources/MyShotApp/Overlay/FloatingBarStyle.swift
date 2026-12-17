import AppKit
import SwiftUI

/// The look of the dark bars that float over a capture or a pin (the capture toolbar and its rows,
/// the pin's annotation bar), kept in one place so they stay the same as they change.
enum FloatingBarStyle {
    /// Near-black and almost opaque: readable over any screen content, light or dark.
    static let background = Color(nsColor: NSColor(white: 0.11, alpha: 0.94))
}
