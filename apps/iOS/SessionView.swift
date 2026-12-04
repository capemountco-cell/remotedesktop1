import SwiftUI

/// Live session. Portrait: top bar, the Mac screen, app dock, shortcut keys, then Touch / Trackpad or the keyboard.
/// Landscape: the screen fills the phone with a floating bar; tap the screen to click.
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

    /// Portrait, as in the regular-iPhone design: top bar, the Mac screen as large as it fits,
    /// the app dock, shortcut keys, then Touch / Trackpad (or the Mac keyboard).
    private func portraitLayout(_ geo: GeometryProxy) -> some View {
        let aspect = session.frameSize.height / max(session.frameSize.width, 1)
        let chrome: CGFloat = 52 + 58 + 52          // top bar, dock, shortcut keys
        let bottom: CGFloat
        switch (panel, inputMode) {
        case (.keyboard, _): bottom = max(250, geo.size.height * 0.36)
        case (_, .trackpad): bottom = max(220, geo.size.height * 0.34)
        case (_, .touch): bottom = 64             // just the Touch / Trackpad switch
        }
        let screenHeight = max(120, min(geo.size.width * aspect, geo.size.height - chrome - bottom - 12))
        // The most room the screen gets (touch mode): the iPhone-sized display is made this exact shape.
        let touchArea = CGSize(width: geo.size.width - 12, height: geo.size.height - chrome - 64 - 12)
        return VStack(spacing: 0) {
            SessionTopBar(session: session, onDone: close, onMore: { showSettings = true })
            ScreenView(session: session, fill: fillScreen).overlay { ScreenPlaceholder(session: session) }
                .frame(height: screenHeight)
                .clipShape(RoundedRectangle(cornerRadius: 14, style: .continuous))
                .padding(.horizontal, 6)
                .padding(.top, 2)
            AppDock(session: session, onSettings: { showSettings = true }, onDisplays: { showDisplays = true })
            ShortcutKeys(session: session, panel: $panel, dictation: dictation, onGeek: { showGeek = true })
            Group {
                if panel == .keyboard {
                    MacKeyboardView(session: session).padding(.horizontal, 6)
                } else {
                    InputArea(session: session, mode: $inputModeRaw)
                }
            }
            .frame(maxHeight: .infinity)
            .padding(.horizontal, 8)
            .padding(.top, 4)
            .padding(.bottom, 6)
        }
        .onAppear { session.portraitScreenArea = touchArea }
        .onChange(of: touchArea) { _, a in session.portraitScreenArea = a }
    }

    private var inputMode: InputMode { InputMode(rawValue: inputModeRaw) ?? .touch }
    @AppStorage("session.inputMode") private var inputModeRaw = InputMode.touch.rawValue
    @State private var showLandscapeTrackpad = false

    /// Landscape: the Mac edge to edge, with Done, the dock and trackpad / keyboard along the bottom.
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
                HStack(spacing: 6) {
                    Button(action: close) {
                        Text("Done").font(.subheadline.weight(.semibold)).padding(.horizontal, 14)
                            .frame(minHeight: DeskTheme.minTouch)
                            .background(DeskTheme.panel, in: Capsule())
                    }
                    .foregroundStyle(DeskTheme.textPrimary)
                    AppDock(session: session, onSettings: { showSettings = true }, onDisplays: { showDisplays = true })
                    ToolbarIcon(symbol: "hand.point.up.left", label: "Trackpad", active: showLandscapeTrackpad) {
                        showLandscapeTrackpad.toggle()
                    }
                    ToolbarIcon(symbol: panel == .keyboard ? "keyboard.chevron.compact.down" : "keyboard", label: "Keyboard",
                                active: panel == .keyboard) {
                        panel = panel == .keyboard ? .trackpad : .keyboard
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

enum InputMode: String { case touch, trackpad }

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
            }
            Spacer(minLength: 4)
            HStack(spacing: 6) {
                Circle().fill(dotColor).frame(width: 8, height: 8)
                Text(session.mac.name).font(.subheadline.weight(.semibold)).lineLimit(1)
                if let ms = session.latencyMs {
                    Text("\(ms) ms").font(.caption).foregroundStyle(DeskTheme.textSecondary).monospacedDigit()
                }
            }
            .padding(.horizontal, 12).frame(height: 32)
            .background(DeskTheme.panel, in: Capsule())
            .accessibilityElement(children: .combine)
            Spacer(minLength: 4)
            Button {
                phoneDisplay.toggle()
                session.setPhoneDisplay(phoneDisplay)
            } label: {
                Image(systemName: "iphone").font(.system(.callout, weight: .medium))
                    .foregroundStyle(phoneDisplay ? DeskTheme.accent : DeskTheme.textPrimary)
                    .frame(width: DeskTheme.minTouch, height: DeskTheme.minTouch)
                    .background(phoneDisplay ? DeskTheme.accent.opacity(0.18) : DeskTheme.panel, in: Circle())
            }
            .accessibilityLabel(phoneDisplay ? "Use the Mac's own screen" : "Fit the Mac screen to this iPhone")
            Button(action: onMore) {
                Image(systemName: "ellipsis").font(.system(.callout, weight: .semibold))
                    .frame(width: DeskTheme.minTouch, height: DeskTheme.minTouch)
                    .background(DeskTheme.panel, in: Circle())
            }
            .accessibilityLabel("Session settings")
        }
        .foregroundStyle(DeskTheme.textPrimary)
        .padding(.horizontal, 12)
        .frame(height: 52)
    }

    private var dotColor: Color {
        guard let ms = session.latencyMs else { return DeskTheme.textSecondary }
        return ms < 60 ? DeskTheme.success : ms < 150 ? DeskTheme.warning : DeskTheme.danger
    }
}

