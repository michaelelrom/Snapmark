import AppKit

protocol ToolbarViewDelegate: AnyObject {
    func toolbar(_ toolbar: ToolbarView, didSelectTool tool: ToolKind)
    func toolbar(_ toolbar: ToolbarView, didChangeColor color: NSColor)
    func toolbar(_ toolbar: ToolbarView, didChangeSize size: CGFloat)
    func toolbar(_ toolbar: ToolbarView, didChangeDashed dashed: Bool)
    func toolbarDidTapUndo(_ toolbar: ToolbarView)
    func toolbarDidTapSave(_ toolbar: ToolbarView)
    func toolbarDidTapCopy(_ toolbar: ToolbarView)
    func toolbarDidTapExtractText(_ toolbar: ToolbarView)
}

final class ToolbarView: NSView {
    weak var delegate: ToolbarViewDelegate?

    private let toolSegments = NSSegmentedControl()
    private let colorWell = NSColorWell()
    private let sizeSlider = NSSlider(value: 3, minValue: 1, maxValue: 20, target: nil, action: nil)
    private let borderControl = NSSegmentedControl(labels: ["Solid", "Dashed"], trackingMode: .selectOne, target: nil, action: nil)
    private var extractTextButton: NSButton!

    private static let tools: [(ToolKind, String, String)] = [
        (.select, "cursorarrow", "Select / Move (V)"),
        (.rectangle, "rectangle", "Rectangle (R)"),
        (.oval, "oval", "Oval (O)"),
        (.arrow, "arrow.up.right", "Arrow (A)"),
        (.text, "textformat", "Text (T)"),
        (.blur, "checkerboard.rectangle", "Blur (B)")
    ]

    override init(frame frameRect: NSRect) {
        super.init(frame: frameRect)
        wantsLayer = true
        layer?.backgroundColor = NSColor.windowBackgroundColor.cgColor
        buildUI()
    }

    required init?(coder: NSCoder) { fatalError("init(coder:) not supported") }

    private func buildUI() {
        toolSegments.segmentStyle = .texturedRounded
        toolSegments.segmentCount = Self.tools.count
        for (index, tool) in Self.tools.enumerated() {
            toolSegments.setImage(NSImage(systemSymbolName: tool.1, accessibilityDescription: tool.2), forSegment: index)
            toolSegments.setWidth(36, forSegment: index)
        }
        toolSegments.selectedSegment = 0
        toolSegments.target = self
        toolSegments.action = #selector(toolChanged)
        toolSegments.toolTip = "Select (V) · Rectangle (R) · Oval (O) · Arrow (A) · Text (T) · Blur (B)"

        colorWell.color = .systemRed
        colorWell.target = self
        colorWell.action = #selector(colorChanged)
        if #available(macOS 13.0, *) {
            colorWell.colorWellStyle = .minimal
        }

        sizeSlider.target = self
        sizeSlider.action = #selector(sizeChanged)
        sizeSlider.translatesAutoresizingMaskIntoConstraints = false
        sizeSlider.widthAnchor.constraint(equalToConstant: 110).isActive = true
        sizeSlider.toolTip = "Size ([ and ])"

        borderControl.selectedSegment = 0
        borderControl.target = self
        borderControl.action = #selector(borderChanged)
        borderControl.toolTip = "Border style (D to toggle)"

