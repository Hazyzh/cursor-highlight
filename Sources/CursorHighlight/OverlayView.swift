import AppKit
import HighlightCore
import QuartzCore

extension Point {
    init(_ value: NSPoint) { self.init(x: value.x, y: value.y) }
    var cgPoint: CGPoint { CGPoint(x: x, y: y) }
}

extension BrushColor {
    var native: NSColor {
        switch self {
        case .red: return .systemRed
        case .yellow: return .systemYellow
        case .gray: return .lightGray
        }
    }
}

final class OverlayPanel: NSPanel {
    override var canBecomeKey: Bool { true }
    override var canBecomeMain: Bool { false }
}

@MainActor
final class OverlayView: NSView {
    weak var controller: AppController?
    var displayFrame: NSRect
    private let dimLayer = CAShapeLayer()
    private let ringLayer = CAGradientLayer()
    private let ringMask = CAShapeLayer()
    let cursorTrailRenderer = CursorTrailRenderer()
    var cursorEffectLayer: CALayer { cursorTrailRenderer.layer }
    private let annotationLayer = CALayer()
    private var imageCache: [UUID: NSImage] = [:]
    private var tracking: NSTrackingArea?
    override var acceptsFirstResponder: Bool { true }

    init(frame: NSRect, displayFrame: NSRect, controller: AppController) {
        self.displayFrame = displayFrame
        self.controller = controller
        super.init(frame: frame)
        wantsLayer = true
        guard let layer else { return }
        layer.addSublayer(dimLayer)
        ringLayer.type = .conic
        ringLayer.colors = [NSColor.cyan, .systemGreen, .systemYellow, .systemRed, .cyan].map { $0.cgColor }
        ringLayer.startPoint = CGPoint(x: 0.5, y: 0.5)
        ringLayer.endPoint = CGPoint(x: 1, y: 1)
        ringMask.fillColor = nil
        ringMask.strokeColor = NSColor.white.cgColor
        ringLayer.mask = ringMask
        layer.addSublayer(ringLayer)
        layer.addSublayer(cursorEffectLayer)
        // Annotations are drawn in a separate backing layer, never invalidated by cursor movement.
        annotationLayer.delegate = self
        layer.addSublayer(annotationLayer)
        updateBackingScale()
    }

    required init?(coder: NSCoder) { fatalError("init(coder:) is not supported") }

    override func viewDidChangeBackingProperties() { super.viewDidChangeBackingProperties(); updateBackingScale() }

    private func updateBackingScale() {
        annotationLayer.contentsScale = window?.backingScaleFactor ?? NSScreen.main?.backingScaleFactor ?? 2
        annotationLayer.setNeedsDisplay()
    }

    override func layout() {
        super.layout()
        CATransaction.begin(); CATransaction.setDisableActions(true)
        dimLayer.frame = bounds
        annotationLayer.frame = bounds
        cursorEffectLayer.frame = bounds
        CATransaction.commit()
        updateSpotlight()
        annotationLayer.setNeedsDisplay()
    }

    func updateSpotlight() {
        guard let controller else { return }
        let preferences = controller.preferences
        let center = NSPoint(x: controller.cursor.x - displayFrame.minX, y: controller.cursor.y - displayFrame.minY)
        let radius = preferences.radius
        CATransaction.begin(); CATransaction.setDisableActions(true)
        let mask = CGMutablePath()
        mask.addRect(bounds)
        // Only cut a hole on the display containing the cursor. Other displays remain dimmed.
        let visible = displayFrame.contains(controller.cursor.cgPoint)
        if visible {
            mask.addEllipse(in: CGRect(x: center.x - radius, y: center.y - radius, width: radius * 2, height: radius * 2))
        }
        dimLayer.path = mask
        dimLayer.fillRule = .evenOdd
        dimLayer.fillColor = NSColor(calibratedRed: 0.267, green: 0.341, blue: 0.376, alpha: preferences.opacity).cgColor
        ringLayer.isHidden = !visible
        let width = max(3, radius / 30)
        let side = (radius + width) * 2
        ringLayer.bounds = CGRect(x: 0, y: 0, width: side, height: side)
        ringLayer.position = center
        ringLayer.opacity = 0.8
        ringMask.frame = ringLayer.bounds
        ringMask.path = CGPath(ellipseIn: ringLayer.bounds.insetBy(dx: width / 2, dy: width / 2), transform: nil)
        ringMask.lineWidth = width
        let showCursorEffect = visible && controller.cursorEffectsActive && preferences.cursorEffect == .trail
            && !NSWorkspace.shared.accessibilityDisplayShouldReduceMotion
        cursorEffectLayer.isHidden = !showCursorEffect
        cursorTrailRenderer.update(at: controller.cursor, display: displayFrame,
                            samples: preferences.cursorEffect == .trail ? controller.cursorTrail.samples : [],
                            time: ProcessInfo.processInfo.systemUptime)
        CATransaction.commit()
        if preferences.animatedRing && visible && !controller.sleeping {
            if ringLayer.animation(forKey: "rotation") == nil {
                let animation = CABasicAnimation(keyPath: "transform.rotation.z")
                animation.fromValue = 0
                animation.toValue = Double.pi * 2
                animation.duration = 6
                animation.repeatCount = .infinity
                ringLayer.add(animation, forKey: "rotation")
            }
        } else { ringLayer.removeAnimation(forKey: "rotation") }
    }

