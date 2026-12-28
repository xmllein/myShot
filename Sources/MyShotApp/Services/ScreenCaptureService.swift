import AppKit
import CoreGraphics
import Foundation
import ScreenCaptureKit

struct DisplayCaptureResult {
    let displayID: CGDirectDisplayID
    let screenFrame: NSRect      // AppKit global coordinates (bottom-left origin)
    let cgBounds: CGRect         // CoreGraphics global coordinates (top-left origin)
    let logicalWidth: CGFloat
    let logicalHeight: CGFloat
    let scaleFactor: CGFloat
    let image: CGImage
}

struct DetectedWindow {
    let id: CGWindowID
    let appName: String
    let title: String
    /// Bounds in display-local top-left coordinates (matching `CaptureCanvasView` flipped coordinates),
    /// clipped to the display.
    let rectTopLeft: CGRect
    /// The whole window in the same coordinates, which can reach past the display's edges.
    let fullRectTopLeft: CGRect

    init(id: CGWindowID, appName: String, title: String, rectTopLeft: CGRect, fullRectTopLeft: CGRect? = nil) {
        self.id = id
        self.appName = appName
        self.title = title
        self.rectTopLeft = rectTopLeft
        self.fullRectTopLeft = fullRectTopLeft ?? rectTopLeft
    }
}

enum ScreenCaptureService {
    static func hasPermission() -> Bool {
        CGPreflightScreenCaptureAccess()
    }

    @discardableResult
    static func requestPermission() -> Bool {
        CGRequestScreenCaptureAccess()
    }

    static func displayID(for screen: NSScreen) -> CGDirectDisplayID {
        if let num = screen.deviceDescription[NSDeviceDescriptionKey("NSScreenNumber")] as? NSNumber {
            return CGDirectDisplayID(num.uint32Value)
        }
        return CGMainDisplayID()
    }

    /// CoreGraphics bounds (global, top-left origin) of every display that is active right now.
    static func activeDisplayBounds() -> [CGDirectDisplayID: CGRect] {
        var count: UInt32 = 0
        guard CGGetActiveDisplayList(0, nil, &count) == .success, count > 0 else { return [:] }
        var ids = [CGDirectDisplayID](repeating: 0, count: Int(count))
        var filled: UInt32 = 0
        guard CGGetActiveDisplayList(count, &ids, &filled) == .success else { return [:] }
        var result: [CGDirectDisplayID: CGRect] = [:]
        for id in ids.prefix(Int(filled)) {
            result[id] = CGDisplayBounds(id)
        }
        return result
    }

    /// Return the NSScreen currently containing the mouse cursor (falls back to main/first screen).
    static func screenUnderCursor() -> NSScreen? {
        let loc = NSEvent.mouseLocation
        return NSScreen.screens.first(where: { $0.frame.contains(loc) })
            ?? NSScreen.main
            ?? NSScreen.screens.first
    }

    /// Global mouse cursor location in top-left CoreGraphics screen coordinates.
    static func currentCursorTopLeft() -> CGPoint {
        let loc = NSEvent.mouseLocation
        let mainHeight = CGDisplayBounds(CGMainDisplayID()).height
        return CGPoint(x: loc.x, y: mainHeight - loc.y)
    }

    /// Capture ALL connected macOS displays concurrently at each display's native Retina resolution.
    static func captureAllDisplays(showCursor: Bool, hidesDesktopIcons: Bool = false) async -> [DisplayCaptureResult] {
        let screens = NSScreen.screens
        guard !screens.isEmpty else { return [] }

        if #available(macOS 14.0, *) {
            do {
                let content = try await SCShareableContent.excludingDesktopWindows(false, onScreenWindowsOnly: true)
                let scByID: [CGDirectDisplayID: SCDisplay] = Dictionary(
                    uniqueKeysWithValues: content.displays.map { ($0.displayID, $0) }
                )
                let excludedWindows = hidesDesktopIcons ? desktopIconWindows(in: content) : []

                var results: [DisplayCaptureResult] = []
                await withTaskGroup(of: DisplayCaptureResult?.self) { group in
                    for screen in screens {
                        let dID = displayID(for: screen)
                        let screenFrame = screen.frame
                        let scale = screen.backingScaleFactor
                        let cgBounds = CGDisplayBounds(dID)
                        let colorSpaceName = screen.colorSpace?.cgColorSpace?.name
                        let scDisplay = scByID[dID]

                        group.addTask {
                            if let scDisplay {
                                if let img = await captureSCDisplay(
                                    scDisplay,
                                    excludingWindows: excludedWindows,
                                    logicalSize: cgBounds.size,
                                    scale: scale,
                                    showCursor: showCursor,
                                    colorSpaceName: colorSpaceName
                                ) {
                                    let actualScale = max(1.0, CGFloat(img.width) / max(1.0, cgBounds.width))
                                    return DisplayCaptureResult(
                                        displayID: dID,
                                        screenFrame: screenFrame,
                                        cgBounds: cgBounds,
                                        logicalWidth: cgBounds.width,
                                        logicalHeight: cgBounds.height,
                                        scaleFactor: actualScale,
                                        image: img
                                    )
                                }
                            }
                            return fallbackCapture(displayID: dID, screenFrame: screenFrame, cgBounds: cgBounds)
                        }
                    }

                    for await item in group {
                        if let item {
                            results.append(item)
                        }
                    }
                }
                if !results.isEmpty {
                    return results
                }
            } catch {
                NSLog("[myShot] ScreenCaptureKit multi-display failed: \(error.localizedDescription)")
            }
        }

