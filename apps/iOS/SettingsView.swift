import SwiftUI

/// In-session settings: a sheet you pull up from half height or swipe down to dismiss.
/// The things you reach for mid-session are tiles at the top; everything else folds away.
struct SessionSettingsView: View {
    @ObservedObject var session: SessionController
    let onDisconnect: () -> Void
    @Environment(\.dismiss) private var dismiss
    @AppStorage(Prefs.sensitivity) private var sensitivity = 2.6
    @AppStorage(Prefs.naturalScroll) private var naturalScroll = true
    @AppStorage(Prefs.haptics) private var haptics = true
    @AppStorage(Prefs.qualityPreset) private var qualityPreset = 1
    @AppStorage(Prefs.fillScreen) private var fillScreen = false
    @AppStorage(Prefs.hardwareKeyboard) private var hardwareKeyboard = true
    @AppStorage(Prefs.voiceReplies) private var voiceReplies = true
    @AppStorage(Prefs.shareScreenWithAI) private var shareScreen = true
    @AppStorage(Prefs.phoneDisplay) private var phoneDisplay = false
    @AppStorage(Prefs.typingZoom) private var typingZoom = true
    @State private var confirmSleep = false
    @State private var open: SettingsSection?

    enum SettingsSection: Hashable { case display, input, geek, billing, about }

    var body: some View {
        NavigationStack {
            ScrollView {
                VStack(alignment: .leading, spacing: 16) {
                    header
                    DeskSectionLabel("Quick actions").padding(.top, 4)
                    actionTiles
                    qualityPicker
                    DeskSectionLabel("Settings").padding(.top, 4)
                    VStack(spacing: 0) {
                        FoldRow(title: "Display", summary: displaySummary, symbol: "display", tint: DeskTheme.dotYellow,
                                isOpen: binding(.display)) { displayBody }
                        RowDivider()
                        FoldRow(title: "Trackpad & keyboard", summary: inputSummary, symbol: "rectangle.and.hand.point.up.left",
                                tint: DeskTheme.dotBlue, isOpen: binding(.input)) { inputBody }
                        RowDivider()
                        FoldRow(title: "Emma, AI tech", summary: geekSummary, symbol: "sparkles", tint: DeskTheme.geek,
                                isOpen: binding(.geek)) { geekBody }
                        RowDivider()
                        FoldRow(title: "Plan & payment", summary: billingSummary, symbol: "creditcard", tint: DeskTheme.success,
                                isOpen: binding(.billing)) { BillingRows() }
                        RowDivider()
                        FoldRow(title: "About this Mac", summary: aboutSummary, symbol: "info.circle", tint: DeskTheme.textSecondary,
                                isOpen: binding(.about)) { aboutBody }
                    }
                    .background(DeskTheme.panel, in: RoundedRectangle(cornerRadius: DeskTheme.radiusCard, style: .continuous))
                    .overlay(RoundedRectangle(cornerRadius: DeskTheme.radiusCard, style: .continuous).strokeBorder(DeskTheme.hairline))

                    Button(role: .destructive) {
                        dismiss()
                        onDisconnect()
                    } label: {
                        Text("Disconnect")
                    }
                    .buttonStyle(.desk(.destructive))
                }
                .padding(.horizontal, 16)
                .padding(.top, 8)
                .padding(.bottom, 24)
            }
            .scrollBounceBehavior(.basedOnSize)
            .background(DeskTheme.background.ignoresSafeArea())
            .toolbar(.hidden, for: .navigationBar)
            .confirmationDialog("Put \(session.mac.name) to sleep?", isPresented: $confirmSleep, titleVisibility: .visible) {
                Button("Sleep", role: .destructive) {
                    session.send(.power(.sleep))
                    dismiss()
                    onDisconnect()
                }
            } message: {
                Text("Use Wake Mac on the home screen to wake it again (works when the Mac allows network wake).")
            }
        }
        .preferredColorScheme(.dark)
    }

    private func binding(_ section: SettingsSection) -> Binding<Bool> {
        Binding(get: { open == section },
                set: { on in withAnimation(.snappy(duration: 0.28)) { open = on ? section : nil } })
    }

    // MARK: Header

