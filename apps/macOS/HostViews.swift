import SwiftUI
import AppKit
import CoreImage.CIFilterBuiltins

struct HostMainView: View {
    @EnvironmentObject var host: HostController
    @AppStorage("setupDone") private var setupDone = false

    var body: some View {
        Group {
            if !setupDone && host.trusted.isEmpty {
                MacSetupView { setupDone = true }
            } else {
                dashboard
            }
        }
        .phoneCodeSheet()
    }

    private var dashboard: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 14) {
                header
                if host.screenStalled || !host.screenPermission { ScreenFixCard() }
                PairingCard()
                PhoneAppCard()
                PermissionsCard()
                if !host.sessions.isEmpty { ConnectedCard() }
                TrustedCard()
                SettingsCard()
                ActivityCard()
                footer
            }
            .padding(20)
        }
        .background(DeskTheme.background)
        .foregroundStyle(DeskTheme.textPrimary)
    }

    private var header: some View {
        HStack(spacing: 12) {
            Image(nsImage: NSApp.applicationIconImage)
                .resizable().frame(width: 44, height: 44)
            VStack(alignment: .leading, spacing: 2) {
                Text("Desk").font(.system(size: 22, weight: .bold))
                Text("Your Mac, in your hands").font(.system(size: 13)).foregroundStyle(DeskTheme.textSecondary)
            }
            Spacer()
            StatusPill(text: statusText, color: statusColor)
        }
        .padding(.top, 18)
    }

    private var statusText: String {
        if !host.listening { return host.listenerError == nil ? "Starting…" : "Not reachable" }
        if !host.sessions.isEmpty { return "Connected" }
        return "Ready"
    }

    private var statusColor: Color {
        if !host.listening { return DeskTheme.warning }
        return host.sessions.isEmpty ? DeskTheme.success : DeskTheme.accent
    }

    private var footer: some View {
        VStack(alignment: .leading, spacing: 4) {
            Text("Listening on port \(host.port) · \(host.addresses.isEmpty ? "no network" : host.addresses.joined(separator: ", "))")
            Text(host.registryStatus)
            if let e = host.listenerError { Text(e).foregroundStyle(DeskTheme.danger) }
        }
        .font(.system(size: 11))
        .foregroundStyle(DeskTheme.textTertiary)
        .textSelection(.enabled)
    }
}

struct StatusPill: View {
    let text: String
    let color: Color
    var body: some View {
        HStack(spacing: 6) {
            Circle().fill(color).frame(width: 8, height: 8)
            Text(text).font(.system(size: 12, weight: .semibold))
        }
        .padding(.horizontal, 12).padding(.vertical, 7)
        .background(DeskTheme.panelRaised, in: Capsule())
    }
}

struct CardTitle: View {
    let title: String
    let systemImage: String
    var body: some View {
        Label(title, systemImage: systemImage)
            .font(.system(size: 13, weight: .semibold))
            .foregroundStyle(DeskTheme.textSecondary)
    }
}

struct PairingCard: View {
    @EnvironmentObject var host: HostController

