import AppKit
import Combine
import HighlightCore
import QuartzCore
import ServiceManagement
import SwiftUI

@MainActor
final class AppController: NSObject, ObservableObject {
    @Published var preferences: Preferences {
        didSet {
            var normalized = preferences
            normalized.normalize()
            if normalized != preferences { preferences = normalized }
            if let data = try? JSONEncoder().encode(normalized) { defaults.set(data, forKey: Self.preferencesKey) }
            refreshSpotlights()
        }
    }
    @Published private(set) var session = Session()
    @Published private(set) var statusMessage: String?
    @Published private(set) var checkingUpdate = false
    @Published private(set) var loginEnabled = false
    @Published private(set) var loginNeedsApproval = false
    @Published private(set) var recordingShortcut: ShortcutAction?
    @Published private(set) var shortcutError: String?
    @Published var settingsPage: SettingsPage = .general {
        didSet { if settingsPage != oldValue { cancelShortcutRecording() } }
    }
    private(set) var sleeping = false
    private var sessionActive = true
    private(set) var cursor = Point(NSEvent.mouseLocation)
    private(set) var cursorTrail = CursorTrail()
    var cursorEffectsActive: Bool { session.mode == .spotlight && !sleeping && sessionActive }
    private(set) var panels: [OverlayPanel] = []
    private let defaults: UserDefaults
    private static let preferencesKey = "native.preferences.v1"
    private let hotkeys = GlobalHotKeys()
    private var timer: Timer?
    private var scrollMonitor: Any?
    private var annotationKeyMonitor: Any?
    private var observers: [(NotificationCenter, NSObjectProtocol)] = []
    private(set) var toolbar: NSPanel?
    private(set) var compactToolbar: CompactToolbarPanel?
    private var settingsWindow: NSWindow?
    private var previousApplication: NSRunningApplication?
    private var lastExternalApplication: NSRunningApplication?
    private var displayFrames: [UInt32: NSRect] = [:]
    let screenshot = ScreenshotController()
    private var screenshotHiddenWindows: [NSWindow] = []

    init(defaults: UserDefaults = .standard) {
        self.defaults = defaults
        preferences = Preferences.load(from: defaults.data(forKey: Self.preferencesKey))
        super.init()
    }

