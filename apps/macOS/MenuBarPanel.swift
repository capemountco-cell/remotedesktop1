import SwiftUI
import AppKit

/// The panel under Desk's menu bar icon, laid out like macOS's own screen-sharing panel:
/// app header with a status disc, a tinted band with what's happening (a live picture while
/// an iPhone is connected), one big action, and a quiet footer.
struct MenuBarPanel: View {
    @EnvironmentObject var host: HostController
    @Environment(\.openWindow) private var openWindow
    @Environment(\.openSettings) private var openSettings
    @Environment(\.dismiss) private var dismiss
    @StateObject private var preview = ScreenPreview()

    /// Same order as the main window (CompactHome): most urgent first.
    private enum PanelState { case unreachable, fixScreen, fixAccess, connected, starting, ready }

    private var state: PanelState {
        if host.listenerError != nil && !host.listening { return .unreachable }
        if host.screenStalled || !host.screenPermission { return .fixScreen }
        if !host.accessibilityPermission { return .fixAccess }
        if !host.sessions.isEmpty { return .connected }
        if !host.listening { return .starting }
        return .ready
    }

    var body: some View {
        VStack(spacing: 0) {
            header
            VStack(alignment: .leading, spacing: 12) {
                Text(sectionTitle)
                    .font(.system(size: 15, weight: .semibold))
                    .foregroundStyle(.secondary)
                content
                bigButton
            }
            .padding(.horizontal, 16)
            .padding(.top, 12)
            .padding(.bottom, 16)
            .frame(maxWidth: .infinity, alignment: .leading)
            .background(.quaternary.opacity(0.6))
            .overlay(alignment: .top) { Divider() }
            footer
        }
        .frame(width: 300)
        .onAppear { preview.watching = state == .connected }
        .onDisappear { preview.watching = false }
        .onChange(of: state == .connected) { _, on in preview.watching = on }
    }

    // MARK: Header

    private var header: some View {
        HStack(spacing: 12) {
            Image(nsImage: NSApp.applicationIconImage)
                .resizable()
                .frame(width: 44, height: 44)
                .accessibilityHidden(true)
            Text("Desk").font(.system(size: 20, weight: .semibold))
            Spacer()
            ZStack {
                Circle().fill(discColor)
                if state == .starting {
                    ProgressView().controlSize(.small)
                } else {
                    Image(systemName: discSymbol)
                        .font(.system(size: 19, weight: .semibold))
                        .foregroundStyle(.white)
                }
            }
            .frame(width: 44, height: 44)
            .accessibilityElement()
            .accessibilityLabel(statusLabel)
        }
        .padding(.horizontal, 16)
        .padding(.vertical, 14)
    }

    private var discColor: Color {
        switch state {
        case .unreachable, .fixScreen, .fixAccess: return DeskTheme.warning
        case .connected: return DeskTheme.success
        case .starting: return Color.gray
        case .ready: return DeskTheme.accent
        }
    }

    private var discSymbol: String {
        switch state {
        case .unreachable: return "wifi.exclamationmark"
        case .fixScreen, .fixAccess: return "exclamationmark.triangle.fill"
        case .connected: return "iphone.gen3.radiowaves.left.and.right"
        case .starting: return "hourglass"   // not shown: the disc shows a spinner instead
        case .ready: return "checkmark"
        }
    }

    /// The same status words as the pill in Desk's window.
    private var statusLabel: String {
        switch state {
        case .unreachable: return "Can't Be Reached"
        case .fixScreen, .fixAccess: return "Needs a Fix"
        case .connected: return "Connected"
        case .starting: return "Starting…"
        case .ready: return "Ready"
        }
    }

    private var sectionTitle: String {
        switch state {
        case .unreachable: return "Can't Be Reached"
        case .fixScreen, .fixAccess: return "Needs a Fix"
        case .connected: return "Currently Sharing"
        case .starting: return "Starting…"
        case .ready: return "Ready to Share"
        }
    }

    // MARK: Band

