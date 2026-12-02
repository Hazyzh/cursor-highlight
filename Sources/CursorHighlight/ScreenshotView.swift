import AppKit
import HighlightCore

@MainActor
final class ScreenshotView: NSView, NSTextViewDelegate {
    enum Tool: String, CaseIterable {
        case select, arrow, pen, rectangle, ellipse, mosaic, text
        var symbol: String {
            switch self {
            case .select: "cursorarrow.and.square.on.square.dashed"
            case .arrow: "arrow.up.right"
            case .pen: "pencil.tip"
            case .rectangle: "rectangle"
            case .ellipse: "circle"
            case .mosaic: "square.grid.3x3.fill"
            case .text: "textformat"
            }
        }
    }

    let image: CGImage
    private(set) var selection: ScreenshotSelection
    private(set) var document = DrawingDocument()
    private var tool: Tool = .select
    private var color: BrushColor = .red
    private var lineWidth: Double = 4
    private let renderer: AnnotationRenderer
    private let toolbar = ScreenshotToolbar()
    private var toolButtons: [Tool: NSButton] = [:]
    private var colorButtons: [BrushColor: NSButton] = [:]
    private var undoButton: NSButton!
    private var redoButton: NSButton!
    private var textEditor: NSTextView?
    private var textTop: CGFloat = 0
    private var selecting = false
    private var drawing = false
    private var lastDrawingPoint: Point?
    private var tracking: NSTrackingArea?
    var onActivate: (() -> Void)?
    var onCancel: (() -> Void)?
    var onCopy: (() -> Void)?
    override var acceptsFirstResponder: Bool { true }
    var canUndoAnnotation: Bool { textEditor?.undoManager?.canUndo ?? document.canUndo }
    var canRedoAnnotation: Bool { textEditor?.undoManager?.canRedo ?? document.canRedo }

    init(frame: NSRect, image: CGImage) {
        self.image = image
        renderer = AnnotationRenderer(mosaicSource: image, canvasSize: frame.size)
        selection = ScreenshotSelection(width: frame.width, height: frame.height)
        super.init(frame: frame)
        buildToolbar()
    }
    required init?(coder: NSCoder) { fatalError("init(coder:) is not supported") }

    func reset() {
        textEditor?.removeFromSuperview(); textEditor = nil
        document.reset()
        selection = ScreenshotSelection(width: bounds.width, height: bounds.height)
        selecting = false; drawing = false
        lastDrawingPoint = nil
        updateControls()
    }

    override func draw(_ dirtyRect: NSRect) {
        guard let context = NSGraphicsContext.current?.cgContext else { return }
        context.draw(image, in: bounds)
        if let region = selection.region {
            context.saveGState()
            context.clip(to: region.rect)
            for shape in document.shapes { renderer.render(shape, in: context) }
            context.restoreGState()
        }
        let mask = CGMutablePath()
        mask.addRect(bounds)
        if let region = selection.region { mask.addRect(region.rect) }
        context.addPath(mask)
        context.setFillColor(NSColor.black.withAlphaComponent(0.48).cgColor)
        context.drawPath(using: .eoFill)
        if let region = selection.region {
            context.setStrokeColor(NSColor.systemBlue.cgColor)
            context.setLineWidth(1)
            context.stroke(region.rect.insetBy(dx: -0.5, dy: -0.5))
            context.setFillColor(NSColor.white.cgColor)
            for handle in selection.handles {
                let rect = CGRect(x: handle.x - 3, y: handle.y - 3, width: 6, height: 6)
                context.fill(rect); context.stroke(rect)
            }
            if let shape = document.selection, !selecting {
                context.setStrokeColor(NSColor.white.cgColor)
                context.setLineDash(phase: 0, lengths: [3, 3])
                context.stroke(shape.bounds.rect.insetBy(dx: -4, dy: -4).intersection(region.rect))
                context.setLineDash(phase: 0, lengths: [])
                context.saveGState()
                context.clip(to: region.rect)
                for handle in shape.handles {
                    let rect = CGRect(x: handle.x - 3, y: handle.y - 3, width: 6, height: 6)
                    context.fillEllipse(in: rect); context.strokeEllipse(in: rect)
                }
                context.restoreGState()
            }
            let size = selection.pixelCrop(imageWidth: image.width, imageHeight: image.height)
            let label = "\(Int(size?.width ?? 0)) × \(Int(size?.height ?? 0)) px"
            drawLabel(label, at: NSPoint(x: region.min.x, y: min(bounds.maxY - 28, region.max.y + 8)))
        } else {
            drawLabel("Drag to capture · Esc to cancel", at: NSPoint(x: max(12, bounds.midX - 150), y: bounds.midY))
        }
    }

