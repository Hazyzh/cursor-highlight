import AppKit
import HighlightCore
import SwiftUI

extension BrushTool {
    var title: String {
        switch self {
        case .arrow: return "Arrow"
        case .pen: return "Pen"
        case .ellipse: return "Ellipse"
        case .rectangle: return "Rectangle"
        }
    }
    var symbol: String {
        switch self {
        case .arrow: return "arrow.up.right"
        case .pen: return "pencil.tip"
        case .ellipse: return "circle"
        case .rectangle: return "rectangle"
        }
    }
}

@MainActor
struct ToolbarView: View {
    @ObservedObject var controller: AppController

    var body: some View {
        VStack(spacing: 12) {
            HStack(spacing: 10) {
                Picker("Mode", selection: Binding(get: { controller.session.mode }, set: { controller.setMode($0) })) {
                    Text("Highlight").tag(SessionMode.spotlight)
                    Text("Annotate").tag(SessionMode.annotate)
                }
                .pickerStyle(.segmented)
                .frame(width: 200)
                Spacer()
                Button { controller.showSettings() } label: { ToolbarIconLabel(symbol: "gearshape") }
                    .buttonStyle(.plain)
                    .help("Settings (ends the current session)")
                Button("Stop", role: .cancel) { controller.setMode(.off) }
                    .help("End session and clear annotations · Esc")
                Button { controller.setToolbarCollapsed(true) } label: {
                    Label("Collapse", systemImage: "arrow.down.right.and.arrow.up.left")
                        .font(.system(size: 13, weight: .semibold))
                        .padding(.horizontal, 10)
                        .frame(height: 32)
                        .foregroundStyle(.white)
                        .background(Color.accentColor, in: RoundedRectangle(cornerRadius: 6))
                        .contentShape(Rectangle())
                }
                .buttonStyle(.plain)
                .fixedSize()
                .help("Collapse to a movable small icon")
                .accessibilityLabel("Collapse controls")
            }
            if controller.session.mode == .annotate {
                HStack(spacing: 8) {
                    ForEach(BrushTool.allCases, id: \.self) { tool in
                        Button { controller.preferences.tool = tool } label: {
                            Image(systemName: tool.symbol)
                                .font(.system(size: 20, weight: .medium))
                                .frame(width: 40, height: 40)
                                .foregroundStyle(controller.preferences.tool == tool ? Color.accentColor : Color.primary)
                                .background(controller.preferences.tool == tool ? Color.accentColor.opacity(0.14) : Color.primary.opacity(0.05),
                                            in: RoundedRectangle(cornerRadius: 8))
                                .contentShape(Rectangle())
                        }
                        .buttonStyle(.plain)
                        .help(tool.title)
                        .accessibilityLabel(tool.title)
                    }
                    Divider().frame(height: 32)
                    ForEach(BrushColor.allCases, id: \.self) { color in
                        Button { controller.preferences.color = color } label: {
                            Circle().fill(Color(nsColor: color.native)).frame(width: 20, height: 20)
                                .frame(width: 40, height: 40)
                                .background(Color.primary.opacity(0.05), in: RoundedRectangle(cornerRadius: 8))
                                .overlay(RoundedRectangle(cornerRadius: 8).stroke(controller.preferences.color == color ? Color.accentColor : .clear, lineWidth: 2))
                                .contentShape(Rectangle())
                        }
                        .buttonStyle(.plain)
                        .help(color.rawValue.capitalized)
                        .accessibilityLabel(color.rawValue.capitalized)
                    }
                    Picker("Width", selection: $controller.preferences.lineWidth) {
                        Text("Thin").tag(4.0)
                        Text("Medium").tag(8.0)
                        Text("Thick").tag(12.0)
                    }.labelsHidden().controlSize(.large).frame(width: 96, height: 40)
                }
                HStack(spacing: 8) {
                    Button { controller.undoDrawing() } label: { ToolbarIconLabel(symbol: "arrow.uturn.backward") }
                        .buttonStyle(.plain)
                        .disabled(!controller.session.document.canUndo)
                        .help("Undo · ⌘Z").accessibilityLabel("Undo")
                    Button { controller.redoDrawing() } label: { ToolbarIconLabel(symbol: "arrow.uturn.forward") }
                        .buttonStyle(.plain)
                        .disabled(!controller.session.document.canRedo)
                        .help("Redo · ⇧⌘Z").accessibilityLabel("Redo")
                    Text("⌘Z undo · ⇧⌘Z redo").font(.caption).foregroundStyle(.secondary)
                    Spacer()
                    Button { controller.pasteImage() } label: { ToolbarIconLabel(symbol: "doc.on.clipboard") }
                        .buttonStyle(.plain)
                        .help("Paste image · ⌘V").accessibilityLabel("Paste image")
                    Button { controller.deleteSelection() } label: { ToolbarIconLabel(symbol: "delete.left") }
                        .buttonStyle(.plain)
                        .disabled(controller.session.document.selectedID == nil)
                        .help("Delete selection · ⌫").accessibilityLabel("Delete selection")
                    Button("Clear") { controller.clearDrawing() }.disabled(controller.session.document.shapes.isEmpty)
                }
            } else {
                Text("Clicks pass through · ⌥ scroll to resize · \(controller.preferences.shortcuts.annotate.displayString) to annotate")
                    .font(.caption).foregroundStyle(.secondary)
            }
            if let message = controller.statusMessage {
                Text(message).font(.caption).foregroundStyle(.secondary).fixedSize(horizontal: false, vertical: true)
            }
            if let message = controller.shortcutError {
                Text(message).font(.caption).foregroundStyle(.secondary).fixedSize(horizontal: false, vertical: true)
            }
        }
        .padding(16)
        .frame(width: 480)
        .background(.regularMaterial)
    }
}

