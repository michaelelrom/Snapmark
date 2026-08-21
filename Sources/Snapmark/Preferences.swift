import AppKit
import Carbon

/// Remembers the last-used tool/color/size/border style — and the global
/// capture hotkeys — across launches.
enum Preferences {
    private static let defaults = UserDefaults.standard
    private static let toolKey = "snapmark.lastTool"
    private static let colorKey = "snapmark.lastColorHex"
    private static let sizeKey = "snapmark.lastSize"
    private static let dashedKey = "snapmark.lastDashed"
    private static let regionKeyCodeKey = "snapmark.regionHotKeyCode"
    private static let regionModsKey = "snapmark.regionHotKeyMods"
    private static let fullScreenKeyCodeKey = "snapmark.fullScreenHotKeyCode"
    private static let fullScreenModsKey = "snapmark.fullScreenHotKeyMods"

    static var regionHotKey: (keyCode: UInt32, modifiers: UInt32) {
        get {
            if let code = defaults.object(forKey: regionKeyCodeKey) as? Int, let mods = defaults.object(forKey: regionModsKey) as? Int {
                return (UInt32(code), UInt32(mods))
            }
            return (UInt32(kVK_ANSI_5), UInt32(cmdKey | optionKey))
        }
        set {
            defaults.set(Int(newValue.keyCode), forKey: regionKeyCodeKey)
            defaults.set(Int(newValue.modifiers), forKey: regionModsKey)
        }
    }

    static var fullScreenHotKey: (keyCode: UInt32, modifiers: UInt32) {
        get {
            if let code = defaults.object(forKey: fullScreenKeyCodeKey) as? Int, let mods = defaults.object(forKey: fullScreenModsKey) as? Int {
                return (UInt32(code), UInt32(mods))
            }
            return (UInt32(kVK_ANSI_6), UInt32(cmdKey | optionKey))
        }
        set {
            defaults.set(Int(newValue.keyCode), forKey: fullScreenKeyCodeKey)
            defaults.set(Int(newValue.modifiers), forKey: fullScreenModsKey)
        }
    }

    static var lastTool: ToolKind {
        get { ToolKind(rawValue: defaults.string(forKey: toolKey) ?? "") ?? .select }
        set { defaults.set(newValue.rawValue, forKey: toolKey) }
    }

    static var lastColor: NSColor {
        get {
            guard let hex = defaults.string(forKey: colorKey), let color = NSColor(hex: hex) else { return .systemRed }
            return color
        }
        set { defaults.set(newValue.hexString, forKey: colorKey) }
    }

    static var lastSize: CGFloat {
        get {
            let value = defaults.double(forKey: sizeKey)
            return value == 0 ? 3 : CGFloat(value)
        }
        set { defaults.set(Double(newValue), forKey: sizeKey) }
    }

    static var lastDashed: Bool {
        get { defaults.bool(forKey: dashedKey) }
        set { defaults.set(newValue, forKey: dashedKey) }
    }
}
