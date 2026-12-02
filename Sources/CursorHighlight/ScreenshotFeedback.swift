import AppKit
import QuartzCore

/// A short-lived preview of the successfully copied image. Never activates or accepts input.
@MainActor
final class ScreenshotFeedback {
    private(set) var panels: [NSPanel] = []
    private var dismissal: Task<Void, Never>?
    private let sound: NSSound?
    private let playShutter: (() -> Void)?

    init(playShutter: (() -> Void)? = nil) {
        self.playShutter = playShutter
        sound = Bundle.main.url(forResource: "ScreenshotShutter", withExtension: "wav")
            .flatMap { NSSound(contentsOf: $0, byReference: false) }
        sound?.volume = 0.6
    }

    static func layout(imageSize: NSSize, visibleFrame: NSRect) -> (card: NSRect, preview: NSRect) {
        let margin = min(24, min(visibleFrame.width, visibleFrame.height) / 12)
        let width = min(260, visibleFrame.width - margin * 2)
        let maxHeight = min(160, max(1, visibleFrame.height - margin * 2 - 64))
        let scale = min((width - 20) / max(1, imageSize.width), maxHeight / max(1, imageSize.height))
        let height = min(maxHeight, max(48, ceil(imageSize.height * scale)))
        let card = NSRect(x: visibleFrame.maxX - margin - width, y: visibleFrame.minY + margin,
                          width: width, height: height + 64)
        return (card, NSRect(x: 10, y: 54, width: width - 20, height: height))
    }

    func show(on screen: NSScreen, region: NSRect, image: CGImage, soundEnabled: Bool,
              reduceMotion: Bool = NSWorkspace.shared.accessibilityDisplayShouldReduceMotion) {
        dismiss()
        let layout = Self.layout(imageSize: NSSize(width: image.width, height: image.height), visibleFrame: screen.visibleFrame)
        let card = panel(frame: layout.card)
        card.title = "Screenshot copied"
        card.hasShadow = true
        card.contentView = cardView(image: thumbnail(image, fitting: layout.preview.size, scale: screen.backingScaleFactor),
                                    size: layout.card.size, previewFrame: layout.preview)
        panels = [card]
        var flight: NSPanel?
        let source = region.intersection(screen.frame)
        if !reduceMotion, !source.isNull, !source.isEmpty {
            let window = panel(frame: source)
            let preview = NSImageView(frame: NSRect(origin: .zero, size: source.size))
            preview.image = NSImage(cgImage: image, size: NSSize(width: image.width, height: image.height))
            preview.imageScaling = .scaleProportionallyUpOrDown
            preview.wantsLayer = true
            preview.layer?.cornerRadius = 6
            preview.layer?.masksToBounds = true
            window.contentView = preview
            window.hasShadow = true
            window.orderFrontRegardless()
            flight = window
            panels.append(window)
            card.alphaValue = 0
        }
        card.orderFrontRegardless()
        if soundEnabled {
            if let playShutter { playShutter() }
            else { sound?.stop(); sound?.play() }
        }
        let destination = layout.preview.offsetBy(dx: layout.card.minX, dy: layout.card.minY)
        dismissal = Task { [weak self, weak flight, weak card] in
            do {
                guard let self else { return }
                if let flight {
                    // Give the compositor one complete source frame before collecting the image.
                    try await Task.sleep(nanoseconds: 40_000_000)
                    guard !Task.isCancelled else { return }
                    // Older AppKit SDKs lack actor annotations on the imported async overload.
                    await withCheckedContinuation { (completion: CheckedContinuation<Void, Never>) in
                        NSAnimationContext.runAnimationGroup({ animation in
                            animation.duration = 0.28
                            animation.timingFunction = CAMediaTimingFunction(name: .easeInEaseOut)
                            flight.animator().setFrame(destination, display: true)
                        }, completionHandler: { completion.resume() })
                    }
                    guard !Task.isCancelled else { return }
                    flight.close()
                    self.panels.removeAll { $0 === flight }
                    card?.alphaValue = 1
                }
                try await Task.sleep(nanoseconds: 2_000_000_000)
                guard !Task.isCancelled else { return }
                if !reduceMotion {
                    NSAnimationContext.runAnimationGroup({ animation in
                        animation.duration = 0.18
                        card?.animator().alphaValue = 0
                    }, completionHandler: nil)
                    try await Task.sleep(nanoseconds: 200_000_000)
                }
                guard !Task.isCancelled else { return }
                self.dismiss()
            } catch { /* New capture/lifecycle cleanup already removed the old preview. */ }
        }
    }

