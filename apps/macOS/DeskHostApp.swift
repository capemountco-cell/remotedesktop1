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
                .frame(minWidth: 460, idealWidth: 480, minHeight: 640)
                .preferredColorScheme(.dark)
        }
        .windowStyle(.hiddenTitleBar)
        .windowResizability(.contentSize)

        MenuBarExtra {
            MenuBarContent().environmentObject(host)
        } label: {
            Image(systemName: host.sessions.isEmpty ? "iphone.and.arrow.forward" : "iphone.radiowaves.left.and.right")
        }
    }
}

final class AppDelegate: NSObject, NSApplicationDelegate {
    func applicationDidFinishLaunching(_ notification: Notification) {
        HostController.shared.start()
        // Keeps Desk on the iPhone signed and up to date while this Mac app runs.
        Task { @MainActor in PhoneInstaller.shared.start() }
    }

    // Keep serving iPhones after the window is closed; the menu bar item stays.
    func applicationShouldTerminateAfterLastWindowClosed(_ sender: NSApplication) -> Bool { false }
}

struct MenuBarContent: View {
    @EnvironmentObject var host: HostController
    @Environment(\.openWindow) private var openWindow

    var body: some View {
        Text(host.sessions.isEmpty ? "Waiting for your iPhone" : "Connected: \(host.sessions.map(\.deviceName).joined(separator: ", "))")
        Text("Desk ID  \(DeskID.format(host.deskID))")
        Text("Pairing code  \(PairCode.format(host.pairCode))")
        Divider()
        Button("Open Desk") {
            openWindow(id: "main")
            NSApp.activate(ignoringOtherApps: true)
        }
        Button("New Pairing Code") { host.rotateCode() }
        if !host.sessions.isEmpty {
            Button("Disconnect All") { host.sessions.forEach { $0.disconnect() } }
        }
        Divider()
        Button("Quit Desk") { NSApp.terminate(nil) }.keyboardShortcut("q")
    }
}