    var body: some View {
        HStack(alignment: .top, spacing: 18) {
            VStack(alignment: .leading, spacing: 14) {
                CardTitle(title: "Pair your iPhone", systemImage: "qrcode.viewfinder")
                VStack(alignment: .leading, spacing: 4) {
                    Text("Desk ID").font(.system(size: 12)).foregroundStyle(DeskTheme.textTertiary)
                    Text(DeskID.format(host.deskID))
                        .font(.system(size: 26, weight: .semibold, design: .monospaced))
                        .textSelection(.enabled)
                }
                VStack(alignment: .leading, spacing: 4) {
                    Text("Pairing code").font(.system(size: 12)).foregroundStyle(DeskTheme.textTertiary)
                    HStack(spacing: 8) {
                        Text(PairCode.format(host.pairCode))
                            .font(.system(size: 26, weight: .semibold, design: .monospaced))
                            .foregroundStyle(DeskTheme.accent)
                        Button { host.rotateCode() } label: { Image(systemName: "arrow.clockwise") }
                            .buttonStyle(.borderless)
                            .help("New code")
                    }
                }
                if let until = host.pairingLockedUntil {
                    Text("Too many wrong codes. Pairing resumes at \(until.formatted(date: .omitted, time: .shortened)).")
                        .font(.system(size: 12)).foregroundStyle(DeskTheme.warning)
                } else {
                    Text("Open Desk on your iPhone and scan this code, or tap \"Add a Mac\" and enter the Desk ID and pairing code.")
                        .font(.system(size: 12)).foregroundStyle(DeskTheme.textSecondary)
                        .fixedSize(horizontal: false, vertical: true)
                }
            }
            Spacer(minLength: 0)
            QRCodeView(text: host.pairingPayload.url.absoluteString)
                .frame(width: 150, height: 150)
                .padding(10)
                .background(Color.white, in: RoundedRectangle(cornerRadius: 14, style: .continuous))
        }
        .deskCard()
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

struct PermissionsCard: View {
    @EnvironmentObject var host: HostController

    var body: some View {
        VStack(alignment: .leading, spacing: 12) {
            CardTitle(title: "Permissions", systemImage: "lock.shield")
            PermissionRow(title: "Screen Recording", detail: "Lets your iPhone see this Mac's screen.",
                          granted: host.screenPermission) { fix(.screen) }
            PermissionRow(title: "Accessibility", detail: "Lets your taps, trackpad and keys control this Mac.",
                          granted: host.accessibilityPermission) { fix(.accessibility) }
            if !(host.screenPermission && host.accessibilityPermission) || !host.permissionsStartedOver.isEmpty {
                PermissionSteps(restartNeeded: !host.permissionsStartedOver.isEmpty)
            }
        }
        .deskCard()
    }

    private func fix(_ p: DeskPermission) {
        MacPermissions.repair(p)
        if !host.permissionsStartedOver.contains(p) { host.permissionsStartedOver.append(p) }
    }
}

/// The same steps that work by hand, spelled out next to the buttons.
struct PermissionSteps: View {
    let restartNeeded: Bool

    var body: some View {
        VStack(alignment: .leading, spacing: 6) {
            Text("1. Click Fix. Desk removes its old entry so your Mac asks again.")
            Text("2. In System Settings, turn on the switch next to Desk. If Desk isn't listed, click + and choose Desk in Applications.")
            Text("3. Click Restart Desk.")
            Group {
                if restartNeeded {
                    Button("Restart Desk") { MacSetupView.relaunch() }.buttonStyle(.borderedProminent)
                } else {
                    Button("Restart Desk") { MacSetupView.relaunch() }
                }
            }
            .controlSize(.large).padding(.top, 4)
        }
        .font(.system(size: 12)).foregroundStyle(DeskTheme.textSecondary)
        .fixedSize(horizontal: false, vertical: true)
        .padding(12)
        .frame(maxWidth: .infinity, alignment: .leading)
        .background(DeskTheme.panelRaised, in: RoundedRectangle(cornerRadius: DeskTheme.radiusSmall, style: .continuous))
    }
}

/// Shown when the iPhone can't see this screen: macOS often needs Screen Recording turned on again after Desk updates.
struct ScreenFixCard: View {
    @EnvironmentObject var host: HostController
    @State private var asked = false

    var body: some View {
        VStack(alignment: .leading, spacing: 10) {
            Label("Your iPhone can't see this screen", systemImage: "exclamationmark.triangle.fill")
                .font(.system(size: 15, weight: .semibold)).foregroundStyle(DeskTheme.warning)
            Text(asked
                 ? "In the window that opened, turn on the switch next to Desk (if Desk isn't listed, click + and choose Desk in Applications). Then click Restart Desk."
                 : "This often happens after Desk is updated: macOS shows Screen Recording as on, but it no longer applies. Click Fix and macOS will ask again.")
                .font(.system(size: 13)).foregroundStyle(DeskTheme.textSecondary)
                .fixedSize(horizontal: false, vertical: true)
            HStack {
                Button("Fix Screen Recording") {
                    asked = true
                    MacPermissions.repair(.screen)
                    if !host.permissionsStartedOver.contains(.screen) { host.permissionsStartedOver.append(.screen) }
                }
                    .buttonStyle(.borderedProminent).controlSize(.large)
                Button("Restart Desk") { MacSetupView.relaunch() }.controlSize(.large)
            }
        }
        .deskCard()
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
                .font(.system(size: 20))
                .foregroundStyle(granted ? DeskTheme.success : DeskTheme.warning)
            VStack(alignment: .leading, spacing: 2) {
                Text(title).font(.system(size: 14, weight: .medium))
                Text(detail).font(.system(size: 12)).foregroundStyle(DeskTheme.textSecondary)
            }
            Spacer()
            if !granted {
                Button("Fix…", action: action).controlSize(.large)
                    .help("Removes Desk's old entry and asks your Mac again")
            }
        }
    }
}

struct ConnectedCard: View {
    @EnvironmentObject var host: HostController
    var body: some View {
        VStack(alignment: .leading, spacing: 12) {
            CardTitle(title: "Connected now", systemImage: "iphone.radiowaves.left.and.right")
            ForEach(host.sessions) { s in SessionRow(session: s) }
        }
        .deskCard()
    }
}

struct SessionRow: View {
    @ObservedObject var session: HostSession
    var body: some View {
        HStack {
            Image(systemName: "iphone").font(.system(size: 18)).foregroundStyle(DeskTheme.accent)
            VStack(alignment: .leading, spacing: 2) {
                Text(session.deviceName).font(.system(size: 14, weight: .medium))
                Text(session.connectedAt.map { "Since \($0.formatted(date: .omitted, time: .shortened)) · \(session.framesSent) frames" } ?? "Securing connection…")
                    .font(.system(size: 12)).foregroundStyle(DeskTheme.textSecondary)
            }
            Spacer()
            Button("Disconnect") { session.disconnect() }
        }
    }
}

struct TrustedCard: View {
    @EnvironmentObject var host: HostController
    var body: some View {
        VStack(alignment: .leading, spacing: 12) {
            CardTitle(title: "Trusted iPhones", systemImage: "checkmark.shield")
            if host.trusted.isEmpty {
                Text("No iPhones yet. Pair one with the code above.")
                    .font(.system(size: 13)).foregroundStyle(DeskTheme.textSecondary)
            }
            ForEach(host.trusted) { d in
                HStack {
                    VStack(alignment: .leading, spacing: 2) {
                        Text(d.name).font(.system(size: 14, weight: .medium))
                        Text("Paired \(d.pairedAt.formatted(date: .abbreviated, time: .omitted))" +
                             (d.lastSeen.map { " · last used \($0.formatted(.relative(presentation: .named)))" } ?? ""))
                            .font(.system(size: 12)).foregroundStyle(DeskTheme.textSecondary)
                    }
                    Spacer()
                    Button("Remove", role: .destructive) { host.forget(d) }
                }
            }
        }
        .deskCard()
    }
}

struct SettingsCard: View {
    @EnvironmentObject var host: HostController
    var body: some View {
        VStack(alignment: .leading, spacing: 12) {
            CardTitle(title: "Settings", systemImage: "gearshape")
            Toggle(isOn: $host.allowAICommands) {
                VStack(alignment: .leading, spacing: 2) {
                    Text("Let Geek Squad run commands").font(.system(size: 14))
                    Text("Each command is approved on your iPhone first. Dangerous ones are always blocked.")
                        .font(.system(size: 12)).foregroundStyle(DeskTheme.textSecondary)
                }
            }
            VStack(alignment: .leading, spacing: 6) {
                Picker(selection: Binding(get: { host.awakeMode }, set: { host.setAwakeMode($0) })) {
                    ForEach(AwakeMode.allCases) { m in Text(m.menuTitle).tag(m) }
                } label: {
                    Text("Keep this Mac awake").font(.system(size: 14))
                }
                Text(host.awakeMode.detail).font(.system(size: 12)).foregroundStyle(DeskTheme.textSecondary)
            }
            Toggle(isOn: $host.startAtLogin) {
                VStack(alignment: .leading, spacing: 2) {
                    Text("Start Desk at login").font(.system(size: 14))
                    Text("So your iPhone can reach this Mac after a restart.")
                        .font(.system(size: 12)).foregroundStyle(DeskTheme.textSecondary)
                }
            }
            Toggle(isOn: $host.publishDeskID) {
                VStack(alignment: .leading, spacing: 2) {
                    Text("Find this Mac by Desk ID").font(.system(size: 14))
                    Text("Publishes this Mac's addresses so your iPhone can find it from anywhere (with Tailscale).")
                        .font(.system(size: 12)).foregroundStyle(DeskTheme.textSecondary)
                }
            }
        }
        .toggleStyle(.switch)
        .deskCard()
    }
}

struct ActivityCard: View {
    @EnvironmentObject var host: HostController
    var body: some View {
        VStack(alignment: .leading, spacing: 10) {
            CardTitle(title: "Activity", systemImage: "list.bullet.rectangle")
            if host.activity.isEmpty {
                Text("Connections and Geek Squad commands show up here.")
                    .font(.system(size: 13)).foregroundStyle(DeskTheme.textSecondary)
            }
            ForEach(host.activity.prefix(30)) { a in
                HStack(alignment: .top, spacing: 10) {
                    Image(systemName: a.ok ? "checkmark.circle" : "xmark.octagon")
                        .foregroundStyle(a.ok ? DeskTheme.success : DeskTheme.danger)
                    VStack(alignment: .leading, spacing: 2) {
                        Text("\(a.title) · \(a.device)").font(.system(size: 13, weight: .medium))
                        if !a.detail.isEmpty {
                            Text(a.detail).font(.system(size: 11, design: .monospaced))
                                .foregroundStyle(DeskTheme.textSecondary).lineLimit(3).textSelection(.enabled)
                        }
                    }
                    Spacer()
                    Text(a.date.formatted(date: .omitted, time: .shortened))
                        .font(.system(size: 11)).foregroundStyle(DeskTheme.textTertiary)
                }
            }
        }
        .deskCard()
    }
}
