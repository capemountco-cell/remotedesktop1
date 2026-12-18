import SwiftUI
import AppKit

/// The panel under Desk's menu bar icon: a graphite card with the app header and a mono status,
/// what's happening (a live picture while an iPhone is connected, the pairing code while ready),
/// one action when something needs it, and menu rows with their shortcuts.
struct MenuBarPanel: View {
    @EnvironmentObject var host: HostController
    @ObservedObject private var installer = PhoneInstaller.shared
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
            VStack(alignment: .leading, spacing: 10) {
                DeskSectionLabel(sectionTitle)
                content
                bigButton
            }
            .padding(.horizontal, 14)
            .padding(.top, 4)
            .padding(.bottom, 14)
            .frame(maxWidth: .infinity, alignment: .leading)
            DeskHairline()
            menu
        }
        .frame(width: 320)
        .background(DeskTheme.sidebar)
        .clipShape(RoundedRectangle(cornerRadius: 16, style: .continuous))
        .overlay(RoundedRectangle(cornerRadius: 16, style: .continuous).strokeBorder(DeskTheme.hairlineStrong))
        .foregroundStyle(DeskTheme.textPrimary)
        .preferredColorScheme(.dark)
        .onAppear { preview.watching = state == .connected }
        .onDisappear { preview.watching = false }
        .onChange(of: state == .connected) { _, on in preview.watching = on }
    }

    // MARK: Header

    private var header: some View {
        HStack(spacing: 10) {
            Image(nsImage: NSApp.applicationIconImage)
                .resizable()
                .frame(width: 26, height: 26)
                .accessibilityHidden(true)
            Text("Desk").font(.system(size: 15, weight: .semibold))
            Spacer()
            HStack(spacing: 6) {
                if state == .starting {
                    ProgressView().controlSize(.mini)
                } else {
                    DeskDot(statusColor, size: 7)
                }
                Text(statusLabel.lowercased())
                    .font(DeskType.label)
                    .foregroundStyle(statusColor)
            }
            .accessibilityElement(children: .ignore)
            .accessibilityLabel(statusLabel)
        }
        .padding(.horizontal, 14)
        .padding(.vertical, 12)
    }

    private var statusColor: Color {
        switch state {
        case .unreachable, .fixScreen, .fixAccess: return DeskTheme.warning
        case .connected, .ready: return DeskTheme.success
        case .starting: return DeskTheme.textTertiary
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
        case .unreachable: return "Can't be reached"
        case .fixScreen, .fixAccess: return "Needs a fix"
        case .connected: return "Currently sharing"
        case .starting: return "Starting…"
        case .ready: return "Ready to share"
        }
    }

    // MARK: Content

    @ViewBuilder private var content: some View {
        switch state {
        case .unreachable:
            VStack(alignment: .leading, spacing: 4) {
                Text("Your iPhone can't reach this Mac").font(.system(size: 13, weight: .semibold))
                Text(host.listenerError ?? "")
                    .font(DeskType.meta).foregroundStyle(DeskTheme.textSecondary)
                    .fixedSize(horizontal: false, vertical: true)
                    .textSelection(.enabled)
            }
            .frame(maxWidth: .infinity, alignment: .leading)
            .deskCard(padding: 12)
        case .starting:
            Text("Desk is getting ready for your iPhone. This takes a moment.")
                .font(.system(size: 13)).foregroundStyle(DeskTheme.textSecondary)
                .fixedSize(horizontal: false, vertical: true)
        case .connected:
            LiveScreenPicture(preview: preview, height: 150, cornerRadius: 12)
            ForEach(host.sessions) { session in
                VStack(alignment: .leading, spacing: 8) {
                    ConnectedDeviceRow(session: session) { session.disconnect() }
                    SharedAppsRow(session: session)
                }
                .deskCard(padding: 12)
            }
        case .ready:
            HStack(alignment: .center, spacing: 12) {
                QRCodeView(text: host.pairingPayload.url.absoluteString)
                    .frame(width: 64, height: 64)
                    .padding(5)   // about 8% of the code's size
                    .background(Color.white, in: RoundedRectangle(cornerRadius: DeskTheme.radiusSmall, style: .continuous))
                    .accessibilityLabel("Pairing code picture")
                VStack(alignment: .leading, spacing: 4) {
                    Text("Pairing code").font(DeskType.label).foregroundStyle(DeskTheme.textTertiary)
                    Text(PairCode.format(host.pairCode))
                        .font(.system(size: 22, weight: .medium, design: .monospaced))
                        .tracking(3)
                        .lineLimit(1).minimumScaleFactor(0.7)
                        .textSelection(.enabled)
                        .accessibilityLabel("Code \(PairCode.format(host.pairCode))")
                    Text("On your iPhone, open Desk and tap **Connect**, or tap **+** to pair a new one.")
                        .font(.system(size: 12)).foregroundStyle(DeskTheme.textSecondary)
                        .fixedSize(horizontal: false, vertical: true)
                }
            }
            .frame(maxWidth: .infinity, alignment: .leading)
            .deskCard(padding: 12)
        case .fixScreen:
            problem(title: "Your iPhone can't see this screen",
                    detail: "macOS needs Screen Recording turned on again for Desk. This is normal after an update.")
        case .fixAccess:
            problem(title: "Your taps can't control this Mac",
                    detail: "macOS needs Accessibility turned on again for Desk. This is normal after an update.")
        }
    }

    private func problem(title: String, detail: String) -> some View {
        HStack(alignment: .top, spacing: 10) {
            DeskDot(DeskTheme.warning, size: 8).padding(.top, 4)
            VStack(alignment: .leading, spacing: 4) {
                Text(title).font(.system(size: 13, weight: .semibold))
                Text(detail).font(.system(size: 12.5)).foregroundStyle(DeskTheme.textSecondary)
                    .fixedSize(horizontal: false, vertical: true)
                Button("Restart Desk") { MacSetupView.relaunch() }
                    .buttonStyle(.plain)
                    .font(DeskType.meta)
                    .foregroundStyle(DeskTheme.textPrimary)
                    .underline()
                    .padding(.top, 2)
            }
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .deskCard(padding: 12)
    }

    // MARK: Action

    @ViewBuilder private var bigButton: some View {
        switch state {
        case .unreachable:
            PanelButton(title: "Restart Desk", role: .primary) { MacSetupView.relaunch() }
        case .connected:
            if host.sessions.count > 1 {
                PanelButton(title: "Disconnect All", role: .destructive) {
                    host.sessions.forEach { $0.disconnect() }
                }
            }
        case .fixScreen:
            PanelButton(title: "Fix Screen Recording…", role: .primary) { ScreenStreamer.repairPermission() }
        case .fixAccess:
            PanelButton(title: "Fix Accessibility…", role: .primary) { MacPermissions.repair(.accessibility) }
        case .starting, .ready:
            EmptyView()
        }
    }

    // MARK: Menu

    private var menu: some View {
        VStack(spacing: 2) {
            HStack(spacing: 10) {
                Image(systemName: host.awakeMode == .off ? "moon.zzz" : "sun.max")
                    .font(.system(size: 13))
                    .foregroundStyle(DeskTheme.textSecondary)
                    .frame(width: 18)
                    .accessibilityHidden(true)
                Text("Keep awake").font(.system(size: 13))
                Spacer()
                Picker("Keep awake", selection: Binding(get: { host.awakeMode }, set: { host.setAwakeMode($0) })) {
                    ForEach([AwakeMode.off, .system, .systemAndDisplay, .lidClosed]) { Text($0.shortTitle).tag($0) }
                }
                .labelsHidden()
                .controlSize(.small)
                .fixedSize()
            }
            .padding(.horizontal, 10)
            .frame(height: 36)
            .help(host.awakeMode.detail)

            PanelMenuRow(title: "Open Desk", icon: "macwindow") { openMain() }
            if !installer.hasInstalled {
                PanelMenuRow(title: "Get Desk on iPhone…", icon: "iphone.gen3") { openMain() }
            }
            PanelMenuRow(title: "Settings…", icon: "gearshape", shortcut: ",") { showSettings() }
            PanelMenuRow(title: "Quit Desk", icon: "power", shortcut: "q") {
                // Don't leave the Mac unable to sleep once Desk is gone.
                KeepAwake.restoreOnQuit(host.awakeMode)
                NSApp.terminate(nil)
            }
        }
        .padding(6)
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

/// One 36pt row of the panel's menu: icon, title, and its ⌘ shortcut in mono on the right.
private struct PanelMenuRow: View {
    let title: String
    let icon: String
    var shortcut: Character? = nil
    let action: () -> Void
    @State private var hovering = false

    var body: some View {
        if let shortcut {
            button.keyboardShortcut(KeyEquivalent(shortcut), modifiers: .command)
        } else {
            button
        }
    }

    private var button: some View {
        Button(action: action) {
            HStack(spacing: 10) {
                Image(systemName: icon)
                    .font(.system(size: 13))
                    .foregroundStyle(DeskTheme.textSecondary)
                    .frame(width: 18)
                    .accessibilityHidden(true)
                Text(title).font(.system(size: 13)).foregroundStyle(DeskTheme.textPrimary)
                Spacer()
                if let shortcut {
                    Text("⌘" + String(shortcut).uppercased())
                        .font(DeskType.meta)
                        .foregroundStyle(DeskTheme.textTertiary)
                        .accessibilityHidden(true)
                }
            }
            .padding(.horizontal, 10)
            .frame(height: 36)
            .contentShape(Rectangle())
            .deskSelected(hovering, radius: 8)
        }
        .buttonStyle(.plain)
        .onHover { hovering = $0 }
    }
}

/// A live, slowly refreshed picture of what the iPhone sees, with a mono LIVE chip.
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
                    Rectangle().fill(DeskTheme.panel)
                        .overlay { ProgressView().controlSize(.small) }
                }
            }
            .frame(minHeight: height ?? 110, maxHeight: height ?? 170)
            .frame(maxWidth: .infinity)
            .clipped()
            HStack(spacing: 5) {
                DeskDot(DeskTheme.danger, size: 6)
                Text("LIVE").font(.system(size: 10, weight: .medium, design: .monospaced)).tracking(1)
            }
            .foregroundStyle(DeskTheme.textPrimary)
            .padding(.horizontal, 8).frame(height: 20)
            .background(Color.black.opacity(0.6), in: Capsule())
            .overlay(Capsule().strokeBorder(DeskTheme.hairlineStrong))
            .padding(8)
        }
        .clipShape(RoundedRectangle(cornerRadius: cornerRadius, style: .continuous))
        .overlay(RoundedRectangle(cornerRadius: cornerRadius, style: .continuous).strokeBorder(DeskTheme.hairlineStrong))
        .accessibilityElement(children: .ignore)
        .accessibilityLabel("What your iPhone sees")
    }
}

