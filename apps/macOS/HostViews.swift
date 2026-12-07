import SwiftUI
import AppKit
import CoreImage.CIFilterBuiltins

/// Desk's window: small and fixed, like a utility. It answers one question: is my iPhone able to use this Mac?
/// Everything you set once lives in Desk ▸ Settings… (⌘,), a window of its own.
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
    @Environment(\.openSettings) private var openSettings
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
                .deskCard(padding: state == .connected ? 12 : 16)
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
            Image(nsImage: NSApp.applicationIconImage).resizable().frame(width: 28, height: 28)
                .accessibilityHidden(true)
            Text("Desk").font(.system(size: 17, weight: .semibold)).foregroundStyle(DeskTheme.textPrimary)
            Spacer()
            StatusPill(text: statusText, color: statusColor)
        }
    }

    private var statusText: String {
        switch state {
        case .unreachable: return "Can't Be Reached"
        case .fixScreen, .fixAccessibility: return "Needs a Fix"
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
                        buttonTitle: "Fix Screen Recording…", permission: .screen)
        case .fixAccessibility:
            ProblemHero(title: "Your taps can't control this Mac",
                        detail: "macOS needs Accessibility turned on again for Desk. This is normal after an update.",
                        buttonTitle: "Fix Accessibility…", permission: .accessibility)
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
            Button {
                NSApp.activate(ignoringOtherApps: true)
                openSettings()
            } label: {
                Label("Settings…", systemImage: "gearshape")
                    .foregroundStyle(DeskTheme.textSecondary)
            }
            .buttonStyle(.plain)
            .font(.system(size: 12))
            Spacer()
            Text(host.addresses.first ?? "no network")
                .font(DeskType.label).foregroundStyle(DeskTheme.textTertiary)
                .textSelection(.enabled)
                .accessibilityLabel(host.addresses.first.map { "This Mac: \($0)" } ?? "No network")
        }
    }
}

// MARK: Hero cards

private struct HeroIcon: View {
    let symbol: String
    let tint: Color
    var body: some View {
        Image(systemName: symbol)
            .font(.system(size: 24, weight: .semibold))
            .foregroundStyle(tint)
            .frame(width: 56, height: 56)   // leaves room for the titles in the fixed window
            .background(DeskTheme.panelRaised, in: Circle())
            .overlay(Circle().strokeBorder(DeskTheme.hairlineStrong))
            .shadow(color: tint.opacity(0.25), radius: 10)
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
            DeskHeroTitle(title)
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
                Text(buttonTitle)
            }
            .buttonStyle(DeskMiniButtonStyle(.primary, fullWidth: true, height: 36))
            if permission != nil {
                Button { MacSetupView.relaunch() } label: { Text("Restart Desk") }
                    .buttonStyle(DeskMiniButtonStyle(.secondary, fullWidth: true, height: 36))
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
            DeskHeroTitle("Ready when you are")
            Text("On \(phoneName), open Desk and tap **Connect**. You can close this window; Desk keeps running in the menu bar.")
                .font(.system(size: 13)).foregroundStyle(DeskTheme.textSecondary)
                .multilineTextAlignment(.center).fixedSize(horizontal: false, vertical: true)
            Spacer(minLength: 0)
            Button("Pair another iPhone", action: onPairAnother)
                .buttonStyle(DeskMiniButtonStyle(.secondary))
        }
    }
}

/// What the iPhone sees, who is connected, and the apps it can switch between.
private struct ConnectedHero: View {
    @EnvironmentObject var host: HostController
    @StateObject private var preview = ScreenPreview()

    var body: some View {
        VStack(alignment: .leading, spacing: 10) {
            // Takes the room left over: up to 170pt, less when the apps row needs the space.
            LiveScreenPicture(preview: preview, height: nil, cornerRadius: DeskTheme.radiusSmall)
            VStack(alignment: .leading, spacing: 8) {
                ForEach(host.sessions) { session in
                    ConnectedDeviceRow(session: session, nameSize: 15) { session.disconnect() }
                    SharedAppsRow(session: session)
                }
            }
            .frame(maxWidth: .infinity, alignment: .leading)
            .layoutPriority(1)
            if host.sessions.count > 1 {
                PanelButton(title: "Disconnect All", role: .destructive) {
                    host.sessions.forEach { $0.disconnect() }
                }
            }
        }
        .onAppear { preview.watching = true }
        .onDisappear { preview.watching = false }
    }
}

private struct PairingHero: View {
    @EnvironmentObject var host: HostController
    let canCancel: Bool
    let onCancel: () -> Void

    var body: some View {
        VStack(spacing: 8) {
            DeskHeroTitle("Pair your iPhone")
                .frame(maxWidth: .infinity)
                .overlay(alignment: .trailing) {
                    if canCancel {
                        Button("Done", action: onCancel).buttonStyle(DeskMiniButtonStyle(.secondary, height: 26))
                    }
                }
            Text("On your iPhone, open Desk, tap **+** and scan this code.")
                .font(.system(size: 13)).foregroundStyle(DeskTheme.textSecondary)
                .multilineTextAlignment(.center).fixedSize(horizontal: false, vertical: true)
            QRCodeView(text: host.pairingPayload.url.absoluteString)
                .frame(width: 116, height: 116)
                .padding(9)   // about 8% of the code's size
                .background(Color.white, in: RoundedRectangle(cornerRadius: DeskTheme.radius, style: .continuous))
                .accessibilityLabel("Pairing code picture")
            if let until = host.pairingLockedUntil {
                Text("Too many wrong codes. Try again at \(until.formatted(date: .omitted, time: .shortened)).")
                    .font(.system(size: 12)).foregroundStyle(DeskTheme.warning).multilineTextAlignment(.center)
            } else {
                HStack(spacing: 18) {
                    codeColumn("Desk ID", DeskID.format(host.deskID), DeskTheme.textSecondary)
                    codeColumn("Code", PairCode.format(host.pairCode), DeskTheme.textPrimary)
                    Button { host.rotateCode() } label: {
                        Image(systemName: "arrow.clockwise").foregroundStyle(DeskTheme.textSecondary)
                    }
                        .buttonStyle(.plain).help("New code")
                        .accessibilityLabel("New pairing code")
                }
            }
        }
    }

