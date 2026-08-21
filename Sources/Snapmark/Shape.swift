import AppKit

enum ToolKind: String, CaseIterable {
    case select
    case rectangle
    case oval
    case arrow
    case text
    case blur
}

struct AnnotationShape {
    var kind: ToolKind
    var start: CGPoint
    var end: CGPoint
    var color: NSColor
    var lineWidth: CGFloat
    var text: String = ""
    var fontSize: CGFloat = 24
    var dashed: Bool = false

    var rect: CGRect {
        CGRect(
            x: min(start.x, end.x),
            y: min(start.y, end.y),
            width: abs(end.x - start.x),
            height: abs(end.y - start.y)
        )
    }

    /// Bounding box used for selection highlighting and move calculations.
    var selectionBounds: CGRect {
        kind == .text ? CGRect(origin: CGPoint(x: min(start.x, end.x), y: min(start.y, end.y)), size: textSize) : rect
    }

    var textSize: CGSize {
        guard kind == .text else { return .zero }
        let attrs: [NSAttributedString.Key: Any] = [.font: NSFont.boldSystemFont(ofSize: fontSize)]
        return (text as NSString).size(withAttributes: attrs)
    }

    func hitTest(_ point: CGPoint) -> Bool {
        switch kind {
        case .select:
            return false
        case .rectangle, .oval, .blur:
            return selectionBounds.insetBy(dx: -6, dy: -6).contains(point)
        case .arrow:
            return Self.distance(from: point, toSegmentFrom: start, to: end) <= max(10, lineWidth / 2 + 6)
        case .text:
            return selectionBounds.contains(point)
        }
    }

    private static func distance(from p: CGPoint, toSegmentFrom a: CGPoint, to b: CGPoint) -> CGFloat {
        let dx = b.x - a.x, dy = b.y - a.y
        let lengthSquared = dx * dx + dy * dy
        if lengthSquared == 0 { return hypot(p.x - a.x, p.y - a.y) }
        var t = ((p.x - a.x) * dx + (p.y - a.y) * dy) / lengthSquared
        t = max(0, min(1, t))
        let projection = CGPoint(x: a.x + t * dx, y: a.y + t * dy)
        return hypot(p.x - projection.x, p.y - projection.y)
    }

    func draw() {
        color.setStroke()
        switch kind {
        case .select:
            break

        case .blur:
            // Blur/pixelate shapes are rendered by AnnotationCanvasView directly
            // against the source image, not by this generic path drawer.
            break

        case .rectangle:
            let path = NSBezierPath(rect: rect)
            path.lineWidth = lineWidth
            applyDash(to: path)
            path.stroke()

        case .oval:
            let path = NSBezierPath(ovalIn: rect)
            path.lineWidth = lineWidth
            applyDash(to: path)
            path.stroke()

        case .arrow:
            drawArrow()

        case .text:
            let attrs: [NSAttributedString.Key: Any] = [
                .foregroundColor: color,
                .font: NSFont.boldSystemFont(ofSize: fontSize)
            ]
            let origin = CGPoint(x: min(start.x, end.x), y: min(start.y, end.y))
            (text as NSString).draw(at: origin, withAttributes: attrs)
        }
    }

    private func applyDash(to path: NSBezierPath) {
        guard dashed else { return }
        let pattern: [CGFloat] = [max(4, lineWidth * 2), max(3, lineWidth * 1.3)]
        pattern.withUnsafeBufferPointer { buffer in
            path.setLineDash(buffer.baseAddress, count: buffer.count, phase: 0)
        }
    }

    private func drawArrow() {
        let shaft = NSBezierPath()
        shaft.lineWidth = lineWidth
        shaft.lineCapStyle = .round
        applyDash(to: shaft)
        shaft.move(to: start)
        shaft.line(to: end)
        shaft.stroke()

        let angle = atan2(end.y - start.y, end.x - start.x)
        let headLength: CGFloat = max(12, lineWidth * 4)
        let headAngle: CGFloat = .pi / 7

        let p1 = CGPoint(
            x: end.x - headLength * cos(angle - headAngle),
            y: end.y - headLength * sin(angle - headAngle)
        )
        let p2 = CGPoint(
            x: end.x - headLength * cos(angle + headAngle),
            y: end.y - headLength * sin(angle + headAngle)
        )

        // Arrowhead is always solid, even for a dashed shaft.
        let head = NSBezierPath()
        head.lineWidth = lineWidth
        head.lineCapStyle = .round
        head.lineJoinStyle = .round
        head.move(to: end)
        head.line(to: p1)
        head.move(to: end)
        head.line(to: p2)
        head.stroke()
    }
}
