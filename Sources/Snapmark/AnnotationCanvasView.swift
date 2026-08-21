import AppKit

protocol AnnotationCanvasDelegate: AnyObject {
    func canvasDidChangeShapeCount(_ count: Int)
    func canvasDidRequestClose()
    func canvasDidRequestUndo()
    func canvasDidRequestSave()
    func canvasDidRequestCopy()
    func canvas(_ canvas: AnnotationCanvasView, didChangeTool tool: ToolKind)
    func canvas(_ canvas: AnnotationCanvasView, didChangeColor color: NSColor)
    func canvas(_ canvas: AnnotationCanvasView, didChangeSize size: CGFloat)
    func canvas(_ canvas: AnnotationCanvasView, didChangeDashed dashed: Bool)
}

final class AnnotationCanvasView: NSView {
    let image: NSImage

    var currentTool: ToolKind = .select {
        didSet {
            Preferences.lastTool = currentTool
            // Leaving the text tool mid-edit commits whatever was typed so far.
            if oldValue == .text, currentTool != .text, let field = editingTextField {
                commitText(field)
            }
        }
    }

    // When a shape is selected, changing these edits that shape live instead
    // of only setting the default for the next new shape.
    var currentColor: NSColor = .systemRed {
        didSet {
            Preferences.lastColor = currentColor
            editingTextField?.textColor = currentColor
            if let index = selectedShapeIndex {
                shapes[index].color = currentColor
                needsDisplay = true
            }
        }
    }

    // Stroke width for shapes; also derives the text font size.
    var currentSize: CGFloat = 3 {
        didSet {
            Preferences.lastSize = currentSize
            updateEditingFieldFont()
            if let index = selectedShapeIndex {
                if shapes[index].kind == .text {
                    shapes[index].fontSize = currentSize * 6 + 8
                } else {
                    shapes[index].lineWidth = currentSize
                }
                needsDisplay = true
            }
        }
    }

    var currentDashed: Bool = false {
        didSet {
            Preferences.lastDashed = currentDashed
            if let index = selectedShapeIndex, shapes[index].kind != .text {
                shapes[index].dashed = currentDashed
                needsDisplay = true
            }
        }
    }

    private(set) var shapes: [AnnotationShape] = []
    private var dragStart: CGPoint?
    private var dragCurrent: CGPoint?

    private var editingTextField: NSTextField?
    private var pendingTextOrigin: CGPoint = .zero
    private var pendingFontSize: CGFloat = 24

    private var selectedShapeIndex: Int?
    private var moveOriginalShape: AnnotationShape?
    private var moveMouseDownPoint: CGPoint?

    private enum ActiveHandle {
        case corner(fixedAnchor: CGPoint)   // rect/oval: opposite corner stays put
        case arrowStart(fixedEnd: CGPoint)
        case arrowEnd(fixedStart: CGPoint)
    }
    private var activeHandle: ActiveHandle?
    private var resizingShapeIndex: Int?
    private let handleRadius: CGFloat = 6

    // Original, unannotated pixel data — used by the blur tool and OCR so
    // pixelating/recognizing text isn't affected by our own drawn shapes.
    private let baseCGImage: CGImage?
    private let imagePixelScale: CGFloat

    weak var delegate: AnnotationCanvasDelegate?

    init(image: NSImage) {
        self.image = image
        let cgImage = image.cgImage(forProposedRect: nil, context: nil, hints: nil)
        self.baseCGImage = cgImage
        self.imagePixelScale = cgImage.map { CGFloat($0.width) / max(image.size.width, 1) } ?? 1
        super.init(frame: NSRect(origin: .zero, size: image.size))
        currentTool = Preferences.lastTool
        currentColor = Preferences.lastColor
        currentSize = Preferences.lastSize
        currentDashed = Preferences.lastDashed
    }

    required init?(coder: NSCoder) { fatalError("init(coder:) not supported") }

    override var isFlipped: Bool { false }
    override var acceptsFirstResponder: Bool { true }

