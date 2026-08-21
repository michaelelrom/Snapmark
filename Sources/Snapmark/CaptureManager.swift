import ScreenCaptureKit
import AppKit

extension NSScreen {
    var displayID: CGDirectDisplayID {
        (deviceDescription[NSDeviceDescriptionKey("NSScreenNumber")] as? CGDirectDisplayID) ?? 0
    }
}

enum CaptureManager {
    /// Captures the full display under the current mouse cursor.
    static func captureScreenUnderCursor(completion: @escaping (CGImage?, NSScreen?) -> Void) {
        let mouseLocation = NSEvent.mouseLocation
        guard let screen = NSScreen.screens.first(where: { NSMouseInRect(mouseLocation, $0.frame, false) }) ?? NSScreen.main else {
            completion(nil, nil)
            return
        }

        Task {
            do {
                let content = try await SCShareableContent.current
                guard let scDisplay = content.displays.first(where: { $0.displayID == screen.displayID }) else {
                    await MainActor.run { completion(nil, nil) }
                    return
                }

                let filter = SCContentFilter(display: scDisplay, excludingWindows: [])
                let config = SCStreamConfiguration()
                let scale = screen.backingScaleFactor
                config.width = Int(screen.frame.width * scale)
                config.height = Int(screen.frame.height * scale)
                config.showsCursor = false
                config.scalesToFit = false

                let cgImage = try await SCScreenshotManager.captureImage(contentFilter: filter, configuration: config)
                await MainActor.run { completion(cgImage, screen) }
            } catch {
                NSLog("Snapmark: screen capture failed - \(error)")
                await MainActor.run { completion(nil, nil) }
            }
        }
    }

    /// Converts a full-display capture into a point-sized NSImage, for the "entire screen" shortcut.
    static func fullImage(_ cgImage: CGImage, on screen: NSScreen) -> NSImage {
        let scale = screen.backingScaleFactor
        return NSImage(cgImage: cgImage, size: NSSize(width: CGFloat(cgImage.width) / scale, height: CGFloat(cgImage.height) / scale))
    }

    /// Crops a full-display capture down to a selection rectangle expressed in
    /// AppKit screen-point coordinates local to `screen` (origin bottom-left, y up).
    static func crop(_ cgImage: CGImage, toSelection selectionRect: CGRect, on screen: NSScreen) -> NSImage? {
        let scale = screen.backingScaleFactor
        let screenHeightPoints = screen.frame.height
        let topLeftY = screenHeightPoints - selectionRect.origin.y - selectionRect.height

        let pixelRect = CGRect(
            x: selectionRect.origin.x * scale,
            y: topLeftY * scale,
            width: selectionRect.width * scale,
            height: selectionRect.height * scale
        ).integral

        guard pixelRect.width > 0, pixelRect.height > 0,
              let cropped = cgImage.cropping(to: pixelRect) else { return nil }
        return NSImage(cgImage: cropped, size: NSSize(width: cropped.width / Int(scale), height: cropped.height / Int(scale)))
    }
}