        return screens.compactMap { screen in
            let dID = displayID(for: screen)
            return fallbackCapture(displayID: dID, screenFrame: screen.frame, cgBounds: CGDisplayBounds(dID))
        }
    }

    /// Capture only the display currently containing the mouse cursor.
    static func captureDisplayUnderCursor(showCursor: Bool, hidesDesktopIcons: Bool = false) async -> DisplayCaptureResult? {
        guard let screen = screenUnderCursor() else { return nil }
        return await captureDisplay(screen: screen, showCursor: showCursor, hidesDesktopIcons: hidesDesktopIcons)
    }

    /// Finder's desktop-icon windows: Finder windows below the normal window level.
    @available(macOS 14.0, *)
    private static func desktopIconWindows(in content: SCShareableContent) -> [SCWindow] {
        content.windows.filter { window in
            window.owningApplication?.bundleIdentifier == "com.apple.finder" && window.windowLayer < 0
        }
    }

    /// Capture a specific NSScreen at its native Retina resolution.
    static func captureDisplay(
        screen: NSScreen,
        showCursor: Bool,
        excludingOwnApp: Bool = false,
        hidesDesktopIcons: Bool = false
    ) async -> DisplayCaptureResult? {
        let dID = displayID(for: screen)
        let screenFrame = screen.frame
        let scale = screen.backingScaleFactor
        let cgBounds = CGDisplayBounds(dID)
        let colorSpaceName = screen.colorSpace?.cgColorSpace?.name

        if #available(macOS 14.0, *) {
            do {
                let content = try await SCShareableContent.excludingDesktopWindows(false, onScreenWindowsOnly: true)
                if let scDisplay = content.displays.first(where: { $0.displayID == dID }) {
                    var excludedApps: [SCRunningApplication] = []
                    var excludedWindows: [SCWindow] = []
                    let myPID = ProcessInfo.processInfo.processIdentifier
                    if hidesDesktopIcons {
                        // One filter cannot exclude both apps and windows, so myShot's own windows
                        // are listed one by one next to the desktop icons.
                        excludedWindows = desktopIconWindows(in: content)
                        if excludingOwnApp {
                            excludedWindows += content.windows.filter { $0.owningApplication?.processID == myPID }
                        }
                    } else if excludingOwnApp {
                        excludedApps = content.applications.filter { $0.processID == myPID }
                    }
                    if let img = await captureSCDisplay(
                        scDisplay,
                        excludingApplications: excludedApps,
                        excludingWindows: excludedWindows,
                        logicalSize: cgBounds.size,
                        scale: scale,
                        showCursor: showCursor,
                        colorSpaceName: colorSpaceName
                    ) {
                        let actualScale = max(1.0, CGFloat(img.width) / max(1.0, cgBounds.width))
                        return DisplayCaptureResult(
                            displayID: dID,
                            screenFrame: screenFrame,
                            cgBounds: cgBounds,
                            logicalWidth: cgBounds.width,
                            logicalHeight: cgBounds.height,
                            scaleFactor: actualScale,
                            image: img
                        )
                    }
                }
            } catch {
                NSLog("[myShot] ScreenCaptureKit captureDisplay(\(dID)) failed: \(error.localizedDescription)")
            }
        }

        return fallbackCapture(displayID: dID, screenFrame: screenFrame, cgBounds: cgBounds)
    }

    @available(macOS 14.0, *)
    private static func captureSCDisplay(
        _ scDisplay: SCDisplay,
        excludingApplications: [SCRunningApplication] = [],
        excludingWindows: [SCWindow] = [],
        logicalSize: CGSize,
        scale: CGFloat,
        showCursor: Bool,
        colorSpaceName: CFString? = nil
    ) async -> CGImage? {
        let filter: SCContentFilter
        if excludingApplications.isEmpty {
            filter = SCContentFilter(display: scDisplay, excludingWindows: excludingWindows)
        } else {
            filter = SCContentFilter(display: scDisplay, excludingApplications: excludingApplications, exceptingWindows: [])
        }
        let config = SCStreamConfiguration()
        config.width = max(1, Int((logicalSize.width * scale).rounded()))
        config.height = max(1, Int((logicalSize.height * scale).rounded()))
        config.captureResolution = .best
        config.showsCursor = showCursor
        config.scalesToFit = false
        if let colorSpaceName {
            config.colorSpaceName = colorSpaceName
        }
        return try? await SCScreenshotManager.captureImage(contentFilter: filter, configuration: config)
    }

    /// Whether a capture can include the pointer and leave out the desktop icons. Before macOS 14
    /// the screen is read as it is (see `fallbackCapture`), without the pointer.
    static var supportsCaptureOptions: Bool {
        if #available(macOS 14.0, *) { return true }
        return false
    }

    private static func fallbackCapture(
        displayID: CGDirectDisplayID,
        screenFrame: NSRect,
        cgBounds: CGRect
    ) -> DisplayCaptureResult? {
        guard let cgImage = CGDisplayCreateImage(displayID) else { return nil }
        let actualScale = max(1.0, CGFloat(cgImage.width) / max(1.0, cgBounds.width))
        return DisplayCaptureResult(
            displayID: displayID,
            screenFrame: screenFrame,
            cgBounds: cgBounds,
            logicalWidth: cgBounds.width,
            logicalHeight: cgBounds.height,
            scaleFactor: actualScale,
            image: cgImage
        )
    }

    /// The outline of `window` as a mask for its capture (see `WindowShapeMask`), read from an image
    /// of the window alone, so its corners match whatever radius the system gives it. Nil before
    /// macOS 14 or when the window can no longer be captured.
    static func windowShapeMask(for window: DetectedWindow, scale: CGFloat) async -> CGImage? {
        guard #available(macOS 14.0, *) else { return nil }
        do {
            let content = try await SCShareableContent.excludingDesktopWindows(false, onScreenWindowsOnly: true)
            guard let scWindow = content.windows.first(where: { $0.windowID == window.id }) else { return nil }
            let frame = window.fullRectTopLeft
            let filter = SCContentFilter(desktopIndependentWindow: scWindow)
            let config = SCStreamConfiguration()
            config.width = max(1, Int((frame.width * scale).rounded()))
            config.height = max(1, Int((frame.height * scale).rounded()))
            config.captureResolution = .best
            config.showsCursor = false
            // The window's outline only: myShot draws its own shadow.
            config.ignoreShadowsSingleWindow = true
            let image = try await SCScreenshotManager.captureImage(contentFilter: filter, configuration: config)
            return WindowShapeMask.make(
                windowImage: image,
                windowRect: frame,
                cropRect: window.rectTopLeft,
                scale: scale
            )
        } catch {
            NSLog("[myShot] Window outline of \(window.id) unavailable: \(error.localizedDescription)")
            return nil
        }
    }

    static func fillsDisplay(_ window: CGRect, displayBounds: CGRect) -> Bool {
        window.width >= displayBounds.width * 0.99 && window.height >= displayBounds.height * 0.99
    }

    /// Enumerate visible on-screen windows intersecting `displayBounds`, returning display-local top-left rects.
    /// - Parameter includesFullScreen: whether windows that fill the display are listed. While an area
    ///   is being selected they are not: the whole screen would light up wherever the pointer is.
    static func listVisibleWindows(displayBounds: CGRect, includesFullScreen: Bool = false) -> [DetectedWindow] {
        guard let infoList = CGWindowListCopyWindowInfo(
            [.optionOnScreenOnly, .excludeDesktopElements],
            kCGNullWindowID
        ) as? [[String: Any]] else {
            return []
        }

        var result: [DetectedWindow] = []
        let myPID = ProcessInfo.processInfo.processIdentifier

        for info in infoList {
            let layer = (info[kCGWindowLayer as String] as? Int) ?? 0
            if layer != 0 { continue }

            let ownerPID = (info[kCGWindowOwnerPID as String] as? Int32) ?? 0
            if ownerPID == myPID { continue }

            let appName = (info[kCGWindowOwnerName as String] as? String) ?? ""
            if appName == "Window Server" || appName == "Dock" || appName.caseInsensitiveCompare("myShot") == .orderedSame {
                continue
            }

            let alpha = (info[kCGWindowAlpha as String] as? Double) ?? 1.0
            if alpha <= 0.01 { continue }

            guard let boundsDict = info[kCGWindowBounds as String] as? NSDictionary,
                  let cgRect = CGRect(dictionaryRepresentation: boundsDict) else {
                continue
            }

            if cgRect.width < 12 || cgRect.height < 12 { continue }

            // Clip window to this specific display's CoreGraphics bounds
            let clippedGlobal = cgRect.intersection(displayBounds)
            guard !clippedGlobal.isNull, clippedGlobal.width >= 8, clippedGlobal.height >= 8 else { continue }

            if !includesFullScreen, fillsDisplay(clippedGlobal, displayBounds: displayBounds) { continue }

            let localRect = CGRect(
                x: clippedGlobal.origin.x - displayBounds.origin.x,
                y: clippedGlobal.origin.y - displayBounds.origin.y,
                width: clippedGlobal.width,
                height: clippedGlobal.height
            )

            let fullLocalRect = cgRect.offsetBy(dx: -displayBounds.origin.x, dy: -displayBounds.origin.y)
            let winID = (info[kCGWindowNumber as String] as? CGWindowID) ?? 0
            let title = (info[kCGWindowName as String] as? String) ?? ""
            result.append(DetectedWindow(
                id: winID,
                appName: appName,
                title: title,
                rectTopLeft: localRect,
                fullRectTopLeft: fullLocalRect
            ))
        }

        return result
    }
}
