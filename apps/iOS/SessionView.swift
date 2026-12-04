import SwiftUI

/// Live session. Portrait: Mac screen on top, toolbar, then trackpad or keyboard (the reference layout).
/// Landscape: the screen fills the phone with a floating toolbar; tap the screen to click.
struct SessionView: View {
    @ObservedObject var session: SessionController
    let onClose: () -> Void

    enum Panel { case trackpad, keyboard }
    @State private var panel: Panel = .trackpad
    @State private var showSettings = false
    @State private var showGeek = false
    @State private var showDisplays = false
    @StateObject private var dictation = Dictation()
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
                    ConnectingView(name: session.mac.name, text: text, onCancel: close)
                case .failed(let reason):
                    FailedView(name: session.mac.name, reason: reason, onRetry: { session.connect() }, onClose: close)
                case .idle, .ended:
                    ConnectingView(name: session.mac.name, text: "Disconnected", onCancel: close)
                }
                HardwareKeyboardCapture(session: session,
                                        enabled: hardwareKeyboard && session.isConnected && !showSettings && !showGeek)
                    .frame(width: 1, height: 1).opacity(0.01)
                    .accessibilityHidden(true)
                    .onAppear { session.orientationChanged(landscape: landscape, initial: true) }
                    .onChange(of: landscape) { _, l in session.orientationChanged(landscape: l) }
                if let notice = session.notice ?? dictation.error ?? (dictation.isListening ? listeningText : nil) {
                    VStack {
                        Text(notice)
                            .font(.system(.footnote, weight: .medium))
                            .multilineTextAlignment(.center)
                            .padding(.horizontal, 16).padding(.vertical, 10)
                            .background(.ultraThinMaterial, in: Capsule())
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
        .statusBarHidden(session.isConnected)
        .persistentSystemOverlays(.hidden)
        .animation(.easeOut(duration: 0.2), value: session.notice)
        .sheet(isPresented: $showSettings) {
            SessionSettingsView(session: session, onDisconnect: close)
        }
        .sheet(isPresented: $showGeek) {
            GeekSquadView(session: session)
        }
        .confirmationDialog("Display", isPresented: $showDisplays, titleVisibility: .visible) {
            ForEach(session.displays) { d in
                Button("\(d.name) · \(d.width)×\(d.height)\(d.id == session.activeDisplay ? " ✓" : "")") {
                    session.send(.selectDisplay(id: d.id))
                }
            }
            Button(UserDefaults.standard.bool(forKey: Prefs.phoneDisplay) ? "Remove iPhone display" : "Add iPhone-sized display") {
                let on = !UserDefaults.standard.bool(forKey: Prefs.phoneDisplay)
                UserDefaults.standard.set(on, forKey: Prefs.phoneDisplay)
                session.setPhoneDisplay(on)
            }
            Button(fillScreen ? "Fit screen" : "Fill screen") { fillScreen.toggle() }
        }
    }

    private var listeningText: String {
        dictation.transcript.isEmpty ? "Listening… tap the mic again to type it on your Mac" : dictation.transcript
    }

    private func close() {
        session.disconnect()
        onClose()
    }

    // MARK: Layouts

    private func portraitLayout(_ geo: GeometryProxy) -> some View {
        let aspect = session.frameSize.height / max(session.frameSize.width, 1)
        let screenHeight = min(geo.size.width * aspect, geo.size.height * (panel == .keyboard ? 0.42 : 0.5))
        return VStack(spacing: 0) {
            ZStack(alignment: .topTrailing) {
                ScreenView(session: session, fill: fillScreen).overlay { ScreenPlaceholder(session: session) }
                    .frame(height: screenHeight)
                    .clipShape(RoundedRectangle(cornerRadius: 14, style: .continuous))
                ConnectionBadge(session: session)
                    .padding(8)
            }
            .padding(.horizontal, 6)
            .padding(.top, 4)

            SessionToolbar(session: session, panel: $panel, dictation: dictation,
                           onSettings: { showSettings = true }, onGeek: { showGeek = true },
                           onDisplays: { showDisplays = true })
                .padding(.vertical, 8)

            Group {
                switch panel {
                case .trackpad:
                    TrackpadWell(session: session)
                case .keyboard:
                    MacKeyboardView(session: session)
                        .padding(.horizontal, 6)
                }
            }
            .padding(.horizontal, 8)

            BottomBar(session: session, panel: $panel, dictation: dictation, onGeek: { showGeek = true })
                .padding(.horizontal, 12)
                .padding(.vertical, 8)
        }
    }

    @State private var showLandscapeTrackpad = false

    private func landscapeLayout(_ geo: GeometryProxy) -> some View {
        ZStack(alignment: .bottom) {
            ScreenView(session: session, fill: fillScreen).overlay { ScreenPlaceholder(session: session) }.ignoresSafeArea()
            VStack(spacing: 8) {
                if showLandscapeTrackpad {
                    TrackpadWell(session: session)
                        .frame(width: min(360, geo.size.width * 0.45), height: min(200, geo.size.height * 0.5))
                        .frame(maxWidth: .infinity, alignment: .trailing)
                        .padding(.trailing, 12)
                }
                if panel == .keyboard {
                    MacKeyboardView(session: session)
                        .frame(height: geo.size.height * 0.55)
                        .padding(8)
                        .background(DeskTheme.background.opacity(0.92), in: RoundedRectangle(cornerRadius: 18, style: .continuous))
                        .padding(.horizontal, 40)
                }
                HStack(spacing: 8) {
                    SessionToolbar(session: session, panel: $panel, dictation: dictation,
                                   onSettings: { showSettings = true }, onGeek: { showGeek = true },
                                   onDisplays: { showDisplays = true })
                    ToolbarIcon(symbol: "hand.point.up.left", label: "Trackpad", active: showLandscapeTrackpad) {
                        showLandscapeTrackpad.toggle()
                    }
                }
                .padding(6)
                .background(.ultraThinMaterial, in: Capsule())
                .padding(.bottom, 6)
                .padding(.horizontal, 30)
            }
            ConnectionBadge(session: session)
                .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .topTrailing)
                .padding(10)
        }
    }
}