private struct ToolbarIconLabel: View {
    let symbol: String
    var body: some View {
        Image(systemName: symbol)
            .font(.system(size: 16))
            .frame(width: 32, height: 32)
            .background(Color.primary.opacity(0.05), in: RoundedRectangle(cornerRadius: 6))
            .contentShape(Rectangle())
    }
}

@MainActor
struct CompactToolbarView: View {
    @ObservedObject var controller: AppController
    @State private var hovering = false

    var body: some View {
        Button { controller.setToolbarCollapsed(false) } label: {
            Image(systemName: controller.session.mode == .annotate ? "pencil.tip" : "cursorarrow.rays")
                .font(.system(size: 18, weight: .medium))
                .frame(width: 44, height: 44)
                .background(.regularMaterial, in: Circle())
                .contentShape(Circle())
        }
        .buttonStyle(.plain)
        .opacity(hovering ? 1 : 0.5)
        .onHover { hovering = $0 }
        .help("Click to show controls · Drag to move")
        .accessibilityLabel("Show controls")
    }
}

enum SettingsPage: String, CaseIterable, Identifiable {
    case general, shortcuts
    var id: String { rawValue }
    var title: String { self == .general ? "General" : "Keyboard Shortcuts" }
}

@MainActor
struct SettingsView: View {
    @ObservedObject var controller: AppController

    var body: some View {
        VStack(spacing: 0) {
            Picker("Settings page", selection: $controller.settingsPage) {
                ForEach(SettingsPage.allCases) { page in Text(page.title).tag(page) }
            }
            .pickerStyle(.segmented)
            .labelsHidden()
            .padding(.horizontal, 20)
            .padding(.top, 12)
            .padding(.bottom, 4)

            if controller.settingsPage == .general { generalSettings }
            else { shortcutSettings }

            Divider()
            HStack {
                Text("Saved automatically").font(.caption).foregroundStyle(.secondary)
                Spacer()
                Button(controller.checkingUpdate ? "Checking…" : "Check for Updates") { controller.checkForUpdates() }
                    .controlSize(.small).disabled(controller.checkingUpdate)
            }
            .padding(.horizontal, 20).padding(.vertical, 12)
            if let message = controller.statusMessage {
                Text(message).font(.caption).foregroundStyle(.secondary).textSelection(.enabled)
                    .frame(maxWidth: .infinity, alignment: .leading)
                    .padding(.horizontal, 20).padding(.bottom, 12)
            }
        }
        .frame(width: 520, height: 620)
        .background(Color(nsColor: .windowBackgroundColor))
    }