    private func drawLabel(_ string: String, at point: NSPoint) {
        let text = NSAttributedString(string: string, attributes: [.font: NSFont.monospacedDigitSystemFont(ofSize: 13, weight: .medium), .foregroundColor: NSColor.white])
        let rect = NSRect(origin: point, size: text.size()).insetBy(dx: -7, dy: -4)
        NSColor.black.withAlphaComponent(0.8).setFill()
        NSBezierPath(roundedRect: rect, xRadius: 4, yRadius: 4).fill()
        text.draw(at: point)
    }

    override func updateTrackingAreas() {
        super.updateTrackingAreas()
        if let tracking { removeTrackingArea(tracking) }
        let area = NSTrackingArea(rect: .zero, options: [.activeAlways, .inVisibleRect, .cursorUpdate], owner: self)
        addTrackingArea(area); tracking = area
    }
    override func cursorUpdate(with event: NSEvent) {
        if tool == .text { NSCursor.iBeam.set() }
        else if tool == .select, selection.region != nil { NSCursor.arrow.set() }
        else { NSCursor.crosshair.set() }
    }

    override func mouseDown(with event: NSEvent) {
        onActivate?()
        commitText()
        window?.makeKey()
        window?.makeFirstResponder(self)
        let p = Point(convert(event.locationInWindow, from: nil))
        let onHandle = selection.handles.contains { $0.distance(to: p) <= 8 }
        if selection.region == nil || tool == .select || onHandle {
            selecting = true
            toolbar.isHidden = true
            document.deselect()
            selection.begin(at: p)
        } else if let region = selection.region, region.contains(p) {
            if tool == .text { beginText(at: p, in: region) }
            else if let kind = ShapeKind(rawValue: tool.rawValue) {
                drawing = true
                lastDrawingPoint = p
                document.begin(at: p, kind: kind, color: color, lineWidth: lineWidth)
            }
        }
        needsDisplay = true
    }
    override func mouseDragged(with event: NSEvent) {
        let p = Point(convert(event.locationInWindow, from: nil))
        if selecting { selection.drag(to: p) }
        else if drawing {
            lastDrawingPoint = p
            document.drag(to: clamped(p), constrainEllipse: event.modifierFlags.contains(.shift), within: selection.region)
        }
        needsDisplay = true
    }
    override func mouseUp(with event: NSEvent) {
        let p = Point(convert(event.locationInWindow, from: nil))
        if selecting { selection.finish(at: p) }
        if drawing { document.finish(at: clamped(p), constrainEllipse: event.modifierFlags.contains(.shift), within: selection.region) }
        selecting = false; drawing = false
        lastDrawingPoint = nil
        updateControls()
    }
    override func flagsChanged(with event: NSEvent) {
        if drawing, let p = lastDrawingPoint {
            document.drag(to: clamped(p), constrainEllipse: event.modifierFlags.contains(.shift), within: selection.region)
            needsDisplay = true
        }
        super.flagsChanged(with: event)
    }
    private func clamped(_ p: Point) -> Point {
        guard let region = selection.region else { return p }
        return Point(x: max(region.min.x, min(region.max.x, p.x)), y: max(region.min.y, min(region.max.y, p.y)))
    }