struct TrackpadWell: View {
    let session: SessionController
    /// Sessions started so far; the how-to text only shows for the first few.
    @AppStorage("hint.trackpadSessions") private var sessionsSeen = 0
    @State private var counted = false

    var body: some View {
        ZStack {
            RoundedRectangle(cornerRadius: DeskTheme.radiusLarge, style: .continuous)
                .fill(DeskTheme.trackpad)
                .overlay(RoundedRectangle(cornerRadius: DeskTheme.radiusLarge, style: .continuous).stroke(DeskTheme.hairline))
            if sessionsSeen <= 3 {
                VStack(spacing: 8) {
                    Image(systemName: "hand.point.up.left").font(.system(size: 22))
                    Text("Slide to move · tap to click\ntwo fingers to scroll or right-click · hold to drag")
                        .font(.footnote)
                        .multilineTextAlignment(.center)
                }
                .foregroundStyle(DeskTheme.textTertiary)
                .padding(30)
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
}

struct ConnectionBadge: View {
    @ObservedObject var session: SessionController
    var body: some View {
        HStack(spacing: 5) {
            Image(systemName: quality.symbol)
                .font(.system(.caption2, weight: .semibold))
                .foregroundStyle(quality.color)
            if let ms = session.latencyMs {
                Text("\(ms) ms").font(.system(.caption2, design: .rounded, weight: .semibold))
            }
        }
        .padding(.horizontal, 8).padding(.vertical, 5)
        .background(.ultraThinMaterial, in: Capsule())
        .accessibilityElement(children: .combine)
        .accessibilityLabel("Connection \(quality.label)")
    }

    private var quality: (symbol: String, color: Color, label: String) {
        guard let ms = session.latencyMs else { return ("wifi", DeskTheme.textSecondary, "measuring") }
        if ms < 60 { return ("wifi", DeskTheme.success, "excellent") }
        if ms < 150 { return ("wifi", DeskTheme.warning, "fair") }
        return ("wifi.exclamationmark", DeskTheme.danger, "poor")
    }
}

/// Row under the screen: settings, display, the Mac apps in use (newest on the left, the Mac sends changes as they happen), then shortcut keys.
struct SessionToolbar: View {
    @ObservedObject var session: SessionController
    @Binding var panel: SessionView.Panel
    @ObservedObject var dictation: Dictation
    let onSettings: () -> Void
    let onGeek: () -> Void
    let onDisplays: () -> Void

    var body: some View {
        ScrollViewReader { proxy in
        ScrollView(.horizontal, showsIndicators: false) {
            HStack(spacing: 4) {
                ToolbarIcon(symbol: "gearshape.fill", label: "Settings", action: onSettings)
                    .id("dock-start")
                ToolbarIcon(symbol: "display", label: "Displays", action: onDisplays)
                ForEach(session.apps.prefix(16)) { app in
                    Button { session.send(.launchApp(bundleID: app.bundleID)) } label: {
                        Group {
                            if let png = app.iconPNG, let img = UIImage(data: png) {
                                Image(uiImage: img).resizable().interpolation(.high)
                            } else {
                                Image(systemName: "app.fill").resizable().foregroundStyle(DeskTheme.textSecondary)
                            }
                        }
                        .frame(width: 26, height: 26)
                        .overlay(alignment: .bottom) {
                            if app.isActive { Circle().fill(Color.white.opacity(0.8)).frame(width: 3, height: 3).offset(y: 5) }
                        }
                        .frame(width: 44, height: DeskTheme.minTouch)
                        .contentShape(Rectangle())
                    }
                    .buttonStyle(.plain)
                    .simultaneousGesture(TapGesture().onEnded { UIImpactFeedbackGenerator(style: .light).impactOccurred() })
                    .accessibilityLabel("Switch to \(app.name)")
                }
                Divider().frame(height: 22).overlay(DeskTheme.hairline)
                TextKey(text: "esc", label: "Escape") { session.keyTap(MacKey.escape) }
                ToolbarIcon(symbol: "return", label: "Return") { session.keyTap(MacKey.returnKey) }
                TextKey(text: "⌘C", label: "Copy") { session.keyTap(MacKey.c, [.command]) }
                TextKey(text: "⌘V", label: "Paste") { session.keyTap(MacKey.v, [.command]) }
                TextKey(text: "⌘Z", label: "Undo") { session.keyTap(MacKey.z, [.command]) }
                TextKey(text: "⌘⇥", label: "Switch apps") { session.keyTap(MacKey.tab, [.command]) }
                ToolbarIcon(symbol: dictation.isListening ? "mic.fill" : "mic", label: "Dictate",
                            active: dictation.isListening) {
                    dictation.toggle { text in session.send(.typeText(text)) }
                }
                ToolbarIcon(symbol: panel == .keyboard ? "keyboard.chevron.compact.down" : "keyboard", label: "Keyboard",
                            active: panel == .keyboard) {
                    panel = panel == .keyboard ? .trackpad : .keyboard
                }
                ToolbarIcon(symbol: "sparkles", label: "Geek Squad", tint: DeskTheme.geek, action: onGeek)
            }
            .padding(.horizontal, 10)
        }
        // A newly opened Mac app appears at the left end: bring the row back so it's in view.
        .onChange(of: session.apps.map(\.id)) { old, new in
            if Set(new) != Set(old) { withAnimation(.snappy) { proxy.scrollTo("dock-start", anchor: .leading) } }
        }
        }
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
                .foregroundStyle(active ? DeskTheme.accent : tint)
                .frame(width: DeskTheme.minTouch, height: DeskTheme.minTouch)
                .background(active ? DeskTheme.accent.opacity(0.18) : Color.clear, in: Circle())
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
                .font(.system(.footnote, design: .rounded, weight: .semibold))
                .foregroundStyle(DeskTheme.textPrimary)
                .frame(minWidth: DeskTheme.minTouch, minHeight: DeskTheme.minTouch)
        }
        .accessibilityLabel(label)
    }
}

/// Bottom row from the reference: quick actions left, big blue mic center, return/⌘ right.
struct BottomBar: View {
    @ObservedObject var session: SessionController
    @Binding var panel: SessionView.Panel
    @ObservedObject var dictation: Dictation
    let onGeek: () -> Void

    var body: some View {
        HStack {
            HStack(spacing: 2) {
                ToolbarIcon(symbol: panel == .keyboard ? "hand.point.up.left" : "keyboard", label: panel == .keyboard ? "Trackpad" : "Keyboard") {
                    panel = panel == .keyboard ? .trackpad : .keyboard
                }
                ToolbarIcon(symbol: "doc.on.clipboard", label: "Send clipboard to Mac") { session.sendClipboard() }
                ToolbarIcon(symbol: "sparkles", label: "Geek Squad", tint: DeskTheme.geek, action: onGeek)
            }
            .background(DeskTheme.panelRaised, in: Capsule())
            Spacer()
            Button {
                dictation.toggle { text in session.send(.typeText(text)) }
            } label: {
                Image(systemName: dictation.isListening ? "waveform" : "mic.fill")
                    .font(.system(.title3, weight: .semibold))
                    .foregroundStyle(.white)
                    .frame(width: 54, height: 54)
                    .background(dictation.isListening ? DeskTheme.danger : DeskTheme.accent, in: Circle())
                    .shadow(color: DeskTheme.accent.opacity(0.45), radius: 10, y: 3)
            }
            .accessibilityLabel(dictation.isListening ? "Stop dictation" : "Dictate text to the Mac")
            Spacer()
            HStack(spacing: 2) {
                ToolbarIcon(symbol: "return", label: "Return") { session.keyTap(MacKey.returnKey) }
                ToolbarIcon(symbol: "command", label: "Spotlight") { session.keyTap(MacKey.space, [.command]) }
            }
            .background(DeskTheme.panelRaised, in: Capsule())
        }
    }
}

struct ConnectingView: View {
    let name: String
    let text: String
    let onCancel: () -> Void
    var body: some View {
        VStack(spacing: 18) {
            Spacer()
            ProgressView().controlSize(.large).tint(.white)
            Text(name).font(.system(.title2, weight: .bold))
            Text(text).font(.system(.subheadline)).foregroundStyle(DeskTheme.textSecondary).multilineTextAlignment(.center)
            Spacer()
            Button("Cancel", action: onCancel)
                .font(.headline)
                .frame(maxWidth: .infinity, minHeight: 52)
                .background(DeskTheme.panelRaised, in: RoundedRectangle(cornerRadius: DeskTheme.radius, style: .continuous))
                .padding(.horizontal, 24).padding(.bottom, 20)
        }
        .foregroundStyle(DeskTheme.textPrimary)
        .padding(.horizontal, 24)
    }
}

struct FailedView: View {
    let name: String
    let reason: String
    let onRetry: () -> Void
    let onClose: () -> Void
    var body: some View {
        VStack(spacing: 16) {
            Spacer()
            Image(systemName: "bolt.horizontal.circle")
                .font(.system(.largeTitle)).foregroundStyle(DeskTheme.warning)
            Text("Can't connect to \(name)").font(.system(.title2, weight: .bold)).multilineTextAlignment(.center)
            Text(reason).font(.system(.subheadline)).foregroundStyle(DeskTheme.textSecondary).multilineTextAlignment(.center)
            Spacer()
            Button(action: onRetry) {
                Text("Try again").font(.headline).foregroundStyle(.white)
                    .frame(maxWidth: .infinity, minHeight: 52)
                    .background(DeskTheme.accent, in: RoundedRectangle(cornerRadius: DeskTheme.radius, style: .continuous))
            }
            Button(action: onClose) {
                Text("Back to my Macs").font(.headline).foregroundStyle(DeskTheme.textPrimary)
                    .frame(maxWidth: .infinity, minHeight: 52)
                    .background(DeskTheme.panelRaised, in: RoundedRectangle(cornerRadius: DeskTheme.radius, style: .continuous))
            }
            .padding(.bottom, 20)
        }
        .foregroundStyle(DeskTheme.textPrimary)
        .padding(.horizontal, 24)
    }
}