    private var header: some View {
        HStack(spacing: 12) {
            Image(systemName: session.mac.symbol)
                .font(.system(size: 20))
                .foregroundStyle(DeskTheme.textPrimary)
                .frame(width: 44, height: 44)
                .background(DeskTheme.panelRaised, in: RoundedRectangle(cornerRadius: 12, style: .continuous))
                .overlay(RoundedRectangle(cornerRadius: 12, style: .continuous).strokeBorder(DeskTheme.hairlineStrong))
                .accessibilityHidden(true)
            VStack(alignment: .leading, spacing: 3) {
                Text(session.mac.name)
                    .font(.system(size: 18, weight: .semibold))
                    .foregroundStyle(DeskTheme.textPrimary)
                    .lineLimit(1)
                HStack(spacing: 6) {
                    DeskDot(session.isConnected ? DeskTheme.success : DeskTheme.dotYellow, size: 7)
                    Text(statusLine).font(DeskType.meta).foregroundStyle(DeskTheme.textTertiary)
                }
            }
            .accessibilityElement(children: .combine)
            Spacer(minLength: 4)
            NavigationLink {
                ConnectionCheckView(session: session)
            } label: {
                DeskIconLabel(systemImage: "waveform.path.ecg")
            }
            .buttonStyle(.plain)
            .accessibilityLabel("Connection check")
            Button { dismiss() } label: {
                Text("Done")
                    .font(.system(size: 16, weight: .semibold))
                    .foregroundStyle(DeskTheme.background)
                    .padding(.horizontal, 16)
                    .frame(minHeight: 44)
                    .background(DeskTheme.textPrimary, in: Capsule())
                    .contentShape(Capsule())
            }
            .buttonStyle(.plain)
        }
    }

    private var statusLine: String {
        guard session.isConnected else { return "Reconnecting…" }
        if let ms = session.latencyMs { return "Connected · \(ms) ms" }
        return "Connected"
    }

    // MARK: Tiles

    private var actionTiles: some View {
        LazyVGrid(columns: Array(repeating: GridItem(.flexible(), spacing: 8), count: 3), spacing: 8) {
            ActionTile(title: "Lock", symbol: "lock") { session.send(.power(.lock)); session.show("Mac locked") }
            ActionTile(title: "Display off", symbol: "display") { session.send(.power(.displayOff)); session.show("Mac display off") }
            ActionTile(title: "Wake display", symbol: "sun.max") { session.send(.power(.wakeDisplay)); session.show("Waking the display") }
            ActionTile(title: "Send clipboard", symbol: "arrow.up.doc.on.clipboard") { session.sendClipboard() }
            ActionTile(title: "Get clipboard", symbol: "arrow.down.doc") { session.send(.clipboardRequest) }
            ActionTile(title: "Sleep Mac", symbol: "moon.zzz", tint: DeskTheme.warning) { confirmSleep = true }
        }
    }

    private var qualityPicker: some View {
        VStack(alignment: .leading, spacing: 8) {
            DeskSectionLabel("Picture quality")
            Picker("Picture quality", selection: $qualityPreset) {
                ForEach(Array(StreamSettings.presets.enumerated()), id: \.offset) { i, p in Text(p.name).tag(i) }
            }
            .pickerStyle(.segmented)
            .controlSize(.large)
            .onChange(of: qualityPreset) { _, _ in session.applyQualityPreset() }
        }
    }

    // MARK: Folded sections

    private var displaySummary: String {
        let scale = fillScreen ? "Fill screen" : "Fit screen"
        return phoneDisplay ? "\(scale) · fitted to iPhone" : "\(scale) · Mac's own display"
    }

    @ViewBuilder private var displayBody: some View {
        Picker("Scaling", selection: $fillScreen) {
            Text("Fit screen").tag(false)
            Text("Fill screen").tag(true)
        }
        .pickerStyle(.segmented)
        .padding(.vertical, 6)
        SettingToggle(title: "Fit Mac screen to iPhone", isOn: $phoneDisplay)
        SettingToggle(title: "Zoom in while typing", isOn: $typingZoom)
            .onChange(of: phoneDisplay) { _, on in session.setPhoneDisplay(on) }
        if session.displays.count > 1 {
            ForEach(session.displays) { d in
                Button {
                    session.send(.selectDisplay(id: d.id))
                } label: {
                    HStack {
                        Image(systemName: d.isVirtual ? "iphone" : "display").frame(width: 22)
                        Text("\(d.name) \(d.width)×\(d.height)").font(.system(size: 15))
                        Spacer()
                        if d.id == session.activeDisplay {
                            Image(systemName: "checkmark").foregroundStyle(DeskTheme.success)
                        }
                    }
                    .frame(minHeight: 44)
                    .contentShape(Rectangle())
                }
                .buttonStyle(.plain)
                .accessibilityAddTraits(d.id == session.activeDisplay ? .isSelected : [])
            }
        }
    }

