import SwiftUI
import AVFoundation

/// One step the assistant proposed, and what happened to it.
struct StepRun: Codable, Identifiable, Equatable {
    enum Status: String, Codable { case pending, running, done, skipped, rejected }
    var id = UUID()
    var step: DeskAPI.AssistStep
    var status: Status = .pending
    var output: String = ""
    var exitCode: Int32?
}

struct GeekMessage: Codable, Identifiable, Equatable {
    enum Role: String, Codable { case user, assistant, error }
    var id = UUID()
    var role: Role
    var text: String
    var steps: [StepRun] = []
    var done = false
    var date = Date()
}

enum GeekSquadStore {
    static func url(_ macID: String) -> URL {
        let dir = FileManager.default.urls(for: .applicationSupportDirectory, in: .userDomainMask)[0]
            .appendingPathComponent("GeekSquad", isDirectory: true)
        try? FileManager.default.createDirectory(at: dir, withIntermediateDirectories: true)
        let safe = macID.filter { $0.isLetter || $0.isNumber || $0 == "-" }
        return dir.appendingPathComponent("\(safe).json")
    }
    static func load(_ macID: String) -> [GeekMessage] {
        guard let d = try? Data(contentsOf: url(macID)) else { return [] }
        return (try? JSONDecoder().decode([GeekMessage].self, from: d)) ?? []
    }
    static func save(_ messages: [GeekMessage], macID: String) {
        if let d = try? JSONEncoder().encode(Array(messages.suffix(80))) {
            try? d.write(to: url(macID), options: [.atomic, .completeFileProtection])
        }
    }
    static func delete(macID: String) { try? FileManager.default.removeItem(at: url(macID)) }
}

/// Geek Squad: an AI IT technician (OpenAI via the Desk server) that diagnoses the Mac, proposes commands,
/// runs the ones you approve through Desk, reads the results and keeps going. Replies can be spoken with ElevenLabs.
@MainActor
final class GeekSquadModel: ObservableObject {
    @Published private(set) var messages: [GeekMessage]
    @Published private(set) var thinking = false
    @Published private(set) var speaking = false
    let session: SessionController
    private var systemInfo = ""
    private var autoTurns = 0
    private var player: AVAudioPlayer?
    private let synth = AVSpeechSynthesizer()

    init(session: SessionController) {
        self.session = session
        self.messages = GeekSquadStore.load(session.mac.id)
    }

    static let suggestions = [
        "My Mac is running slow",
        "Wi-Fi keeps dropping",
        "Free up disk space",
        "Check for macOS updates",
        "An app keeps crashing",
        "Bluetooth isn't working",
        "Printer won't print",
        "Check my Mac's health",
    ]

    var canSend: Bool { !thinking && !messages.contains { $0.steps.contains { $0.status == .running } } }

    func newChat() {
        messages = []
        systemInfo = ""
        autoTurns = 0
        persist()
    }

    func send(_ text: String) {
        let t = text.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !t.isEmpty else { return }
        autoTurns = 0
        messages.append(GeekMessage(role: .user, text: t))
        persist()
        Task { await ask() }
    }

    /// Converts the conversation into turns the model understands, including command results.
    private func history() -> [DeskAPI.ChatTurn] {
        var turns: [DeskAPI.ChatTurn] = []
        for m in messages {
            switch m.role {
            case .user:
                turns.append(.init(role: "user", content: m.text))
            case .assistant:
                var c = m.text
                if !m.steps.isEmpty {
                    c += "\n\nCommands I proposed:\n" + m.steps.map { "- \($0.step.command)" }.joined(separator: "\n")
                }
                turns.append(.init(role: "assistant", content: c))
                let finished = m.steps.filter { $0.status != .pending && $0.status != .running }
                if !finished.isEmpty {
                    let results = finished.map { r -> String in
                        switch r.status {
                        case .done: return "$ \(r.step.command)\n(exit \(r.exitCode ?? 0))\n\(r.output)"
                        case .skipped: return "$ \(r.step.command)\n(the user chose not to run this)"
                        case .rejected: return "$ \(r.step.command)\n(not run: \(r.output))"
                        default: return ""
                        }
                    }.joined(separator: "\n\n")
                    turns.append(.init(role: "user", content: "Results of your commands:\n\n\(results)"))
                }
            case .error:
                continue
            }
        }
        return turns
    }