    func start() {
        rememberExternalApplication()
        screenshot.onSuspend = { [weak self] in
            guard let self else { return }
            self.stopTracking()
            self.panels.forEach { ($0.contentView as? OverlayView)?.stopAnimations() }
            self.screenshotHiddenWindows = (self.panels + [self.toolbar, self.compactToolbar, self.settingsWindow].compactMap { $0 }).filter(\.isVisible)
            self.screenshotHiddenWindows.forEach { $0.orderOut(nil) }
            _ = self.hotkeys.register(.escape)
        }
        screenshot.onFinish = { [weak self] in
            guard let self else { return }
            self.screenshotHiddenWindows.forEach { $0.orderFrontRegardless() }
            self.screenshotHiddenWindows.removeAll()
            if self.session.mode == .off { self.hotkeys.unregister(.escape) }
            self.startTracking()
            self.refreshSpotlights()
            if self.session.mode == .annotate {
                self.panelUnderCursor?.makeKeyAndOrderFront(nil)
                self.panelUnderCursor?.makeFirstResponder(self.panelUnderCursor?.contentView)
            }
        }
        annotationKeyMonitor = NSEvent.addLocalMonitorForEvents(matching: .keyDown) { [weak self] event in
            guard event.charactersIgnoringModifiers?.lowercased() == "z" else { return event }
            let modifiers = event.modifierFlags.intersection([.command, .shift, .control, .option])
            let isUndo = modifiers == [.command]
            let isRedo = modifiers == [.command, .shift]
            guard isUndo || isRedo else { return event }
            let handled = MainActor.assumeIsolated {
                guard let self, !self.screenshot.isActive, self.session.mode == .annotate else { return false }
                if isRedo { self.redoDrawing() } else { self.undoDrawing() }
                return true
            }
            return handled ? nil : event
        }
        hotkeys.onCommand = { [weak self] command in
            guard self?.recordingShortcut == nil else { return }
            switch command {
            case .toggle: self?.toggle()
            case .annotate: self?.toggleAnnotation()
            case .escape:
                if self?.screenshot.isActive == true { self?.screenshot.finish() }
                else { self?.setMode(.off) }
            case .screenshot: self?.takeScreenshot()
            }
        }
        let unavailable = hotkeys.apply(preferences.shortcuts)
        if !unavailable.isEmpty {
            shortcutError = "Shortcut in use: \(unavailable.map(\.title).joined(separator: ", ")). Choose another combination in Keyboard Shortcuts. Menu bar controls remain available."
        }
        observe(NSApplication.didChangeScreenParametersNotification, center: .default) { [weak self] in
            self?.screenshot.finish()
            self?.rebuildDisplays()
        }
        observe(NSWorkspace.willSleepNotification, center: NSWorkspace.shared.notificationCenter) { [weak self] in
            guard let self else { return }
            self.screenshot.finish(restoreFocus: false)
            self.sleeping = true
            self.stopTracking()
            self.panels.forEach { ($0.contentView as? OverlayView)?.stopAnimations() }
        }
        observe(NSWorkspace.didWakeNotification, center: NSWorkspace.shared.notificationCenter) { [weak self] in
            guard let self else { return }
            self.sleeping = false
            self.rebuildDisplays()
            self.startTracking()
        }
        observe(NSApplication.didBecomeActiveNotification, center: .default) { [weak self] in self?.refreshLoginStatus() }
        observe(NSApplication.didResignActiveNotification, center: .default) { [weak self] in
            self?.cancelShortcutRecording()
            self?.screenshot.finish(restoreFocus: false, dismissFeedback: false)
        }
        observe(NSWorkspace.accessibilityDisplayOptionsDidChangeNotification, center: NSWorkspace.shared.notificationCenter) { [weak self] in
            self?.refreshSpotlights()
        }
        observe(NSWorkspace.didActivateApplicationNotification, center: NSWorkspace.shared.notificationCenter) { [weak self] in
            self?.rememberExternalApplication()
            self?.refreshSpotlights()
        }
        observe(NSWorkspace.sessionDidResignActiveNotification, center: NSWorkspace.shared.notificationCenter) { [weak self] in
            guard let self else { return }
            self.screenshot.finish(restoreFocus: false)
            self.sessionActive = false
            self.stopTracking()
            self.refreshSpotlights()
        }
        observe(NSWorkspace.sessionDidBecomeActiveNotification, center: NSWorkspace.shared.notificationCenter) { [weak self] in
            guard let self else { return }
            self.sessionActive = true
            self.rebuildDisplays()
            self.startTracking()
        }
        observe(NSWorkspace.screensDidSleepNotification, center: NSWorkspace.shared.notificationCenter) { [weak self] in
            guard let self else { return }
            self.screenshot.finish(restoreFocus: false)
            self.sleeping = true
            self.stopTracking()
            self.panels.forEach { ($0.contentView as? OverlayView)?.stopAnimations() }
        }
        observe(NSWorkspace.screensDidWakeNotification, center: NSWorkspace.shared.notificationCenter) { [weak self] in
            guard let self else { return }
            self.sleeping = false
            self.rebuildDisplays()
            self.startTracking()
        }
        refreshLoginStatus()
    }

    private func observe(_ name: Notification.Name, center: NotificationCenter, action: @escaping @MainActor () -> Void) {
        let token = center.addObserver(forName: name, object: nil, queue: .main) { _ in
            MainActor.assumeIsolated { action() }
        }
        observers.append((center, token))
    }

    func stop() {
        screenshot.finish(restoreFocus: false)
        setMode(.off)
        hotkeys.stop()
        if let annotationKeyMonitor { NSEvent.removeMonitor(annotationKeyMonitor); self.annotationKeyMonitor = nil }
        for (center, observer) in observers { center.removeObserver(observer) }
        observers.removeAll()
        settingsWindow?.close()
        settingsWindow = nil
    }

    var startSessionTitle: String { preferences.lastMode == .annotate ? "Start Annotation" : "Start Highlight" }

    func toggle() { setMode(session.mode == .off ? preferences.lastMode : .off) }
    func toggleAnnotation() { setMode(session.mode == .annotate ? .spotlight : .annotate) }
    func takeScreenshot() {
        screenshot.start(frameEnabled: preferences.screenshotFrameEnabled, soundEnabled: preferences.screenshotSoundEnabled)
    }
    var canUndoDrawing: Bool { screenshot.isActive ? screenshot.canUndo : session.mode == .annotate && session.document.canUndo }
    var canRedoDrawing: Bool { screenshot.isActive ? screenshot.canRedo : session.mode == .annotate && session.document.canRedo }

