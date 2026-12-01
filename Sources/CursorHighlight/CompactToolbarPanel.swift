import AppKit

/// Keeps pointer dragging separate from the hosted button's click action.
@MainActor
final class CompactToolbarPanel: NSPanel {
    var onClick: (() -> Void)?
    var onDragEnded: ((CompactToolbarPanel) -> Void)?
    private var pointerStart: NSPoint?
    private var originStart = NSPoint.zero
    private var dragging = false

    override func sendEvent(_ event: NSEvent) {
        switch event.type {
        case .leftMouseDown:
            pointerStart = convertPoint(toScreen: event.locationInWindow)
            originStart = frame.origin
            dragging = false
        case .leftMouseDragged where pointerStart != nil:
            movePointer(to: convertPoint(toScreen: event.locationInWindow))
        case .leftMouseUp where pointerStart != nil:
            movePointer(to: convertPoint(toScreen: event.locationInWindow))
            let didDrag = dragging
            pointerStart = nil
            dragging = false
            if didDrag { onDragEnded?(self) } else { onClick?() }
        default:
            super.sendEvent(event)
        }
    }

    private func movePointer(to point: NSPoint) {
        guard let start = pointerStart else { return }
        let dx = point.x - start.x, dy = point.y - start.y
        if hypot(dx, dy) >= 4 { dragging = true }
        if dragging { setFrameOrigin(NSPoint(x: originStart.x + dx, y: originStart.y + dy)) }
    }
}
