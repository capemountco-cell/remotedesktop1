import SwiftUI

/// In-session settings, laid out like the reference (dark grouped list, Done at top right).
struct SessionSettingsView: View {
    @ObservedObject var session: SessionController
    let onDisconnect: () -> Void
    @Environment(\.dismiss) private var dismiss
    @AppStorage(Prefs.sensitivity) private var sensitivity = 1.2
    @AppStorage(Prefs.naturalScroll) private var naturalScroll = true
    @AppStorage(Prefs.haptics) private var haptics = true
    @AppStorage(Prefs.qualityPreset) private var qualityPreset = 1
    @AppStorage(Prefs.fillScreen) private var fillScreen = false
    @AppStorage(Prefs.hardwareKeyboard) private var hardwareKeyboard = true
    @AppStorage(Prefs.voiceReplies) private var voiceReplies = true
    @AppStorage(Prefs.shareScreenWithAI) private var shareScreen = true
    @AppStorage(Prefs.phoneDisplay) private var phoneDisplay = false
    @State private var confirmSleep = false

    var body: some View {
        NavigationStack {
            List {
                Section("Connection") {
                    LabeledContent {
                        Text(session.mac.name).foregroundStyle(DeskTheme.textSecondary)
                    } label: { Label("Your Mac", systemImage: session.mac.symbol) }
                    NavigationLink {
                        ConnectionCheckView(session: session)
                    } label: { Label("Connection check", systemImage: "waveform.path.ecg") }
                    Picker(selection: $qualityPreset) {
                        ForEach(Array(StreamSettings.presets.enumerated()), id: \.offset) { i, p in Text(p.name).tag(i) }
                    } label: { Label("Picture quality", systemImage: "sparkles.tv") }
                    .onChange(of: qualityPreset) { _, _ in session.applyQualityPreset() }
                }

                Section {
                    LabeledContent("Mac model", value: session.welcome?.macModel ?? "—")
                    LabeledContent("macOS", value: session.welcome?.osVersion ?? "—")
                    LabeledContent("Desk on this Mac", value: session.welcome?.appVersion ?? "—")
                    LabeledContent("Desk ID", value: DeskID.format(session.mac.deskID))
                } header: { Text("Mac companion") } footer: {
                    Text("Get Desk for Mac at desk website › Download.")
                }

                Section("Display") {
                    Picker(selection: $fillScreen) {
                        Text("Fit screen").tag(false)
                        Text("Fill screen").tag(true)
                    } label: { Label("Scaling", systemImage: "rectangle.expand.vertical") }
                    Toggle(isOn: $phoneDisplay) { Label("iPhone-sized display", systemImage: "rectangle.on.rectangle") }
                        .onChange(of: phoneDisplay) { _, on in session.setPhoneDisplay(on) }
                    if session.displays.count > 1 {
                        ForEach(session.displays) { d in
                            Button {
                                session.send(.selectDisplay(id: d.id))
                            } label: {
                                HStack {
                                    Label("\(d.name) \(d.width)×\(d.height)", systemImage: d.isVirtual ? "iphone" : "display")
                                    Spacer()
                                    if d.id == session.activeDisplay { Image(systemName: "checkmark").foregroundStyle(DeskTheme.accent) }
                                }
                            }
                            .foregroundStyle(DeskTheme.textPrimary)
                        }
                    }
                }

                Section("Trackpad & keyboard") {
                    VStack(alignment: .leading) {
                        Label("Pointer speed", systemImage: "cursorarrow.motionlines")
                        Slider(value: $sensitivity, in: 0.5...3) { Text("Pointer speed") }
                    }
                    Toggle(isOn: $naturalScroll) { Label("Natural scrolling", systemImage: "arrow.up.and.down") }
                    Toggle(isOn: $haptics) { Label("Haptic clicks", systemImage: "hand.tap") }
                    Toggle(isOn: $hardwareKeyboard) { Label("Send hardware keyboard to Mac", systemImage: "keyboard") }
                }

                Section("Clipboard") {
                    Button { session.sendClipboard() } label: { Label("Send iPhone clipboard to Mac", systemImage: "arrow.up.doc.on.clipboard") }
                    Button { session.send(.clipboardRequest) } label: { Label("Copy Mac clipboard to iPhone", systemImage: "arrow.down.doc") }
                }

                Section("Power") {
                    Button { session.send(.power(.lock)) } label: { Label("Lock screen", systemImage: "lock") }
                    Button { session.send(.power(.displayOff)) } label: { Label("Turn display off", systemImage: "display") }
                    Button { session.send(.power(.wakeDisplay)) } label: { Label("Wake display", systemImage: "sun.max") }
                    Button(role: .destructive) { confirmSleep = true } label: { Label("Sleep Mac", systemImage: "moon.zzz") }
                }

                Section("Geek Squad") {
                    Toggle(isOn: $voiceReplies) { Label("Speak replies", systemImage: "speaker.wave.2") }
                    Toggle(isOn: $shareScreen) { Label("Share my screen with Geek Squad", systemImage: "eye") }
                }

                Section {
                    Button(role: .destructive) {
                        dismiss()
                        onDisconnect()
                    } label: { Label("Disconnect", systemImage: "xmark.circle") }
                }
            }
            .navigationTitle("Settings")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .topBarTrailing) {
                    Button("Done") { dismiss() }
                        .fontWeight(.semibold)
                        .padding(.horizontal, 6)
                }
            }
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
}

struct ConnectionCheckView: View {
    @ObservedObject var session: SessionController
    var body: some View {
        List {
            Section("Live") {
                LabeledContent("Status", value: session.isConnected ? "Connected, encrypted" : "Not connected")
                LabeledContent("Latency", value: session.latencyMs.map { "\($0) ms" } ?? "—")
                LabeledContent("Frame rate", value: String(format: "%.0f fps", session.fps))
                LabeledContent("Bandwidth", value: String(format: "%.1f Mbit/s", session.kbps / 1000))
                LabeledContent("Picture", value: "\(Int(session.frameSize.width))×\(Int(session.frameSize.height))")
            }
            Section("Tips") {
                Text("Under 60 ms feels instant. On a slow network choose Data saver in Picture quality.")
                Text("To reach your Mac away from home, install Tailscale on both devices and sign in to the same account. Desk finds the Mac's Tailscale address automatically.")
            }
            .font(.system(.footnote))
            .foregroundStyle(DeskTheme.textSecondary)
        }
        .navigationTitle("Connection check")
    }
}
