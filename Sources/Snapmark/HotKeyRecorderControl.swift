import AppKit
import Carbon

/// A button that, when clicked, records the next key combination the user
/// presses and reports it back as a Carbon keyCode/modifier pair.
final class HotKeyRecorderControl: NSView {
    var onChange: ((UInt32, UInt32) -> Void)?

    private var keyCode: UInt32
    private var modifiers: UInt32
    private let button = NSButton()
    private var localMonitor: Any?

    init(keyCode: UInt32, modifiers: UInt32) {
        self.keyCode = keyCode
        self.modifiers = modifiers
        super.init(frame: .zero)

        button.bezelStyle = .rounded
        button.target = self
        button.action = #selector(startRecording)
        button.translatesAutoresizingMaskIntoConstraints = false
        addSubview(button)

        translatesAutoresizingMaskIntoConstraints = false
        NSLayoutConstraint.activate([
            button.leadingAnchor.constraint(equalTo: leadingAnchor),
            button.trailingAnchor.constraint(equalTo: trailingAnchor),
            button.topAnchor.constraint(equalTo: topAnchor),
            button.bottomAnchor.constraint(equalTo: bottomAnchor),
            widthAnchor.constraint(greaterThanOrEqualToConstant: 130)
        ])
        updateTitle()
    }

    required init?(coder: NSCoder) { fatalError("init(coder:) not supported") }

    deinit {
        if let monitor = localMonitor { NSEvent.removeMonitor(monitor) }
    }

    @objc private func startRecording() {
        guard localMonitor == nil else { return }
        button.title = "Press keys…"
        localMonitor = NSEvent.addLocalMonitorForEvents(matching: [.keyDown]) { [weak self] event in
            self?.finishRecording(keyCode: UInt32(event.keyCode), modifierFlags: event.modifierFlags)
            return nil // swallow so it doesn't also type/beep
        }
    }

    private func finishRecording(keyCode: UInt32, modifierFlags: NSEvent.ModifierFlags) {
        stopRecording()

        var carbonMods: UInt32 = 0
        if modifierFlags.contains(.control) { carbonMods |= UInt32(controlKey) }
        if modifierFlags.contains(.option) { carbonMods |= UInt32(optionKey) }
        if modifierFlags.contains(.shift) { carbonMods |= UInt32(shiftKey) }
        if modifierFlags.contains(.command) { carbonMods |= UInt32(cmdKey) }

        guard carbonMods != 0 else {
            // Require at least one modifier so plain letters still type normally elsewhere.
            updateTitle()
            return
        }

        self.keyCode = keyCode
        self.modifiers = carbonMods
        updateTitle()
        onChange?(keyCode, carbonMods)
    }

    private func stopRecording() {
        if let monitor = localMonitor {
            NSEvent.removeMonitor(monitor)
            localMonitor = nil
        }
    }

    private func updateTitle() {
        button.title = Self.displayString(keyCode: keyCode, modifiers: modifiers)
    }

    static func character(for keyCode: UInt32) -> String? {
        keyCodeMap[keyCode]?.lowercased()
    }

    static func displayString(keyCode: UInt32, modifiers: UInt32) -> String {
        var result = ""
        if modifiers & UInt32(controlKey) != 0 { result += "⌃" }
        if modifiers & UInt32(optionKey) != 0 { result += "⌥" }
        if modifiers & UInt32(shiftKey) != 0 { result += "⇧" }
        if modifiers & UInt32(cmdKey) != 0 { result += "⌘" }
        result += keyCodeMap[keyCode] ?? "Key\(keyCode)"
        return result
    }

    private static let keyCodeMap: [UInt32: String] = [
        UInt32(kVK_ANSI_0): "0", UInt32(kVK_ANSI_1): "1", UInt32(kVK_ANSI_2): "2", UInt32(kVK_ANSI_3): "3",
        UInt32(kVK_ANSI_4): "4", UInt32(kVK_ANSI_5): "5", UInt32(kVK_ANSI_6): "6", UInt32(kVK_ANSI_7): "7",
        UInt32(kVK_ANSI_8): "8", UInt32(kVK_ANSI_9): "9",
        UInt32(kVK_ANSI_A): "A", UInt32(kVK_ANSI_B): "B", UInt32(kVK_ANSI_C): "C", UInt32(kVK_ANSI_D): "D",
        UInt32(kVK_ANSI_E): "E", UInt32(kVK_ANSI_F): "F", UInt32(kVK_ANSI_G): "G", UInt32(kVK_ANSI_H): "H",
        UInt32(kVK_ANSI_I): "I", UInt32(kVK_ANSI_J): "J", UInt32(kVK_ANSI_K): "K", UInt32(kVK_ANSI_L): "L",
        UInt32(kVK_ANSI_M): "M", UInt32(kVK_ANSI_N): "N", UInt32(kVK_ANSI_O): "O", UInt32(kVK_ANSI_P): "P",
        UInt32(kVK_ANSI_Q): "Q", UInt32(kVK_ANSI_R): "R", UInt32(kVK_ANSI_S): "S", UInt32(kVK_ANSI_T): "T",
        UInt32(kVK_ANSI_U): "U", UInt32(kVK_ANSI_V): "V", UInt32(kVK_ANSI_W): "W", UInt32(kVK_ANSI_X): "X",
        UInt32(kVK_ANSI_Y): "Y", UInt32(kVK_ANSI_Z): "Z"
    ]
}
