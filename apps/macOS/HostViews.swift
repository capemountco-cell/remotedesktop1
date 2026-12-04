import SwiftUI
import AppKit
import CoreImage.CIFilterBuiltins

/// Desk's window: small and fixed, like a utility. It answers one question: is my iPhone able to use this Mac?
/// Everything you set once lives in Settings, a sheet inside this window.
struct HostMainView: View {
    @EnvironmentObject var host: HostController
    @AppStorage("setupDone") private var setupDone = false

    static let size = CGSize(width: 360, height: 540)

    var body: some View {
        Group {
            if !setupDone && host.trusted.isEmpty {
                MacSetupView { setupDone = true }
            } else {
                CompactHome()
            }
        }
        .frame(width: Self.size.width, height: Self.size.height)
        .background(DeskTheme.background)
        .foregroundStyle(DeskTheme.textPrimary)
        .phoneCodeSheet()
        .sheet(isPresented: $host.showSettings) {
            HostSettingsView()
                .environmentObject(host)
                .preferredColorScheme(.dark)
        }
    }
}

/// What the big card shows, most urgent first.
enum HomeState: Equatable {
    case unreachable(String)
    case fixScreen
    case fixAccessibility
    case connected
    case pairing
    case ready
}

struct CompactHome: View {
    @EnvironmentObject var host: HostController
    @State private var pairingAnother = false

    private var state: HomeState {
        if let e = host.listenerError, !host.listening { return .unreachable(e) }
        if host.screenStalled || !host.screenPermission { return .fixScreen }
        if !host.accessibilityPermission { return .fixAccessibility }
        if !host.sessions.isEmpty { return .connected }
        if host.trusted.isEmpty || pairingAnother { return .pairing }
        return .ready
    }

    var body: some View {
        VStack(spacing: 12) {
            header
            hero
                .frame(maxWidth: .infinity, maxHeight: .infinity)
                .deskCard()
                .animation(.easeInOut(duration: 0.2), value: state)
            PhoneAppCard()
            AwakeRow()
            footer
        }
        .padding(.horizontal, 16)
        .padding(.top, 34)   // clears the window's traffic lights
        .padding(.bottom, 14)
        .onChange(of: host.trusted.count) { old, new in if new > old { pairingAnother = false } }
    }

    private var header: some View {
        HStack(spacing: 10) {
            Image(nsImage: NSApp.applicationIconImage).resizable().frame(width: 30, height: 30)
                .accessibilityHidden(true)
            Text("Desk").font(.system(size: 18, weight: .bold))
            Spacer()
            StatusPill(text: statusText, color: statusColor)
        }
    }

    private var statusText: String {
        switch state {
        case .unreachable: return "Not reachable"
        case .fixScreen, .fixAccessibility: return "Needs a fix"
        case .connected: return "Connected"
        case .pairing, .ready: return host.listening ? "Ready" : "Starting…"
        }
    }

    private var statusColor: Color {
        switch state {
        case .unreachable, .fixScreen, .fixAccessibility: return DeskTheme.warning
        case .connected: return DeskTheme.success
        case .pairing, .ready: return host.listening ? DeskTheme.success : DeskTheme.textTertiary
        }
    }

    @ViewBuilder private var hero: some View {
        switch state {
        case .unreachable(let error):
            ProblemHero(title: "Your iPhone can't reach this Mac",
                        detail: error, buttonTitle: "Restart Desk") { MacSetupView.relaunch() }
        case .fixScreen:
            ProblemHero(title: "Your iPhone can't see this screen",
                        detail: "macOS needs Screen Recording turned on again for Desk. This is normal after an update.",
                        buttonTitle: "Fix Screen Recording", permission: .screen)
        case .fixAccessibility:
            ProblemHero(title: "Your taps can't control this Mac",
                        detail: "macOS needs Accessibility turned on again for Desk. This is normal after an update.",
                        buttonTitle: "Fix Accessibility", permission: .accessibility)
        case .connected:
            ConnectedHero()
        case .pairing:
            PairingHero(canCancel: !host.trusted.isEmpty) { pairingAnother = false }
        case .ready:
            ReadyHero { pairingAnother = true }
        }
    }

    private var footer: some View {
        HStack {
            Button { host.showSettings = true } label: {
                Label("Settings", systemImage: "gearshape")
            }
            .buttonStyle(.borderless)
            Spacer()
            Text(host.addresses.first.map { "This Mac: \($0)" } ?? "No network")
                .font(.system(size: 11)).foregroundStyle(DeskTheme.textTertiary)
                .textSelection(.enabled)
        }
        .font(.system(size: 12))
    }
}