    private func ask() async {
        thinking = true
        defer { thinking = false }
        if systemInfo.isEmpty, session.isConnected { systemInfo = await session.systemInfo() }
        let shareScreen = UserDefaults.standard.bool(forKey: Prefs.shareScreenWithAI)
        let shot = shareScreen ? session.lastJPEG : nil
        do {
            let r = try await DeskAPI.shared.assist(deviceID: DeviceIdentity.id, messages: history(),
                                                    systemInfo: systemInfo.isEmpty ? "Mac not connected right now." : systemInfo,
                                                    screenshotJPEG: shot)
            var msg = GeekMessage(role: .assistant, text: r.reply, done: r.done)
            msg.steps = r.steps.map { step in
                var run = StepRun(step: step)
                if step.blocked == true { run.status = .rejected; run.output = "Blocked by Desk for safety." }
                return run
            }
            messages.append(msg)
            persist()
            if UserDefaults.standard.bool(forKey: Prefs.voiceReplies) { speak(r.spoken.isEmpty ? r.reply : r.spoken) }
            await runSafeStepsAutomatically(messageID: msg.id)
        } catch {
            messages.append(GeekMessage(role: .error, text: (error as? LocalizedError)?.errorDescription ?? error.localizedDescription))
            persist()
        }
    }

    /// Read-only diagnostics run without asking (they change nothing); everything else waits for the user's OK.
    private func runSafeStepsAutomatically(messageID: UUID) async {
        guard session.isConnected, session.welcome?.aiCommandsAllowed != false else { return }
        guard let m = messages.first(where: { $0.id == messageID }) else { return }
        for s in m.steps where s.status == .pending && s.step.riskLevel == .readOnly && !s.step.needs_admin {
            await run(stepID: s.id, in: messageID, continueAfter: false)
        }
        await continueIfFinished(messageID)
    }

    func run(stepID: UUID, in messageID: UUID, continueAfter: Bool = true) async {
        guard let (mi, si) = index(stepID, messageID) else { return }
        guard messages[mi].steps[si].status == .pending else { return }
        messages[mi].steps[si].status = .running
        let step = messages[mi].steps[si].step
        let (output, code) = await session.runCommand(step.command, admin: step.needs_admin)
        guard let (mi2, si2) = index(stepID, messageID) else { return }
        if code == -2 {
            messages[mi2].steps[si2].status = .rejected
        } else {
            messages[mi2].steps[si2].status = .done
            messages[mi2].steps[si2].exitCode = code
        }
        messages[mi2].steps[si2].output = output
        persist()
        if continueAfter { await continueIfFinished(messageID) }
    }

    func skip(stepID: UUID, in messageID: UUID) {
        guard let (mi, si) = index(stepID, messageID), messages[mi].steps[si].status == .pending else { return }
        messages[mi].steps[si].status = .skipped
        persist()
        Task { await continueIfFinished(messageID) }
    }

    func runAll(in messageID: UUID) async {
        guard let m = messages.first(where: { $0.id == messageID }) else { return }
        for s in m.steps where s.status == .pending {
            await run(stepID: s.id, in: messageID, continueAfter: false)
        }
        await continueIfFinished(messageID)
    }

    /// When every step of the latest answer is resolved, send the results back so the technician keeps working.
    private func continueIfFinished(_ messageID: UUID) async {
        guard let m = messages.last, m.id == messageID, !m.steps.isEmpty, !m.done else { return }
        guard m.steps.allSatisfy({ $0.status != .pending && $0.status != .running }) else { return }
        guard m.steps.contains(where: { $0.status == .done || $0.status == .rejected }) else { return }
        guard autoTurns < 8 else { return }
        autoTurns += 1
        await ask()
    }

    private func index(_ stepID: UUID, _ messageID: UUID) -> (Int, Int)? {
        guard let mi = messages.firstIndex(where: { $0.id == messageID }),
              let si = messages[mi].steps.firstIndex(where: { $0.id == stepID }) else { return nil }
        return (mi, si)
    }

    private func persist() { GeekSquadStore.save(messages, macID: session.mac.id) }

    // MARK: Voice (ElevenLabs via the Desk server, Apple voice as fallback)