    func setMode(_ mode: SessionMode) {
        cancelShortcutRecording()
        screenshot.finish()
        let oldMode = session.mode
        if oldMode == .off && mode != .off {
            let active = NSWorkspace.shared.frontmostApplication
            previousApplication = active?.processIdentifier == ProcessInfo.processInfo.processIdentifier ? lastExternalApplication : active
            cursor = Point(NSEvent.mouseLocation)
        }
        session.setMode(mode)
        // Ending a session must not overwrite the user's preferred active mode.
        if mode != .off && preferences.lastMode != mode { preferences.lastMode = mode }
        if mode == .off {
            stopTracking()
            hotkeys.unregister(.escape)
            panels.forEach { ($0.contentView as? OverlayView)?.stopAnimations(); $0.close() }
            panels.removeAll()
            toolbar?.close(); toolbar = nil
            compactToolbar?.close(); compactToolbar = nil
            if oldMode == .annotate { restorePreviousApplication() }
            previousApplication = nil
        } else {
            settingsWindow?.orderOut(nil)
            if !hotkeys.register(.escape) { statusMessage = "Escape could not be registered. Use \(preferences.shortcuts.toggle.displayString) or the Stop button to end this session." }
            if panels.isEmpty { createDisplays() }
            for panel in panels { panel.ignoresMouseEvents = mode != .annotate }
            if mode == .annotate {
                NSApp.activate(ignoringOtherApps: true)
                if let panel = panelUnderCursor {
                    panel.makeKeyAndOrderFront(nil)
                    panel.makeFirstResponder(panel.contentView)
                }
            } else { restorePreviousApplication() }
            showToolbar()
            startTracking()
            refreshSpotlights()
            refreshAnnotations()
        }
    }

    private func restorePreviousApplication() {
        guard NSWorkspace.shared.frontmostApplication?.processIdentifier == ProcessInfo.processInfo.processIdentifier else { return }
        previousApplication?.activate(options: [])
    }

    private func rememberExternalApplication() {
        if let active = NSWorkspace.shared.frontmostApplication,
           active.processIdentifier != ProcessInfo.processInfo.processIdentifier { lastExternalApplication = active }
    }

    private var panelUnderCursor: OverlayPanel? { panels.first { $0.frame.contains(cursor.cgPoint) } ?? panels.first }

    private func createDisplays() {
        displayFrames.removeAll()
        for screen in NSScreen.screens {
            if let number = screen.deviceDescription[NSDeviceDescriptionKey("NSScreenNumber")] as? NSNumber {
                displayFrames[number.uint32Value] = screen.frame
            }
            let panel = OverlayPanel(contentRect: screen.frame, styleMask: [.borderless, .nonactivatingPanel],
                                     backing: .buffered, defer: false, screen: screen)
            panel.setFrame(screen.frame, display: false)
            panel.title = "Cursor Highlight Overlay"
            panel.isReleasedWhenClosed = false
            panel.isOpaque = false
            panel.backgroundColor = .clear
            panel.hasShadow = false
            panel.level = .screenSaver
            panel.collectionBehavior = [.canJoinAllSpaces, .fullScreenAuxiliary, .stationary, .ignoresCycle]
            panel.hidesOnDeactivate = false
            panel.acceptsMouseMovedEvents = true
            panel.ignoresMouseEvents = session.mode != .annotate
            panel.contentView = OverlayView(frame: NSRect(origin: .zero, size: screen.frame.size),
                                            displayFrame: screen.frame, controller: self)
            panel.orderFrontRegardless()
            panels.append(panel)
        }
    }

    private func rebuildDisplays() {
        guard session.mode != .off else { return }
        let moves: [(from: Bounds, to: Bounds)] = NSScreen.screens.compactMap { screen in
            guard let number = screen.deviceDescription[NSDeviceDescriptionKey("NSScreenNumber")] as? NSNumber,
                  let old = displayFrames[number.uint32Value] else { return nil }
            let new = screen.frame
            return (Bounds(Point(old.origin), Point(x: old.maxX, y: old.maxY)),
                    Bounds(Point(new.origin), Point(x: new.maxX, y: new.maxY)))
        }
        session.document.relocateDisplays(moves)
        panels.forEach { ($0.contentView as? OverlayView)?.stopAnimations(); $0.close() }
        panels.removeAll()
        cursor = Point(NSEvent.mouseLocation)
        createDisplays()
        if session.mode == .annotate {
            panelUnderCursor?.makeKeyAndOrderFront(nil)
            panelUnderCursor?.makeFirstResponder(panelUnderCursor?.contentView)
        }
        toolbar?.close(); toolbar = nil
        compactToolbar?.close(); compactToolbar = nil
        showToolbar()
        refreshSpotlights()
        refreshAnnotations()
    }