    override func keyDown(with event: NSEvent) {
        switch event.keyCode {
        case 53: onCancel?()
        case 36, 76: copyCapture(nil)
        case 51, 117: deleteAnnotation(nil)
        default: super.keyDown(with: event)
        }
    }
    override func performKeyEquivalent(with event: NSEvent) -> Bool {
        // NSTextView owns editing shortcuts while text is being composed.
        if textEditor != nil { return super.performKeyEquivalent(with: event) }
        let modifiers = event.modifierFlags.intersection([.command, .shift, .option, .control])
        if event.charactersIgnoringModifiers?.lowercased() == "z" {
            if modifiers == [.command] { undoAnnotation(nil); return true }
            if modifiers == [.command, .shift] { redoAnnotation(nil); return true }
        }
        if event.charactersIgnoringModifiers?.lowercased() == "c", modifiers == [.command] { copyCapture(nil); return true }
        return super.performKeyEquivalent(with: event)
    }

    private func buildToolbar() {
        toolbar.material = .hudWindow
        toolbar.blendingMode = .withinWindow
        toolbar.state = .active
        toolbar.wantsLayer = true
        toolbar.layer?.cornerRadius = 10
        toolbar.layer?.masksToBounds = true
        toolbar.appearance = NSAppearance(named: .darkAqua)
        addSubview(toolbar)
        let tools = NSStackView()
        tools.spacing = 6
        for (index, item) in Tool.allCases.enumerated() {
            let button = makeButton(item.rawValue.capitalized, symbol: item.symbol, action: #selector(chooseTool(_:)))
            button.setButtonType(.toggle)
            if item == .ellipse { button.toolTip = "Ellipse · Hold Shift for a circle" }
            if item == .mosaic { button.toolTip = "Mosaic · Drag over an area to pixelate it" }
            button.tag = index; tools.addArrangedSubview(button); toolButtons[item] = button
        }
        undoButton = makeButton("Undo (⌘Z)", symbol: "arrow.uturn.backward", action: #selector(undoAnnotation(_:)))
        redoButton = makeButton("Redo (⇧⌘Z)", symbol: "arrow.uturn.forward", action: #selector(redoAnnotation(_:)))
        tools.addArrangedSubview(undoButton); tools.addArrangedSubview(redoButton)
        tools.addArrangedSubview(makeButton("Delete annotation", symbol: "trash", action: #selector(deleteAnnotation(_:))))
        let options = NSStackView(); options.spacing = 8
        for (index, item) in BrushColor.allCases.enumerated() {
            let button = makeButton(item.rawValue.capitalized, symbol: "circle.fill", action: #selector(chooseColor(_:)))
            button.setButtonType(.toggle)
            let swatch = NSImage(size: NSSize(width: 18, height: 18))
            swatch.lockFocus()
            item.native.setFill()
            NSBezierPath(ovalIn: NSRect(x: 1, y: 1, width: 16, height: 16)).fill()
            swatch.unlockFocus()
            swatch.isTemplate = false
            button.image = swatch; button.tag = index
            options.addArrangedSubview(button); colorButtons[item] = button
        }
        let width = NSSegmentedControl(labels: ["Thin", "Medium", "Thick"], trackingMode: .selectOne, target: self, action: #selector(chooseWidth(_:)))
        width.selectedSegment = 0; width.toolTip = "Stroke width / text size / mosaic block size"
        options.addArrangedSubview(width)
        let cancel = NSButton(title: "Cancel", target: self, action: #selector(cancelCapture(_:)))
        cancel.bezelStyle = .rounded
        options.addArrangedSubview(cancel)
        let copy = NSButton(title: "Copy ↵", target: self, action: #selector(copyCapture(_:)))
        copy.bezelStyle = .rounded
        options.addArrangedSubview(copy)
        let stack = NSStackView(views: [tools, options]); stack.orientation = .vertical; stack.spacing = 8
        stack.translatesAutoresizingMaskIntoConstraints = false
        toolbar.addSubview(stack)
        NSLayoutConstraint.activate([stack.leadingAnchor.constraint(equalTo: toolbar.leadingAnchor, constant: 12),
                                     stack.trailingAnchor.constraint(equalTo: toolbar.trailingAnchor, constant: -12),
                                     stack.topAnchor.constraint(equalTo: toolbar.topAnchor, constant: 10),
                                     stack.bottomAnchor.constraint(equalTo: toolbar.bottomAnchor, constant: -10)])
        toolbar.setFrameSize(stack.fittingSize + NSSize(width: 24, height: 20))
        updateControls()
    }
    private func makeButton(_ title: String, symbol: String, action: Selector) -> NSButton {
        let button = NSButton(image: NSImage(systemSymbolName: symbol, accessibilityDescription: title) ?? NSImage(), target: self, action: action)
        button.bezelStyle = .regularSquare
        button.toolTip = title; button.setAccessibilityLabel(title)
        button.widthAnchor.constraint(equalToConstant: 30).isActive = true
        button.heightAnchor.constraint(equalToConstant: 28).isActive = true
        return button
    }
    private func updateControls() {
        toolbar.isHidden = selection.region == nil || selecting
        for (item, button) in toolButtons { button.state = tool == item ? .on : .off }
        for (item, button) in colorButtons { button.state = color == item ? .on : .off }
        undoButton.isEnabled = document.canUndo; undoButton.state = .off
        redoButton.isEnabled = document.canRedo; redoButton.state = .off
        if let region = selection.region {
            let size = toolbar.frame.size
            let x = max(8, min(bounds.width - size.width - 8, region.max.x - size.width))
            let y: CGFloat
            if region.min.y >= size.height + 12 { y = region.min.y - size.height - 12 }
            else if bounds.height - region.max.y >= size.height + 12 { y = region.max.y + 12 }
            else { y = max(8, min(bounds.height - size.height - 8, region.min.y + 12)) }
            toolbar.setFrameOrigin(NSPoint(x: x, y: y))
        }
        needsDisplay = true
    }
    @objc private func chooseTool(_ sender: NSButton) {
        commitText(); document.deselect()
        tool = Tool.allCases[sender.tag]; updateControls(); window?.makeFirstResponder(self)
    }
    @objc private func chooseColor(_ sender: NSButton) {
        commitText(); color = BrushColor.allCases[sender.tag]; updateControls()
    }
    @objc private func chooseWidth(_ sender: NSSegmentedControl) {
        commitText(); lineWidth = [4.0, 8, 12][sender.selectedSegment]
    }
    @objc func undoAnnotation(_ sender: Any?) {
        if let textEditor { textEditor.undoManager?.undo(); return }
        document.undo(); updateControls()
    }
    @objc func redoAnnotation(_ sender: Any?) {
        if let textEditor { textEditor.undoManager?.redo(); return }
        document.redo(); updateControls()
    }
    @objc private func deleteAnnotation(_ sender: Any?) { commitText(); document.deleteSelection(); updateControls() }
    @objc private func cancelCapture(_ sender: Any?) { onCancel?() }

    private func beginText(at p: Point, in region: Bounds) {
        guard region.width >= 24, region.height >= 24 else { return }
        let font = NSFont.systemFont(ofSize: 18 + lineWidth, weight: .medium)
        let width = min(120, region.width), height = min(ceil(font.ascender - font.descender + font.leading) + 8, region.height)
        let frame = NSRect(x: min(p.x, region.max.x - width), y: max(region.min.y, p.y - height), width: width, height: height)
        let editor = ScreenshotTextView(frame: frame)
        editor.font = font
        editor.textColor = color.native
        editor.backgroundColor = NSColor.black.withAlphaComponent(0.16)
        editor.insertionPointColor = .white
        editor.isRichText = false; editor.allowsUndo = true
        editor.isVerticallyResizable = false; editor.isHorizontallyResizable = false
        editor.textContainerInset = NSSize(width: 4, height: 4)
        editor.textContainer?.lineFragmentPadding = 0
        editor.delegate = self
        editor.setAccessibilityLabel("Screenshot text")
        editor.onCommit = { [weak self] in self?.commitText() }
        editor.onCancel = { [weak self] in self?.onCancel?() }
        addSubview(editor); textEditor = editor
        textTop = frame.maxY
        resizeTextEditor()
        window?.makeFirstResponder(editor)
    }
    func textDidChange(_ notification: Notification) { resizeTextEditor() }

    private func resizeTextEditor() {
        guard let editor = textEditor, let region = selection.region, let font = editor.font else { return }
        let maxWidth = min(480, CGFloat(region.max.x) - editor.frame.minX)
        let string = editor.string.isEmpty || editor.string.hasSuffix("\n") ? editor.string + " " : editor.string
        let text = NSAttributedString(string: string, attributes: [.font: font])
        let natural = text.boundingRect(with: NSSize(width: CGFloat.greatestFiniteMagnitude, height: CGFloat.greatestFiniteMagnitude), options: [.usesLineFragmentOrigin, .usesFontLeading]).size
        let width = min(maxWidth, max(120, ceil(natural.width) + 12))
        let measured = text.boundingRect(with: NSSize(width: max(1, width - 8), height: .greatestFiniteMagnitude), options: [.usesLineFragmentOrigin, .usesFontLeading]).size
        let lineHeight = ceil(font.ascender - font.descender + font.leading)
        let height = min(CGFloat(region.height), max(lineHeight, ceil(measured.height)) + 8)
        editor.setFrameSize(NSSize(width: width, height: height))
        editor.setFrameOrigin(NSPoint(x: editor.frame.minX, y: max(CGFloat(region.min.y), textTop - height)))
        editor.textContainer?.containerSize = NSSize(width: max(1, width - 8), height: .greatestFiniteMagnitude)
    }
    private func commitText() {
        guard let editor = textEditor else { return }
        textEditor = nil
        defer { editor.removeFromSuperview(); window?.makeFirstResponder(self); updateControls() }
        guard !editor.string.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty else { return }
        let fontSize = editor.font?.pointSize ?? 22
        let attributed = NSAttributedString(string: editor.string, attributes: [.font: editor.font ?? NSFont.systemFont(ofSize: fontSize)])
        let size = attributed.boundingRect(with: NSSize(width: editor.bounds.width - 8, height: .greatestFiniteMagnitude), options: [.usesLineFragmentOrigin, .usesFontLeading]).size
        let height = min(editor.bounds.height - 8, ceil(size.height))
        let origin = Point(x: Double(editor.frame.minX) + 4, y: Double(editor.frame.maxY) - 4 - Double(height))
        document.insert(DrawingShape(kind: .text, points: [origin, origin + Point(x: editor.bounds.width - 8, y: height)],
                                     color: color, text: editor.string, fontSize: fontSize))
    }

    /// Excludes selection handles, dimming and all editor controls from the exported pixels.
    func renderedCapture() -> NSBitmapImageRep? {
        guard let crop = selection.pixelCrop(imageWidth: image.width, imageHeight: image.height),
              let bitmap = NSBitmapImageRep(bitmapDataPlanes: nil, pixelsWide: Int(crop.width), pixelsHigh: Int(crop.height),
                  bitsPerSample: 8, samplesPerPixel: 4, hasAlpha: true, isPlanar: false, colorSpaceName: .deviceRGB, bytesPerRow: 0, bitsPerPixel: 0),
              let context = NSGraphicsContext(bitmapImageRep: bitmap)?.cgContext else { return nil }
        let sx = Double(image.width) / bounds.width, sy = Double(image.height) / bounds.height
        context.scaleBy(x: sx, y: sy)
        context.translateBy(x: -crop.min.x / sx, y: -(Double(image.height) - crop.max.y) / sy)
        context.draw(image, in: bounds)
        for shape in document.shapes { renderer.render(shape, in: context) }
        return bitmap
    }
    @objc private func copyCapture(_ sender: Any?) {
        guard copyCapture(to: .general) else { NSSound.beep(); return }
        onCopy?()
    }

    @discardableResult
    private func copyCapture(to pasteboard: NSPasteboard) -> Bool {
        commitText(); document.finish()
        guard let bitmap = renderedCapture(), let png = bitmap.representation(using: .png, properties: [:]),
              let tiff = bitmap.tiffRepresentation else { return false }
        let item = NSPasteboardItem()
        item.setData(png, forType: .png); item.setData(tiff, forType: .tiff)
        pasteboard.clearContents()
        return pasteboard.writeObjects([item])
    }

    /// Exercises real AppKit input and rasterization using generated pixels; never captures the desktop or writes the clipboard.
    static func runSmokeTest(directory: URL?) throws {
        let source = CGContext(data: nil, width: 1400, height: 1000, bitsPerComponent: 8, bytesPerRow: 0,
                               space: CGColorSpaceCreateDeviceRGB(), bitmapInfo: CGImageAlphaInfo.premultipliedLast.rawValue)!
        source.setFillColor(NSColor.systemGreen.cgColor)
        source.fill(CGRect(x: 0, y: 0, width: 1400, height: 1000))
        source.setFillColor(NSColor.systemRed.cgColor)
        source.fill(CGRect(x: 0, y: 500, width: 1400, height: 500))
        // High-frequency detail makes actual pixelation observable in the exported raster.
        for x in stride(from: 160, to: 480, by: 4) {
            source.setFillColor((x % 8 == 0 ? NSColor.black : NSColor.white).cgColor)
            source.fill(CGRect(x: x, y: 300, width: 4, height: 160))
        }
        let view = ScreenshotView(frame: NSRect(x: 0, y: 0, width: 700, height: 500), image: source.makeImage()!)
        let panel = OverlayPanel(contentRect: view.bounds, styleMask: [.borderless], backing: .buffered, defer: false)
        panel.isReleasedWhenClosed = false
        panel.contentView = view
        defer { panel.close() }
        func pointer(_ type: NSEvent.EventType, _ x: CGFloat, _ y: CGFloat, modifiers: NSEvent.ModifierFlags = []) {
            let event = NSEvent.mouseEvent(with: type, location: NSPoint(x: x, y: y), modifierFlags: modifiers,
                timestamp: ProcessInfo.processInfo.systemUptime, windowNumber: panel.windowNumber,
                context: nil, eventNumber: 0, clickCount: 1, pressure: 1)!
            switch type {
            case .leftMouseDown: view.mouseDown(with: event)
            case .leftMouseDragged: view.mouseDragged(with: event)
            default: view.mouseUp(with: event)
            }
        }
        pointer(.leftMouseDown, 50, 120)
        pointer(.leftMouseDragged, 650, 450)
        pointer(.leftMouseUp, 650, 450)
        precondition(!view.toolbar.isHidden)
        precondition(view.bounds.contains(view.toolbar.frame), "Screenshot controls must remain on screen")
        let bitmap = view.renderedCapture()!
        precondition(bitmap.pixelsWide == 1200 && bitmap.pixelsHigh == 660, "Retina crop must preserve native pixels")
        let top = bitmap.colorAt(x: 10, y: 10)!.usingColorSpace(.deviceRGB)!
        let bottom = bitmap.colorAt(x: 10, y: 650)!.usingColorSpace(.deviceRGB)!
        precondition(top.redComponent > top.greenComponent && bottom.greenComponent > bottom.redComponent,
                     "Screenshot crop must preserve top/bottom orientation without dimming or selection chrome")
        view.toolButtons[.arrow]!.performClick(nil)
        view.colorButtons[.yellow]!.performClick(nil)
        pointer(.leftMouseDown, 120, 330)
        pointer(.leftMouseDragged, 330, 390)
        pointer(.leftMouseUp, 330, 390)
        precondition(view.document.shapes.count == 1)
        view.toolButtons[.text]!.performClick(nil)
        view.colorButtons[.gray]!.performClick(nil)
        pointer(.leftMouseDown, 350, 280)
        let singleLineHeight = view.textEditor!.frame.height
        precondition(singleLineHeight < 50 && view.textEditor!.frame.width <= 120, "Text entry must start as one compact line")
        view.textEditor!.string = "Screenshot 截图标注\nShift-Return: new line"
        view.textDidChange(Notification(name: NSText.didChangeNotification))
        precondition(view.textEditor!.frame.height > singleLineHeight, "Text entry must grow to fit multiple lines")
        precondition(view.selection.region!.rect.contains(view.textEditor!.frame))
        if let directory {
            try FileManager.default.createDirectory(at: directory, withIntermediateDirectories: true)
            view.layoutSubtreeIfNeeded()
            let preview = view.bitmapImageRepForCachingDisplay(in: view.bounds)!
            view.cacheDisplay(in: view.bounds, to: preview)
            try preview.representation(using: .png, properties: [:])!.write(to: directory.appendingPathComponent("screenshot-text-input.png"))
        }
        view.commitText()
        precondition(view.document.shapes.count == 2 && view.document.shapes.last?.kind == .text)
        view.undoAnnotation(nil)
        precondition(view.document.shapes.count == 1 && view.document.canRedo)
        view.redoAnnotation(nil)
        precondition(view.document.shapes.count == 2)
        view.toolButtons[.ellipse]!.performClick(nil)
        pointer(.leftMouseDown, 400, 330)
        pointer(.leftMouseDragged, 500, 380, modifiers: .shift)
        pointer(.leftMouseUp, 500, 380, modifiers: .shift)
        precondition(view.document.shapes.last!.bounds.width == 100 && view.document.shapes.last!.bounds.height == 100)
        view.toolButtons[.mosaic]!.performClick(nil)
        let unredacted = view.renderedCapture()!.colorAt(x: 120, y: 540)!.usingColorSpace(.deviceRGB)!
        pointer(.leftMouseDown, 80, 150)
        pointer(.leftMouseDragged, 240, 230)
        pointer(.leftMouseUp, 240, 230)
        precondition(view.document.shapes.last?.kind == .mosaic)
        let redacted = view.renderedCapture()!.colorAt(x: 120, y: 540)!.usingColorSpace(.deviceRGB)!
        precondition(abs(unredacted.redComponent - redacted.redComponent) > 0.15, "Mosaic must replace source detail in the exported pixels")
        view.undoAnnotation(nil)
        let undone = view.renderedCapture()!.colorAt(x: 120, y: 540)!.usingColorSpace(.deviceRGB)!
        precondition(abs(unredacted.redComponent - undone.redComponent) < 0.01)
        view.redoAnnotation(nil)
        let pasteboard = NSPasteboard.withUniqueName()
        defer { pasteboard.releaseGlobally() }
        precondition(view.copyCapture(to: pasteboard))
        precondition(pasteboard.data(forType: .png) != nil && pasteboard.data(forType: .tiff) != nil)
        let copied = NSImage(pasteboard: pasteboard)!
        precondition(copied.size == NSSize(width: 1200, height: 660), "Clipboard formats must decode at the crop's native resolution")
        if let directory {
            try FileManager.default.createDirectory(at: directory, withIntermediateDirectories: true)
            try view.renderedCapture()!.representation(using: .png, properties: [:])!.write(to: directory.appendingPathComponent("screenshot-export.png"))
            view.layoutSubtreeIfNeeded()
            let preview = view.bitmapImageRepForCachingDisplay(in: view.bounds)!
            view.cacheDisplay(in: view.bounds, to: preview)
            try preview.representation(using: .png, properties: [:])!.write(to: directory.appendingPathComponent("screenshot-editor.png"))
        }
        view.reset()
        precondition(view.document.shapes.isEmpty && view.selection.region == nil && view.toolbar.isHidden)
        print("Screenshot smoke test passed: selection, Retina crop, Shift-circle, compact growing text entry, mosaic pixels and undo/redo, clean export, isolated PNG/TIFF clipboard and reset.")
    }
}

private final class ScreenshotToolbar: NSVisualEffectView {
    override func mouseDown(with event: NSEvent) {}
}

private final class ScreenshotTextView: NSTextView {
    var onCommit: (() -> Void)?
    var onCancel: (() -> Void)?
    override func keyDown(with event: NSEvent) {
        if hasMarkedText() { super.keyDown(with: event); return }
        if event.keyCode == 53 { onCancel?() }
        else if [36, 76].contains(event.keyCode), !event.modifierFlags.contains(.shift) { onCommit?() }
        else { super.keyDown(with: event) }
    }
}

private extension Bounds {
    var rect: NSRect { NSRect(x: min.x, y: min.y, width: width, height: height) }
}

private extension NSSize {
    static func + (lhs: NSSize, rhs: NSSize) -> NSSize { NSSize(width: lhs.width + rhs.width, height: lhs.height + rhs.height) }
}
