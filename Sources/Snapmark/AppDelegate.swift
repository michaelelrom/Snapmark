import AppKit
import Carbon

final class AppDelegate: NSObject, NSApplicationDelegate {
    private var statusItem: NSStatusItem!
    private var regionMenuItem: NSMenuItem!
    private var fullScreenMenuItem: NSMenuItem!

    private var regionHotKey: HotKey?
    private var fullScreenHotKey: HotKey?
    private var overlayWindow: SelectionOverlayWindow?
    private var annotationController: AnnotationWindowController?
    private var preferencesController: PreferencesWindowController?

    func applicationDidFinishLaunching(_ notification: Notification) {
        setupStatusItem()
        registerHotKeys()
    }

    private func setupStatusItem() {
        statusItem = NSStatusBar.system.statusItem(withLength: NSStatusItem.squareLength)
        statusItem.button?.image = NSImage(systemSymbolName: "camera.viewfinder", accessibilityDescription: "Snapmark")

        let menu = NSMenu()

        regionMenuItem = NSMenuItem(title: "Capture Region", action: #selector(regionMenuItemTapped), keyEquivalent: "")
        regionMenuItem.target = self
        menu.addItem(regionMenuItem)

        fullScreenMenuItem = NSMenuItem(title: "Capture Entire Screen", action: #selector(fullScreenMenuItemTapped), keyEquivalent: "")
        fullScreenMenuItem.target = self
        menu.addItem(fullScreenMenuItem)

        menu.addItem(NSMenuItem.separator())

        let preferencesItem = NSMenuItem(title: "Preferences…", action: #selector(openPreferences), keyEquivalent: ",")
        preferencesItem.keyEquivalentModifierMask = [.command]
        preferencesItem.target = self
        menu.addItem(preferencesItem)

        menu.addItem(NSMenuItem.separator())
        menu.addItem(NSMenuItem(title: "Quit Snapmark", action: #selector(quit), keyEquivalent: "q"))
        statusItem.menu = menu
    }

    private func registerHotKeys() {
        let region = Preferences.regionHotKey
        regionHotKey = HotKey(keyCode: region.keyCode, modifiers: region.modifiers) { [weak self] in
            self?.beginRegionCapture()
        }

        let fullScreen = Preferences.fullScreenHotKey
        fullScreenHotKey = HotKey(keyCode: fullScreen.keyCode, modifiers: fullScreen.modifiers) { [weak self] in
            self?.beginFullScreenCapture()
        }

        updateMenuShortcuts()
    }

    private func updateMenuShortcuts() {
        let region = Preferences.regionHotKey
        regionMenuItem.keyEquivalent = HotKeyRecorderControl.character(for: region.keyCode) ?? ""
        regionMenuItem.keyEquivalentModifierMask = Self.modifierFlags(from: region.modifiers)

        let fullScreen = Preferences.fullScreenHotKey
        fullScreenMenuItem.keyEquivalent = HotKeyRecorderControl.character(for: fullScreen.keyCode) ?? ""
        fullScreenMenuItem.keyEquivalentModifierMask = Self.modifierFlags(from: fullScreen.modifiers)
    }

    private static func modifierFlags(from carbonMods: UInt32) -> NSEvent.ModifierFlags {
        var flags: NSEvent.ModifierFlags = []
        if carbonMods & UInt32(controlKey) != 0 { flags.insert(.control) }
        if carbonMods & UInt32(optionKey) != 0 { flags.insert(.option) }
        if carbonMods & UInt32(shiftKey) != 0 { flags.insert(.shift) }
        if carbonMods & UInt32(cmdKey) != 0 { flags.insert(.command) }
        return flags
    }

    @objc private func regionMenuItemTapped() {
        beginRegionCapture()
    }

    @objc private func fullScreenMenuItemTapped() {
        beginFullScreenCapture()
    }

    @objc private func openPreferences() {
        if preferencesController == nil {
            preferencesController = PreferencesWindowController { [weak self] in
                self?.registerHotKeys()
            }
        }
        preferencesController?.show()
    }

    @objc private func quit() {
        NSApp.terminate(nil)
    }

    private func beginRegionCapture() {
        guard overlayWindow == nil else { return }
        activateThenCapture { [weak self] cgImage, screen in
            guard let self, let cgImage, let screen else { return }
            self.presentSelectionOverlay(cgImage: cgImage, screen: screen)
        }
    }

    private func beginFullScreenCapture() {
        guard overlayWindow == nil else { return }
        activateThenCapture { [weak self] cgImage, screen in
            guard let self, let cgImage, let screen else { return }
            self.presentAnnotation(image: CaptureManager.fullImage(cgImage, on: screen))
        }
    }

    /// TCC refuses to present the screen-recording consent prompt ("does not
    /// allow prompting") to a background/accessory app with no active
    /// foreground UI context. Activating the app first — and giving that a
    /// beat to actually take effect — gives it that context.
    private func activateThenCapture(completion: @escaping (CGImage?, NSScreen?) -> Void) {
        NSApp.activate(ignoringOtherApps: true)
        DispatchQueue.main.asyncAfter(deadline: .now() + 0.15) {
            CaptureManager.captureScreenUnderCursor(completion: completion)
        }
    }

    private func presentSelectionOverlay(cgImage: CGImage, screen: NSScreen) {
        let window = SelectionOverlayWindow(screen: screen) { [weak self] rect in
            self?.finishSelection(cgImage: cgImage, screen: screen, rect: rect)
        }
        overlayWindow = window
        window.begin()
    }

    private func finishSelection(cgImage: CGImage, screen: NSScreen, rect: CGRect?) {
        overlayWindow?.orderOut(nil)
        overlayWindow = nil

        guard let rect, let cropped = CaptureManager.crop(cgImage, toSelection: rect, on: screen) else { return }
        presentAnnotation(image: cropped)
    }

    private func presentAnnotation(image: NSImage) {
        let controller = AnnotationWindowController(image: image) { [weak self] in
            self?.annotationController = nil
        }
        annotationController = controller
        controller.show()
    }
}
