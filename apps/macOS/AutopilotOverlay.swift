import AppKit
import SwiftUI

/// Shown on the Mac while Autopilot, started from the phone, is driving it: a thin purple edge around the screen and
/// one pill at the top saying what it's doing, with Stop. Someone at the Mac can also stop it by pressing Esc twice or
/// moving the mouse. Both windows are left out of screen capture where macOS allows, so Autopilot's own screenshots
/// show the Mac as it is.
@MainActor
final class AutopilotOverlay {
    static let shared = AutopilotOverlay()

    private var edge: NSPanel?
    private var pill: NSPanel?
    private let model = PillModel()
    private var monitors: [Any] = []
    private var onStop: (() -> Void)?
    private var shownAt: TimeInterval = 0
    private var lastEsc: TimeInterval = 0

    /// state: "working", "waiting", "done" or "off".
    func show(state: String, text: String, device: String, display: CGDirectDisplayID, onStop: @escaping () -> Void) {
        guard state != "off" else { hide(); return }
        self.onStop = onStop
        model.state = state
        model.text = text
        model.device = device
        let screen = NSScreen.screens.first { ($0.deviceDescription[NSDeviceDescriptionKey("NSScreenNumber")] as? NSNumber)?.uint32Value == display }
            ?? NSScreen.main
        guard let screen else { return }
        if edge == nil || pill == nil { build() }
        place(on: screen)
        model.edgeColor = state == "waiting" ? Color(red: 0.95, green: 0.76, blue: 0.31) : Color(red: 0.655, green: 0.545, blue: 0.98)
        edge?.orderFrontRegardless()
        pill?.orderFrontRegardless()
        if monitors.isEmpty {
            shownAt = ProcessInfo.processInfo.systemUptime
            watchForPerson()
        }
        if state == "done" { stopWatching() } // nothing left to stop
    }

    func hide() {
        stopWatching()
        edge?.orderOut(nil)
        pill?.orderOut(nil)
        onStop = nil
    }

    private func stopFromMac() {
        let stop = onStop
        hide()
        stop?()
    }

    // MARK: Windows

    private func build() {
        let edge = Self.panel(clickThrough: true)
        edge.contentView = NSHostingView(rootView: EdgeView(model: model))
        let pill = Self.panel(clickThrough: false)
        pill.contentView = NSHostingView(rootView: PillView(model: model, onStop: { [weak self] in self?.stopFromMac() }))
        self.edge = edge
        self.pill = pill
    }

    private static func panel(clickThrough: Bool) -> NSPanel {
        let p = NSPanel(contentRect: .zero, styleMask: [.borderless, .nonactivatingPanel], backing: .buffered, defer: false)
        p.isOpaque = false
        p.backgroundColor = .clear
        p.hasShadow = false
        p.level = .statusBar
        p.ignoresMouseEvents = clickThrough
        p.collectionBehavior = [.canJoinAllSpaces, .fullScreenAuxiliary, .stationary, .ignoresCycle]
        p.isReleasedWhenClosed = false
        p.hidesOnDeactivate = false
        p.sharingType = .none
        return p
    }

    private func place(on screen: NSScreen) {
        edge?.setFrame(screen.frame, display: true)
        let width: CGFloat = 520, height: CGFloat = 44
        let top = screen.visibleFrame.maxY - 10
        pill?.setFrame(NSRect(x: screen.frame.midX - width / 2, y: top - height, width: width, height: height), display: true)
    }

    // MARK: Someone at the Mac