    override func mouseDown(with event: NSEvent) {
        window?.makeFirstResponder(self)
        let point = convert(event.locationInWindow, from: nil)

        switch currentTool {
        case .select:
            if let index = selectedShapeIndex, let handle = handleTest(point, for: shapes[index]) {
                activeHandle = handle
                resizingShapeIndex = index
            } else if let index = shapes.lastIndex(where: { $0.hitTest(point) }) {
                selectedShapeIndex = index
                moveOriginalShape = shapes[index]
                moveMouseDownPoint = point
                syncCurrentPropertiesAndToolbar(to: shapes[index])
            } else {
                selectedShapeIndex = nil
            }
            needsDisplay = true

        case .text:
            beginTextEntry(at: point)

        case .rectangle, .oval, .arrow, .blur:
            dragStart = point
            dragCurrent = point
        }
    }

    override func mouseDragged(with event: NSEvent) {
        let point = convert(event.locationInWindow, from: nil)

        if currentTool == .select, let handle = activeHandle, let index = resizingShapeIndex {
            switch handle {
            case .corner(let anchor):
                shapes[index].start = anchor
                shapes[index].end = point
            case .arrowStart(let fixedEnd):
                shapes[index].start = point
                shapes[index].end = fixedEnd
            case .arrowEnd(let fixedStart):
                shapes[index].start = fixedStart
                shapes[index].end = point
            }
            needsDisplay = true
            return
        }

        if currentTool == .select, let index = selectedShapeIndex, let original = moveOriginalShape, let downPoint = moveMouseDownPoint {
            let dx = point.x - downPoint.x
            let dy = point.y - downPoint.y
            shapes[index].start = CGPoint(x: original.start.x + dx, y: original.start.y + dy)
            shapes[index].end = CGPoint(x: original.end.x + dx, y: original.end.y + dy)
            needsDisplay = true
            return
        }

        guard currentTool != .text, currentTool != .select else { return }
        dragCurrent = point
        needsDisplay = true
    }

    override func mouseUp(with event: NSEvent) {
        if currentTool == .select {
            moveOriginalShape = nil
            moveMouseDownPoint = nil
            activeHandle = nil
            resizingShapeIndex = nil
            return
        }

        guard currentTool != .text, let start = dragStart, let current = dragCurrent else { return }
        defer {
            dragStart = nil
            dragCurrent = nil
            needsDisplay = true
        }
        if abs(current.x - start.x) < 2, abs(current.y - start.y) < 2 { return }
        let shape = AnnotationShape(kind: currentTool, start: start, end: current, color: currentColor, lineWidth: currentSize, dashed: currentDashed)
        shapes.append(shape)
        delegate?.canvasDidChangeShapeCount(shapes.count)
    }

    private func beginTextEntry(at point: CGPoint) {
        editingTextField?.removeFromSuperview()
        let fontSize = currentSize * 6 + 8
        let field = NSTextField(frame: CGRect(x: point.x, y: point.y - fontSize, width: 280, height: fontSize + 14))
        field.font = NSFont.boldSystemFont(ofSize: fontSize)
        field.textColor = currentColor
        field.isBordered = false
        field.drawsBackground = false
        field.focusRingType = .none
        field.delegate = self
        field.target = self
        field.action = #selector(commitText(_:))
        addSubview(field)
        window?.makeFirstResponder(field)
        editingTextField = field
        pendingTextOrigin = point
        pendingFontSize = fontSize
    }

    private func updateEditingFieldFont() {
        guard currentTool == .text, let field = editingTextField else { return }
        let fontSize = currentSize * 6 + 8
        field.font = NSFont.boldSystemFont(ofSize: fontSize)
        pendingFontSize = fontSize
        field.frame = CGRect(x: pendingTextOrigin.x, y: pendingTextOrigin.y - fontSize, width: max(field.frame.width, 280), height: fontSize + 14)
    }

    @objc private func commitText(_ sender: NSTextField) {
        guard editingTextField === sender else { return }
        editingTextField = nil
        let text = sender.stringValue
        sender.removeFromSuperview()
        window?.makeFirstResponder(self)

        // Finishing text entry returns to the select/move tool instead of
        // stamping out a new empty text box on the next click.
        if currentTool == .text {
            currentTool = .select
            delegate?.canvas(self, didChangeTool: .select)
        }

        guard !text.isEmpty else { return }
        let shape = AnnotationShape(
            kind: .text, start: pendingTextOrigin, end: pendingTextOrigin,
            color: currentColor, lineWidth: currentSize, text: text, fontSize: pendingFontSize
        )
        shapes.append(shape)
        delegate?.canvasDidChangeShapeCount(shapes.count)
        needsDisplay = true
    }