/// A connected iPhone: its dot, name, a mono "connected · 12 min", and an End button when given one.
struct ConnectedDeviceRow: View {
    @ObservedObject var session: HostSession
    var nameSize: CGFloat = 13
    var onEnd: (() -> Void)? = nil

    var body: some View {
        HStack(spacing: 10) {
            DeskDot(DeskTheme.dot(for: session.deviceName))
            VStack(alignment: .leading, spacing: 2) {
                Text(session.deviceName).font(.system(size: nameSize, weight: .medium))
                    .foregroundStyle(DeskTheme.textPrimary)
                    .lineLimit(1)
                TimelineView(.periodic(from: .now, by: 30)) { context in
                    Text(since(context.date)).font(DeskType.meta).foregroundStyle(DeskTheme.textTertiary)
                        .accessibilityLabel(spoken(context.date))
                }
            }
            .accessibilityElement(children: .combine)
            Spacer(minLength: 8)
            if let onEnd {
                Button("End", action: onEnd)
                    .buttonStyle(DeskMiniButtonStyle(.secondary, height: 26))
                    .accessibilityLabel("Disconnect \(session.deviceName)")
            }
        }
    }

    private func since(_ now: Date) -> String {
        guard let start = session.connectedAt else { return "connecting…" }
        let minutes = Int(now.timeIntervalSince(start) / 60)
        if minutes < 1 { return "connected · now" }
        if minutes < 60 { return "connected · \(minutes) min" }
        return "connected · \(minutes / 60) h \(minutes % 60) min"
    }