    private func watchForPerson() {
        let m = NSEvent.addGlobalMonitorForEvents(matching: [.keyDown, .mouseMoved, .leftMouseDown, .rightMouseDown]) { [weak self] event in
            // Desk's own input (Autopilot's clicks and keys) carries Desk's marker.
            if event.cgEvent?.getIntegerValueField(.eventSourceUserData) == InputInjector.marker { return }
            // keyCode exists only on key events and deltaX only on mouse events: AppKit throws on the others.
            let type = event.type
            let keyCode: UInt16 = type == .keyDown ? event.keyCode : 0
            let delta: CGFloat = type == .mouseMoved ? hypot(event.deltaX, event.deltaY) : 0
            Task { @MainActor in self?.personActed(type, keyCode: keyCode, delta: delta) }
        }
        if let m { monitors.append(m) }
    }

    private func personActed(_ type: NSEvent.EventType, keyCode: UInt16, delta: CGFloat) {
        let now = ProcessInfo.processInfo.systemUptime
        // A moment's grace after the pill appears, so a mouse already drifting doesn't stop the job at once.
        guard now - shownAt > 0.8 else { return }
        // Also ignore anything right after Desk's own input, in case macOS drops Desk's marker on the way.
        guard now - InputInjector.lastPostTime > 0.4 else { return }
        switch type {
        case .keyDown where keyCode == 53: // Esc
            if now - lastEsc < 0.6 { stopFromMac() } else { lastEsc = now }
        case .mouseMoved where delta > 3, .leftMouseDown, .rightMouseDown:
            stopFromMac()
        default:
            break
        }
    }

    private func stopWatching() {
        monitors.forEach { NSEvent.removeMonitor($0) }
        monitors = []
    }
}

final class PillModel: ObservableObject {
    @Published var state = "working"
    @Published var text = ""
    @Published var device = "iPhone"
    @Published var edgeColor = Color(red: 0.655, green: 0.545, blue: 0.98)
}

private struct EdgeView: View {
    @ObservedObject var model: PillModel
    var body: some View {
        RoundedRectangle(cornerRadius: 10)
            .strokeBorder(model.edgeColor.opacity(model.state == "done" ? 0 : 0.8), lineWidth: 3)
            .ignoresSafeArea()
    }
}

private struct PillView: View {
    @ObservedObject var model: PillModel
    let onStop: () -> Void

    var body: some View {
        HStack(spacing: 10) {
            Circle().fill(dot).frame(width: 9, height: 9).shadow(color: dot, radius: 4)
            Text(title).font(.system(size: 13, weight: .medium)).foregroundStyle(.white)
            Text(model.text.isEmpty ? "Desk Autopilot · from \(model.device)" : model.text)
                .font(.system(size: 13)).foregroundStyle(Color.white.opacity(0.6)).lineLimit(1)
            if model.state != "done" {
                Button(action: onStop) {
                    HStack(spacing: 6) {
                        Text("Stop").font(.system(size: 12, weight: .medium))
                        Text("esc esc").font(.system(size: 11, design: .monospaced)).foregroundStyle(Color.white.opacity(0.5))
                    }
                    .padding(.horizontal, 10).frame(height: 26)
                    .background(Color.white.opacity(0.1), in: Capsule())
                    .overlay(Capsule().strokeBorder(Color.white.opacity(0.14)))
                }
                .buttonStyle(.plain)
                .foregroundStyle(.white)
                .accessibilityLabel("Stop Autopilot")
            }
        }
        .padding(.leading, 14).padding(.trailing, 8)
        .frame(height: 36)
        .background(Color(red: 0.055, green: 0.055, blue: 0.059).opacity(0.92), in: Capsule())
        .overlay(Capsule().strokeBorder(Color.white.opacity(0.14)))
        .frame(maxWidth: .infinity, maxHeight: .infinity)
    }

    private var title: String {
        switch model.state {
        case "waiting": return "Waiting for you"
        case "done": return "Done"
        default: return "Working"
        }
    }

    private var dot: Color {
        switch model.state {
        case "waiting": return Color(red: 0.95, green: 0.76, blue: 0.31)
        case "done": return Color(red: 0.37, green: 0.83, blue: 0.55)
        default: return Color(red: 0.655, green: 0.545, blue: 0.98)
        }
    }
}
