import SwiftUI
import AppKit

/// Desk ▸ Settings… (⌘,): the things you set once, in a standard Mac Settings window
/// with General, iPhones and Activity tabs.
struct HostSettingsView: View {
    static let width: CGFloat = 520

    var body: some View {
        TabView {
            GeneralSettings()
                .frame(width: Self.width, height: 600)
                .tabItem { Label("General", systemImage: "gearshape") }
            DevicesSettings()
                .frame(width: Self.width, height: 400)
                .tabItem { Label("iPhones", systemImage: "iphone") }
            ActivitySettings()
                .frame(width: Self.width, height: 420)
                .tabItem { Label("Activity", systemImage: "clock.arrow.circlepath") }
        }
    }
}

private struct GeneralSettings: View {
    @EnvironmentObject var host: HostController
    @ObservedObject private var installer = PhoneInstaller.shared

    var body: some View {
        Form {
            Section {
                Picker("Keep awake", selection: Binding(get: { host.awakeMode }, set: { host.setAwakeMode($0) })) {
                    ForEach(AwakeMode.allCases) { m in Text(m.menuTitle).tag(m) }
                }
                Text(host.awakeMode.detail).font(.caption).foregroundStyle(.secondary)
                Toggle("Start Desk when you log in", isOn: $host.startAtLogin)
            } header: { Text("This Mac") } footer: {
                Text("Your iPhone can only reach this Mac while it's awake and Desk is running.")
            }

            Section("Desk on iPhone") {
                Toggle("Renew and update automatically", isOn: $installer.autoKeep)
                if installer.hasPassword {
                    LabeledContent("Apple ID", value: installer.appleID)
                }
            }

            Section {
                Toggle("Let Emma run commands", isOn: $host.allowAICommands)
            } header: { Text("Emma, AI tech") } footer: {
                Text("Each command is approved on your iPhone first. Dangerous ones are always blocked.")
            }

            Section {
                Toggle("Find this Mac by Desk ID", isOn: $host.publishDeskID)
                LabeledContent("Desk ID", value: DeskID.format(host.deskID))
                LabeledContent("Port", value: String(host.port))
                LabeledContent("Addresses") {
                    if host.addresses.isEmpty {
                        Text("No network")
                    } else {
                        VStack(alignment: .trailing, spacing: 2) {
                            ForEach(host.addresses, id: \.self) { address in
                                Text(address).textSelection(.enabled)
                            }
                        }
                    }
                }
                LabeledContent("Status", value: host.registryStatus)
                if let e = host.listenerError { Text(e).foregroundStyle(.red) }
            } header: { Text("Connection") } footer: {
                Text("Publishing lets your iPhone find this Mac from anywhere, for example over Tailscale.")
            }
        }
        .formStyle(.grouped)
        .textSelection(.enabled)
    }
}

private struct DevicesSettings: View {
    @EnvironmentObject var host: HostController
    @State private var pendingRemoval: TrustedDevice?

    var body: some View {
        Form {
            Section("Paired iPhones") {
                if host.trusted.isEmpty {
                    Text("None yet. Scan the code in Desk's window with your iPhone.").foregroundStyle(.secondary)
                }
                ForEach(host.trusted) { d in
                    HStack {
                        VStack(alignment: .leading, spacing: 2) {
                            Text(d.name)
                            Text("Paired \(d.pairedAt.formatted(date: .abbreviated, time: .omitted))" +
                                 (d.lastSeen.map { " · last used \($0.formatted(.relative(presentation: .named)))" } ?? ""))
                                .font(.caption).foregroundStyle(.secondary)
                        }
                        Spacer()
                        Button("Remove", role: .destructive) { pendingRemoval = d }
                    }
                }
            }

            Section {
                PermissionRow(title: "Screen Recording", detail: "Lets your iPhone see this Mac's screen.",
                              granted: host.screenPermission) { fix(.screen) }
                PermissionRow(title: "Accessibility", detail: "Lets your taps, trackpad and keys control this Mac.",
                              granted: host.accessibilityPermission) { fix(.accessibility) }
            } header: { Text("Permissions") } footer: {
                if !(host.screenPermission && host.accessibilityPermission) || !host.permissionsStartedOver.isEmpty {
                    VStack(alignment: .leading, spacing: 6) {
                        Text("Click Fix, turn on the switch next to Desk (or add it with +), then restart Desk.")
                        Button("Restart Desk") { MacSetupView.relaunch() }
                    }
                }
            }
        }
        .formStyle(.grouped)
        .confirmationDialog(pendingRemoval.map { "Remove \"\($0.name)\"?" } ?? "Remove iPhone?",
                            isPresented: Binding(get: { pendingRemoval != nil },
                                                 set: { if !$0 { pendingRemoval = nil } }),
                            titleVisibility: .visible,
                            presenting: pendingRemoval) { device in
            Button("Remove", role: .destructive) { host.forget(device) }
            Button("Cancel", role: .cancel) {}
        } message: { _ in
            Text("It will need to scan the code again to connect.")
        }
    }

    private func fix(_ p: DeskPermission) {
        MacPermissions.repair(p)
        if !host.permissionsStartedOver.contains(p) { host.permissionsStartedOver.append(p) }
    }
}

private struct ActivitySettings: View {
    @EnvironmentObject var host: HostController

    var body: some View {
        Group {
            if host.activity.isEmpty {
                ContentUnavailableView("No activity yet", systemImage: "list.bullet.rectangle",
                                       description: Text("Connections and Emma’s commands show up here."))
            } else {
                List(host.activity.prefix(100)) { a in
                    HStack(alignment: .top, spacing: 10) {
                        Image(systemName: a.ok ? "checkmark.circle" : "xmark.octagon")
                            .foregroundStyle(a.ok ? DeskTheme.success : DeskTheme.danger)
                        VStack(alignment: .leading, spacing: 2) {
                            Text("\(a.title) · \(a.device)").font(.body.weight(.medium))
                            if !a.detail.isEmpty {
                                Text(a.detail).font(.system(.caption, design: .monospaced))
                                    .foregroundStyle(.secondary).lineLimit(3).textSelection(.enabled)
                            }
                        }
                        Spacer()
                        Text(a.date.formatted(date: .omitted, time: .shortened)).font(.caption).foregroundStyle(.tertiary)
                    }
                    .padding(.vertical, 2)
                }
            }
        }
    }
}