    private func startTracking() {
        guard session.mode != .off, !screenshot.isActive, !sleeping, sessionActive, timer == nil else { return }
        let timer = Timer(timeInterval: 1.0 / 60, repeats: true) { [weak self] _ in
            MainActor.assumeIsolated { self?.updateCursor() }
        }
        timer.tolerance = 0.004
        RunLoop.main.add(timer, forMode: .common)
        self.timer = timer
        // Passive mode leaves ordinary scrolling alone; Option-scroll adjusts the spotlight.
        scrollMonitor = NSEvent.addGlobalMonitorForEvents(matching: .scrollWheel) { [weak self] event in
            MainActor.assumeIsolated {
                guard let self, self.session.mode == .spotlight, event.modifierFlags.contains(.option) else { return }
                self.adjustRadius(delta: event.scrollingDeltaY, precise: event.hasPreciseScrollingDeltas)
            }
        }
    }

    private func stopTracking() {
        timer?.invalidate(); timer = nil
        if let scrollMonitor { NSEvent.removeMonitor(scrollMonitor); self.scrollMonitor = nil }
        cursorTrail.reset()
    }

    func updateCursor() {
        let current = Point(NSEvent.mouseLocation)
        let moved = current != cursor
        let hadTrail = !cursorTrail.samples.isEmpty
        cursor = current
        if cursorEffectsActive && preferences.cursorEffect == .trail
            && !NSWorkspace.shared.accessibilityDisplayShouldReduceMotion {
            cursorTrail.update(position: current, at: ProcessInfo.processInfo.systemUptime)
        } else { cursorTrail.reset() }
        guard moved || hadTrail else { return }
        refreshSpotlights()
    }

    private func refreshSpotlights() {
        if !cursorEffectsActive || preferences.cursorEffect != .trail || NSWorkspace.shared.accessibilityDisplayShouldReduceMotion {
            cursorTrail.reset()
        }
        panels.forEach { ($0.contentView as? OverlayView)?.updateSpotlight() }
    }
    private func refreshAnnotations() { panels.forEach { ($0.contentView as? OverlayView)?.invalidateAnnotations() } }

    func adjustRadius(delta: Double, precise: Bool) {
        guard delta.isFinite, delta != 0 else { return }
        // Precise scrolling reports points; mouse wheels report much smaller line-based deltas.
        // Keep smooth trackpad control while making even small wheel ticks useful.
        let change = precise ? delta * 2.5 : copysign(min(60, max(20, abs(delta) * 10)), delta)
        let radius = min(300, max(20, preferences.radius + change))
        if radius != preferences.radius { preferences.radius = radius }
    }

    func beginDrawing(at point: Point) {
        guard session.mode == .annotate else { return }
        session.document.begin(at: point, tool: preferences.tool, color: preferences.color, lineWidth: preferences.lineWidth)
        refreshAnnotations()
    }
    func dragDrawing(to point: Point) {
        guard session.mode == .annotate else { return }
        session.document.drag(to: point)
        refreshAnnotations()
    }
    func finishDrawing(at point: Point) {
        session.document.finish(at: point)
        refreshAnnotations()
    }
    func deleteSelection() { session.document.deleteSelection(); refreshAnnotations() }
    func clearDrawing() { session.document.clear(); refreshAnnotations() }
    func undoDrawing() {
        if screenshot.isActive { screenshot.undo(); return }
        guard session.mode == .annotate else { return }
        session.document.undo()
        refreshAnnotations()
    }
    func redoDrawing() {
        if screenshot.isActive { screenshot.redo(); return }
        guard session.mode == .annotate else { return }
        session.document.redo()
        refreshAnnotations()
    }