    private func codeColumn(_ label: String, _ value: String, _ color: Color) -> some View {
        VStack(spacing: 2) {
            Text(label).font(DeskType.label).foregroundStyle(DeskTheme.textTertiary)
            Text(value).font(.system(size: 15, weight: .medium, design: .monospaced)).tracking(1).foregroundStyle(color)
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
            Text("Keep awake").font(.system(size: 13, weight: .medium)).foregroundStyle(DeskTheme.textPrimary)
            Spacer()
            Picker("Keep awake", selection: Binding(get: { host.awakeMode }, set: { host.setAwakeMode($0) })) {
                ForEach(AwakeMode.allCases) { m in Text(m.shortTitle).tag(m) }
            }
            .labelsHidden().fixedSize()
        }
        .padding(.horizontal, 12).padding(.vertical, 8)
        .background(DeskTheme.panel, in: RoundedRectangle(cornerRadius: 12, style: .continuous))
        .overlay(RoundedRectangle(cornerRadius: 12, style: .continuous).strokeBorder(DeskTheme.hairline))
        .help(host.awakeMode.detail)
    }
}

// MARK: Shared pieces

struct StatusPill: View {
    let text: String
    let color: Color
    var body: some View {
        HStack(spacing: 6) {
            DeskDot(color, size: 7)
            Text(text.lowercased()).font(DeskType.label).foregroundStyle(color)
        }
        .padding(.horizontal, 10).padding(.vertical, 5)
        .background(DeskTheme.panelRaised, in: Capsule())
        .overlay(Capsule().strokeBorder(DeskTheme.hairlineStrong))
        .accessibilityElement(children: .ignore)
        .accessibilityLabel(text)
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
            DeskDot(granted ? DeskTheme.success : DeskTheme.warning, size: 8)
            VStack(alignment: .leading, spacing: 3) {
                Text(title).font(.system(size: 14)).foregroundStyle(DeskTheme.textPrimary)
                Text(detail).font(.system(size: 12.5)).foregroundStyle(DeskTheme.textSecondary)
                    .fixedSize(horizontal: false, vertical: true)
            }
            Spacer(minLength: 12)
            if granted {
                Text("on").font(DeskType.meta).foregroundStyle(DeskTheme.success)
            } else {
                Button("Fix…", action: action)
                    .buttonStyle(DeskMiniButtonStyle(.primary))
                    .help("Removes Desk's old entry and asks your Mac again")
            }
        }
        .padding(.vertical, 10)
        .accessibilityElement(children: .contain)
        .accessibilityValue(granted ? "On" : "Off")
    }
}

/// A light title for the small fixed windows: the display look, sized to fit 360pt.
struct DeskHeroTitle: View {
    let text: String
    init(_ text: String) { self.text = text }
    var body: some View {
        Text(text)
            .font(.system(size: 24, weight: .light))
            .tracking(-0.4)
            .foregroundStyle(DeskTheme.textPrimary)
            .multilineTextAlignment(.center)
            .fixedSize(horizontal: false, vertical: true)
            .accessibilityAddTraits(.isHeader)
    }
}

/// A 1pt divider in Desk's hairline color.
struct DeskHairline: View {
    var body: some View {
        Rectangle().fill(DeskTheme.hairline).frame(height: 1).accessibilityHidden(true)
    }
}

/// A compact capsule button for the Mac's rows and panels, in the same roles as `DeskButtonStyle`:
/// primary is light with dark text, secondary raised grey with a light edge, destructive grey with red text.
struct DeskMiniButtonStyle: ButtonStyle {
    var role: DeskButtonStyle.Role
    var fullWidth: Bool
    var height: CGFloat
    @Environment(\.isEnabled) private var isEnabled

    init(_ role: DeskButtonStyle.Role = .secondary, fullWidth: Bool = false, height: CGFloat = 28) {
        self.role = role
        self.fullWidth = fullWidth
        self.height = height
    }

    func makeBody(configuration: Configuration) -> some View {
        configuration.label
            .font(.system(size: height >= 34 ? 14 : 12.5, weight: .semibold))
            .foregroundStyle(foreground)
            .lineLimit(1)
            .padding(.horizontal, height >= 34 ? 16 : 12)
            .frame(maxWidth: fullWidth ? .infinity : nil, minHeight: height)
            .background(role == .primary ? DeskTheme.textPrimary : DeskTheme.panelRaised, in: Capsule())
            .overlay(Capsule().strokeBorder(role == .primary ? Color.clear : DeskTheme.hairlineStrong))
            .contentShape(Capsule())
            .opacity(isEnabled ? (configuration.isPressed ? 0.8 : 1) : 0.45)
    }

    private var foreground: Color {
        switch role {
        case .primary: return DeskTheme.background
        case .secondary: return DeskTheme.textPrimary
        case .destructive: return DeskTheme.danger
        }
    }
}
