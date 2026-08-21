import AppKit

final class AnnotationWindowController: NSWindowController, NSWindowDelegate {
    private let canvasView: AnnotationCanvasView
    private let toolbarView = ToolbarView(frame: .zero)
    private var onClosed: (() -> Void)?

    init(image: NSImage, onClosed: @escaping () -> Void) {
        canvasView = AnnotationCanvasView(image: image)
        self.onClosed = onClosed

        let toolbarHeight: CGFloat = 50
        let contentSize = NSSize(width: max(image.size.width, 420), height: image.size.height + toolbarHeight)

        let window = NSWindow(
            contentRect: NSRect(origin: .zero, size: contentSize),
            styleMask: [.titled, .closable, .miniaturizable, .resizable],
            backing: .buffered,
            defer: false
        )
        window.title = "Snapmark"
        window.isReleasedWhenClosed = false
        window.minSize = NSSize(width: 320, height: toolbarHeight + 100)

        super.init(window: window)
        window.delegate = self

        toolbarView.delegate = self
        canvasView.delegate = self

        let contentView = NSView(frame: NSRect(origin: .zero, size: contentSize))
        toolbarView.frame = NSRect(x: 0, y: image.size.height, width: contentSize.width, height: toolbarHeight)
        toolbarView.autoresizingMask = [.width, .minYMargin]

        canvasView.frame = NSRect(x: 0, y: 0, width: image.size.width, height: image.size.height)

        contentView.addSubview(canvasView)
        contentView.addSubview(toolbarView)
        window.contentView = contentView
        window.center()

        // Reflect the loaded (persisted) tool/color/size/border in the toolbar UI.
        toolbarView.selectTool(canvasView.currentTool)
        toolbarView.setColor(canvasView.currentColor)
        toolbarView.setSize(canvasView.currentSize)
        toolbarView.setDashed(canvasView.currentDashed)
    }

    required init?(coder: NSCoder) { fatalError("init(coder:) not supported") }

    func show() {
        showWindow(nil)
        window?.makeKeyAndOrderFront(nil)
        NSApp.activate(ignoringOtherApps: true)
        window?.makeFirstResponder(canvasView)
    }

    func windowWillClose(_ notification: Notification) {
        onClosed?()
        onClosed = nil
    }

    private func saveImage() {
        guard let window = window else { return }
        let panel = NSSavePanel()
        panel.allowedContentTypes = [.png]
        panel.nameFieldStringValue = "Screenshot_\(Self.timestamp()).png"
        panel.directoryURL = FileManager.default.urls(for: .desktopDirectory, in: .userDomainMask).first
        panel.beginSheetModal(for: window) { [weak self] response in
            guard response == .OK, let url = panel.url, let self else { return }
            if let data = self.canvasView.renderComposedImage().pngData() {
                try? data.write(to: url)
            }
        }
    }

    private func copyToClipboard() {
        // Writing the NSImage directly defaults to TIFF as its pasteboard
        // representation; write PNG explicitly instead since that's what
        // other apps save/paste as by default.
        guard let pngData = canvasView.renderComposedImage().pngData() else { return }
        let pasteboard = NSPasteboard.general
        pasteboard.clearContents()
        let item = NSPasteboardItem()
        item.setData(pngData, forType: .png)
        pasteboard.writeObjects([item])
        close()
    }

    private static func timestamp() -> String {
        let formatter = DateFormatter()
        formatter.dateFormat = "yyyyMMdd_HHmmss"
        return formatter.string(from: Date())
    }
}

extension AnnotationWindowController: ToolbarViewDelegate {
    func toolbar(_ toolbar: ToolbarView, didSelectTool tool: ToolKind) {
        canvasView.currentTool = tool
    }

    func toolbar(_ toolbar: ToolbarView, didChangeColor color: NSColor) {
        canvasView.currentColor = color
    }

    func toolbar(_ toolbar: ToolbarView, didChangeSize size: CGFloat) {
        canvasView.currentSize = size
    }

    func toolbar(_ toolbar: ToolbarView, didChangeDashed dashed: Bool) {
        canvasView.currentDashed = dashed
    }

    func toolbarDidTapUndo(_ toolbar: ToolbarView) { canvasView.undo() }
    func toolbarDidTapSave(_ toolbar: ToolbarView) { saveImage() }
    func toolbarDidTapCopy(_ toolbar: ToolbarView) { copyToClipboard() }

    func toolbarDidTapExtractText(_ toolbar: ToolbarView) {
        TextRecognizer.recognizeText(in: canvasView.image) { [weak self] text in
            guard let self else { return }
            if text.isEmpty {
                self.toolbarView.flashExtractTextResult(found: false)
            } else {
                NSPasteboard.general.clearContents()
                NSPasteboard.general.setString(text, forType: .string)
                self.toolbarView.flashExtractTextResult(found: true)
            }
        }
    }
}

extension AnnotationWindowController: AnnotationCanvasDelegate {
    func canvasDidChangeShapeCount(_ count: Int) {}
    func canvasDidRequestClose() { close() }
    func canvasDidRequestUndo() { canvasView.undo() }
    func canvasDidRequestSave() { saveImage() }
    func canvasDidRequestCopy() { copyToClipboard() }
    func canvas(_ canvas: AnnotationCanvasView, didChangeTool tool: ToolKind) { toolbarView.selectTool(tool) }
    func canvas(_ canvas: AnnotationCanvasView, didChangeColor color: NSColor) { toolbarView.setColor(color) }
    func canvas(_ canvas: AnnotationCanvasView, didChangeSize size: CGFloat) { toolbarView.setSize(size) }
    func canvas(_ canvas: AnnotationCanvasView, didChangeDashed dashed: Bool) { toolbarView.setDashed(dashed) }
}