        let undoButton = makeButton(symbol: "arrow.uturn.backward", action: #selector(undoTapped), tooltip: "Undo (⌘Z)")
        extractTextButton = makeButton(symbol: "text.viewfinder", action: #selector(extractTextTapped), tooltip: "Copy Text from Image (OCR)")
        let saveButton = makeButton(symbol: "square.and.arrow.down", action: #selector(saveTapped), tooltip: "Save… (⌘S)")
        let copyButton = makeButton(symbol: "doc.on.doc", action: #selector(copyTapped), tooltip: "Copy to Clipboard (⌘C)")

        let sizeLabel = NSTextField(labelWithString: "Size")
        sizeLabel.textColor = .secondaryLabelColor
        sizeLabel.font = .systemFont(ofSize: 11)

        let sizeGroup = NSStackView(views: [sizeLabel, sizeSlider])
        sizeGroup.orientation = .horizontal
        sizeGroup.spacing = 6

        let stack = NSStackView(views: [
            toolSegments,
            NSView.separator(), colorWell,
            NSView.separator(), sizeGroup,
            NSView.separator(), borderControl,
            NSView.separator(), undoButton, extractTextButton,
            NSView.separator(), saveButton, copyButton
        ])
        stack.orientation = .horizontal
        stack.spacing = 14
        stack.edgeInsets = NSEdgeInsets(top: 8, left: 14, bottom: 8, right: 14)
        stack.translatesAutoresizingMaskIntoConstraints = false
        addSubview(stack)

        NSLayoutConstraint.activate([
            stack.leadingAnchor.constraint(equalTo: leadingAnchor),
            stack.trailingAnchor.constraint(lessThanOrEqualTo: trailingAnchor),
            stack.centerYAnchor.constraint(equalTo: centerYAnchor)
        ])
    }

    private func makeButton(symbol: String, action: Selector, tooltip: String) -> NSButton {
        let button = NSButton(image: NSImage(systemSymbolName: symbol, accessibilityDescription: tooltip) ?? NSImage(), target: self, action: action)
        button.bezelStyle = .texturedRounded
        button.toolTip = tooltip
        return button
    }

    @objc private func toolChanged() {
        let tool = Self.tools[toolSegments.selectedSegment].0
        delegate?.toolbar(self, didSelectTool: tool)
    }

    @objc private func colorChanged() {
        delegate?.toolbar(self, didChangeColor: colorWell.color)
    }

    @objc private func sizeChanged() {
        delegate?.toolbar(self, didChangeSize: CGFloat(sizeSlider.doubleValue))
    }

    @objc private func borderChanged() {
        delegate?.toolbar(self, didChangeDashed: borderControl.selectedSegment == 1)
    }

    @objc private func undoTapped() { delegate?.toolbarDidTapUndo(self) }
    @objc private func saveTapped() { delegate?.toolbarDidTapSave(self) }
    @objc private func copyTapped() { delegate?.toolbarDidTapCopy(self) }
    @objc private func extractTextTapped() { delegate?.toolbarDidTapExtractText(self) }

    /// Confirms the OCR result with a tint flash plus a small "Copied" bubble,
    /// since a color change alone is easy to miss.
    func flashExtractTextResult(found: Bool) {
        extractTextButton.contentTintColor = found ? .systemGreen : .systemRed
        DispatchQueue.main.asyncAfter(deadline: .now() + 1.1) { [weak self] in
            self?.extractTextButton.contentTintColor = nil
        }
        showToast(message: found ? "Copied to Clipboard" : "No Text Found", relativeTo: extractTextButton, symbol: found ? "checkmark.circle.fill" : "xmark.circle.fill", tint: found ? .systemGreen : .systemRed)
    }

    /// Shows a small auto-dismissing popover bubble anchored to `view`.
    private func showToast(message: String, relativeTo view: NSView, symbol: String, tint: NSColor) {
        let icon = NSImageView(image: NSImage(systemSymbolName: symbol, accessibilityDescription: nil) ?? NSImage())
        icon.contentTintColor = tint
        icon.translatesAutoresizingMaskIntoConstraints = false
        icon.widthAnchor.constraint(equalToConstant: 16).isActive = true
        icon.heightAnchor.constraint(equalToConstant: 16).isActive = true

        let label = NSTextField(labelWithString: message)
        label.font = .systemFont(ofSize: 12, weight: .medium)

        let row = NSStackView(views: [icon, label])
        row.orientation = .horizontal
        row.spacing = 6
        row.edgeInsets = NSEdgeInsets(top: 8, left: 10, bottom: 8, right: 10)
        row.translatesAutoresizingMaskIntoConstraints = false

        let container = NSView()
        container.addSubview(row)
        NSLayoutConstraint.activate([
            row.leadingAnchor.constraint(equalTo: container.leadingAnchor),
            row.trailingAnchor.constraint(equalTo: container.trailingAnchor),
            row.topAnchor.constraint(equalTo: container.topAnchor),
            row.bottomAnchor.constraint(equalTo: container.bottomAnchor)
        ])

        let popover = NSPopover()
        let viewController = NSViewController()
        viewController.view = container
        popover.contentViewController = viewController
        popover.behavior = .transient
        popover.animates = true
        popover.show(relativeTo: view.bounds, of: view, preferredEdge: .maxY)

        DispatchQueue.main.asyncAfter(deadline: .now() + 1.4) {
            popover.performClose(nil)
        }
    }

    // Keep the toolbar UI in sync when a tool/size/border change originates
    // from a keyboard shortcut instead of a click on these controls.
    func selectTool(_ tool: ToolKind) {
        if let index = Self.tools.firstIndex(where: { $0.0 == tool }) {
            toolSegments.selectedSegment = index
        }
    }

    func setColor(_ color: NSColor) {
        colorWell.color = color
    }

    func setSize(_ size: CGFloat) {
        sizeSlider.doubleValue = Double(size)
    }

    func setDashed(_ dashed: Bool) {
        borderControl.selectedSegment = dashed ? 1 : 0
    }
}

private extension NSView {
    static func separator() -> NSView {
        let box = NSBox()
        box.boxType = .separator
        return box
    }
}