    func invalidateAnnotations() {
        let ids = Set(controller?.session.document.shapes.map(\.id) ?? [])
        imageCache = imageCache.filter { ids.contains($0.key) }
        annotationLayer.setNeedsDisplay()
    }

    func stopAnimations() {
        ringLayer.removeAllAnimations()
    }

    override func updateTrackingAreas() {
        super.updateTrackingAreas()
        if let tracking { removeTrackingArea(tracking) }
        let area = NSTrackingArea(rect: .zero, options: [.activeAlways, .inVisibleRect, .mouseMoved], owner: self)
        addTrackingArea(area)
        tracking = area
    }

    private func point(_ event: NSEvent) -> Point {
        Point(window?.convertPoint(toScreen: event.locationInWindow) ?? .zero)
    }
    override func mouseMoved(with event: NSEvent) { controller?.updateCursor() }
    override func mouseDown(with event: NSEvent) {
        window?.makeFirstResponder(self)
        controller?.beginDrawing(at: point(event))
    }
    override func mouseDragged(with event: NSEvent) { controller?.dragDrawing(to: point(event)); controller?.updateCursor() }
    override func mouseUp(with event: NSEvent) { controller?.finishDrawing(at: point(event)) }
    override func scrollWheel(with event: NSEvent) {
        controller?.adjustRadius(delta: event.scrollingDeltaY, precise: event.hasPreciseScrollingDeltas)
    }
    override func keyDown(with event: NSEvent) {
        switch event.keyCode {
        case 53: controller?.setMode(.off)
        case 51, 117: controller?.deleteSelection()
        default: super.keyDown(with: event)
        }
    }
    @objc func paste(_ sender: Any?) { controller?.pasteImage() }
}

// AppKit renders this layer synchronously on the main thread; enforce that at the delegate boundary.
extension OverlayView: @preconcurrency CALayerDelegate {
    func draw(_ layer: CALayer, in context: CGContext) {
        guard layer === annotationLayer, let controller else { return }
        context.saveGState()
        context.translateBy(x: -displayFrame.minX, y: -displayFrame.minY)
        for shape in controller.session.document.shapes {
            render(shape, in: context)
        }
        if controller.session.mode == .annotate, let shape = controller.session.document.selection {
            context.setFillColor(NSColor.white.cgColor)
            context.setStrokeColor(NSColor.systemBlue.cgColor)
            context.setLineWidth(1.5)
            if shape.kind != .pen && shape.kind != .arrow {
                context.setLineDash(phase: 0, lengths: [4, 4])
                context.stroke(CGRect(x: shape.bounds.min.x, y: shape.bounds.min.y,
                                      width: shape.bounds.width, height: shape.bounds.height))
                context.setLineDash(phase: 0, lengths: [])
            }
            for handle in shape.handles {
                let rect = CGRect(x: handle.x - 4, y: handle.y - 4, width: 8, height: 8)
                context.fillEllipse(in: rect); context.strokeEllipse(in: rect)
            }
        }
        context.restoreGState()
    }

    private func render(_ shape: DrawingShape, in context: CGContext) {
        context.saveGState()
        defer { context.restoreGState() }
        context.setStrokeColor(shape.color.native.cgColor)
        context.setFillColor(shape.color.native.cgColor)
        context.setLineWidth(shape.lineWidth)
        context.setLineCap(.round); context.setLineJoin(.round)
        let b = shape.bounds
        let rect = CGRect(x: b.min.x, y: b.min.y, width: b.width, height: b.height)
        let path = CGMutablePath()
        switch shape.kind {
        case .rectangle: context.stroke(rect)
        case .ellipse: context.strokeEllipse(in: rect)
        case .pen, .arrow:
            let vertices = shape.kind == .arrow ? shape.arrowVertices : shape.points
            guard let first = vertices.first else { return }
            path.move(to: first.cgPoint)
            for vertex in vertices.dropFirst() { path.addLine(to: vertex.cgPoint) }
            if shape.kind == .arrow { path.closeSubpath() }
            context.addPath(path)
            if shape.kind == .arrow { context.fillPath() } else { context.strokePath() }
        case .image:
            if imageCache[shape.id] == nil, let data = shape.imageData { imageCache[shape.id] = NSImage(data: data) }
            if let image = imageCache[shape.id], let cg = image.cgImage(forProposedRect: nil, context: nil, hints: nil) {
                context.draw(cg, in: rect)
            }
        }
    }
}
