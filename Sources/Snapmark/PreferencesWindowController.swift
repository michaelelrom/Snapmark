import AppKit

final class PreferencesWindowController: NSWindowController {
    private let onHotKeysChanged: () -> Void

    init(onHotKeysChanged: @escaping () -> Void) {
        self.onHotKeysChanged = onHotKeysChanged

        let window = NSWindow(
            contentRect: NSRect(x: 0, y: 0, width: 380, height: 170),
            styleMask: [.titled, .closable],
            backing: .buffered,
            defer: false
        )
        window.title = "Snapmark Preferences"
        window.isReleasedWhenClosed = false

        super.init(window: window)
        buildUI()
        window.center()
    }

    required init?(coder: NSCoder) { fatalError("init(coder:) not supported") }

    private func buildUI() {
        guard let window = window else { return }
        let contentView = NSView()

        let region = Preferences.regionHotKey
        let regionLabel = makeLabel("Capture Region:")
        let regionRecorder = HotKeyRecorderControl(keyCode: region.keyCode, modifiers: region.modifiers)
        regionRecorder.onChange = { [weak self] code, mods in
            Preferences.regionHotKey = (code, mods)
            self?.onHotKeysChanged()
        }

        let fullScreen = Preferences.fullScreenHotKey
        let fullScreenLabel = makeLabel("Capture Entire Screen:")
        let fullScreenRecorder = HotKeyRecorderControl(keyCode: fullScreen.keyCode, modifiers: fullScreen.modifiers)
        fullScreenRecorder.onChange = { [weak self] code, mods in
            Preferences.fullScreenHotKey = (code, mods)
            self?.onHotKeysChanged()
        }

        let row1 = NSStackView(views: [regionLabel, regionRecorder])
        row1.orientation = .horizontal
        row1.spacing = 12

        let row2 = NSStackView(views: [fullScreenLabel, fullScreenRecorder])
        row2.orientation = .horizontal
        row2.spacing = 12

        let hint = NSTextField(labelWithString: "Click a shortcut, then press the key combination you want (must include ⌘, ⌥, ⌃, or ⇧).")
        hint.font = .systemFont(ofSize: 11)
        hint.textColor = .secondaryLabelColor
        hint.lineBreakMode = .byWordWrapping
        hint.maximumNumberOfLines = 2
        hint.preferredMaxLayoutWidth = 320

        let stack = NSStackView(views: [row1, row2, hint])
        stack.orientation = .vertical
        stack.alignment = .leading
        stack.spacing = 18
        stack.edgeInsets = NSEdgeInsets(top: 22, left: 22, bottom: 22, right: 22)
        stack.translatesAutoresizingMaskIntoConstraints = false
        contentView.addSubview(stack)

        NSLayoutConstraint.activate([
            stack.leadingAnchor.constraint(equalTo: contentView.leadingAnchor),
            stack.trailingAnchor.constraint(lessThanOrEqualTo: contentView.trailingAnchor),
            stack.topAnchor.constraint(equalTo: contentView.topAnchor),
            regionLabel.widthAnchor.constraint(equalToConstant: 150),
            fullScreenLabel.widthAnchor.constraint(equalToConstant: 150)
        ])

        window.contentView = contentView
    }

    private func makeLabel(_ text: String) -> NSTextField {
        let label = NSTextField(labelWithString: text)
        label.alignment = .right
        return label
    }

    func show() {
        showWindow(nil)
        window?.makeKeyAndOrderFront(nil)
        NSApp.activate(ignoringOtherApps: true)
    }
}