    func speak(_ text: String) {
        stopSpeaking()
        speaking = true
        Task {
            do {
                let audio = try await DeskAPI.shared.speak(deviceID: DeviceIdentity.id, text: text)
                try AVAudioSession.sharedInstance().setCategory(.playback, mode: .spokenAudio)
                try AVAudioSession.sharedInstance().setActive(true)
                let p = try AVAudioPlayer(data: audio)
                player = p
                p.play()
                DispatchQueue.main.asyncAfter(deadline: .now() + p.duration + 0.2) { [weak self] in self?.speaking = false }
            } catch {
                let u = AVSpeechUtterance(string: text)
                u.rate = AVSpeechUtteranceDefaultSpeechRate * 1.05
                synth.speak(u)
                DispatchQueue.main.asyncAfter(deadline: .now() + Double(text.count) / 14) { [weak self] in self?.speaking = false }
            }
        }
    }

    func stopSpeaking() {
        player?.stop()
        synth.stopSpeaking(at: .immediate)
        speaking = false
    }
}

struct GeekSquadView: View {
    @StateObject private var model: GeekSquadModel
    @StateObject private var dictation = Dictation()
    @State private var draft = ""
    @FocusState private var focused: Bool
    @AppStorage(Prefs.voiceReplies) private var voiceReplies = true
    @AppStorage(Prefs.shareScreenWithAI) private var shareScreen = true
    @Environment(\.dismiss) private var dismiss

    init(session: SessionController) {
        _model = StateObject(wrappedValue: GeekSquadModel(session: session))
    }

    var body: some View {
        NavigationStack {
            VStack(spacing: 0) {
                ScrollViewReader { proxy in
                    ScrollView {
                        LazyVStack(alignment: .leading, spacing: 14) {
                            if model.messages.isEmpty { intro }
                            ForEach(model.messages) { m in
                                MessageView(message: m, model: model).id(m.id)
                            }
                            if model.thinking {
                                HStack(spacing: 10) {
                                    ProgressView().tint(DeskTheme.geek)
                                    Text("Geek Squad is looking into it…").foregroundStyle(DeskTheme.textSecondary)
                                }
                                .font(.system(size: 15))
                                .id("thinking")
                            }
                        }
                        .padding(16)
                    }
                    .scrollDismissesKeyboard(.interactively)
                    .onChange(of: model.messages) { _, _ in
                        withAnimation { proxy.scrollTo(model.messages.last?.id, anchor: .bottom) }
                    }
                    .onChange(of: model.thinking) { _, t in
                        if t { withAnimation { proxy.scrollTo("thinking", anchor: .bottom) } }
                    }
                }
                composer
            }
            .background(DeskTheme.background)
            .navigationTitle("Geek Squad")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .topBarLeading) {
                    Menu {
                        Toggle("Speak replies", isOn: $voiceReplies)
                        Toggle("Share my screen", isOn: $shareScreen)
                        Button("New conversation", role: .destructive) { model.newChat() }
                    } label: {
                        Image(systemName: "ellipsis.circle").frame(width: 44, height: 44)
                    }
                    .accessibilityLabel("Geek Squad options")
                }
                ToolbarItem(placement: .topBarTrailing) {
                    Button("Done") { model.stopSpeaking(); dismiss() }.fontWeight(.semibold)
                }
            }
        }
        .preferredColorScheme(.dark)
    }

    private var intro: some View {
        VStack(alignment: .leading, spacing: 16) {
            HStack(spacing: 12) {
                Image(systemName: "sparkles")
                    .font(.system(size: 22, weight: .semibold)).foregroundStyle(.white)
                    .frame(width: 48, height: 48)
                    .background(DeskTheme.geek, in: RoundedRectangle(cornerRadius: 14, style: .continuous))
                VStack(alignment: .leading, spacing: 2) {
                    Text("Your IT partner").font(.system(size: 20, weight: .bold))
                    Text(model.session.isConnected ? "Connected to \(model.session.mac.name)" : "Connect to a Mac to run fixes")
                        .font(.system(size: 14)).foregroundStyle(DeskTheme.textSecondary)
                }
            }
            Text("Describe the problem. Geek Squad checks the Mac with safe, read-only diagnostics, explains what it finds and proposes fixes. Nothing that changes your Mac runs until you tap Run.")
                .font(.system(size: 15)).foregroundStyle(DeskTheme.textSecondary)
            LazyVGrid(columns: [GridItem(.flexible()), GridItem(.flexible())], spacing: 10) {
                ForEach(GeekSquadModel.suggestions, id: \.self) { s in
                    Button { model.send(s) } label: {
                        Text(s).font(.system(size: 14, weight: .medium)).multilineTextAlignment(.leading)
                            .frame(maxWidth: .infinity, minHeight: 52, alignment: .leading)
                            .padding(.horizontal, 12)
                            .background(DeskTheme.panel, in: RoundedRectangle(cornerRadius: 14, style: .continuous))
                    }
                    .foregroundStyle(DeskTheme.textPrimary)
                }
            }
        }
    }

    private var composer: some View {
        HStack(alignment: .bottom, spacing: 8) {
            Button {
                dictation.toggle { text in draft = draft.isEmpty ? text : draft + " " + text }
            } label: {
                Image(systemName: dictation.isListening ? "waveform" : "mic.fill")
                    .font(.system(size: 18, weight: .semibold))
                    .foregroundStyle(dictation.isListening ? DeskTheme.danger : DeskTheme.textPrimary)
                    .frame(width: 44, height: 44)
                    .background(DeskTheme.panelRaised, in: Circle())
            }
            .accessibilityLabel(dictation.isListening ? "Stop dictation" : "Dictate")
            TextField(dictation.isListening ? (dictation.transcript.isEmpty ? "Listening…" : dictation.transcript) : "Describe the problem…",
                      text: $draft, axis: .vertical)
                .lineLimit(1...5)
                .focused($focused)
                .padding(.horizontal, 14).padding(.vertical, 11)
                .background(DeskTheme.panel, in: RoundedRectangle(cornerRadius: 22, style: .continuous))
            Button {
                model.send(draft)
                draft = ""
            } label: {
                Image(systemName: "arrow.up")
                    .font(.system(size: 18, weight: .bold)).foregroundStyle(.white)
                    .frame(width: 44, height: 44)
                    .background(canSend ? DeskTheme.geek : DeskTheme.panelRaised, in: Circle())
            }
            .disabled(!canSend)
            .accessibilityLabel("Send")
        }
        .padding(.horizontal, 12).padding(.vertical, 10)
        .background(DeskTheme.background)
    }

    private var canSend: Bool { model.canSend && !draft.trimmingCharacters(in: .whitespaces).isEmpty }
}