    func dismiss() {
        dismissal?.cancel(); dismissal = nil
        panels.forEach { $0.close() }
        panels.removeAll()
        sound?.stop()
    }

    private func panel(frame: NSRect) -> NSPanel {
        let panel = ScreenshotFeedbackPanel(contentRect: frame, styleMask: [.borderless, .nonactivatingPanel],
                                            backing: .buffered, defer: false)
        panel.setFrame(frame, display: false)
        panel.isReleasedWhenClosed = false
        panel.isOpaque = false
        panel.backgroundColor = .clear
        panel.hasShadow = false
        panel.level = .screenSaver
        panel.ignoresMouseEvents = true
        panel.hidesOnDeactivate = false
        panel.collectionBehavior = [.canJoinAllSpaces, .fullScreenAuxiliary, .ignoresCycle]
        return panel
    }

    private func thumbnail(_ image: CGImage, fitting size: NSSize, scale: CGFloat) -> NSImage {
        let ratio = min(size.width / CGFloat(image.width), size.height / CGFloat(image.height))
        let display = NSSize(width: CGFloat(image.width) * ratio, height: CGFloat(image.height) * ratio)
        // Keep only the small preview after the collection animation finishes.
        if let context = CGContext(data: nil, width: max(1, Int(ceil(display.width * scale))),
                                   height: max(1, Int(ceil(display.height * scale))), bitsPerComponent: 8, bytesPerRow: 0,
                                   space: CGColorSpaceCreateDeviceRGB(), bitmapInfo: CGImageAlphaInfo.premultipliedLast.rawValue) {
            context.interpolationQuality = .high
            context.draw(image, in: CGRect(x: 0, y: 0, width: context.width, height: context.height))
            if let small = context.makeImage() { return NSImage(cgImage: small, size: display) }
        }
        return NSImage(cgImage: image, size: display)
    }

    private func cardView(image: NSImage, size: NSSize, previewFrame: NSRect) -> NSView {
        let view = NSView(frame: NSRect(origin: .zero, size: size))
        view.wantsLayer = true
        view.layer?.backgroundColor = NSColor.windowBackgroundColor.cgColor
        view.layer?.cornerRadius = 12
        view.layer?.masksToBounds = true
        view.layer?.borderWidth = 0.5
        view.layer?.borderColor = NSColor.separatorColor.cgColor
        let preview = NSImageView(frame: previewFrame)
        preview.image = image
        preview.imageScaling = .scaleProportionallyUpOrDown
        preview.wantsLayer = true
        preview.layer?.backgroundColor = NSColor.controlBackgroundColor.cgColor
        preview.layer?.cornerRadius = 6
        preview.layer?.masksToBounds = true
        preview.setAccessibilityLabel("Screenshot preview")
        view.addSubview(preview)
        let check = NSImageView(frame: NSRect(x: 12, y: 15, width: 23, height: 23))
        check.image = NSImage(systemSymbolName: "checkmark.circle.fill", accessibilityDescription: nil)
        check.contentTintColor = .systemGreen
        check.symbolConfiguration = NSImage.SymbolConfiguration(pointSize: 22, weight: .medium)
        view.addSubview(check)
        let title = NSTextField(labelWithString: "Copied to clipboard")
        title.font = .systemFont(ofSize: 13, weight: .semibold)
        title.frame = NSRect(x: 44, y: 26, width: size.width - 54, height: 17)
        view.addSubview(title)
        let subtitle = NSTextField(labelWithString: "Paste it anywhere")
        subtitle.font = .systemFont(ofSize: 10)
        subtitle.textColor = .secondaryLabelColor
        subtitle.frame = NSRect(x: 44, y: 10, width: size.width - 54, height: 14)
        view.addSubview(subtitle)
        view.setAccessibilityLabel("Screenshot copied to clipboard")
        return view
    }
}

private final class ScreenshotFeedbackPanel: NSPanel {
    override var canBecomeKey: Bool { false }
    override var canBecomeMain: Bool { false }
}
