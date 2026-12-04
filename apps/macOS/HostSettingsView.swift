import SwiftUI
import AppKit

/// Desk ▸ Settings… (⌘,): the things you set once, kept out of the small main window.
struct HostSettingsView: View {
    var body: some View {
        TabView {
            GeneralSettings().tabItem { Label("General", systemImage: "gearshape") }
            DevicesSettings().tabItem { Label("iPhones", systemImage: "iphone") }
            ActivitySettings().tabItem { Label("Activity", systemImage: "list.bullet.rectangle") }
        }
        .frame(width: 480, height: 460)
    }
}

private struct GeneralSettings: View {
    @EnvironmentObject var host: HostController
    @ObservedObject private var installer = PhoneInstaller.shared

    var body: some View {
        Form {
            Section {
                Picker("Keep this Mac awake", selection: Binding(get: { host.awakeMode }, set: { host.setAwakeMode($0) })) {
                    ForEach(AwakeMode.allCases) { m in Text(m.menuTitle).tag(m) }
                }
                Text(host.awakeMode.detail).font(.caption).foregroundStyle(.secondary)
                Toggle("Start Desk when you log in", isOn: $host.startAtLogin)
            } header: { Text("This Mac") } footer: {
                Text("Your iPhone can only reach this Mac while it's awake and Desk is running.")
            }

            Section("Desk on iPhone") {
                Toggle("Renew and update it automatically", isOn: $installer.autoKeep)
                if installer.hasPassword {
                    LabeledContent("Apple ID", value: installer.appleID)
                }
            }

            Section {
                Toggle("Let Emma, Desk’s AI tech, run commands", isOn: $host.allowAICommands)
            } header: { Text("Emma, AI tech") } footer: {
                Text("Each command is approved on your iPhone first. Dangerous ones are always blocked.")
            }

            Section {
                Toggle("Find this Mac by Desk ID", isOn: $host.publishDeskID)
                LabeledContent("Desk ID", value: DeskID.format(host.deskID))
                LabeledContent("Port", value: String(host.port))
                LabeledContent("Addresses", value: host.addresses.isEmpty ? "No network" : host.addresses.joined(separator: ", "))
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
                        Button("Remove", role: .destructive) { host.forget(d) }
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
