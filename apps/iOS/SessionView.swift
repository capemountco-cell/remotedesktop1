import SwiftUI

/// Live session. Portrait: top bar, the Mac screen, app dock, shortcut keys, then the trackpad in the room left over, or the keyboard.
/// Landscape: the screen fills the phone with a floating bar; tap the screen to click.
struct SessionView: View {
    @ObservedObject var session: SessionController
    /// Called when the session screen closes, with a note for Home to show (e.g. why the session ended), if any.
    let onClose: (_ note: String?) -> Void

    enum Panel { case trackpad, keyboard, voice }
    @State private var panel: Panel = .trackpad
    @State private var showSettings = false
    @State private var showGeek = false
    @StateObject private var voice = VoiceTyper()
    @ObservedObject private var billing = BillingStore.shared
    @State private var showLimit = false
    @AppStorage(Prefs.typingZoom) private var typingZoom = true

    /// The Enter button shows with the trackpad, only while a text field is active on the Mac.
    private var showEnter: Bool { panel == .trackpad && session.focus?.textField == true && session.isConnected }
    @AppStorage(Prefs.fillScreen) private var fillScreen = false
    @AppStorage(Prefs.hardwareKeyboard) private var hardwareKeyboard = true

    var body: some View {
        GeometryReader { geo in
            let landscape = geo.size.width > geo.size.height * 1.1
            ZStack {
                DeskTheme.background.ignoresSafeArea()
                switch session.phase {
                case .connected:
                    if landscape { landscapeLayout(geo) } else { portraitLayout(geo) }
                case .connecting(let text):
                    if session.retryAttempt > 0 {
                        FailedView(session: session, reason: "", onClose: close)
                    } else {
                        ConnectingView(name: session.mac.name, text: text, onCancel: close)
                    }
                case .failed(let reason):
                    FailedView(session: session, reason: reason, onClose: close)
                case .idle, .ended:
                    ConnectingView(name: session.mac.name, text: "Disconnected", onCancel: close)
                }
                HardwareKeyboardCapture(session: session,
                                        enabled: hardwareKeyboard && session.isConnected && !showSettings && !showGeek)
                    .frame(width: 1, height: 1).opacity(0.01)
                    .accessibilityHidden(true)
                    .onAppear { session.orientationChanged(landscape: landscape, initial: true) }
                    .onChange(of: landscape) { _, l in session.orientationChanged(landscape: l) }
                if let notice = session.notice {
                    VStack {
                        Text(notice)
                            .font(.system(.footnote, weight: .medium))
                            .foregroundStyle(DeskTheme.textPrimary)
                            .multilineTextAlignment(.center)
                            .padding(.horizontal, 16).padding(.vertical, 10)
                            .background(DeskTheme.panelRaised, in: Capsule())
                            .overlay(Capsule().strokeBorder(DeskTheme.hairlineStrong))
                            .padding(.top, 8).padding(.horizontal, 20)
                        Spacer()
                    }
                    .transition(.move(edge: .top).combined(with: .opacity))
                    .allowsHitTesting(false)
                }
            }
        }
        // The live session is a dense control surface; cap text growth there so controls stay usable.
        .dynamicTypeSize(...DynamicTypeSize.xxxLarge)
        .preferredColorScheme(.dark)
        .onAppear {
            session.watchTyping = typingZoom && panel == .keyboard
            session.watchTextField = panel == .trackpad
        }
        .onChange(of: panel) { _, p in session.watchTextField = p == .trackpad }
        .onDisappear { session.watchTextField = false }
        .onChange(of: typingZoom && panel == .keyboard) { _, on in session.watchTyping = on }
        .statusBarHidden(session.isConnected)
        .persistentSystemOverlays(.hidden)
        .animation(.easeOut(duration: 0.2), value: session.notice)
        .sheet(isPresented: $showSettings) {
            SessionSettingsView(session: session, onDisconnect: close)
                .presentationDetents([.medium, .large])
                .presentationDragIndicator(.visible)
                .presentationCornerRadius(22)
                .presentationBackground(DeskTheme.background)
        }
        .sheet(isPresented: $showGeek) {
            GeekSquadView(session: session)
        }
        .sheet(isPresented: $showLimit, onDismiss: {
            // Closed without a plan or pass: the free minutes are gone, so the session ends.
            if !billing.canConnect {
                end(note: "Session ended. Free time resets at \(billing.todayUsage.resetClockText).")
            }
        }) {
            PaywallView(context: .freeTimeUpInSession)
        }
        .task(id: session.isConnected) { await countFreeMinutes() }
    }