    @ViewBuilder private var content: some View {
        switch state {
        case .unreachable:
            VStack(alignment: .leading, spacing: 3) {
                Text("Your iPhone can't reach this Mac").font(.system(size: 13, weight: .semibold))
                Text(host.listenerError ?? "")
                    .font(.system(size: 13)).foregroundStyle(.secondary)
                    .fixedSize(horizontal: false, vertical: true)
                    .textSelection(.enabled)
            }
        case .starting:
            Text("Desk is getting ready for your iPhone. This takes a moment.")
                .font(.system(size: 13)).foregroundStyle(.secondary)
                .fixedSize(horizontal: false, vertical: true)
        case .connected:
            LiveScreenPicture(preview: preview)
            ForEach(host.sessions) { session in
                ConnectedDeviceRow(session: session)
                SharedAppsRow(session: session)
            }
            awakeRow
        case .ready:
            HStack(alignment: .center, spacing: 12) {
                QRCodeView(text: host.pairingPayload.url.absoluteString)
                    .frame(width: 72, height: 72)
                    .padding(6)   // about 8% of the code's size
                    .background(Color.white, in: RoundedRectangle(cornerRadius: DeskTheme.radiusSmall, style: .continuous))
                    .accessibilityLabel("Pairing code picture")
                VStack(alignment: .leading, spacing: 4) {
                    Text("On your iPhone, open Desk and tap **Connect**, or tap **+** to pair a new one.")
                        .font(.system(size: 13)).foregroundStyle(.secondary)
                        .fixedSize(horizontal: false, vertical: true)
                    Text("Code \(PairCode.format(host.pairCode))")
                        .font(.system(size: 12, design: .monospaced)).foregroundStyle(.secondary)
                        .textSelection(.enabled)
                }
            }
            awakeRow
        case .fixScreen:
            problem(title: "Your iPhone can't see this screen",
                    detail: "macOS needs Screen Recording turned on again for Desk. This is normal after an update.")
        case .fixAccess:
            problem(title: "Your taps can't control this Mac",
                    detail: "macOS needs Accessibility turned on again for Desk. This is normal after an update.")
        }
    }

    private var awakeRow: some View {
        HStack(spacing: 10) {
            Image(systemName: "moon.fill").foregroundStyle(.secondary).frame(width: 18)
            Text("Keep awake").font(.system(size: 13))
            Spacer()
            Picker("Keep awake", selection: Binding(get: { host.awakeMode }, set: { host.setAwakeMode($0) })) {
                ForEach([AwakeMode.off, .system, .systemAndDisplay, .lidClosed]) { Text($0.shortTitle).tag($0) }
            }
            .labelsHidden()
            .fixedSize()
        }
        .frame(minHeight: 32)
    }

    private func problem(title: String, detail: String) -> some View {
        HStack(alignment: .top, spacing: 10) {
            Image(systemName: "exclamationmark.triangle.fill").foregroundStyle(DeskTheme.warning).font(.system(size: 18))
            VStack(alignment: .leading, spacing: 3) {
                Text(title).font(.system(size: 13, weight: .semibold))
                Text(detail).font(.system(size: 13)).foregroundStyle(.secondary)
                    .fixedSize(horizontal: false, vertical: true)
                Button("Restart Desk") { MacSetupView.relaunch() }
                    .buttonStyle(.link).font(.system(size: 13)).padding(.top, 4)
            }
        }
    }

    // MARK: Big action

    @ViewBuilder private var bigButton: some View {
        switch state {
        case .unreachable:
            PanelButton(title: "Restart Desk", color: DeskTheme.accent) { MacSetupView.relaunch() }
        case .starting:
            PanelButton(title: "Open Desk", color: DeskTheme.accent) { openMain() }
        case .connected:
            PanelButton(title: host.sessions.count > 1 ? "Disconnect All" : "Disconnect", color: .red) {
                host.sessions.forEach { $0.disconnect() }
            }
        case .ready:
            PanelButton(title: "Open Desk", color: DeskTheme.accent) { openMain() }
        case .fixScreen:
            PanelButton(title: "Fix Screen Recording…", color: DeskTheme.accent) { ScreenStreamer.repairPermission() }
        case .fixAccess:
            PanelButton(title: "Fix Accessibility…", color: DeskTheme.accent) { MacPermissions.repair(.accessibility) }
        }
    }

    // MARK: Footer

    private var footer: some View {
        HStack(spacing: 14) {
            Button { showSettings() } label: { Label("Settings…", systemImage: "gearshape") }
                .keyboardShortcut(",")
            if state != .ready && state != .starting {
                Button("Open Desk") { openMain() }
            }
            Spacer()
            Button("Quit") {
                // Don't leave the Mac unable to sleep once Desk is gone.
                KeepAwake.restoreOnQuit(host.awakeMode)
                NSApp.terminate(nil)
            }
            .keyboardShortcut("q")
        }
        .buttonStyle(.plain)
        .font(.system(size: 12))
        .foregroundStyle(.secondary)
        .padding(.horizontal, 16)
        .frame(height: 40)
        .overlay(alignment: .top) { Divider() }
    }

    private func openMain() {
        openWindow(id: "main")
        NSApp.activate(ignoringOtherApps: true)
        dismiss()
    }

    private func showSettings() {
        dismiss()
        NSApp.activate(ignoringOtherApps: true)
        openSettings()
    }
}

/// A live, slowly refreshed picture of what the iPhone sees, with a red LIVE badge.
/// The owner turns `preview.watching` on only while it's on screen.
struct LiveScreenPicture: View {
    @ObservedObject var preview: ScreenPreview
    /// A fixed height, or nil to take the room left over (between 110 and 170pt).
    var height: CGFloat? = 150
    var cornerRadius: CGFloat = 8

