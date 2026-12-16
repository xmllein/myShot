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
    /// Bounds in display-local top-left coordinates (matching `CaptureCanvasView` flipped coordinates).
    let rectTopLeft: CGRect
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

    /// Return the NSScreen currently containing the mouse cursor (falls back to main/first screen).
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
    static func captureAllDisplays(showCursor: Bool) async -> [DisplayCaptureResult] {
        let screens = NSScreen.screens
        guard !screens.isEmpty else { return [] }

        if #available(macOS 14.0, *) {
            do {
                let content = try await SCShareableContent.excludingDesktopWindows(false, onScreenWindowsOnly: true)
                let scByID: [CGDirectDisplayID: SCDisplay] = Dictionary(
                    uniqueKeysWithValues: content.displays.map { ($0.displayID, $0) }
                )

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
    static func captureDisplayUnderCursor(showCursor: Bool) async -> DisplayCaptureResult? {
        guard let screen = screenUnderCursor() else { return nil }
        return await captureDisplay(screen: screen, showCursor: showCursor)
    }

    /// Capture a specific NSScreen at its native Retina resolution.
    static func captureDisplay(screen: NSScreen, showCursor: Bool, excludingOwnApp: Bool = false) async -> DisplayCaptureResult? {
        let dID = displayID(for: screen)
        let screenFrame = screen.frame
        let scale = screen.backingScaleFactor
        let cgBounds = CGDisplayBounds(dID)
        let colorSpaceName = screen.colorSpace?.cgColorSpace?.name

        if #available(macOS 14.0, *) {
            do {
                let content = try await SCShareableContent.excludingDesktopWindows(false, onScreenWindowsOnly: true)
                if let scDisplay = content.displays.first(where: { $0.displayID == dID }) {
                    let excludedApps: [SCRunningApplication]
                    if excludingOwnApp {
                        let myPID = ProcessInfo.processInfo.processIdentifier
                        excludedApps = content.applications.filter { $0.processID == myPID }
                    } else {
                        excludedApps = []
                    }
                    if let img = await captureSCDisplay(
                        scDisplay,
                        excludingApplications: excludedApps,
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
        logicalSize: CGSize,
        scale: CGFloat,
        showCursor: Bool,
        colorSpaceName: CFString? = nil
    ) async -> CGImage? {
        let filter: SCContentFilter
        if excludingApplications.isEmpty {
            filter = SCContentFilter(display: scDisplay, excludingWindows: [])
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

    /// Enumerate visible on-screen windows intersecting `displayBounds`, returning display-local top-left rects.
    static func listVisibleWindows(displayBounds: CGRect) -> [DetectedWindow] {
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

            // Skip full-screen wallpaper/desktop backdrop windows
            if clippedGlobal.width >= displayBounds.width * 0.99 && clippedGlobal.height >= displayBounds.height * 0.99 {
                continue
            }

            let localRect = CGRect(
                x: clippedGlobal.origin.x - displayBounds.origin.x,
                y: clippedGlobal.origin.y - displayBounds.origin.y,
                width: clippedGlobal.width,
                height: clippedGlobal.height
            )

            let winID = (info[kCGWindowNumber as String] as? CGWindowID) ?? 0
            let title = (info[kCGWindowName as String] as? String) ?? ""
            result.append(DetectedWindow(id: winID, appName: appName, title: title, rectTopLeft: localRect))
        }

        return result
    }
}