    /// Free plan: one minute is counted on the server for each minute connected.
    private func countFreeMinutes() async {
        guard session.isConnected else { return }
        while !Task.isCancelled && session.isConnected {
            try? await Task.sleep(for: .seconds(60))
            guard !Task.isCancelled, session.isConnected, !billing.isUnlimited else { continue }
            if !(await billing.tickRemoteMinute()) {
                showSettings = false
                showGeek = false
                try? await Task.sleep(for: .milliseconds(600))
                showLimit = true
                return
            }
        }
    }

    private func close() { end(note: nil) }

    /// Closes the session and tells Home, with an optional note for its toast.
    private func end(note: String?) {
        session.disconnect()
        onClose(note)
    }

    // MARK: Layouts

    /// Portrait, as in the regular-iPhone design: top bar, the Mac screen as large as it fits,
    /// the app dock, shortcut keys, then the trackpad in any room left over (or the Mac keyboard).
    private func portraitLayout(_ geo: GeometryProxy) -> some View {
        let aspect = session.frameSize.height / max(session.frameSize.width, 1)
        let chrome: CGFloat = 52 + 58 + 52          // top bar, dock, shortcut keys
        // The screen is always touchable, so it gets all the room it can use; the trackpad fills whatever is left
        // (a wide Mac display on a tall phone), and the Mac keyboard takes the bottom when it's open.
        let keyboard: CGFloat = panel == .keyboard ? max(250, geo.size.height * 0.36)
            : panel == .voice ? max(300, geo.size.height * 0.40) : 0
        let screenHeight = max(120, min(geo.size.width * aspect, geo.size.height - chrome - keyboard - 12))
        // The most room the screen can get: the iPhone-sized display is made this exact shape.
        let touchArea = CGSize(width: geo.size.width - 20, height: geo.size.height - chrome - 12)
        return VStack(spacing: 0) {
            SessionTopBar(session: session, onDone: close, onMore: { showSettings = true })
            ScreenView(session: session, fill: fillScreen, typing: typingZoom && panel == .keyboard).overlay { ScreenPlaceholder(session: session) }
                .frame(height: screenHeight)
                .clipShape(RoundedRectangle(cornerRadius: DeskTheme.radius, style: .continuous))
                .padding(.horizontal, 10)   // one side margin for the screen, keys and trackpad
                .padding(.top, 2)
            AppDock(session: session)
            ShortcutKeys(session: session, panel: $panel, onGeek: { showGeek = true })
            if showEnter {
                EnterBar(session: session)
                    .padding(.horizontal, 10)
                    .padding(.top, 6)
                    .transition(.move(edge: .top).combined(with: .opacity))
            }
            Group {
                if panel == .keyboard {
                    MacKeyboardView(session: session, onVoice: { panel = .voice }).padding(.horizontal, 2)
                } else if panel == .voice {
                    VoicePanel(session: session, voice: voice, onKeyboard: { panel = .keyboard })
                } else {
                    GeometryReader { g in
                        if g.size.height >= 110 { TrackpadWell(session: session) }
                    }
                }
            }
            .frame(maxHeight: .infinity)
            .padding(.horizontal, panel == .trackpad ? 10 : 8)
            .padding(.top, 4)
            .padding(.bottom, 4)
        }
        .animation(.easeOut(duration: 0.2), value: showEnter)
        .onAppear { session.portraitScreenArea = touchArea }
        .onChange(of: touchArea) { _, a in session.portraitScreenArea = a }
    }

    @State private var showLandscapeTrackpad = false