    func pasteImage() {
        guard session.mode == .annotate else { return }
        guard let image = NSImage(pasteboard: .general), let data = image.tiffRepresentation,
              image.size.width > 0, image.size.height > 0 else {
            statusMessage = "The clipboard does not contain a supported image."
            return
        }
        let visible = panelUnderCursor?.screen?.visibleFrame ?? NSScreen.main?.visibleFrame ?? .zero
        let scale = min(1, min(visible.width * 0.7 / image.size.width, visible.height * 0.7 / image.size.height))
        let width = image.size.width * scale, height = image.size.height * scale
        let origin = Point(x: visible.midX - width / 2, y: visible.midY - height / 2)
        session.document.insert(DrawingShape(kind: .image, points: [origin, Point(x: origin.x + width, y: origin.y + height)], imageData: data))
        refreshAnnotations()
    }

    private func showToolbar() {
        if preferences.toolbarCollapsed {
            toolbar?.orderOut(nil)
            showCompactToolbar()
            return
        }
        compactToolbar?.orderOut(nil)
        if toolbar == nil {
            let panel = NSPanel(contentRect: NSRect(x: 0, y: 0, width: 420, height: 130),
                                styleMask: [.titled, .nonactivatingPanel, .fullSizeContentView], backing: .buffered, defer: false)
            panel.title = "Cursor Highlight"
            panel.titleVisibility = .hidden
            panel.titlebarAppearsTransparent = true
            panel.standardWindowButton(.closeButton)?.isHidden = true
            panel.standardWindowButton(.miniaturizeButton)?.isHidden = true
            panel.standardWindowButton(.zoomButton)?.isHidden = true
            panel.isReleasedWhenClosed = false
            panel.isMovableByWindowBackground = true
            panel.hidesOnDeactivate = false
            panel.becomesKeyOnlyIfNeeded = true
            panel.level = NSWindow.Level(rawValue: NSWindow.Level.screenSaver.rawValue + 1)
            panel.collectionBehavior = [.canJoinAllSpaces, .fullScreenAuxiliary, .ignoresCycle]
            panel.contentView = NSHostingView(rootView: ToolbarView(controller: self))
            if let screen = panelUnderCursor?.screen ?? NSScreen.main {
                panel.setFrameOrigin(NSPoint(x: screen.visibleFrame.midX - panel.frame.width / 2, y: screen.visibleFrame.minY + 36))
            }
            toolbar = panel
        }
        let contentHeight: CGFloat = (session.mode == .annotate ? 180 : 100)
            + (statusMessage == nil ? 0 : 40) + (shortcutError == nil ? 0 : 60)
        toolbar?.setContentSize(NSSize(width: 480, height: contentHeight))
        toolbar?.orderFrontRegardless()
    }

    func setToolbarCollapsed(_ collapsed: Bool) {
        preferences.toolbarCollapsed = collapsed
        if session.mode != .off { showToolbar() }
    }

    private func showCompactToolbar() {
        if compactToolbar == nil {
            let panel = CompactToolbarPanel(contentRect: NSRect(x: 0, y: 0, width: 44, height: 44),
                                styleMask: [.borderless, .nonactivatingPanel], backing: .buffered, defer: false)
            panel.title = "Show Cursor Highlight Controls"
            panel.isReleasedWhenClosed = false
            panel.isOpaque = false
            panel.backgroundColor = .clear
            panel.hasShadow = true
            panel.hidesOnDeactivate = false
            panel.becomesKeyOnlyIfNeeded = true
            panel.level = NSWindow.Level(rawValue: NSWindow.Level.screenSaver.rawValue + 1)
            panel.collectionBehavior = [.canJoinAllSpaces, .fullScreenAuxiliary, .ignoresCycle]
            panel.contentView = NSHostingView(rootView: CompactToolbarView(controller: self))
            panel.onClick = { [weak self] in self?.setToolbarCollapsed(false) }
            panel.onDragEnded = { [weak self] in self?.rememberCompactToolbarPosition($0) }
            let saved = preferences.compactToolbarPosition
            let screen = NSScreen.screens.first { self.displayID(for: $0) == saved?.displayID }
                ?? panelUnderCursor?.screen ?? NSScreen.main
            if let screen {
                let visible = screen.visibleFrame
                if let saved {
                    panel.setFrameOrigin(NSPoint(x: visible.minX + max(0, visible.width - 44) * saved.xFraction,
                                                 y: visible.minY + max(0, visible.height - 44) * saved.yFraction))
                } else {
                    panel.setFrameOrigin(NSPoint(x: visible.maxX - 68, y: visible.minY + 24))
                }
            }
            compactToolbar = panel
        }
        compactToolbar?.orderFrontRegardless()
    }