// MARK: Hero cards

private struct HeroIcon: View {
    let symbol: String
    let tint: Color
    var body: some View {
        Image(systemName: symbol)
            .font(.system(size: 30, weight: .semibold))
            .foregroundStyle(tint)
            .frame(width: 72, height: 72)
            .background(tint.opacity(0.14), in: Circle())
            .overlay(Circle().stroke(tint.opacity(0.35), lineWidth: 1.5))
            .accessibilityHidden(true)
    }
}

private struct ProblemHero: View {
    @EnvironmentObject var host: HostController
    let title: String
    let detail: String
    let buttonTitle: String
    var permission: DeskPermission? = nil
    var action: (() -> Void)? = nil
    @State private var asked = false

    init(title: String, detail: String, buttonTitle: String, permission: DeskPermission) {
        self.title = title; self.detail = detail; self.buttonTitle = buttonTitle; self.permission = permission
    }

    init(title: String, detail: String, buttonTitle: String, action: @escaping () -> Void) {
        self.title = title; self.detail = detail; self.buttonTitle = buttonTitle; self.action = action
    }

    var body: some View {
        VStack(spacing: 12) {
            Spacer(minLength: 0)
            HeroIcon(symbol: "exclamationmark.triangle.fill", tint: DeskTheme.warning)
            Text(title).font(.system(size: 17, weight: .semibold)).multilineTextAlignment(.center)
            Text(asked ? "Turn on the switch next to Desk. If Desk isn't listed, click + and choose it in Applications. Then restart Desk." : detail)
                .font(.system(size: 13)).foregroundStyle(DeskTheme.textSecondary)
                .multilineTextAlignment(.center).fixedSize(horizontal: false, vertical: true)
            Spacer(minLength: 0)
            Button {
                if let permission {
                    asked = true
                    MacPermissions.repair(permission)
                    if !host.permissionsStartedOver.contains(permission) { host.permissionsStartedOver.append(permission) }
                } else {
                    action?()
                }
            } label: {
                Text(buttonTitle).frame(maxWidth: .infinity)
            }
            .buttonStyle(.borderedProminent).controlSize(.large)
            if permission != nil {
                Button { MacSetupView.relaunch() } label: { Text("Restart Desk").frame(maxWidth: .infinity) }
                    .controlSize(.large)
            }
        }
    }
}

private struct ReadyHero: View {
    @EnvironmentObject var host: HostController
    let onPairAnother: () -> Void

    private var phoneName: String {
        host.trusted.max(by: { ($0.lastSeen ?? $0.pairedAt) < ($1.lastSeen ?? $1.pairedAt) })?.name ?? "your iPhone"
    }

    var body: some View {
        VStack(spacing: 12) {
            Spacer(minLength: 0)
            HeroIcon(symbol: "checkmark", tint: DeskTheme.success)
            Text("Ready when you are").font(.system(size: 19, weight: .semibold))
            Text("Open Desk on \(phoneName) and tap Connect. You can close this window; Desk keeps running in the menu bar.")
                .font(.system(size: 13)).foregroundStyle(DeskTheme.textSecondary)
                .multilineTextAlignment(.center).fixedSize(horizontal: false, vertical: true)
            Spacer(minLength: 0)
            Button("Pair another iPhone", action: onPairAnother).buttonStyle(.link)
        }
    }
}

private struct ConnectedHero: View {
    @EnvironmentObject var host: HostController
    var body: some View {
        VStack(spacing: 12) {
            Spacer(minLength: 0)
            HeroIcon(symbol: "iphone.radiowaves.left.and.right", tint: DeskTheme.success)
            ForEach(host.sessions) { s in ConnectedLine(session: s) }
            Spacer(minLength: 0)
            Button {
                host.sessions.forEach { $0.disconnect() }
            } label: {
                Text(host.sessions.count > 1 ? "Disconnect all" : "Disconnect").frame(maxWidth: .infinity)
            }
            .controlSize(.large)
        }
    }
}

private struct ConnectedLine: View {
    @ObservedObject var session: HostSession
    var body: some View {
        VStack(spacing: 3) {
            Text("\(session.deviceName) is connected").font(.system(size: 17, weight: .semibold))
                .multilineTextAlignment(.center)
            Text(session.connectedAt.map { "Since \($0.formatted(date: .omitted, time: .shortened))" } ?? "Securing the connection…")
                .font(.system(size: 13)).foregroundStyle(DeskTheme.textSecondary)
        }
    }
}

private struct PairingHero: View {
    @EnvironmentObject var host: HostController
    let canCancel: Bool
    let onCancel: () -> Void