    /// Landscape: the Mac edge to edge, with Done, the dock and trackpad / keyboard along the bottom.
    private func landscapeLayout(_ geo: GeometryProxy) -> some View {
        ZStack(alignment: .bottom) {
            ScreenView(session: session, fill: fillScreen, typing: typingZoom && panel == .keyboard).overlay { ScreenPlaceholder(session: session) }.ignoresSafeArea()
            VStack(spacing: 8) {
                if showLandscapeTrackpad {
                    TrackpadWell(session: session)
                        .frame(width: min(360, geo.size.width * 0.45), height: min(200, geo.size.height * 0.5))
                        .frame(maxWidth: .infinity, alignment: .trailing)
                        .padding(.trailing, 12)
                }
                if panel == .keyboard {
                    MacKeyboardView(session: session, onVoice: { panel = .voice })
                        .frame(height: geo.size.height * 0.55)
                        .padding(8)
                        .background(DeskTheme.background.opacity(0.94), in: RoundedRectangle(cornerRadius: 18, style: .continuous))
                        .overlay(RoundedRectangle(cornerRadius: 18, style: .continuous).strokeBorder(DeskTheme.hairline))
                        .padding(.horizontal, 40)
                }
                if panel == .voice {
                    VoicePanel(session: session, voice: voice, compact: true, onKeyboard: { panel = .keyboard })
                        .frame(width: min(520, geo.size.width - 80), height: min(230, geo.size.height * 0.6))
                        .padding(10)
                        .background(DeskTheme.background.opacity(0.94), in: RoundedRectangle(cornerRadius: 20, style: .continuous))
                        .overlay(RoundedRectangle(cornerRadius: 20, style: .continuous).strokeBorder(DeskTheme.hairline))
                }
                HStack(spacing: 6) {
                    Button(action: close) {
                        Text("Done").font(.subheadline.weight(.semibold)).padding(.horizontal, 14)
                            .frame(minHeight: DeskTheme.minTouch)
                            .background(DeskTheme.panelRaised, in: Capsule())
                            .overlay(Capsule().strokeBorder(DeskTheme.hairlineStrong))
                    }
                    .foregroundStyle(DeskTheme.textPrimary)
                    ToolbarIcon(symbol: "ellipsis", label: "Session settings") { showSettings = true }
                    AppDock(session: session)
                    ToolbarIcon(symbol: "hand.point.up.left", label: "Trackpad", active: showLandscapeTrackpad) {
                        showLandscapeTrackpad.toggle()
                    }
                    ToolbarIcon(symbol: "mic", label: "Voice", active: panel == .voice) {
                        panel = panel == .voice ? .trackpad : .voice
                    }
                    ToolbarIcon(symbol: panel == .keyboard ? "keyboard.chevron.compact.down" : "keyboard", label: "Keyboard",
                                active: panel == .keyboard) {
                        panel = panel == .keyboard ? .trackpad : .keyboard
                    }
                }
                .padding(6)
                .background(DeskTheme.panel.opacity(0.94), in: Capsule())
                .overlay(Capsule().strokeBorder(DeskTheme.hairlineStrong))
                .padding(.bottom, 6)
                .padding(.horizontal, 30)
            }
            // The connection badge is also the way to the Mac's displays, as the pill is in portrait.
            Menu {
                DisplayMenuItems(session: session)
            } label: {
                ConnectionBadge(session: session)
                    .foregroundStyle(DeskTheme.textPrimary)
                    .frame(minWidth: DeskTheme.minTouch, minHeight: DeskTheme.minTouch)
                    .contentShape(Rectangle())
            }
            .accessibilityHint("Shows the Mac's displays")
            .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .topTrailing)
            .padding(4)
        }
    }
}

/// Done · Mac name with live latency · iPhone-sized screen · more.
struct SessionTopBar: View {
    @ObservedObject var session: SessionController
    let onDone: () -> Void
    let onMore: () -> Void
    @AppStorage(Prefs.phoneDisplay) private var phoneDisplay = false