private struct MessageView: View {
    let message: GeekMessage
    @ObservedObject var model: GeekSquadModel

    var body: some View {
        switch message.role {
        case .user:
            HStack {
                Spacer(minLength: 40)
                Text(message.text)
                    .font(.system(size: 16))
                    .padding(.horizontal, 14).padding(.vertical, 10)
                    .background(DeskTheme.accent, in: RoundedRectangle(cornerRadius: 18, style: .continuous))
                    .foregroundStyle(.white)
            }
        case .error:
            Label(message.text, systemImage: "exclamationmark.triangle.fill")
                .font(.system(size: 14)).foregroundStyle(DeskTheme.warning)
        case .assistant:
            VStack(alignment: .leading, spacing: 10) {
                HStack(alignment: .top, spacing: 8) {
                    Image(systemName: "sparkles").foregroundStyle(DeskTheme.geek).font(.system(size: 14, weight: .bold))
                        .padding(.top, 3)
                    Text(message.text).font(.system(size: 16)).textSelection(.enabled)
                }
                ForEach(message.steps) { run in
                    StepCard(run: run,
                             onRun: { Task { await model.run(stepID: run.id, in: message.id) } },
                             onSkip: { model.skip(stepID: run.id, in: message.id) })
                }
                if message.steps.filter({ $0.status == .pending }).count > 1 {
                    Button { Task { await model.runAll(in: message.id) } } label: {
                        Text("Run all").font(.system(size: 15, weight: .semibold))
                            .frame(maxWidth: .infinity, minHeight: 44)
                            .background(DeskTheme.geek.opacity(0.2), in: RoundedRectangle(cornerRadius: 12, style: .continuous))
                    }
                    .foregroundStyle(DeskTheme.geek)
                }
                if message.done {
                    Label("Geek Squad finished this one", systemImage: "checkmark.seal.fill")
                        .font(.system(size: 13, weight: .semibold)).foregroundStyle(DeskTheme.success)
                }
                HStack {
                    Spacer()
                    Button { model.speak(message.text) } label: {
                        Image(systemName: "speaker.wave.2").frame(width: 44, height: 32)
                    }
                    .foregroundStyle(DeskTheme.textTertiary)
                    .accessibilityLabel("Read aloud")
                }
            }
        }
    }
}

