import AppKit
import CoreGraphics

extension NSScreen {
    var displayID: CGDirectDisplayID {
        (deviceDescription[NSDeviceDescriptionKey("NSScreenNumber")] as? CGDirectDisplayID) ?? 0
    }
}

enum CaptureManager {
    /// Captures the full display under the current mouse cursor.
    ///
    /// Uses the classic `CGDisplayCreateImage` API rather than ScreenCaptureKit's
    /// `SCShareableContent`. The latter's TCC check is mediated through Apple's
    /// `replayd` daemon, which — for ad-hoc-signed apps — was observed to return
    /// "does not allow prompting; returning denied" and never show the system
    /// permission dialog or list the app in Screen Recording settings at all.
    /// CGDisplayCreateImage's TCC check talks directly to tccd from this
    /// process, which reliably prompts and registers.
    static func captureScreenUnderCursor(completion: @escaping (CGImage?, NSScreen?) -> Void) {
        let mouseLocation = NSEvent.mouseLocation
        guard let screen = NSScreen.screens.first(where: { NSMouseInRect(mouseLocation, $0.frame, false) }) ?? NSScreen.main else {
            completion(nil, nil)
            return
        }

        let displayID = screen.displayID
        DispatchQueue.global(qos: .userInitiated).async {
            let cgImage = CGDisplayCreateImage(displayID)
            DispatchQueue.main.async { completion(cgImage, screen) }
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
