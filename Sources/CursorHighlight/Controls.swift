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
                Text("Clicks pass through · ⌥ scroll to resize · ⌥A to annotate")
                    .font(.caption).foregroundStyle(.secondary)
            }
            if let message = controller.statusMessage {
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

@MainActor
struct SettingsView: View {
    @ObservedObject var controller: AppController

    var body: some View {
        Form {
            Section("Spotlight") {
                Slider(value: $controller.preferences.radius, in: 20...300, step: 1) {
                    Text("Radius: \(Int(controller.preferences.radius)) pt")
                }
                Slider(value: $controller.preferences.opacity, in: 0.1...0.9, step: 0.05) {
                    Text("Background: \(Int(controller.preferences.opacity * 100))%")
                }
                Toggle("Animate the color ring", isOn: $controller.preferences.animatedRing)
                Toggle("Show cursor trail", isOn: Binding(
                    get: { controller.preferences.cursorEffect == .trail },
                    set: { controller.preferences.cursorEffect = $0 ? .trail : .none }
                ))
                .help("A fading trail follows the native cursor in Highlight mode. Reduce Motion disables it.")
            }
            Section("General") {
                Toggle("Open at login", isOn: Binding(get: { controller.loginEnabled }, set: { controller.setLoginEnabled($0) }))
                if controller.loginNeedsApproval {
                    Button("Approve in Login Items…") { controller.openLoginSettings() }
                }
                Text("⌥X  Toggle highlight    ⌥A  Toggle annotation    Esc  End session")
                    .font(.caption).foregroundStyle(.secondary)
                Text("Ending a session clears its drawings and pasted images.")
                    .font(.caption).foregroundStyle(.secondary)
            }
            Section {
                HStack {
                    Button(controller.checkingUpdate ? "Checking…" : "Check for Updates") { controller.checkForUpdates() }
                        .disabled(controller.checkingUpdate)
                    Spacer()
                    Button(controller.startSessionTitle) { controller.toggle() }
                        .disabled(controller.session.mode != .off)
                }
                if let message = controller.statusMessage {
                    Text(message).font(.caption).foregroundStyle(.secondary).textSelection(.enabled)
                }
            }
        }
        .formStyle(.grouped)
        .padding(8)
        .frame(width: 460, height: 460)
    }
}