    override func keyDown(with event: NSEvent) {
        if event.keyCode == 53 { // Escape
            delegate?.canvasDidRequestClose()
            return
        }

        if event.keyCode == 51 || event.keyCode == 117 { // Delete / Forward Delete
            if currentTool == .select, let index = selectedShapeIndex {
                shapes.remove(at: index)
                selectedShapeIndex = nil
                delegate?.canvasDidChangeShapeCount(shapes.count)
                needsDisplay = true
                return
            }
        }

        if event.modifierFlags.contains(.command) {
            switch event.charactersIgnoringModifiers?.lowercased() {
            case "z": delegate?.canvasDidRequestUndo(); return
            case "s": delegate?.canvasDidRequestSave(); return
            case "c": delegate?.canvasDidRequestCopy(); return
            default: break
            }
        } else if event.modifierFlags.intersection([.option, .control, .shift]).isEmpty {
            switch event.charactersIgnoringModifiers?.lowercased() {
            case "v": changeTool(.select); return
            case "r": changeTool(.rectangle); return
            case "o": changeTool(.oval); return
            case "a": changeTool(.arrow); return
            case "t": changeTool(.text); return
            case "b": changeTool(.blur); return
            case "d":
                currentDashed.toggle()
                delegate?.canvas(self, didChangeDashed: currentDashed)
                return
            case "[":
                currentSize = max(1, currentSize - 1)
                delegate?.canvas(self, didChangeSize: currentSize)
                return
            case "]":
                currentSize = min(20, currentSize + 1)
                delegate?.canvas(self, didChangeSize: currentSize)
                return
            default: break
            }
        }

        super.keyDown(with: event)
    }

    private func handleTest(_ point: CGPoint, for shape: AnnotationShape) -> ActiveHandle? {
        switch shape.kind {
        case .rectangle, .oval, .blur:
            let rect = shape.rect
            let corners = [
                CGPoint(x: rect.minX, y: rect.minY), CGPoint(x: rect.minX, y: rect.maxY),
                CGPoint(x: rect.maxX, y: rect.minY), CGPoint(x: rect.maxX, y: rect.maxY)
            ]
            for corner in corners where hypot(point.x - corner.x, point.y - corner.y) <= handleRadius + 4 {
                let anchor = CGPoint(
                    x: corner.x == rect.minX ? rect.maxX : rect.minX,
                    y: corner.y == rect.minY ? rect.maxY : rect.minY
                )
                return .corner(fixedAnchor: anchor)
            }
            return nil

        case .arrow:
            if hypot(point.x - shape.start.x, point.y - shape.start.y) <= handleRadius + 4 {
                return .arrowStart(fixedEnd: shape.end)
            }
            if hypot(point.x - shape.end.x, point.y - shape.end.y) <= handleRadius + 4 {
                return .arrowEnd(fixedStart: shape.start)
            }
            return nil

        case .text, .select:
            return nil
        }
    }

    private func handlePoints(for shape: AnnotationShape) -> [CGPoint] {
        switch shape.kind {
        case .rectangle, .oval, .blur:
            let rect = shape.rect
            return [
                CGPoint(x: rect.minX, y: rect.minY), CGPoint(x: rect.minX, y: rect.maxY),
                CGPoint(x: rect.maxX, y: rect.minY), CGPoint(x: rect.maxX, y: rect.maxY)
            ]
        case .arrow:
            return [shape.start, shape.end]
        case .text, .select:
            return []
        }
    }

    private func syncCurrentPropertiesAndToolbar(to shape: AnnotationShape) {
        currentColor = shape.color
        currentDashed = shape.dashed
        currentSize = shape.kind == .text ? (shape.fontSize - 8) / 6 : shape.lineWidth
        delegate?.canvas(self, didChangeColor: currentColor)
        delegate?.canvas(self, didChangeSize: currentSize)
        delegate?.canvas(self, didChangeDashed: currentDashed)
    }