    var body: some View {
        HStack(spacing: 8) {
            Button(action: onDone) {
                Text("Done").font(.subheadline.weight(.semibold))
                    .padding(.horizontal, 14).frame(minHeight: DeskTheme.minTouch)
                    .background(DeskTheme.panel, in: Capsule())
                    .overlay(Capsule().strokeBorder(DeskTheme.hairlineStrong))
            }
            Spacer(minLength: 4)
            // Connection pill, which is also the menu for the Mac's displays, the iPhone-sized display and Fill / Fit.
            Menu {
                DisplayMenuItems(session: session)
            } label: {
                HStack(spacing: 7) {
                    DeskDot(dotColor, size: 7)
                    Image(systemName: wifiSymbol).font(.system(size: 12, weight: .semibold))
                        .foregroundStyle(DeskTheme.textSecondary)
                        .contentTransition(.symbolEffect(.replace))
                    if let ms = session.latencyMs {
                        Text("\(ms) ms").font(DeskType.meta).foregroundStyle(DeskTheme.textPrimary)
                    }
                    Image(systemName: "chevron.down").font(.system(size: 10, weight: .semibold))
                        .foregroundStyle(DeskTheme.textTertiary)
                }
                .padding(.horizontal, 12).frame(height: 32)
                .background(DeskTheme.panel, in: Capsule())
                .overlay(Capsule().strokeBorder(DeskTheme.hairlineStrong))
                .frame(minHeight: DeskTheme.minTouch)
                .contentShape(Rectangle())
            }
            .accessibilityLabel("Connected to \(session.mac.name)")
            .accessibilityValue(session.latencyMs.map { "\($0) milliseconds" } ?? "Measuring")
            .accessibilityHint("Shows the Mac's displays")
            Spacer(minLength: 4)
            Button {
                phoneDisplay.toggle()
                session.setPhoneDisplay(phoneDisplay)
                session.show(phoneDisplay ? "Mac screen fitted to your iPhone" : "Back to the Mac's own screen")
            } label: {
                // Expand arrows: "make the Mac fill my phone"; inward arrows when it already does, to go back.
                Image(systemName: phoneDisplay ? "arrow.down.right.and.arrow.up.left" : "arrow.up.left.and.arrow.down.right")
                    .font(.system(.callout, weight: .semibold))
                    .foregroundStyle(phoneDisplay ? DeskTheme.background : DeskTheme.textPrimary)
                    .frame(width: DeskTheme.minTouch, height: DeskTheme.minTouch)
                    .background(phoneDisplay ? DeskTheme.textPrimary : DeskTheme.panel,
                                in: RoundedRectangle(cornerRadius: 12, style: .continuous))
                    .overlay(RoundedRectangle(cornerRadius: 12, style: .continuous)
                        .strokeBorder(phoneDisplay ? Color.clear : DeskTheme.hairlineStrong))
            }
            .accessibilityLabel(phoneDisplay ? "Use the Mac's own screen" : "Fit the Mac screen to this iPhone")
            Button(action: onMore) {
                Image(systemName: "ellipsis").font(.system(.callout, weight: .semibold))
                    .frame(width: DeskTheme.minTouch, height: DeskTheme.minTouch)
                    .background(DeskTheme.panel, in: RoundedRectangle(cornerRadius: 12, style: .continuous))
                    .overlay(RoundedRectangle(cornerRadius: 12, style: .continuous).strokeBorder(DeskTheme.hairlineStrong))
            }
            .accessibilityLabel("Session settings")
        }
        .foregroundStyle(DeskTheme.textPrimary)
        .padding(.horizontal, 12)
        .frame(height: 52)
    }

    private var wifiSymbol: String {
        guard let ms = session.latencyMs else { return "wifi" }
        return ms < 150 ? "wifi" : "wifi.exclamationmark"
    }

    private var dotColor: Color {
        guard let ms = session.latencyMs else { return DeskTheme.textSecondary }
        return ms < 60 ? DeskTheme.success : ms < 150 ? DeskTheme.dotYellow : DeskTheme.danger
    }
}

/// The Mac's displays (the current one checked), the iPhone-sized display switch, and Fill / Fit.
/// Shown from the connection pill (portrait) and the connection badge (landscape).
struct DisplayMenuItems: View {
    @ObservedObject var session: SessionController
    @AppStorage(Prefs.phoneDisplay) private var phoneDisplay = false
    @AppStorage(Prefs.fillScreen) private var fillScreen = false

    var body: some View {
        if !session.displays.isEmpty {
            Picker("Mac display", selection: Binding(get: { session.activeDisplay },
                                                     set: { session.send(.selectDisplay(id: $0)) })) {
                ForEach(session.displays) { d in
                    Text("\(d.name) · \(d.width)×\(d.height)").tag(d.id)
                }
            }
            .pickerStyle(.inline)
        }
        Section {
            Toggle(isOn: Binding(get: { phoneDisplay }, set: { on in
                phoneDisplay = on
                session.setPhoneDisplay(on)
                session.show(on ? "Mac screen fitted to your iPhone" : "Back to the Mac's own screen")
            })) {
                Label("Fit Mac screen to iPhone", systemImage: "iphone")
            }
            Button { fillScreen.toggle() } label: {
                Label(fillScreen ? "Fit screen" : "Fill screen", systemImage: "aspectratio")
            }
        }
    }
}

/// The wide Enter button over the trackpad: only there while a text field is active on the Mac.
struct EnterBar: View {
    let session: SessionController
    var body: some View {
        Button {
            session.keyTap(MacKey.returnKey)
        } label: {
            Label("Enter", systemImage: "return")
                .font(.system(size: 16, weight: .semibold))
                .frame(maxWidth: .infinity, minHeight: 52)
        }
        .buttonStyle(EnterBarStyle())
        .accessibilityHint("Presses Return on the Mac")
    }
}

private struct EnterBarStyle: ButtonStyle {
    func makeBody(configuration: Configuration) -> some View {
        configuration.label
            .foregroundStyle(DeskTheme.background)
            .background(DeskTheme.textPrimary.opacity(configuration.isPressed ? 0.78 : 1),
                        in: RoundedRectangle(cornerRadius: 14, style: .continuous))
            .scaleEffect(configuration.isPressed ? 0.98 : 1)
            .animation(.easeOut(duration: 0.12), value: configuration.isPressed)
    }
}

