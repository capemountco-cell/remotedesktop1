import SwiftUI
import AppKit

/// Desk ▸ Settings… (⌘,): the things you set once, as a graphite dashboard with a sidebar of
/// sections (Overview, iPhones, Emma, Connection, Permissions, Activity) and the paired iPhones.
struct HostSettingsView: View {
    @EnvironmentObject var host: HostController
    @ObservedObject private var installer = PhoneInstaller.shared
    @State private var selection: SettingsSection = .overview
    @State private var search = ""
    @FocusState private var searchFocused: Bool
    @State private var pendingRemoval: TrustedDevice?

    static let sidebarWidth: CGFloat = 250

    var body: some View {
        HStack(spacing: 0) {
            sidebar
                .frame(width: Self.sidebarWidth)
                .frame(maxHeight: .infinity)
                .background(DeskTheme.sidebar)
                .overlay(alignment: .trailing) {
                    Rectangle().fill(DeskTheme.hairline).frame(width: 1).accessibilityHidden(true)
                }
            ScrollView {
                VStack(alignment: .leading, spacing: 20) {
                    contentHeader
                    sectionContent
                }
                .padding(.horizontal, 36)
                .padding(.vertical, 28)
                .frame(maxWidth: .infinity, alignment: .leading)
            }
            .frame(maxWidth: .infinity, maxHeight: .infinity)
            .background(DeskTheme.background)
        }
        .frame(minWidth: 900, idealWidth: 960, minHeight: 600, idealHeight: 660)
        .background(DeskTheme.background.ignoresSafeArea())
        .foregroundStyle(DeskTheme.textPrimary)
        .textSelection(.enabled)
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

    // MARK: Derived values (all from HostController)

    private var missingPermissions: Int {
        (host.screenPermission ? 0 : 1) + (host.accessibilityPermission ? 0 : 1)
    }

    /// Emma's commands this run: the ones she ran and the ones Desk blocked.
    private var emmaEntries: [ActivityEntry] {
        host.activity.filter { $0.title.hasPrefix("Ran command") || $0.title.hasPrefix("Blocked command") }
    }

    private var statusWord: String {
        if host.listenerError != nil && !host.listening { return "can't be reached" }
        if host.screenStalled || missingPermissions > 0 { return "needs a fix" }
        if !host.sessions.isEmpty { return "connected" }
        if !host.listening { return "starting" }
        return "ready"
    }

    private func isLive(_ device: TrustedDevice) -> Bool {
        host.sessions.contains { $0.deviceID == device.id && $0.connectedAt != nil }
    }

    private func shortAgo(_ date: Date?) -> String {
        guard let date else { return "—" }
        let s = max(0, Int(Date().timeIntervalSince(date)))
        if s < 60 { return "now" }
        if s < 3600 { return "\(s / 60)m" }
        if s < 86_400 { return "\(s / 3600)h" }
        return "\(s / 86_400)d"
    }

    private func count(for section: SettingsSection) -> String? {
        switch section {
        case .overview, .connection: return nil
        case .iphones: return String(host.trusted.count)
        case .emma: return String(emmaEntries.count)
        case .permissions: return missingPermissions > 0 ? String(missingPermissions) : nil
        case .activity: return String(host.activity.count)
        }
    }

    private var visibleSections: [SettingsSection] {
        let q = search.trimmingCharacters(in: .whitespaces)
        guard !q.isEmpty else { return SettingsSection.allCases }
        return SettingsSection.allCases.filter { $0.title.localizedCaseInsensitiveContains(q) }
    }

    private var visibleDevices: [TrustedDevice] {
        let q = search.trimmingCharacters(in: .whitespaces)
        guard !q.isEmpty else { return host.trusted }
        return host.trusted.filter { $0.name.localizedCaseInsensitiveContains(q) }
    }

    // MARK: Sidebar

    private var sidebar: some View {
        VStack(alignment: .leading, spacing: 14) {
            HStack(spacing: 10) {
                Image(nsImage: NSApp.applicationIconImage).resizable().frame(width: 26, height: 26)
                    .accessibilityHidden(true)
                Text("Desk").font(.system(size: 16, weight: .semibold))
                Spacer()
            }
            .padding(.top, 8)

            searchField

            DeskHairline()

            ScrollView {
                VStack(alignment: .leading, spacing: 4) {
                    if !visibleSections.isEmpty {
                        DeskSectionLabel("Settings").padding(.horizontal, 10).padding(.bottom, 4)
                        ForEach(visibleSections) { section in
                            sidebarRow(section)
                        }
                    }
                    if !visibleDevices.isEmpty {
                        DeskHairline().padding(.vertical, 10)
                        DeskSectionLabel("iPhones").padding(.horizontal, 10).padding(.bottom, 4)
                        ForEach(visibleDevices) { device in
                            deviceRow(device)
                        }
                    }
                    if visibleSections.isEmpty && visibleDevices.isEmpty {
                        Text("No matches").font(DeskType.meta).foregroundStyle(DeskTheme.textTertiary)
                            .padding(.horizontal, 10)
                    }
                }
            }
            .scrollIndicators(.never)
        }
        .padding(.horizontal, 14)
        .padding(.vertical, 14)
    }

    private var searchField: some View {
        HStack(spacing: 8) {
            Image(systemName: "magnifyingglass")
                .font(.system(size: 12))
                .foregroundStyle(DeskTheme.textTertiary)
                .accessibilityHidden(true)
            TextField("Search", text: $search)
                .textFieldStyle(.plain)
                .font(.system(size: 13))
                .focused($searchFocused)
                .onExitCommand { search = ""; searchFocused = false }
            DeskKeycap("⌘").accessibilityHidden(true)
            DeskKeycap("K").accessibilityHidden(true)
        }
        .padding(.leading, 10)
        .padding(.trailing, 6)
        .frame(height: 36)
        .background(DeskTheme.panel, in: RoundedRectangle(cornerRadius: 10, style: .continuous))
        .overlay(RoundedRectangle(cornerRadius: 10, style: .continuous).strokeBorder(DeskTheme.hairline))
        .background {
            // ⌘K puts the cursor in the search field.
            Button("Search Settings") { searchFocused = true }
                .keyboardShortcut("k", modifiers: .command)
                .opacity(0)
                .frame(width: 0, height: 0)
                .accessibilityHidden(true)
        }
    }

    private func sidebarRow(_ section: SettingsSection) -> some View {
        let on = selection == section
        return Button { selection = section } label: {
            HStack(spacing: 10) {
                Image(systemName: section.icon)
                    .font(.system(size: 13))
                    .frame(width: 18)
                    .foregroundStyle(on ? DeskTheme.textPrimary : DeskTheme.textSecondary)
                    .accessibilityHidden(true)
                Text(section.title)
                    .font(.system(size: 13.5, weight: on ? .medium : .regular))
                    .foregroundStyle(on ? DeskTheme.textPrimary : DeskTheme.textSecondary)
                Spacer(minLength: 4)
                if let c = count(for: section) {
                    Text(c).font(DeskType.meta).foregroundStyle(DeskTheme.textTertiary)
                }
            }
            .padding(.horizontal, 10)
            .frame(height: 40)
            .contentShape(Rectangle())
            .deskSelected(on)
        }
        .buttonStyle(.plain)
        .accessibilityAddTraits(on ? .isSelected : [])
    }

    private func deviceRow(_ device: TrustedDevice) -> some View {
        let live = isLive(device)
        return Button { selection = .iphones } label: {
            HStack(spacing: 10) {
                // An iPhone outline, not a coloured dot: "live" is the row's one status indicator.
                Image(systemName: "iphone")
                    .font(.system(size: 12))
                    .foregroundStyle(DeskTheme.textSecondary)
                    .frame(width: 18)
                    .accessibilityHidden(true)
                Text(device.name)
                    .font(.system(size: 13.5))
                    .foregroundStyle(DeskTheme.textSecondary)
                    .lineLimit(1)
                Spacer(minLength: 4)
                Text(live ? "live" : shortAgo(device.lastSeen ?? device.pairedAt))
                    .font(DeskType.meta)
                    .foregroundStyle(live ? DeskTheme.success : DeskTheme.textTertiary)
            }
            .padding(.horizontal, 10)
            .frame(height: 36)
            .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .accessibilityLabel(device.name)
        .accessibilityValue(live ? "Connected" : "Not connected")
    }

    // MARK: Content

    private var contentHeader: some View {
        HStack(spacing: 8) {
            Image(systemName: selection.icon).accessibilityHidden(true)
            Text(selection.title)
        }
        .font(.system(size: 13))
        .foregroundStyle(DeskTheme.textSecondary)
    }

    @ViewBuilder private var sectionContent: some View {
        switch selection {
        case .overview: overview
        case .iphones: iphones
        case .emma: emma
        case .connection: connection
        case .permissions: permissions
        case .activity: activity
        }
    }

    // MARK: Overview

    private var overview: some View {
        VStack(alignment: .leading, spacing: 20) {
            DeskTitle(MacSystem.hostName, muted: statusWord)
            HStack(alignment: .top, spacing: 14) {
                DeskStatCard("Connected iPhones",
                             value: String(host.sessions.count),
                             highlight: host.sessions.isEmpty ? "" : "live",
                             note: host.sessions.isEmpty ? "\(host.trusted.count) paired" : "· \(host.trusted.count) paired")
                DeskStatCard("Pairing code",
                             value: PairCode.format(host.pairCode),
                             note: host.pairingLockedUntil.map { "paused until \($0.formatted(date: .omitted, time: .shortened))" }
                                 ?? "works once · new every 10 min",
                             monoValue: true)
                DeskStatCard("Emma commands",
                             value: String(emmaEntries.count),
                             highlight: host.allowAICommands ? "on" : "",
                             note: host.allowAICommands ? "· since Desk started" : "off")
            }
            thisMacCard
            recentActivityCard
        }
    }

    private var awakeBinding: Binding<AwakeMode> {
        Binding(get: { host.awakeMode }, set: { host.setAwakeMode($0) })
    }

    private var thisMacCard: some View {
        VStack(alignment: .leading, spacing: 8) {
            SettingsCard(title: "This Mac") {
                SettingsRow(title: "Keep awake", subtitle: host.awakeMode.statusText.lowercased()) {
                    Picker("Keep awake", selection: awakeBinding) {
                        ForEach(AwakeMode.allCases) { m in Text(m.menuTitle).tag(m) }
                    }
                    .labelsHidden()
                    .fixedSize()
                }
                .help(host.awakeMode.detail)
                DeskHairline()
                SettingsRow(title: "Start Desk when you log in", subtitle: host.startAtLogin ? "login item · on" : "login item · off") {
                    Toggle("Start Desk when you log in", isOn: $host.startAtLogin).toggleStyle(.switch).labelsHidden()
                }
                DeskHairline()
                SettingsRow(title: "Let Emma run commands", subtitle: "approved on your iPhone first") {
                    Toggle("Let Emma run commands", isOn: $host.allowAICommands).toggleStyle(.switch).labelsHidden()
                }
                DeskHairline()
                SettingsRow(title: "Find this Mac by Desk ID", subtitle: DeskID.format(host.deskID)) {
                    Toggle("Find this Mac by Desk ID", isOn: $host.publishDeskID).toggleStyle(.switch).labelsHidden()
                }
            }
            SettingsFootnote("\(host.awakeMode.detail) Your iPhone can only reach this Mac while it's awake and Desk is running.")
        }
    }

    private var recentActivityCard: some View {
        SettingsCard(title: "Activity", trailing: {
            if !host.activity.isEmpty {
                Button("View all") { selection = .activity }
                    .buttonStyle(.plain)
                    .font(DeskType.meta)
                    .foregroundStyle(DeskTheme.textSecondary)
            }
        }) {
            if host.activity.isEmpty {
                Text("Connections and Emma’s commands show up here.")
                    .font(DeskType.meta).foregroundStyle(DeskTheme.textTertiary)
                    .padding(.vertical, 8)
            } else {
                ActivityList(entries: Array(host.activity.prefix(5)), showDetail: false)
            }
        }
    }

    // MARK: iPhones

    private var iphones: some View {
        VStack(alignment: .leading, spacing: 20) {
            DeskTitle("iPhones", muted: "\(host.trusted.count) paired")
            VStack(alignment: .leading, spacing: 8) {
                DeskSectionLabel("Paired")
                SettingsCard(title: nil) {
                    if host.trusted.isEmpty {
                        Text("None yet. Scan the code in Desk's window with your iPhone.")
                            .font(.system(size: 13)).foregroundStyle(DeskTheme.textSecondary)
                            .padding(.vertical, 8)
                    }
                    ForEach(Array(host.trusted.enumerated()), id: \.element.id) { index, d in
                        if index > 0 { DeskHairline() }
                        pairedRow(d)
                    }
                }
            }
            VStack(alignment: .leading, spacing: 8) {
                DeskSectionLabel("Desk on iPhone")
                SettingsCard(title: nil) {
                    SettingsRow(title: "Renew and update automatically", subtitle: installer.autoKeep ? "weekly · on" : "off") {
                        Toggle("Renew and update automatically", isOn: $installer.autoKeep).toggleStyle(.switch).labelsHidden()
                    }
                    if installer.hasPassword {
                        DeskHairline()
                        SettingsRow(title: "Apple ID", subtitle: "saved in this Mac's Keychain") {
                            Text(installer.appleID).font(DeskType.meta).foregroundStyle(DeskTheme.textSecondary)
                                .lineLimit(1).truncationMode(.middle)
                        }
                    }
                }
            }
        }
    }

    private func pairedRow(_ d: TrustedDevice) -> some View {
        let live = isLive(d)
        return HStack(spacing: 12) {
            Image(systemName: "iphone")
                .font(.system(size: 14))
                .foregroundStyle(DeskTheme.textSecondary)
                .accessibilityHidden(true)
            VStack(alignment: .leading, spacing: 3) {
                Text(d.name).font(.system(size: 14))
                Text("paired \(d.pairedAt.formatted(date: .abbreviated, time: .omitted))" +
                     (d.lastSeen.map { " · last used \($0.formatted(.relative(presentation: .named)))" } ?? ""))
                    .font(DeskType.meta).foregroundStyle(DeskTheme.textTertiary)
            }
            Spacer(minLength: 12)
            if live {
                Text("live").font(DeskType.meta).foregroundStyle(DeskTheme.success)
            }
            Button("Remove") { pendingRemoval = d }
                .buttonStyle(DeskMiniButtonStyle(.destructive))
                .accessibilityLabel("Remove \(d.name)")
        }
        .padding(.vertical, 10)
    }

    // MARK: Emma

    private var emma: some View {
        VStack(alignment: .leading, spacing: 20) {
            DeskTitle("Emma", muted: host.allowAICommands ? "on" : "off")
            VStack(alignment: .leading, spacing: 8) {
                DeskSectionLabel("AI tech")
                SettingsCard(title: nil) {
                    SettingsRow(title: "Let Emma run commands", subtitle: "\(emmaEntries.count) commands since Desk started") {
                        Toggle("Let Emma run commands", isOn: $host.allowAICommands).toggleStyle(.switch).labelsHidden()
                    }
                }
                SettingsFootnote("Each command is approved on your iPhone first. Dangerous ones are always blocked.")
            }
            VStack(alignment: .leading, spacing: 8) {
                DeskSectionLabel("Commands")
                SettingsCard(title: nil) {
                    if emmaEntries.isEmpty {
                        Text("Commands Emma runs or Desk blocks show up here.")
                            .font(DeskType.meta).foregroundStyle(DeskTheme.textTertiary)
                            .padding(.vertical, 8)
                    } else {
                        ActivityList(entries: emmaEntries, showDetail: true)
                    }
                }
            }
        }
    }

    // MARK: Connection

    private var connection: some View {
        VStack(alignment: .leading, spacing: 20) {
            DeskTitle("Connection", muted: host.listening ? "listening" : "offline")
            VStack(alignment: .leading, spacing: 8) {
                DeskSectionLabel("Desk ID")
                SettingsCard(title: nil) {
                    SettingsRow(title: "Find this Mac by Desk ID", subtitle: host.registryStatus.lowercased()) {
                        Toggle("Find this Mac by Desk ID", isOn: $host.publishDeskID).toggleStyle(.switch).labelsHidden()
                    }
                    DeskHairline()
                    valueRow("Desk ID", DeskID.format(host.deskID))
                    DeskHairline()
                    valueRow("Port", String(host.port))
                    DeskHairline()
                    HStack(alignment: .top) {
                        Text("Addresses").font(.system(size: 14))
                        Spacer(minLength: 12)
                        if host.addresses.isEmpty {
                            Text("no network").font(DeskType.meta).foregroundStyle(DeskTheme.textTertiary)
                        } else {
                            VStack(alignment: .trailing, spacing: 3) {
                                ForEach(host.addresses, id: \.self) { address in
                                    Text(address).font(DeskType.meta).foregroundStyle(DeskTheme.textSecondary)
                                        .textSelection(.enabled)
                                }
                            }
                        }
                    }
                    .padding(.vertical, 10)
                    .accessibilityElement(children: .combine)
                    DeskHairline()
                    valueRow("Status", host.registryStatus)
                    if let e = host.listenerError {
                        DeskHairline()
                        HStack(spacing: 10) {
                            DeskDot(DeskTheme.danger, size: 8)
                            Text(e).font(DeskType.meta).foregroundStyle(DeskTheme.danger)
                                .fixedSize(horizontal: false, vertical: true)
                        }
                        .padding(.vertical, 10)
                    }
                }
                SettingsFootnote("Publishing lets your iPhone find this Mac from anywhere, for example over Tailscale.")
            }
        }
    }

    private func valueRow(_ title: String, _ value: String) -> some View {
        HStack {
            Text(title).font(.system(size: 14))
            Spacer(minLength: 12)
            Text(value).font(DeskType.meta).foregroundStyle(DeskTheme.textSecondary)
                .lineLimit(2).multilineTextAlignment(.trailing)
                .textSelection(.enabled)
        }
        .padding(.vertical, 10)
        .accessibilityElement(children: .combine)
    }

    // MARK: Permissions

    private var permissions: some View {
        VStack(alignment: .leading, spacing: 20) {
            DeskTitle("Permissions", muted: missingPermissions == 0 ? "all set" : "\(missingPermissions) missing")
            VStack(alignment: .leading, spacing: 8) {
                DeskSectionLabel("macOS")
                SettingsCard(title: nil) {
                    PermissionRow(title: "Screen Recording", detail: "Lets your iPhone see this Mac's screen.",
                                  granted: host.screenPermission) { fix(.screen) }
                    DeskHairline()
                    PermissionRow(title: "Accessibility", detail: "Lets your taps, trackpad and keys control this Mac.",
                                  granted: host.accessibilityPermission) { fix(.accessibility) }
                }
                if missingPermissions > 0 || !host.permissionsStartedOver.isEmpty {
                    HStack(alignment: .center, spacing: 12) {
                        SettingsFootnote("Click Fix, turn on the switch next to Desk (or add it with +), then restart Desk.")
                        Spacer(minLength: 8)
                        Button("Restart Desk") { MacSetupView.relaunch() }
                            .buttonStyle(DeskMiniButtonStyle(.primary))
                    }
                }
            }
        }
    }

    private func fix(_ p: DeskPermission) {
        MacPermissions.repair(p)
        if !host.permissionsStartedOver.contains(p) { host.permissionsStartedOver.append(p) }
    }

    // MARK: Activity

    private var activity: some View {
        VStack(alignment: .leading, spacing: 20) {
            DeskTitle("Activity", muted: String(host.activity.count))
            if host.activity.isEmpty {
                ContentUnavailableView("No activity yet", systemImage: "list.bullet.rectangle",
                                       description: Text("Connections and Emma’s commands show up here."))
                    .frame(maxWidth: .infinity, minHeight: 260)
                    .deskCard()
            } else {
                VStack(alignment: .leading, spacing: 8) {
                    DeskSectionLabel("Since Desk started")
                    SettingsCard(title: nil) {
                        ActivityList(entries: Array(host.activity.prefix(100)), showDetail: true)
                    }
                }
            }
        }
    }
}

// MARK: - Pieces

enum SettingsSection: String, CaseIterable, Identifiable {
    case overview, iphones, emma, connection, permissions, activity
    var id: String { rawValue }

    var title: String {
        switch self {
        case .overview: return "Overview"
        case .iphones: return "iPhones"
        case .emma: return "Emma"
        case .connection: return "Connection"
        case .permissions: return "Permissions"
        case .activity: return "Activity"
        }
    }

    var icon: String {
        switch self {
        case .overview: return "square.grid.2x2"
        case .iphones: return "iphone"
        case .emma: return "sparkles"
        case .connection: return "network"
        case .permissions: return "lock.shield"
        case .activity: return "clock.arrow.circlepath"
        }
    }
}

/// A card with an optional heading (and something on its right), holding rows split by hairlines.
private struct SettingsCard<Trailing: View, Content: View>: View {
    let title: String?
    let trailing: Trailing
    let content: Content

    init(title: String?, @ViewBuilder trailing: () -> Trailing, @ViewBuilder content: () -> Content) {
        self.title = title
        self.trailing = trailing()
        self.content = content()
    }

    var body: some View {
        VStack(alignment: .leading, spacing: 0) {
            if let title {
                HStack {
                    Text(title).font(.system(size: 15, weight: .medium)).foregroundStyle(DeskTheme.textPrimary)
                        .accessibilityAddTraits(.isHeader)
                    Spacer()
                    trailing
                }
                .padding(.bottom, 6)
            }
            content
        }
        .padding(.horizontal, 18)
        .padding(.vertical, 8)
        .padding(.top, title == nil ? 0 : 8)
        .frame(maxWidth: .infinity, alignment: .leading)
        .background(DeskTheme.panel, in: RoundedRectangle(cornerRadius: DeskTheme.radiusCard, style: .continuous))
        .overlay(RoundedRectangle(cornerRadius: DeskTheme.radiusCard, style: .continuous).strokeBorder(DeskTheme.hairline))
    }
}

private extension SettingsCard where Trailing == EmptyView {
    init(title: String?, @ViewBuilder content: () -> Content) {
        self.init(title: title, trailing: { EmptyView() }, content: content)
    }
}

/// A settings row: title, a mono subtitle, and a control on the right.
private struct SettingsRow<Control: View>: View {
    let title: String
    let subtitle: String
    let control: Control

    init(title: String, subtitle: String, @ViewBuilder control: () -> Control) {
        self.title = title
        self.subtitle = subtitle
        self.control = control()
    }

    var body: some View {
        HStack(spacing: 12) {
            VStack(alignment: .leading, spacing: 3) {
                Text(title).font(.system(size: 14)).foregroundStyle(DeskTheme.textPrimary)
                Text(subtitle).font(DeskType.meta).foregroundStyle(DeskTheme.textTertiary)
                    .lineLimit(1).truncationMode(.middle)
            }
            Spacer(minLength: 12)
            control
        }
        .padding(.vertical, 10)
    }
}

/// A small mono note under a card.
private struct SettingsFootnote: View {
    let text: String
    init(_ text: String) { self.text = text }
    var body: some View {
        Text(text)
            .font(DeskType.meta)
            .foregroundStyle(DeskTheme.textTertiary)
            .fixedSize(horizontal: false, vertical: true)
            .padding(.horizontal, 4)
    }
}

/// Activity rows: a dot (green ok, red refused), the title, the device and time in mono.
private struct ActivityList: View {
    let entries: [ActivityEntry]
    let showDetail: Bool

    var body: some View {
        VStack(alignment: .leading, spacing: 0) {
            ForEach(Array(entries.enumerated()), id: \.element.id) { index, a in
                if index > 0 { DeskHairline() }
                HStack(alignment: .top, spacing: 12) {
                    DeskDot(a.ok ? DeskTheme.success : DeskTheme.danger, size: 7)
                        .padding(.top, 5)
                    VStack(alignment: .leading, spacing: 3) {
                        Text(a.title).font(.system(size: 13.5)).foregroundStyle(DeskTheme.textPrimary)
                        if showDetail && !a.detail.isEmpty {
                            Text(a.detail).font(DeskType.meta)
                                .foregroundStyle(DeskTheme.textSecondary).lineLimit(3).textSelection(.enabled)
                        }
                    }
                    Spacer(minLength: 12)
                    Text(a.device).font(DeskType.meta).foregroundStyle(DeskTheme.textSecondary).lineLimit(1)
                    Text(a.date.formatted(date: .omitted, time: .shortened))
                        .font(DeskType.meta).foregroundStyle(DeskTheme.textTertiary)
                        .frame(minWidth: 64, alignment: .trailing)
                }
                .padding(.vertical, 10)
                .accessibilityElement(children: .combine)
                .accessibilityValue(a.ok ? "Succeeded" : "Failed")
            }
        }
    }
}