    private func displayID(for screen: NSScreen) -> UInt32? {
        (screen.deviceDescription[NSDeviceDescriptionKey("NSScreenNumber")] as? NSNumber)?.uint32Value
    }

    private func rememberCompactToolbarPosition(_ panel: CompactToolbarPanel) {
        let center = NSPoint(x: panel.frame.midX, y: panel.frame.midY)
        // Choose the closest visible screen, including releases outside a screen's edge.
        guard let screen = NSScreen.screens.min(by: { lhs, rhs in
            func distance(to rect: NSRect) -> Double {
                let dx = max(rect.minX - center.x, 0, center.x - rect.maxX)
                let dy = max(rect.minY - center.y, 0, center.y - rect.maxY)
                return hypot(dx, dy)
            }
            return distance(to: lhs.visibleFrame) < distance(to: rhs.visibleFrame)
        }), let id = displayID(for: screen) else { return }
        let visible = screen.visibleFrame
        let travelX = max(0, visible.width - panel.frame.width)
        let travelY = max(0, visible.height - panel.frame.height)
        let x = min(travelX, max(0, panel.frame.minX - visible.minX))
        let y = min(travelY, max(0, panel.frame.minY - visible.minY))
        panel.setFrameOrigin(NSPoint(x: visible.minX + x, y: visible.minY + y))
        preferences.compactToolbarPosition = CompactToolbarPosition(displayID: id,
            xFraction: travelX > 0 ? x / travelX : 0, yFraction: travelY > 0 ? y / travelY : 0)
    }

    func showSettings() {
        settingsPage = .general
        screenshot.finish()
        if session.mode != .off { setMode(.off) }
        rememberExternalApplication()
        refreshLoginStatus()
        if settingsWindow == nil {
            let window = NSWindow(contentRect: NSRect(x: 0, y: 0, width: 520, height: 620),
                                  styleMask: [.titled, .closable, .miniaturizable], backing: .buffered, defer: false)
            window.title = "Cursor Highlight Settings"
            window.isReleasedWhenClosed = false
            window.delegate = self
            window.contentView = NSHostingView(rootView: SettingsView(controller: self))
            window.center()
            settingsWindow = window
        }
        NSApp.activate(ignoringOtherApps: true)
        settingsWindow?.makeKeyAndOrderFront(nil)
    }

    func beginShortcutRecording(_ action: ShortcutAction) {
        recordingShortcut = action
        shortcutError = nil
        hotkeys.suspendConfiguredShortcuts()
    }

    func cancelShortcutRecording(action: ShortcutAction? = nil) {
        guard let recordingShortcut, action == nil || action == recordingShortcut else { return }
        self.recordingShortcut = nil
        restoreConfiguredShortcuts()
    }

    func recordShortcut(_ shortcut: GlobalKeyboardShortcut, for action: ShortcutAction) {
        guard recordingShortcut == action else { return }
        recordingShortcut = nil
        guard shortcut.isValid else {
            restoreConfiguredShortcuts(error: "Use a key together with Control, Option or Command. Escape is reserved for canceling.")
            return
        }
        if let duplicate = ShortcutAction.allCases.first(where: { $0 != action && preferences.shortcuts[$0] == shortcut }) {
            restoreConfiguredShortcuts(error: "\(shortcut.displayString) is already assigned to \(duplicate.title). Choose another combination.")
            return
        }
        var next = preferences.shortcuts
        next[action] = shortcut
        applyShortcutBindings(next)
    }

    func resetKeyboardShortcuts() {
        recordingShortcut = nil
        applyShortcutBindings(ShortcutBindings(), requireAll: true)
    }

    private func applyShortcutBindings(_ next: ShortcutBindings, requireAll: Bool = false) {
        let unavailable = hotkeys.apply(next)
        let changed = ShortcutAction.allCases.filter { next[$0] != preferences.shortcuts[$0] }
        if unavailable.isEmpty || (!requireAll && unavailable.allSatisfy({ !changed.contains($0) })) {
            preferences.shortcuts = next
            shortcutError = unavailable.isEmpty ? nil : "Shortcut in use: \(unavailable.map(\.title).joined(separator: ", ")). Choose another combination for these actions."
        } else {
            restoreConfiguredShortcuts(error: "Shortcut in use: \(unavailable.map(\.title).joined(separator: ", ")). Your previous settings were kept.")
        }
    }

