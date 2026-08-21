// Standalone script (not part of the app target) that renders Snapmark's
// app icon: a rounded-square gradient with a white camera-viewfinder glyph.
// Run with: swift generate_icon.swift <output.png> [size]
import AppKit

// SF Symbol rendering needs a live AppKit context to rasterize correctly;
// merely referencing NSApplication.shared is enough to initialize it (we
// never call run() since this is a one-shot script, not a real app).
_ = NSApplication.shared

let args = CommandLine.arguments
guard args.count >= 2 else {
    FileHandle.standardError.write("Usage: swift generate_icon.swift <output.png> [size]\n".data(using: .utf8)!)
    exit(1)
}
let outputPath = args[1]
let size: CGFloat = args.count >= 3 ? CGFloat(Double(args[2]) ?? 1024) : 1024

let image = NSImage(size: NSSize(width: size, height: size))
image.lockFocus()

let rect = NSRect(x: 0, y: 0, width: size, height: size)
let cornerRadius = size * 0.2237 // matches macOS's standard app-icon squircle ratio
let backgroundPath = NSBezierPath(roundedRect: rect, xRadius: cornerRadius, yRadius: cornerRadius)
backgroundPath.addClip()

let gradient = NSGradient(
    starting: NSColor(calibratedRed: 0.29, green: 0.20, blue: 0.90, alpha: 1.0),
    ending: NSColor(calibratedRed: 0.02, green: 0.58, blue: 0.98, alpha: 1.0)
)
gradient?.draw(in: rect, angle: -60)

if let symbol = NSImage(systemSymbolName: "camera.viewfinder", accessibilityDescription: nil) {
    let sizeConfig = NSImage.SymbolConfiguration(pointSize: size * 0.52, weight: .medium)
    let colorConfig = NSImage.SymbolConfiguration(paletteColors: [.white, .white])
    let combined = sizeConfig.applying(colorConfig)
    if let configured = symbol.withSymbolConfiguration(combined) {
        let symbolSize = configured.size
        let symbolRect = NSRect(
            x: (size - symbolSize.width) / 2,
            y: (size - symbolSize.height) / 2,
            width: symbolSize.width,
            height: symbolSize.height
        )
        configured.draw(in: symbolRect)
    }
}

image.unlockFocus()

guard let tiff = image.tiffRepresentation, let rep = NSBitmapImageRep(data: tiff), let png = rep.representation(using: .png, properties: [:]) else {
    FileHandle.standardError.write("Failed to render icon\n".data(using: .utf8)!)
    exit(1)
}

try png.write(to: URL(fileURLWithPath: outputPath))
print("Wrote \(outputPath) at \(Int(size))x\(Int(size))")