    var body: some View {
        ZStack(alignment: .topLeading) {
            Group {
                if let image = preview.image {
                    Image(nsImage: image).resizable().aspectRatio(contentMode: .fill)
                } else {
                    Rectangle().fill(.quaternary)
                        .overlay { ProgressView().controlSize(.small) }
                }
            }
            .frame(minHeight: height ?? 110, maxHeight: height ?? 170)
            .frame(maxWidth: .infinity)
            .clipped()
            HStack(spacing: 4) {
                Circle().fill(Color.red).frame(width: 6, height: 6)
                Text("LIVE").font(.system(size: 10, weight: .bold))
            }
            .foregroundStyle(.white)
            .padding(.horizontal, 7).frame(height: 18)
            .background(.black.opacity(0.55), in: Capsule())
            .padding(8)
        }
        .clipShape(RoundedRectangle(cornerRadius: cornerRadius, style: .continuous))
        .overlay(RoundedRectangle(cornerRadius: cornerRadius, style: .continuous).strokeBorder(.separator))
        .accessibilityElement(children: .ignore)
        .accessibilityLabel("What your iPhone sees")
    }
}

struct ConnectedDeviceRow: View {
    @ObservedObject var session: HostSession
    var nameSize: CGFloat = 13

    var body: some View {
        HStack(spacing: 10) {
            Image(systemName: "iphone")
                .foregroundStyle(DeskTheme.success)
                .frame(width: 32, height: 32)
                .background(DeskTheme.success.opacity(0.18), in: Circle())
            VStack(alignment: .leading, spacing: 1) {
                Text(session.deviceName).font(.system(size: nameSize, weight: .semibold))
                TimelineView(.periodic(from: .now, by: 30)) { context in
                    Text(since(context.date)).font(.system(size: 12)).foregroundStyle(.secondary)
                }
            }
        }
        .accessibilityElement(children: .combine)
    }

    private func since(_ now: Date) -> String {
        guard let start = session.connectedAt else { return "Connecting…" }
        let minutes = Int(now.timeIntervalSince(start) / 60)
        if minutes < 1 { return "Connected just now" }
        if minutes < 60 { return "Connected for \(minutes) min" }
        return "Connected for \(minutes / 60) h \(minutes % 60) min"
    }
}

/// The apps the iPhone sees, as on its app row: the one in front in color, the rest greyed, fading as you switch.
struct SharedAppsRow: View {
    @ObservedObject var session: HostSession

    var body: some View {
        if !session.sharedApps.isEmpty {
            ScrollView(.horizontal, showsIndicators: false) {
                HStack(spacing: 6) {
                    ForEach(session.sharedApps.prefix(10)) { app in
                        Button { MacSystem.activate(bundleID: app.bundleID) } label: {
                            VStack(spacing: 3) {
                                Group {
                                    if let png = app.iconPNG, let img = NSImage(data: png) {
                                        Image(nsImage: img).resizable().interpolation(.high)
                                    } else {
                                        Image(systemName: "app.fill").resizable().foregroundStyle(.secondary)
                                    }
                                }
                                .frame(width: 28, height: 28)
                                .activeAppIcon(app.isActive)
                                Circle().fill(Color.primary.opacity(0.7)).frame(width: 4, height: 4)
                                    .opacity(app.isActive ? 1 : 0)
                                    .animation(ActiveAppStyle.fade, value: app.isActive)
                            }
                            .frame(width: 32, height: 38)
                            .contentShape(Rectangle())
                        }
                        .buttonStyle(.plain)
                        .help(app.name)
                        .accessibilityLabel("Switch to \(app.name)")
                        .accessibilityAddTraits(app.isActive ? .isSelected : [])
                    }
                }
            }
            .frame(height: 40)
        }
    }
}

/// The wide, rounded button at the bottom of the band, as in the system sharing panel.
struct PanelButton: View {
    let title: String
    let color: Color
    let action: () -> Void
    @State private var hovering = false

    var body: some View {
        Button(action: action) {
            Text(title)
                .font(.system(size: 15, weight: .regular))
                .foregroundStyle(color)
                .frame(maxWidth: .infinity, minHeight: 40)
                .background(.primary.opacity(hovering ? 0.12 : 0.07), in: RoundedRectangle(cornerRadius: 10, style: .continuous))
                .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .onHover { hovering = $0 }
    }
}

/// A small, slowly refreshed picture of the main display, only while the panel is open and someone is connected.
@MainActor
final class ScreenPreview: ObservableObject {
    @Published private(set) var image: NSImage?
    private var timer: Timer?

    var watching = false {
        didSet {
            guard watching != oldValue else { return }
            timer?.invalidate(); timer = nil
            guard watching else { return }
            refresh()
            timer = Timer.scheduledTimer(withTimeInterval: 2, repeats: true) { [weak self] _ in
                Task { @MainActor in self?.refresh() }
            }
        }
    }

    private func refresh() {
        guard ScreenStreamer.hasPermission else { return }
        Task {
            if let data = await ScreenStreamer.snapshotJPEG(displayID: CGMainDisplayID(), maxDimension: 640),
               let img = NSImage(data: data) {
                self.image = img
            }
        }
    }
}