    private func restoreConfiguredShortcuts(error: String? = nil) {
        let unavailable = hotkeys.apply(preferences.shortcuts)
        shortcutError = error
        if !unavailable.isEmpty {
            let message = "Unavailable: \(unavailable.map(\.title).joined(separator: ", ")). Use the menu bar or choose another shortcut."
            shortcutError = error.map { $0 + " " + message } ?? message
        }
    }

    func setLoginEnabled(_ enabled: Bool) {
        do {
            if enabled { try SMAppService.mainApp.register() }
            else { try SMAppService.mainApp.unregister() }
            statusMessage = nil
        } catch { statusMessage = "Could not change login startup: \(error.localizedDescription)" }
        refreshLoginStatus()
    }

    func openLoginSettings() { SMAppService.openSystemSettingsLoginItems() }
    private func refreshLoginStatus() {
        let status = SMAppService.mainApp.status
        loginEnabled = status == .enabled || status == .requiresApproval
        loginNeedsApproval = status == .requiresApproval
    }

    func checkForUpdates() {
        guard !checkingUpdate else { return }
        checkingUpdate = true
        Task {
            defer { checkingUpdate = false }
            do {
                var request = URLRequest(url: URL(string: "https://api.github.com/repos/Hazyzh/cursor-highlight/releases/latest")!)
                request.timeoutInterval = 20
                request.setValue("application/vnd.github+json", forHTTPHeaderField: "Accept")
                request.setValue("CursorHighlight-macOS", forHTTPHeaderField: "User-Agent")
                let (data, response) = try await URLSession.shared.data(for: request)
                guard (response as? HTTPURLResponse)?.statusCode == 200 else { throw UpdateError.invalidResponse }
                let release = try JSONDecoder().decode(Release.self, from: data)
                let current = Bundle.main.object(forInfoDictionaryKey: "CFBundleShortVersionString") as? String ?? "2.0.0"
                guard let available = ReleaseVersion(release.tag_name), let installed = ReleaseVersion(current) else {
                    throw UpdateError.invalidResponse
                }
                if available > installed {
                    let alert = NSAlert()
                    alert.messageText = "Cursor Highlight \(release.tag_name) is available"
                    alert.informativeText = "Open GitHub Releases to review and download the update."
                    alert.addButton(withTitle: "Open Releases"); alert.addButton(withTitle: "Later")
                    setMode(.off)
                    NSApp.activate(ignoringOtherApps: true)
                    if alert.runModal() == .alertFirstButtonReturn {
                        NSWorkspace.shared.open(URL(string: "https://github.com/Hazyzh/cursor-highlight/releases/latest")!)
                    }
                } else { statusMessage = "You are using the latest available version (\(current))."; showSettings() }
            } catch { statusMessage = "Update check failed: \(error.localizedDescription)"; showSettings() }
        }
    }