struct TrackpadWell: View {
    let session: SessionController
    /// Sessions started so far; the how-to text only shows for the first few.
    @AppStorage("hint.trackpadSessions") private var sessionsSeen = 0
    @State private var counted = false

    var body: some View {
        ZStack {
            // Same corner as the Mac screen above it; the edge drawn inside so it stays one even hairline.
            RoundedRectangle(cornerRadius: DeskTheme.radius, style: .continuous)
                .fill(DeskTheme.trackpad)
                .overlay(RoundedRectangle(cornerRadius: DeskTheme.radius, style: .continuous).strokeBorder(DeskTheme.hairline, lineWidth: 1))
            if sessionsSeen <= 3 {
                VStack(alignment: .leading, spacing: 10) {
                    hintLine("hand.point.up.left", "Slide to move · tap to click")
                    hintLine("hand.draw", "Two fingers: scroll or right-click")
                    hintLine("hand.tap", "Hold to drag")
                }
                .font(DeskType.meta)
                .foregroundStyle(DeskTheme.textTertiary)
                .padding(24)
                .allowsHitTesting(false)
                .accessibilityHidden(true)
            }
            TrackpadView(session: session)
        }
        .onAppear {
            guard !counted else { return }
            counted = true
            sessionsSeen += 1
        }
    }

    private func hintLine(_ symbol: String, _ text: String) -> some View {
        HStack(spacing: 10) {
            Image(systemName: symbol).frame(width: 22)
            Text(text).fixedSize(horizontal: false, vertical: true)
        }
    }
}

struct ConnectionBadge: View {
    @ObservedObject var session: SessionController
    var body: some View {
        HStack(spacing: 5) {
            DeskDot(quality.color, size: 6)
            Image(systemName: quality.symbol)
                .font(.system(.caption2, weight: .semibold))
                .foregroundStyle(DeskTheme.textSecondary)
            if let ms = session.latencyMs {
                Text("\(ms) ms").font(.system(size: 11, weight: .medium, design: .monospaced))
            }
        }
        .padding(.horizontal, 8).padding(.vertical, 5)
        .background(DeskTheme.panel.opacity(0.92), in: Capsule())
        .overlay(Capsule().strokeBorder(DeskTheme.hairlineStrong))
        .accessibilityElement(children: .combine)
        .accessibilityLabel("Connection \(quality.label)")
    }

    private var quality: (symbol: String, color: Color, label: String) {
        guard let ms = session.latencyMs else { return ("wifi", DeskTheme.textSecondary, "measuring") }
        if ms < 60 { return ("wifi", DeskTheme.success, "excellent") }
        if ms < 150 { return ("wifi", DeskTheme.dotYellow, "fair") }
        return ("wifi.exclamationmark", DeskTheme.danger, "poor")
    }
}

/// The Mac apps in use (newest on the left; the Mac sends changes as they happen).
/// Settings live behind the top bar's "…", displays behind the connection pill.
struct AppDock: View {
    @ObservedObject var session: SessionController

    var body: some View {
        // Centered when the apps fit; scrolls from the left when they don't.
        GeometryReader { geo in
        ScrollViewReader { proxy in
            ScrollView(.horizontal, showsIndicators: false) {
                HStack(spacing: 2) {
                    Color.clear.frame(width: 0, height: 1).id("dock-start")
                    ForEach(session.apps.prefix(16)) { app in
                        Button { session.send(.launchApp(bundleID: app.bundleID)) } label: {
                            VStack(spacing: 4) {
                                Group {
                                    if let png = app.iconPNG, let img = UIImage(data: png) {
                                        Image(uiImage: img).resizable().interpolation(.high)
                                    } else {
                                        Image(systemName: "app.fill").resizable().foregroundStyle(DeskTheme.textSecondary)
                                    }
                                }
                                .frame(width: 30, height: 30)
                                .activeAppIcon(app.isActive)
                                Circle().fill(DeskTheme.textPrimary).frame(width: 4, height: 4)
                                    .opacity(app.isActive ? 1 : 0)
                                    .animation(ActiveAppStyle.fade, value: app.isActive)
                            }
                            .frame(width: 44, height: 52)
                            .contentShape(Rectangle())
                        }
                        .buttonStyle(.plain)
                        .simultaneousGesture(TapGesture().onEnded { UIImpactFeedbackGenerator(style: .light).impactOccurred() })
                        .accessibilityLabel("Switch to \(app.name)")
                        .accessibilityAddTraits(app.isActive ? .isSelected : [])
                    }
                }
                .padding(.horizontal, 8)
                .frame(minWidth: geo.size.width)
            }
            .scrollBounceBehavior(.basedOnSize, axes: .horizontal)
            // A newly opened Mac app appears at the left end: bring the row back so it's in view.
            .onChange(of: session.apps.map(\.id)) { old, new in
                if Set(new) != Set(old) { withAnimation(.snappy) { proxy.scrollTo("dock-start", anchor: .leading) } }
            }
        }
        }
        .frame(height: 58)
    }
}