private struct StepCard: View {
    let run: StepRun
    let onRun: () -> Void
    let onSkip: () -> Void
    @State private var expanded = false

    private var riskColor: Color {
        switch run.step.riskLevel {
        case .readOnly: return DeskTheme.success
        case .low: return DeskTheme.accent
        case .medium: return DeskTheme.warning
        case .high: return DeskTheme.danger
        }
    }

    var body: some View {
        VStack(alignment: .leading, spacing: 8) {
            HStack {
                Text(run.step.purpose).font(.system(size: 14, weight: .semibold))
                Spacer()
                Text(run.step.needs_admin ? "\(run.step.riskLevel.label) · admin" : run.step.riskLevel.label)
                    .font(.system(size: 11, weight: .bold))
                    .padding(.horizontal, 8).padding(.vertical, 3)
                    .background(riskColor.opacity(0.18), in: Capsule())
                    .foregroundStyle(riskColor)
            }
            Text(run.step.command)
                .font(.system(size: 13, design: .monospaced))
                .foregroundStyle(DeskTheme.textSecondary)
                .textSelection(.enabled)
                .frame(maxWidth: .infinity, alignment: .leading)
                .padding(10)
                .background(Color.black.opacity(0.35), in: RoundedRectangle(cornerRadius: 10, style: .continuous))
            switch run.status {
            case .pending:
                HStack(spacing: 10) {
                    Button(action: onRun) {
                        Text("Run on Mac").font(.system(size: 15, weight: .semibold)).foregroundStyle(.white)
                            .frame(maxWidth: .infinity, minHeight: 44)
                            .background(run.step.riskLevel == .high ? DeskTheme.danger : DeskTheme.geek,
                                        in: RoundedRectangle(cornerRadius: 12, style: .continuous))
                    }
                    Button(action: onSkip) {
                        Text("Skip").font(.system(size: 15, weight: .semibold))
                            .frame(width: 80, height: 44)
                            .background(DeskTheme.panelRaised, in: RoundedRectangle(cornerRadius: 12, style: .continuous))
                    }
                    .foregroundStyle(DeskTheme.textPrimary)
                }
                if run.step.needs_admin {
                    Text("Your Mac will ask for its password. Type it with the Desk keyboard.")
                        .font(.system(size: 12)).foregroundStyle(DeskTheme.textTertiary)
                }
            case .running:
                HStack(spacing: 8) { ProgressView(); Text("Running on your Mac…").font(.system(size: 14)) }
            case .skipped:
                Label("Skipped", systemImage: "forward.end").font(.system(size: 13)).foregroundStyle(DeskTheme.textTertiary)
            case .rejected:
                Label(run.output, systemImage: "hand.raised.fill").font(.system(size: 13)).foregroundStyle(DeskTheme.warning)
            case .done:
                VStack(alignment: .leading, spacing: 6) {
                    Button { expanded.toggle() } label: {
                        Label(run.exitCode == 0 ? "Done" : "Finished with exit code \(run.exitCode ?? -1)",
                              systemImage: run.exitCode == 0 ? "checkmark.circle.fill" : "exclamationmark.circle.fill")
                            .font(.system(size: 13, weight: .semibold))
                            .foregroundStyle(run.exitCode == 0 ? DeskTheme.success : DeskTheme.warning)
                            .frame(minHeight: 32)
                    }
                    if expanded || run.output.count < 240 {
                        Text(run.output.isEmpty ? "(no output)" : run.output)
                            .font(.system(size: 12, design: .monospaced))
                            .foregroundStyle(DeskTheme.textSecondary)
                            .textSelection(.enabled)
                    } else {
                        Text("Show output (\(run.output.count) characters)").font(.system(size: 12)).foregroundStyle(DeskTheme.accent)
                            .onTapGesture { expanded = true }
                    }
                }
            }
        }
        .padding(12)
        .background(DeskTheme.panel, in: RoundedRectangle(cornerRadius: 16, style: .continuous))
        .overlay(RoundedRectangle(cornerRadius: 16, style: .continuous).stroke(DeskTheme.hairline))
    }
}