    var body: some View {
        VStack(spacing: 10) {
            Text("Scan with Desk on your iPhone").font(.system(size: 15, weight: .semibold))
            QRCodeView(text: host.pairingPayload.url.absoluteString)
                .frame(width: 150, height: 150)
                .padding(10)
                .background(Color.white, in: RoundedRectangle(cornerRadius: 14, style: .continuous))
                .accessibilityLabel("Pairing code picture")
            if let until = host.pairingLockedUntil {
                Text("Too many wrong codes. Try again at \(until.formatted(date: .omitted, time: .shortened)).")
                    .font(.system(size: 12)).foregroundStyle(DeskTheme.warning).multilineTextAlignment(.center)
            } else {
                HStack(spacing: 18) {
                    codeColumn("Desk ID", DeskID.format(host.deskID), DeskTheme.textPrimary)
                    codeColumn("Code", PairCode.format(host.pairCode), DeskTheme.accent)
                    Button { host.rotateCode() } label: { Image(systemName: "arrow.clockwise") }
                        .buttonStyle(.borderless).help("New code")
                        .accessibilityLabel("New pairing code")
                }
            }
            if canCancel {
                Button("Done", action: onCancel).buttonStyle(.link).font(.system(size: 12))
            }
        }
    }

    private func codeColumn(_ label: String, _ value: String, _ color: Color) -> some View {
        VStack(spacing: 2) {
            Text(label).font(.system(size: 10, weight: .medium)).foregroundStyle(DeskTheme.textTertiary)
            Text(value).font(.system(size: 15, weight: .semibold, design: .monospaced)).foregroundStyle(color)
                .textSelection(.enabled)
        }
    }
}

/// One line: how hard Desk keeps the Mac awake.
struct AwakeRow: View {
    @EnvironmentObject var host: HostController
    var body: some View {
        HStack(spacing: 10) {
            Image(systemName: host.awakeMode == .off ? "moon.zzz" : "sun.max.fill")
                .font(.system(size: 15))
                .foregroundStyle(host.awakeMode == .off ? DeskTheme.textTertiary : DeskTheme.warning)
                .frame(width: 28)
            Text("Keep awake").font(.system(size: 13, weight: .medium))
            Spacer()
            Picker("Keep awake", selection: Binding(get: { host.awakeMode }, set: { host.setAwakeMode($0) })) {
                ForEach(AwakeMode.allCases) { m in Text(m.shortTitle).tag(m) }
            }
            .labelsHidden().fixedSize()
        }
        .padding(.horizontal, 12).padding(.vertical, 8)
        .background(DeskTheme.panel, in: RoundedRectangle(cornerRadius: DeskTheme.radiusSmall, style: .continuous))
        .help(host.awakeMode.detail)
    }
}

// MARK: Shared pieces

struct StatusPill: View {
    let text: String
    let color: Color
    var body: some View {
        HStack(spacing: 6) {
            Circle().fill(color).frame(width: 8, height: 8)
            Text(text).font(.system(size: 12, weight: .semibold))
        }
        .padding(.horizontal, 10).padding(.vertical, 5)
        .background(DeskTheme.panelRaised, in: Capsule())
        .accessibilityElement(children: .combine)
    }
}

struct QRCodeView: View {
    let text: String
    var body: some View {
        if let image = QRCodeView.make(text) {
            Image(nsImage: image).interpolation(.none).resizable()
        } else {
            Color.white
        }
    }

    static func make(_ text: String) -> NSImage? {
        let f = CIFilter.qrCodeGenerator()
        f.message = Data(text.utf8)
        f.correctionLevel = "M"
        guard let out = f.outputImage?.transformed(by: CGAffineTransform(scaleX: 10, y: 10)) else { return nil }
        let rep = NSCIImageRep(ciImage: out)
        let img = NSImage(size: rep.size)
        img.addRepresentation(rep)
        return img
    }
}

struct PermissionRow: View {
    let title: String
    let detail: String
    let granted: Bool
    let action: () -> Void

    var body: some View {
        HStack(spacing: 12) {
            Image(systemName: granted ? "checkmark.circle.fill" : "exclamationmark.circle.fill")
                .font(.system(size: 18))
                .foregroundStyle(granted ? DeskTheme.success : DeskTheme.warning)
            VStack(alignment: .leading, spacing: 2) {
                Text(title)
                Text(detail).font(.caption).foregroundStyle(.secondary)
            }
            Spacer()
            if !granted {
                Button("Fix…", action: action)
                    .help("Removes Desk's old entry and asks your Mac again")
            }
        }
    }
}