    /// Developer-only rendering evidence for --smoke-test; renders owned views, not the user's screen.
    func writeSmokeSnapshots(to directory: URL) async throws {
        try FileManager.default.createDirectory(at: directory, withIntermediateDirectories: true)
        func write(_ view: NSView?, name: String, region: NSRect? = nil) throws {
            guard let view else { throw SnapshotError.unavailable }
            view.layoutSubtreeIfNeeded()
            view.displayIfNeeded()
            let region = region ?? view.bounds
            guard let bitmap = NSBitmapImageRep(bitmapDataPlanes: nil, pixelsWide: Int(ceil(region.width)),
                                                pixelsHigh: Int(ceil(region.height)), bitsPerSample: 8,
                                                samplesPerPixel: 4, hasAlpha: true, isPlanar: false,
                                                colorSpaceName: .deviceRGB, bytesPerRow: 0, bitsPerPixel: 0),
                  let context = NSGraphicsContext(bitmapImageRep: bitmap)?.cgContext else { throw SnapshotError.unavailable }
            if view.isFlipped {
                context.translateBy(x: 0, y: region.height)
                context.scaleBy(x: 1, y: -1)
            }
            context.translateBy(x: -region.minX, y: -region.minY)
            if let layer = view.layer {
                layer.sublayers?.forEach { $0.displayIfNeeded() }
                layer.render(in: context)
            } else { view.cacheDisplay(in: view.bounds, to: bitmap) }
            guard let data = bitmap.representation(using: .png, properties: [:]) else { throw SnapshotError.unavailable }
            try data.write(to: directory.appendingPathComponent(name))
        }
        try write(panels.first?.contentView, name: "overlay.png")
        if let shape = session.document.shapes.first,
           let panel = panels.first(where: { $0.frame.contains(shape.bounds.center.cgPoint) }),
           let view = panel.contentView {
            let b = shape.bounds
            let region = NSRect(x: b.min.x - panel.frame.minX, y: b.min.y - panel.frame.minY,
                                width: b.width, height: b.height).insetBy(dx: -40, dy: -40).intersection(view.bounds)
            try write(view, name: "arrow.png", region: region)
        }
        try write(toolbar?.contentView, name: "toolbar.png")
        setMode(.spotlight)
        try await Task.sleep(nanoseconds: 200_000_000)
        if let panel = panels.first(where: { $0.frame.contains(cursor.cgPoint) }), let view = panel.contentView {
            let region = NSRect(x: cursor.x - panel.frame.minX - 60, y: cursor.y - panel.frame.minY - 60,
                                width: 120, height: 120).intersection(view.bounds)
            try write(view, name: "cursor-effect.png", region: region)
        }
        let preview = NSView(frame: NSRect(x: 0, y: 0, width: 240, height: 160))
        preview.wantsLayer = true
        preview.layer?.backgroundColor = NSColor(calibratedWhite: 0.12, alpha: 1).cgColor
        let presentation = CursorTrailRenderer()
        presentation.layer.frame = preview.bounds
        preview.layer?.addSublayer(presentation.layer)
        var trail = CursorTrail()
        for index in 0..<12 {
            trail.update(position: Point(x: 25 + Double(index) * 14, y: 30 + Double(index * index) * 0.65),
                         at: Double(index) * 0.025)
        }
        presentation.update(at: trail.samples.last!.position, display: preview.bounds, samples: trail.samples,
                            time: 0.3)
        // Draw a native arrow image for scale only; the running effect never changes the system cursor.
        let nativeCursor = NSCursor.arrow
        let arrow = CALayer()
        arrow.contents = nativeCursor.image.cgImage(forProposedRect: nil, context: nil, hints: nil)
        let tip = trail.samples.last!.position
        arrow.frame = CGRect(x: tip.x - nativeCursor.hotSpot.x,
                             y: tip.y - (nativeCursor.image.size.height - nativeCursor.hotSpot.y),
                             width: nativeCursor.image.size.width, height: nativeCursor.image.size.height)
        preview.layer?.addSublayer(arrow)
        try write(preview, name: "cursor-trail.png")
        preview.layer?.backgroundColor = NSColor(calibratedWhite: 0.96, alpha: 1).cgColor
        try write(preview, name: "cursor-trail-light.png")
        setMode(.annotate)
        setToolbarCollapsed(true)
        try await Task.sleep(nanoseconds: 200_000_000)
        try write(compactToolbar?.contentView, name: "compact-toolbar.png")
        setToolbarCollapsed(false)
        showSettings()
        // Allow SwiftUI's first layout/display transaction to complete before rendering the new window.
        try await Task.sleep(nanoseconds: 200_000_000)
        try write(settingsWindow?.contentView, name: "settings.png")
        let previousFrame = preferences.screenshotFrameEnabled
        preferences.screenshotFrameEnabled = true
        try await Task.sleep(nanoseconds: 200_000_000)
        try write(settingsWindow?.contentView, name: "settings-frame-enabled.png")
        settingsPage = .shortcuts
        try await Task.sleep(nanoseconds: 200_000_000)
        try write(settingsWindow?.contentView, name: "settings-shortcuts.png")
        settingsPage = .general
        preferences.screenshotFrameEnabled = previousFrame
    }

    private enum SnapshotError: Error { case unavailable }

    private struct Release: Decodable { let tag_name: String }
    private enum UpdateError: LocalizedError {
        case invalidResponse
        var errorDescription: String? { "GitHub returned an invalid release response." }
    }
}

extension AppController: NSWindowDelegate {
    func windowWillClose(_ notification: Notification) {
        if (notification.object as? NSWindow) === settingsWindow { cancelShortcutRecording() }
    }
}