    private var inputSummary: String {
        "Speed \(String(format: "%.1f", sensitivity))" + (naturalScroll ? " · natural scrolling" : "")
    }

    @ViewBuilder private var inputBody: some View {
        VStack(alignment: .leading, spacing: 6) {
            HStack {
                Text("Pointer speed").font(.system(size: 15))
                Spacer()
                Text(String(format: "%.1f×", sensitivity)).font(DeskType.meta).foregroundStyle(DeskTheme.textSecondary)
            }
            Slider(value: $sensitivity, in: 0.5...3) { Text("Pointer speed") }
                .tint(DeskTheme.textPrimary)
        }
        .padding(.vertical, 6)
        SettingToggle(title: "Natural scrolling", isOn: $naturalScroll)
        SettingToggle(title: "Haptic clicks", isOn: $haptics)
        SettingToggle(title: "Send hardware keyboard", isOn: $hardwareKeyboard)
    }

    private var geekSummary: String {
        switch (voiceReplies, shareScreen) {
        case (true, true): return "Speaks replies · sees screen"
        case (true, false): return "Speaks replies"
        case (false, true): return "Sees screen"
        case (false, false): return "Text only"
        }
    }

    @ViewBuilder private var geekBody: some View {
        SettingToggle(title: "Speak replies", isOn: $voiceReplies)
        SettingToggle(title: "Let Emma see my screen", isOn: $shareScreen)
    }

    private var billingSummary: String {
        let b = BillingStore.shared
        let plan: String
        switch b.entitlement.kind {
        case _ where !b.isUnlimited: plan = "Free plan"
        case "trial": plan = "Free trial"
        case "pass": plan = "24-hour pass"
        case "subscription": plan = b.entitlement.plan == "annual" ? "Yearly" : "Monthly"
        default: plan = "Unlimited"
        }
        return b.card.saved ? "\(plan) · \(b.card.label)" : plan
    }

    private var aboutSummary: String {
        [session.welcome?.macModel, session.welcome?.osVersion]
            .compactMap { $0 }.joined(separator: " · ").nilIfEmpty ?? "Desk ID \(DeskID.format(session.mac.deskID))"
    }

    @ViewBuilder private var aboutBody: some View {
        InfoLine(title: "Mac model", value: session.welcome?.macModel ?? "—")
        InfoLine(title: "macOS", value: session.welcome?.osVersion ?? "—")
        InfoLine(title: "Desk on this Mac", value: session.welcome?.appVersion ?? "—")
        InfoLine(title: "Desk ID", value: DeskID.format(session.mac.deskID))
    }
}

private extension String {
    var nilIfEmpty: String? { isEmpty ? nil : self }
}

/// A row that folds open in place, with a coloured icon, a one-line summary of its settings and a chevron.
private struct FoldRow<Content: View>: View {
    let title: String
    let summary: String
    let symbol: String
    let tint: Color
    @Binding var isOpen: Bool
    @ViewBuilder let content: Content

    var body: some View {
        VStack(spacing: 0) {
            Button { isOpen.toggle() } label: {
                HStack(spacing: 12) {
                    Image(systemName: symbol)
                        .font(.system(size: 14, weight: .medium))
                        .foregroundStyle(tint)
                        .frame(width: 32, height: 32)
                        .background(DeskTheme.panelRaised, in: RoundedRectangle(cornerRadius: 9, style: .continuous))
                        .overlay(RoundedRectangle(cornerRadius: 9, style: .continuous).strokeBorder(DeskTheme.hairlineStrong))
                        .accessibilityHidden(true)
                    VStack(alignment: .leading, spacing: 2) {
                        Text(title).font(.system(size: 16)).foregroundStyle(DeskTheme.textPrimary)
                        Text(summary).font(DeskType.meta).foregroundStyle(DeskTheme.textTertiary).lineLimit(1)
                    }
                    Spacer(minLength: 8)
                    Image(systemName: "chevron.right")
                        .font(.system(size: 13, weight: .bold))
                        .foregroundStyle(DeskTheme.textTertiary)
                        .rotationEffect(.degrees(isOpen ? 90 : 0))
                }
                .padding(.horizontal, 14)
                .frame(minHeight: 58)
                .contentShape(Rectangle())
            }
            .buttonStyle(.plain)
            .accessibilityAddTraits(.isHeader)
            .accessibilityValue(isOpen ? "Expanded" : "Collapsed")
            .accessibilityHint(summary)

            if isOpen {
                VStack(alignment: .leading, spacing: 2) { content }
                    .padding(.leading, 58)
                    .padding(.trailing, 14)
                    .padding(.bottom, 10)
                    .transition(.opacity.combined(with: .move(edge: .top)))
            }
        }
        .clipped()
    }
}