/// Shortcut keys that scroll (Spotlight, return, copy, paste, undo, switch apps; esc lives on the Mac keyboard), a hairline,
/// then voice typing, keyboard and Emma, which stay put. Send clipboard lives in session settings.
struct ShortcutKeys: View {
    @ObservedObject var session: SessionController
    @Binding var panel: SessionView.Panel
    let onGeek: () -> Void

    var body: some View {
        HStack(spacing: 0) {
            ScrollView(.horizontal, showsIndicators: false) {
                HStack(spacing: 6) {
                    KeyCap(symbol: "magnifyingglass", label: "Spotlight") { session.keyTap(MacKey.space, [.command]) }
                    KeyCap(symbol: "return", label: "Return") { session.keyTap(MacKey.returnKey) }
                    KeyCap(text: "⌘C", label: "Copy") { session.keyTap(MacKey.c, [.command]) }
                    KeyCap(text: "⌘V", label: "Paste") { session.keyTap(MacKey.v, [.command]) }
                    KeyCap(text: "⌘Z", label: "Undo") { session.keyTap(MacKey.z, [.command]) }
                    KeyCap(text: "⌘⇥", label: "Switch apps") { session.keyTap(MacKey.tab, [.command]) }
                }
                .padding(.leading, 10)
                .padding(.trailing, 16)
            }
            // Fade the right edge so it's clear the row scrolls under the pinned keys.
            .mask {
                HStack(spacing: 0) {
                    Rectangle()
                    LinearGradient(colors: [.black, .black.opacity(0)], startPoint: .leading, endPoint: .trailing)
                        .frame(width: 16)
                }
            }
            Rectangle().fill(DeskTheme.hairline).frame(width: 1, height: 28)
                .padding(.horizontal, 6)
                .accessibilityHidden(true)
            HStack(spacing: 6) {
                KeyCap(symbol: panel == .voice ? "mic.fill" : "mic", label: panel == .voice ? "Close voice typing" : "Voice typing",
                       active: panel == .voice) {
                    panel = panel == .voice ? .trackpad : .voice
                }
                KeyCap(symbol: panel == .keyboard ? "keyboard.chevron.compact.down" : "keyboard", label: "Keyboard",
                       active: panel == .keyboard) {
                    panel = panel == .keyboard ? .trackpad : .keyboard
                }
                KeyCap(symbol: "sparkles", label: "Ask Emma", tint: DeskTheme.geek, fill: DeskTheme.geek.opacity(0.12), action: onGeek)
            }
            .padding(.trailing, 10)
        }
        .frame(height: 52)
    }
}

struct KeyCap: View {
    var text: String? = nil
    var symbol: String? = nil
    let label: String
    var active = false
    var tint: Color = DeskTheme.textPrimary
    /// Background when not active; the panel color unless set.
    var fill: Color? = nil
    let action: () -> Void

    var body: some View {
        Button(action: action) {
            Group {
                if let symbol { Image(systemName: symbol).font(.system(.callout, weight: .medium)) }
                else { Text(text ?? "").font(.system(.footnote, design: .monospaced, weight: .medium)) }
            }
            .foregroundStyle(active ? DeskTheme.background : tint)
            .padding(.horizontal, 8)
            .frame(minWidth: DeskTheme.minTouch, minHeight: DeskTheme.minTouch)
            .background(active ? DeskTheme.textPrimary : (fill ?? DeskTheme.panel),
                        in: RoundedRectangle(cornerRadius: DeskTheme.radiusSmall, style: .continuous))
            .overlay(RoundedRectangle(cornerRadius: DeskTheme.radiusSmall, style: .continuous)
                .strokeBorder(active ? Color.clear : DeskTheme.hairline))
        }
        .accessibilityLabel(label)
    }
}

struct ToolbarIcon: View {
    let symbol: String
    let label: String
    var active = false
    var tint: Color = DeskTheme.textPrimary
    let action: () -> Void