    private func spoken(_ now: Date) -> String {
        guard let start = session.connectedAt else { return "Connecting" }
        let minutes = Int(now.timeIntervalSince(start) / 60)
        if minutes < 1 { return "Connected just now" }
        if minutes < 60 { return "Connected for \(minutes) minutes" }
        return "Connected for \(minutes / 60) hours \(minutes % 60) minutes"
    }
}

/// The apps the iPhone sees, as on its app row: the one in front in color, the rest greyed, fading as you switch.
struct SharedAppsRow: View {
    @ObservedObject var session: HostSession

    var body: some View {
        if !session.sharedApps.isEmpty {
            // Centered when the apps fit; scrolls when they don't.
            GeometryReader { geo in
            ScrollView(.horizontal, showsIndicators: false) {
                HStack(spacing: 6) {
                    ForEach(session.sharedApps.prefix(10)) { app in
                        Button { MacSystem.activate(bundleID: app.bundleID) } label: {
                            VStack(spacing: 3) {
                                Group {
                                    if let png = app.iconPNG, let img = NSImage(data: png) {
                                        Image(nsImage: img).resizable().interpolation(.high)
                                    } else {
                                        Image(systemName: "app.fill").resizable().foregroundStyle(DeskTheme.textSecondary)
                                    }
                                }
                                .frame(width: 28, height: 28)
                                .activeAppIcon(app.isActive)
                                Circle().fill(DeskTheme.textPrimary.opacity(0.7)).frame(width: 4, height: 4)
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
                .frame(minWidth: geo.size.width)
            }
            .scrollBounceBehavior(.basedOnSize, axes: .horizontal)
            }
            .frame(height: 40)
        }
    }
}

/// The one wide action of a panel: a light capsule with dark text, or grey with red text to disconnect.
struct PanelButton: View {
    let title: String
    var role: DeskButtonStyle.Role = .primary
    let action: () -> Void

    var body: some View {
        Button(title, action: action)
            .buttonStyle(DeskMiniButtonStyle(role, fullWidth: true, height: 38))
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