/// Touch the screen / Trackpad switch, with the trackpad under it when chosen (or when there's room for it).
struct InputArea: View {
    let session: SessionController
    @Binding var mode: String

    var body: some View {
        VStack(spacing: 6) {
            Picker("Input", selection: $mode) {
                Text("Touch the screen").tag(InputMode.touch.rawValue)
                Text("Trackpad").tag(InputMode.trackpad.rawValue)
            }
            .pickerStyle(.segmented)
            .controlSize(.large)
            GeometryReader { g in
                if mode == InputMode.trackpad.rawValue || g.size.height > 110 {
                    TrackpadWell(session: session)
                } else {
                    Text("Tap anything on the screen above. Pinch to zoom.")
                        .font(.footnote).foregroundStyle(DeskTheme.textTertiary)
                        .frame(maxWidth: .infinity, maxHeight: .infinity)
                }
            }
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

/// The Mac apps in use (newest on the left; the Mac sends changes as they happen), after Settings and Displays.
struct AppDock: View {
    @ObservedObject var session: SessionController
    let onSettings: () -> Void
    let onDisplays: () -> Void

    var body: some View {
        ScrollViewReader { proxy in
            ScrollView(.horizontal, showsIndicators: false) {
                HStack(spacing: 2) {
                    ToolbarIcon(symbol: "gearshape.fill", label: "Settings", action: onSettings)
                        .id("dock-start")
                    ToolbarIcon(symbol: "display", label: "Displays", action: onDisplays)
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
                                Circle().fill(app.isActive ? Color.white.opacity(0.8) : .clear).frame(width: 4, height: 4)
                            }
                            .frame(width: 44, height: 52)
                            .contentShape(Rectangle())
                        }
                        .buttonStyle(.plain)
                        .simultaneousGesture(TapGesture().onEnded { UIImpactFeedbackGenerator(style: .light).impactOccurred() })
                        .accessibilityLabel("Switch to \(app.name)")
                    }
                }
                .padding(.horizontal, 8)
            }
            // A newly opened Mac app appears at the left end: bring the row back so it's in view.
            .onChange(of: session.apps.map(\.id)) { old, new in
                if Set(new) != Set(old) { withAnimation(.snappy) { proxy.scrollTo("dock-start", anchor: .leading) } }
            }
        }
        .frame(height: 58)
    }
}

/// esc, return, copy, paste, undo, switch apps, Spotlight, clipboard, dictation, keyboard, Geek Squad.
struct ShortcutKeys: View {
    @ObservedObject var session: SessionController
    @Binding var panel: SessionView.Panel
    @ObservedObject var dictation: Dictation
    let onGeek: () -> Void

    var body: some View {
        ScrollView(.horizontal, showsIndicators: false) {
            HStack(spacing: 6) {
                KeyCap(text: "esc", label: "Escape") { session.keyTap(MacKey.escape) }
                KeyCap(symbol: "return", label: "Return") { session.keyTap(MacKey.returnKey) }
                KeyCap(text: "⌘C", label: "Copy") { session.keyTap(MacKey.c, [.command]) }
                KeyCap(text: "⌘V", label: "Paste") { session.keyTap(MacKey.v, [.command]) }
                KeyCap(text: "⌘Z", label: "Undo") { session.keyTap(MacKey.z, [.command]) }
                KeyCap(text: "⌘⇥", label: "Switch apps") { session.keyTap(MacKey.tab, [.command]) }
                KeyCap(symbol: "magnifyingglass", label: "Spotlight") { session.keyTap(MacKey.space, [.command]) }
                KeyCap(symbol: "doc.on.clipboard", label: "Send clipboard to Mac") { session.sendClipboard() }
                KeyCap(symbol: dictation.isListening ? "waveform" : "mic", label: dictation.isListening ? "Stop dictation" : "Dictate",
                       active: dictation.isListening) {
                    dictation.toggle { text in session.send(.typeText(text)) }
                }
                KeyCap(symbol: panel == .keyboard ? "keyboard.chevron.compact.down" : "keyboard", label: "Keyboard",
                       active: panel == .keyboard) {
                    panel = panel == .keyboard ? .trackpad : .keyboard
                }
                KeyCap(symbol: "sparkles", label: "Geek Squad", tint: DeskTheme.geek, action: onGeek)
            }
            .padding(.horizontal, 10)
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
    let action: () -> Void

    var body: some View {
        Button(action: action) {
            Group {
                if let symbol { Image(systemName: symbol).font(.system(.callout, weight: .medium)) }
                else { Text(text ?? "").font(.system(.footnote, design: .rounded, weight: .semibold)) }
            }
            .foregroundStyle(active ? DeskTheme.accent : tint)
            .padding(.horizontal, 8)
            .frame(minWidth: DeskTheme.minTouch, minHeight: DeskTheme.minTouch)
            .background(active ? DeskTheme.accent.opacity(0.18) : DeskTheme.panel,
                        in: RoundedRectangle(cornerRadius: DeskTheme.radiusSmall, style: .continuous))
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
