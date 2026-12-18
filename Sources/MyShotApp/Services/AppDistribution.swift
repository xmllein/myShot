import Foundation

/// Compile-time and runtime capabilities that differ between direct distribution
/// (GitHub Releases / Homebrew) and the Mac App Store (App Sandbox).
enum AppDistribution {
    #if APP_STORE
    static let isAppStore = true
    #else
    static let isAppStore = false
    #endif

    /// True when the current process runs inside macOS App Sandbox.
    static var isSandboxed: Bool {
        ProcessInfo.processInfo.environment["APP_SANDBOX_CONTAINER_ID"] != nil
    }

    /// Mac App Store Guideline 2.4.5(iv) prohibits external in-app update checkers.
    static var supportsInAppUpdateChecks: Bool { !isAppStore }

    /// Synthesizing scroll wheel events into other apps requires Accessibility and is
    /// disallowed in App Sandbox / Mac App Store builds. Manual scrolling stays enabled.
    static var supportsAutoScrollCapture: Bool { !isAppStore }

    /// Monitoring global keystrokes across other apps requires Input Monitoring;
    /// Mac App Store builds keep mouse click ripples without requesting Input Monitoring.
    static var supportsGlobalKeystrokeMonitoring: Bool { !isAppStore }

    /// Default folder for saved captures and recordings.
    /// Direct builds use Desktop; App Sandbox builds default to a writable folder inside
    /// the app container until the user grants access to an external folder via Choose…
    static func defaultSaveDirectoryPath(isSandboxed: Bool = Self.isSandboxed) -> String {
        if isSandboxed {
            if let docs = FileManager.default.urls(for: .documentDirectory, in: .userDomainMask).first {
                return docs.appendingPathComponent("myShot", isDirectory: true).path
            }
        }
        return FileManager.default.urls(for: .desktopDirectory, in: .userDomainMask).first?.path
            ?? NSHomeDirectory()
    }
}