    private var generalSettings: some View {
        Form {
            Section("Startup") {
                Toggle(isOn: Binding(get: { controller.loginEnabled }, set: { controller.setLoginEnabled($0) })) {
                    settingLabel("Launch at login", detail: "Start in the menu bar when you sign in.")
                }
                if controller.loginNeedsApproval {
                    Button("Approve in Login Items…") { controller.openLoginSettings() }
                }
            }
            Section("Highlight") {
                HStack {
                    Text("Spotlight size").frame(width: 150, alignment: .leading)
                    Slider(value: $controller.preferences.radius, in: 20...300, step: 1)
                        .accessibilityLabel("Spotlight size")
                    Text("\(Int(controller.preferences.radius)) pt")
                        .monospacedDigit().foregroundStyle(.secondary).frame(width: 50, alignment: .trailing)
                }
                .help("Size of the clear area around your pointer.")
                HStack {
                    Text("Background dimming").frame(width: 150, alignment: .leading)
                    Slider(value: $controller.preferences.opacity, in: 0.1...0.9, step: 0.05)
                        .accessibilityLabel("Background dimming")
                    Text("\(Int(controller.preferences.opacity * 100))%")
                        .monospacedDigit().foregroundStyle(.secondary).frame(width: 50, alignment: .trailing)
                }
                .help("Darken everything outside the spotlight.")
                Toggle(isOn: $controller.preferences.animatedRing) {
                    settingLabel("Animated color ring", detail: "Animate the spotlight outline.")
                }
                Toggle(isOn: Binding(get: { controller.preferences.cursorEffect == .trail },
                                     set: { controller.preferences.cursorEffect = $0 ? .trail : .none })) {
                    settingLabel("Cursor trail", detail: "Help viewers follow pointer movement.")
                }
                .help("The fading trail is disabled when Reduce Motion is enabled.")
            }
            Section("Screenshots") {
                Toggle(isOn: $controller.preferences.screenshotFrameEnabled) {
                    HStack(spacing: 12) {
                        settingLabel("Rounded white frame", detail: "A thin white edge and subtle shadow on copied images.")
                        Spacer(minLength: 0)
                        Image(nsImage: ScreenshotFrameRenderer.preview(enabled: controller.preferences.screenshotFrameEnabled))
                            .resizable().interpolation(.high).scaledToFit()
                            .frame(width: 80, height: 50).padding(4)
                            .background(Color.primary.opacity(0.04), in: RoundedRectangle(cornerRadius: 6))
                            .accessibilityHidden(true)
                    }
                }
                .accessibilityLabel("Rounded white screenshot frame")
                Toggle("Play shutter sound", isOn: $controller.preferences.screenshotSoundEnabled)
                    .help("Play a camera click after a screenshot is copied to the clipboard.")
            }
            if controller.shortcutError != nil {
                Button("Review keyboard shortcuts…") { controller.settingsPage = .shortcuts }
                    .font(.caption)
            }
        }
        .formStyle(.grouped)
        .padding(.horizontal, 8)
    }

    private var shortcutSettings: some View {
        Form {
            Section("Global shortcuts") {
                ForEach(ShortcutAction.allCases) { action in
                    HStack {
                        Text(action.title)
                        Spacer()
                        ShortcutRecorder(controller: controller, action: action)
                            .frame(width: 170, height: 30)
                    }
                }
                HStack {
                    Text("Cancel / end session")
                    Spacer()
                    Text("Esc · fixed").foregroundStyle(.secondary)
                }
            }
            Section {
                Text("Click a shortcut, then press a key with ⌃ Control, ⌥ Option or ⌘ Command. Esc cancels recording.")
                    .font(.caption).foregroundStyle(.secondary)
                Button("Restore Defaults") { controller.resetKeyboardShortcuts() }
                if let message = controller.shortcutError {
                    Text(message).font(.caption).foregroundStyle(.red).fixedSize(horizontal: false, vertical: true)
                }
            }
        }
        .formStyle(.grouped)
        .padding(.horizontal, 8)
    }

    private func settingLabel(_ title: String, detail: String) -> some View {
        VStack(alignment: .leading, spacing: 3) {
            Text(title)
            Text(detail).font(.caption).foregroundStyle(.secondary).fixedSize(horizontal: false, vertical: true)
        }
    }
}