    private func changeTool(_ tool: ToolKind) {
        guard currentTool != tool else { return }
        currentTool = tool
        delegate?.canvas(self, didChangeTool: tool)
        needsDisplay = true
    }

    func undo() {
        guard !shapes.isEmpty else { return }
        shapes.removeLast()
        if let index = selectedShapeIndex, index >= shapes.count { selectedShapeIndex = nil }
        delegate?.canvasDidChangeShapeCount(shapes.count)
        needsDisplay = true
    }

    override func draw(_ dirtyRect: NSRect) {
        image.draw(in: bounds)
        for shape in shapes {
            drawShape(shape)
        }
        if currentTool == .blur, let start = dragStart, let current = dragCurrent {
            drawBlurDragPreview(rect: CGRect(x: min(start.x, current.x), y: min(start.y, current.y), width: abs(current.x - start.x), height: abs(current.y - start.y)))
        } else if currentTool != .text, currentTool != .select, let start = dragStart, let current = dragCurrent {
            AnnotationShape(kind: currentTool, start: start, end: current, color: currentColor, lineWidth: currentSize, dashed: currentDashed).draw()
        }
        if let index = selectedShapeIndex, index < shapes.count {
            drawSelectionOutline(around: shapes[index].selectionBounds)
            drawHandles(for: shapes[index])
        }
    }

    private func drawShape(_ shape: AnnotationShape) {
        if shape.kind == .blur {
            drawBlurredRegion(shape)
        } else {
            shape.draw()
        }
    }

    private func drawBlurredRegion(_ shape: AnnotationShape) {
        guard let baseCGImage else { return }
        let rect = shape.rect
        let pixelRect = CGRect(
            x: rect.minX * imagePixelScale, y: rect.minY * imagePixelScale,
            width: rect.width * imagePixelScale, height: rect.height * imagePixelScale
        ).integral
        let blockSize = max(6, shape.lineWidth * 4) * imagePixelScale
        guard let pixelated = Pixelator.pixelatedImage(from: baseCGImage, pixelRect: pixelRect, blockSize: blockSize) else { return }
        NSImage(cgImage: pixelated, size: rect.size).draw(in: rect)
    }

    private func drawBlurDragPreview(rect: CGRect) {
        NSColor.black.withAlphaComponent(0.25).setFill()
        rect.fill()
        let outline = NSBezierPath(rect: rect)
        outline.lineWidth = 1.5
        let pattern: [CGFloat] = [5, 4]
        pattern.withUnsafeBufferPointer { buffer in
            outline.setLineDash(buffer.baseAddress, count: buffer.count, phase: 0)
        }
        NSColor.white.setStroke()
        outline.stroke()
    }

    private func drawSelectionOutline(around rect: CGRect) {
        let outline = NSBezierPath(rect: rect.insetBy(dx: -5, dy: -5))
        outline.lineWidth = 1.5
        let pattern: [CGFloat] = [4, 3]
        pattern.withUnsafeBufferPointer { buffer in
            outline.setLineDash(buffer.baseAddress, count: buffer.count, phase: 0)
        }
        NSColor.systemBlue.setStroke()
        outline.stroke()
    }

    private func drawHandles(for shape: AnnotationShape) {
        for point in handlePoints(for: shape) {
            let handleRect = CGRect(x: point.x - handleRadius, y: point.y - handleRadius, width: handleRadius * 2, height: handleRadius * 2)
            let path = NSBezierPath(ovalIn: handleRect)
            NSColor.white.setFill()
            path.fill()
            NSColor.systemBlue.setStroke()
            path.lineWidth = 1.5
            path.stroke()
        }
    }

    func renderComposedImage() -> NSImage {
        let composed = NSImage(size: image.size)
        composed.lockFocus()
        image.draw(in: NSRect(origin: .zero, size: image.size))
        for shape in shapes {
            drawShape(shape)
        }
        composed.unlockFocus()
        return composed
    }
}

extension AnnotationCanvasView: NSTextFieldDelegate {
    func controlTextDidEndEditing(_ obj: Notification) {
        if let field = obj.object as? NSTextField {
            commitText(field)
        }
    }
}
