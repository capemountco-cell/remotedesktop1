import SwiftUI
import AppKit

@main
struct DeskHostApp: App {
    @NSApplicationDelegateAdaptor(AppDelegate.self) var appDelegate
    @StateObject private var host = HostController.shared

    var body: some Scene {
        Window("Desk", id: "main") {
            HostMainView()
                .environmentObject(host)
                .preferredColorScheme(.dark)
        }
        .windowStyle(.hiddenTitleBar)
        .windowResizability(.contentSize)
        .defaultPosition(.center)

        Settings {
            HostSettingsView()
                .environmentObject(host)
                .preferredColorScheme(.dark)
        }

        MenuBarExtra {
            MenuBarContent().environmentObject(host)
        } label: {
            Image(nsImage: MenuBarIcon.image(connected: !host.sessions.isEmpty))
                .accessibilityLabel(host.sessions.isEmpty ? "Desk" : "Desk, connected")
        }
    }
}

final class AppDelegate: NSObject, NSApplicationDelegate {
    func applicationDidFinishLaunching(_ notification: Notification) {
        HostController.shared.start()
        // Keeps Desk on the iPhone signed and up to date while this Mac app runs.
        Task { @MainActor in PhoneInstaller.shared.start() }
        StatusItemHighlight.disable()
    }

    // Keep serving iPhones after the window is closed; the menu bar item stays.
    func applicationShouldTerminateAfterLastWindowClosed(_ sender: NSApplication) -> Bool { false }
}

struct MenuBarContent: View {
    @EnvironmentObject var host: HostController
    @Environment(\.openWindow) private var openWindow

    var body: some View {
        Text(host.sessions.isEmpty ? "Waiting for your iPhone" : "Connected: \(host.sessions.map(\.deviceName).joined(separator: ", "))")
        Text("Keep awake: \(host.awakeMode.statusText)")
        Text("Desk ID  \(DeskID.format(host.deskID))")
        Text("Pairing code  \(PairCode.format(host.pairCode))")
        if host.screenStalled || !host.screenPermission {
            Divider()
            Text("⚠︎ Your iPhone can't see this screen")
            Button("Fix Screen Recording…") { ScreenStreamer.repairPermission() }
            Button("Restart Desk") { MacSetupView.relaunch() }
        }
        if !host.accessibilityPermission {
            Divider()
            Text("⚠︎ Your taps can't control this Mac")
            Button("Fix Accessibility…") { MacPermissions.repair(.accessibility) }
        }
        Divider()
        Button("Open Desk") {
            openWindow(id: "main")
            NSApp.activate(ignoringOtherApps: true)
        }
        SettingsLink { Text("Settings…") }
            .keyboardShortcut(",")
        Button("New Pairing Code") { host.rotateCode() }
        if !host.sessions.isEmpty {
            Button("Disconnect All") { host.sessions.forEach { $0.disconnect() } }
        }
        Divider()
        ForEach([AwakeMode.system, .systemAndDisplay, .lidClosed, .off]) { mode in
            Toggle(mode.menuTitle, isOn: Binding(get: { host.awakeMode == mode }, set: { if $0 { host.setAwakeMode(mode) } }))
        }
        Divider()
        Toggle("Start at Login", isOn: $host.startAtLogin)
        Divider()
        Button("Quit Desk") {
            // Don't leave the Mac unable to sleep once Desk is gone.
            KeepAwake.restoreOnQuit(host.awakeMode)
            NSApp.terminate(nil)
        }
        .keyboardShortcut("q")
    }
}

/// The menu bar icon: the plain template glyph when idle (follows light/dark menu bar),
/// white on a green pill while an iPhone is connected.
enum MenuBarIcon {
    private static let glyph: NSImage = {
        let img = NSImage(named: "MenuBarIcon") ?? NSImage(systemSymbolName: "iphone", accessibilityDescription: nil)!
        img.isTemplate = true
        return img
    }()

    private static let connectedImage: NSImage = {
        // Measured from the reference: the pill 1.67× as wide as tall, the glyph about 52% of its height.
        let pill = NSSize(width: 33, height: 20)
        let glyphHeight: CGFloat = 10.5
        let g = NSSize(width: glyph.size.width / max(glyph.size.height, 1) * glyphHeight, height: glyphHeight)
        let image = NSImage(size: pill, flipped: false) { rect in
            NSColor(srgbRed: 0.188, green: 0.820, blue: 0.345, alpha: 1).setFill() // DeskTheme.success
            NSBezierPath(roundedRect: rect, xRadius: rect.height / 2, yRadius: rect.height / 2).fill()
            // The glyph in white: draw it, then fill over it keeping only its shape.
            let glyphRect = NSRect(x: ((rect.width - g.width) / 2).rounded(), y: ((rect.height - g.height) / 2).rounded(),
                                   width: g.width, height: g.height)
            let white = NSImage(size: g, flipped: false) { r in
                glyph.draw(in: r)
                NSColor.white.set()
                r.fill(using: .sourceAtop)
                return true
            }
            white.draw(in: glyphRect)
            return true
        }
        image.isTemplate = false
        return image
    }()

    static func image(connected: Bool) -> NSImage { connected ? connectedImage : glyph }
}

/// macOS draws its own pressed capsule behind a menu bar item while its menu is open. Around the green
/// connected pill that shows as a second, offset rectangle, so Desk's item never shows the pressed state.
/// SwiftUI's MenuBarExtra doesn't expose its status item, so find its button in the menu bar window.
enum StatusItemHighlight {
    private static var guardian: HighlightGuard?

    static func disable(attempt: Int = 0) {
        if guardian == nil, let button = findButton() {
            guardian = HighlightGuard(button)
            return
        }
        guard guardian == nil, attempt < 30 else { return }
        DispatchQueue.main.asyncAfter(deadline: .now() + 0.5) { disable(attempt: attempt + 1) }
    }

    private static func findButton() -> NSStatusBarButton? {
        for window in NSApp.windows where String(describing: type(of: window)).contains("StatusBar") {
            if let b = search(window.contentView) { return b }
        }
        return nil
    }

    private static func search(_ view: NSView?) -> NSStatusBarButton? {
        guard let view else { return nil }
        if let b = view as? NSStatusBarButton { return b }
        for sub in view.subviews { if let b = search(sub) { return b } }
        return nil
    }
}

final class HighlightGuard: NSObject {
    private weak var button: NSStatusBarButton?
    private var resetting = false

    init(_ button: NSStatusBarButton) {
        self.button = button
        super.init()
        (button.cell as? NSButtonCell)?.highlightsBy = []
        button.addObserver(self, forKeyPath: "highlighted", options: [.new], context: nil)
        button.cell?.addObserver(self, forKeyPath: "highlighted", options: [.new], context: nil)
    }

    override func observeValue(forKeyPath keyPath: String?, of object: Any?,
                               change: [NSKeyValueChangeKey: Any]?, context: UnsafeMutableRawPointer?) {
        guard !resetting, let button, button.isHighlighted || (button.cell?.isHighlighted ?? false) else { return }
        resetting = true
        button.highlight(false)
        button.needsDisplay = true
        resetting = false
    }

    deinit {
        button?.removeObserver(self, forKeyPath: "highlighted")
        button?.cell?.removeObserver(self, forKeyPath: "highlighted")
    }
}