    var body: some View {
        Button(action: action) {
            Image(systemName: symbol)
                .font(.system(.callout, weight: .medium))
                .foregroundStyle(active ? DeskTheme.background : tint)
                .frame(width: DeskTheme.minTouch, height: DeskTheme.minTouch)
                .background(active ? DeskTheme.textPrimary : Color.clear, in: Circle())
        }
        .accessibilityLabel(label)
    }
}

struct TextKey: View {
    let text: String
    let label: String
    let action: () -> Void
    var body: some View {
        Button(action: action) {
            Text(text)
                .font(.system(.footnote, design: .monospaced, weight: .medium))
                .foregroundStyle(DeskTheme.textPrimary)
                .frame(minWidth: DeskTheme.minTouch, minHeight: DeskTheme.minTouch)
        }
        .accessibilityLabel(label)
    }
}

struct ConnectingView: View {
    let name: String
    let text: String
    let onCancel: () -> Void
    var body: some View {
        VStack(spacing: 18) {
            Spacer()
            ProgressView().controlSize(.large).tint(DeskTheme.textPrimary)
            HStack(spacing: 8) {
                Text(name).font(.system(size: 30, weight: .light)).tracking(-0.6)
                DeskDot(DeskTheme.dot(for: name), size: 8)
            }
            Text(text).font(DeskType.meta).foregroundStyle(DeskTheme.textSecondary).multilineTextAlignment(.center)
            Spacer()
            Button("Cancel", action: onCancel)
                .buttonStyle(.desk(.secondary))
                .padding(.horizontal, 24).padding(.bottom, 20)
        }
        .foregroundStyle(DeskTheme.textPrimary)
        .padding(.horizontal, 24)
    }
}

/// Shown when a connection drops or can't be made: a picture of the broken link, what Desk is doing
/// about it (reconnecting by itself after a drop), what to check, and the next steps.
struct FailedView: View {
    @ObservedObject var session: SessionController
    let reason: String
    let onClose: () -> Void

    private var name: String { session.mac.name }
    private var retrying: Bool { session.retryAttempt > 0 }
    private var canWake: Bool { session.mac.macAddress != nil }

    private var title: String {
        switch session.failure {
        case .lost: return "Connection lost"
        case .unreachable: return "Can’t reach your Mac"
        case .notPaired: return "Pair this iPhone again"
        case .other: return "Can’t connect"
        }
    }

    private var subtitle: String {
        switch session.failure {
        case .lost: return "\(name) stopped answering."
        case .unreachable: return "\(name) may be asleep, or on another network."
        case .notPaired, .other: return reason
        }
    }

    var body: some View {
        VStack(spacing: 20) {
            Spacer(minLength: 12)
            BrokenLink(macSymbol: session.mac.symbol, tint: session.failure == .lost ? DeskTheme.dotYellow : DeskTheme.danger)
            VStack(spacing: 6) {
                Text(title).font(.system(size: 30, weight: .light)).tracking(-0.6)
                Text(subtitle).font(.system(size: 16)).foregroundStyle(DeskTheme.textSecondary)
                    .fixedSize(horizontal: false, vertical: true)
            }
            .multilineTextAlignment(.center)
            .accessibilityElement(children: .combine)

            if retrying {
                HStack(spacing: 12) {
                    ProgressView().tint(DeskTheme.textPrimary)
                    Text(session.waking ? "Waking the Mac, then reconnecting…" : "Reconnecting automatically…")
                        .font(.system(size: 15))
                    Spacer(minLength: 4)
                    Text("try \(session.retryAttempt) of \(session.maxRetries)")
                        .font(DeskType.meta).foregroundStyle(DeskTheme.success)
                }
                .padding(.horizontal, 16).frame(minHeight: 52)
                .background(DeskTheme.panel, in: RoundedRectangle(cornerRadius: DeskTheme.radiusCard, style: .continuous))
                .overlay(RoundedRectangle(cornerRadius: DeskTheme.radiusCard, style: .continuous).strokeBorder(DeskTheme.hairline))
                .accessibilityElement(children: .combine)
            }

            if session.failure != .notPaired {
                VStack(spacing: 0) {
                    if session.failure == .unreachable && canWake {
                        CheckRow(symbol: "moon.zzz", title: "Wake it from here",
                                 detail: "Works when the Mac allows wake for network access.")
                    } else {
                        CheckRow(symbol: "sun.max", title: "Is the Mac awake?",
                                 detail: "A closed lid or sleep cuts the connection.")
                    }
                    Rectangle().fill(DeskTheme.hairline).frame(height: 1).padding(.leading, 56)
                    CheckRow(symbol: "wifi", title: "Same Wi-Fi as this iPhone?",
                             detail: "Away from home, use Tailscale on both.")
                    Rectangle().fill(DeskTheme.hairline).frame(height: 1).padding(.leading, 56)
                    CheckRow(symbol: "menubar.rectangle", title: "Is Desk still open on the Mac?",
                             detail: "Look for the green pill in the menu bar.")
                }
                .background(DeskTheme.panel, in: RoundedRectangle(cornerRadius: DeskTheme.radiusCard, style: .continuous))
                .overlay(RoundedRectangle(cornerRadius: DeskTheme.radiusCard, style: .continuous).strokeBorder(DeskTheme.hairline))
            }

            Spacer(minLength: 12)

            VStack(spacing: 10) {
                if session.failure == .unreachable && canWake {
                    FailureButton(title: "Wake Mac and connect", symbol: "moon.zzz", primary: true) { session.wakeAndConnect() }
                    FailureButton(title: "Try again", symbol: "arrow.clockwise", primary: false) { session.retryNow() }
                } else if session.failure == .notPaired {
                    FailureButton(title: "Back to my Macs", symbol: nil, primary: true, action: onClose)
                } else {
                    FailureButton(title: retrying ? "Reconnect now" : "Try again", symbol: "arrow.clockwise", primary: true) {
                        session.retryNow()
                    }
                    if canWake {
                        FailureButton(title: "Wake Mac", symbol: "moon.zzz", primary: false) { session.wakeAndConnect() }
                    }
                }
                if session.failure != .notPaired {
                    Button(action: onClose) {
                        Text("Back to my Macs").font(.system(size: 16, weight: .semibold)).foregroundStyle(DeskTheme.textSecondary)
                            .frame(maxWidth: .infinity, minHeight: 44)
                    }
                }
            }
            .padding(.bottom, 12)
        }
        .foregroundStyle(DeskTheme.textPrimary)
        .padding(.horizontal, 20)
        .animation(.easeOut(duration: 0.2), value: retrying)
    }
}

