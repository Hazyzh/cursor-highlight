import AppKit

/// Immutable, front-to-back window geometry matching the frozen screenshot.
struct ScreenshotWindowTarget: Equatable {
    let id: CGWindowID
    let frame: NSRect

    func clipped(to display: NSRect) -> ScreenshotWindowTarget? {
        let visible = frame.intersection(display)
        guard !visible.isNull, visible.width >= 3, visible.height >= 3 else { return nil }
        return ScreenshotWindowTarget(id: id, frame: visible.offsetBy(dx: -display.minX, dy: -display.minY))
    }

    @MainActor
    static func capture(excludingPID: pid_t? = ProcessInfo.processInfo.processIdentifier) -> [Self] {
        guard let windows = CGWindowListCopyWindowInfo([.optionOnScreenOnly, .excludeDesktopElements], kCGNullWindowID)
                as? [[String: Any]] else { return [] }
        return targets(from: windows, excludingPID: excludingPID, primaryTop: CGDisplayBounds(CGMainDisplayID()).height)
    }

    static func targets(from windows: [[String: Any]], excludingPID: pid_t?, primaryTop: CGFloat) -> [Self] {
        windows.compactMap { info in
            guard let layer = info[kCGWindowLayer as String] as? NSNumber, layer.intValue == 0,
                  let owner = info[kCGWindowOwnerPID as String] as? NSNumber, owner.int32Value != excludingPID,
                  let id = info[kCGWindowNumber as String] as? NSNumber,
                  let alpha = info[kCGWindowAlpha as String] as? NSNumber, alpha.doubleValue > 0,
                  let dictionary = info[kCGWindowBounds as String] as? NSDictionary,
                  let rect = CGRect(dictionaryRepresentation: dictionary),
                  rect.minX.isFinite, rect.minY.isFinite, rect.width.isFinite, rect.height.isFinite,
                  rect.width >= 3, rect.height >= 3 else { return nil }
            // Quartz uses a downward y axis from the primary display's top-left.
            let frame = NSRect(x: rect.minX, y: primaryTop - rect.maxY, width: rect.width, height: rect.height)
            return Self(id: id.uint32Value, frame: frame)
        }
    }

    @MainActor
    static func runSmokeTest() {
        func info(_ id: Int, x: CGFloat = -100, y: CGFloat = 80, width: CGFloat = 400,
                  height: CGFloat = 300, layer: Int = 0, pid: Int = 123, alpha: Double = 1) -> [String: Any] {
            [kCGWindowNumber as String: id, kCGWindowLayer as String: layer,
             kCGWindowOwnerPID as String: pid, kCGWindowAlpha as String: alpha,
             kCGWindowBounds as String: CGRect(x: x, y: y, width: width, height: height).dictionaryRepresentation]
        }
        let targets = targets(from: [info(1), info(2, x: 0), info(3, layer: 25), info(4, pid: 99),
                                    info(5, alpha: 0), info(6, width: 2), [:]], excludingPID: 99, primaryTop: 900)
        precondition(targets.map(\.id) == [1, 2], "Filter system layers, own windows, transparent and invalid windows without reordering")
        precondition(targets[0].frame == NSRect(x: -100, y: 520, width: 400, height: 300))
        let leftDisplay = NSRect(x: -800, y: 0, width: 800, height: 900)
        precondition(targets[0].clipped(to: leftDisplay)?.frame == NSRect(x: 700, y: 520, width: 100, height: 300),
                     "A window spanning displays must clip and localize correctly at a negative origin")
        let upper = Self(id: 7, frame: NSRect(x: 20, y: 950, width: 400, height: 300))
        precondition(upper.clipped(to: NSRect(x: 0, y: 900, width: 1440, height: 900))?.frame
                     == NSRect(x: 20, y: 50, width: 400, height: 300))
        let lower = Self.targets(from: [info(8, x: 10, y: 1000)], excludingPID: nil, primaryTop: 900)[0]
        precondition(lower.clipped(to: NSRect(x: 0, y: -900, width: 1440, height: 900))?.frame
                     == NSRect(x: 10, y: 500, width: 400, height: 300))
        precondition(upper.clipped(to: leftDisplay) == nil)

        // Verify the actual WindowServer ordering/conversion using only our own temporary windows.
        let origin = NSScreen.screens[0].visibleFrame.origin
        let back = NSWindow(contentRect: NSRect(x: origin.x + 50, y: origin.y + 60, width: 320, height: 220),
                            styleMask: [.borderless], backing: .buffered, defer: false)
        let front = NSWindow(contentRect: back.frame.offsetBy(dx: 30, dy: 30),
                             styleMask: [.borderless], backing: .buffered, defer: false)
        back.isReleasedWhenClosed = false; front.isReleasedWhenClosed = false
        defer { front.close(); back.close() }
        back.orderFrontRegardless(); front.orderFrontRegardless()
        back.display(); front.display()
        NSApp.updateWindows()
        RunLoop.current.run(until: Date(timeIntervalSinceNow: 0.05))
        let ownedIDs = [CGWindowID(front.windowNumber), CGWindowID(back.windowNumber)]
        let actual = capture(excludingPID: nil).filter { ownedIDs.contains($0.id) }
        precondition(actual.map(\.id) == ownedIDs, "Live window enumeration must preserve front-to-back ordering")
        precondition(actual[0].frame == front.frame && actual[1].frame == back.frame,
                     "Live WindowServer coordinates must agree with AppKit's window frames")
        precondition(!capture().contains { ownedIDs.contains($0.id) }, "Screenshot overlays and controls must not detect themselves")
        print("Window detection smoke test passed: live ordering/coordinates, filtering, negative origins and single-display clipping.")
    }
}
