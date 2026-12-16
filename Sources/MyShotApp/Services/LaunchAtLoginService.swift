import Foundation
import ServiceManagement

/// Starts myShot when the user logs in, through the system's Login Items (macOS 13+).
/// The state lives in System Settings → General → Login Items, not in myShot's config,
/// so it is read from there each time instead of being cached.
enum LaunchAtLoginService {
    static var isEnabled: Bool {
        SMAppService.mainApp.status == .enabled
    }

    /// True when the user must still allow myShot in System Settings → Login Items.
    static var needsApproval: Bool {
        SMAppService.mainApp.status == .requiresApproval
    }

    static func setEnabled(_ enabled: Bool) throws {
        if enabled {
            try SMAppService.mainApp.register()
        } else {
            try SMAppService.mainApp.unregister()
        }
    }

    static func openLoginItemsSettings() {
        SMAppService.openSystemSettingsLoginItems()
    }
}