private struct BrokenLink: View {
    let macSymbol: String
    let tint: Color
    var body: some View {
        HStack(spacing: 10) {
            tile("iphone")
            HStack(spacing: 6) {
                dots
                Image(systemName: "xmark")
                    .font(.system(size: 13, weight: .heavy))
                    .foregroundStyle(DeskTheme.background)
                    .frame(width: 30, height: 30)
                    .background(tint, in: Circle())
                dots
            }
            tile(macSymbol)
        }
        .accessibilityHidden(true)
    }
    private var dots: some View {
        HStack(spacing: 6) {
            ForEach(0..<2, id: \.self) { _ in Circle().fill(DeskTheme.textTertiary).frame(width: 6, height: 6) }
        }
    }
    private func tile(_ symbol: String) -> some View {
        Image(systemName: symbol)
            .font(.system(size: 26))
            .frame(width: 64, height: 64)
            .background(DeskTheme.panel, in: RoundedRectangle(cornerRadius: 18, style: .continuous))
            .overlay(RoundedRectangle(cornerRadius: 18, style: .continuous).strokeBorder(DeskTheme.hairlineStrong))
    }
}

private struct CheckRow: View {
    let symbol: String
    let title: String
    let detail: String
    var body: some View {
        HStack(alignment: .top, spacing: 12) {
            Image(systemName: symbol)
                .font(.system(size: 15, weight: .semibold))
                .foregroundStyle(DeskTheme.textSecondary)
                .frame(width: 30, height: 30)
                .background(DeskTheme.panelRaised, in: RoundedRectangle(cornerRadius: 9, style: .continuous))
                .overlay(RoundedRectangle(cornerRadius: 9, style: .continuous).strokeBorder(DeskTheme.hairlineStrong))
            VStack(alignment: .leading, spacing: 2) {
                Text(title).font(.system(size: 15, weight: .semibold))
                Text(detail).font(.system(size: 13)).foregroundStyle(DeskTheme.textSecondary)
                    .fixedSize(horizontal: false, vertical: true)
            }
            Spacer(minLength: 0)
        }
        .padding(.horizontal, 14).padding(.vertical, 12)
        .accessibilityElement(children: .combine)
    }
}

private struct FailureButton: View {
    let title: String
    let symbol: String?
    let primary: Bool
    let action: () -> Void
    var body: some View {
        Button(action: action) {
            HStack(spacing: 8) {
                if let symbol { Image(systemName: symbol) }
                Text(title)
            }
        }
        .buttonStyle(.desk(primary ? .primary : .secondary))
    }
}