private struct RowDivider: View {
    var body: some View {
        Rectangle().fill(DeskTheme.hairline).frame(height: 1).padding(.leading, 58)
    }
}

private struct SettingToggle: View {
    let title: String
    @Binding var isOn: Bool
    var body: some View {
        Toggle(title, isOn: $isOn)
            .font(.system(size: 15))
            .tint(DeskTheme.success)
            .frame(minHeight: 46)
    }
}

private struct InfoLine: View {
    let title: String
    let value: String
    var body: some View {
        HStack {
            Text(title).font(.system(size: 15))
            Spacer()
            Text(value).font(DeskType.meta).foregroundStyle(DeskTheme.textSecondary).textSelection(.enabled)
        }
        .frame(minHeight: 40)
        .accessibilityElement(children: .combine)
    }
}

private struct ActionTile: View {
    let title: String
    let symbol: String
    var tint: Color = DeskTheme.textPrimary
    let action: () -> Void

    var body: some View {
        Button {
            UIImpactFeedbackGenerator(style: .light).impactOccurred()
            action()
        } label: {
            VStack(alignment: .leading, spacing: 0) {
                Image(systemName: symbol).font(.system(size: 19, weight: .medium))
                Spacer(minLength: 6)
                Text(title).font(.system(size: 13, weight: .semibold)).lineLimit(1).minimumScaleFactor(0.8)
            }
            .foregroundStyle(tint)
            .padding(12)
            .frame(maxWidth: .infinity, minHeight: 76, alignment: .leading)
            .background(tint == DeskTheme.textPrimary ? DeskTheme.panel : tint.opacity(0.14),
                        in: RoundedRectangle(cornerRadius: 16, style: .continuous))
            .overlay(RoundedRectangle(cornerRadius: 16, style: .continuous).strokeBorder(DeskTheme.hairline))
            .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
    }
}

struct ConnectionCheckView: View {
    @ObservedObject var session: SessionController
    var body: some View {
        List {
            Section {
                line("Status", session.isConnected ? "Connected, encrypted" : "Not connected",
                     dot: session.isConnected ? DeskTheme.success : DeskTheme.dotYellow)
                line("Latency", session.latencyMs.map { "\($0) ms" } ?? "—")
                line("Frame rate", String(format: "%.0f fps", session.fps))
                line("Bandwidth", String(format: "%.1f Mbit/s", session.kbps / 1000))
                line("Picture", "\(Int(session.frameSize.width))×\(Int(session.frameSize.height))")
            } header: {
                Text("Live").deskFormHeaderStyle()
            }
            .listRowBackground(DeskTheme.panel)
            Section {
                Text("Under 60 ms feels instant. On a slow network choose Data saver in Picture quality.")
                Text("To reach your Mac away from home, install Tailscale on both devices and sign in to the same account. Desk finds the Mac's Tailscale address automatically.")
            } header: {
                Text("Tips").deskFormHeaderStyle()
            }
            .font(.system(.footnote))
            .foregroundStyle(DeskTheme.textSecondary)
            .listRowBackground(DeskTheme.panel)
        }
        .deskFormBackground()
        .navigationTitle("Connection check")
    }

    private func line(_ title: String, _ value: String, dot: Color? = nil) -> some View {
        LabeledContent {
            HStack(spacing: 6) {
                if let dot { DeskDot(dot, size: 7) }
                Text(value).font(DeskType.meta).foregroundStyle(DeskTheme.textSecondary)
            }
        } label: {
            Text(title).foregroundStyle(DeskTheme.textPrimary)
        }
    }
}
