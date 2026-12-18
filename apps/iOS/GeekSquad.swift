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
    /// A job Emma offered to do on the Mac's screen with Autopilot, and how it went.
    var job: ScreenJob?
}

/// Emma's hand-off to Autopilot: clicks in System Settings, Software Update or an app that no command can do.
struct ScreenJob: Codable, Equatable {
    enum Status: String, Codable { case offered, running, done, failed, declined }
    var goal: String
    var status: Status = .offered
    var summary = ""
    var steps: [String] = []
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
    /// On a live voice call: every reply is spoken, and the server keeps replies short and speakable.
    @Published var live = false
    /// What Emma said last, for the call's captions.
    @Published private(set) var lastSpoken = ""
    let session: SessionController
    private var systemInfo = ""
    private var autoTurns = 0
    private var player: AVAudioPlayer?
    private let synth = AVSpeechSynthesizer()
    private let voiceDone = VoiceDoneRelay()
    private var speechQueue: [String] = []
    private var speechTask: Task<Void, Never>?

    let autopilot = Autopilot.shared

    init(session: SessionController) {
        self.session = session
        var saved = GeekSquadStore.load(session.mac.id)
        // A job that was running when the app last closed didn't finish.
        for i in saved.indices where saved[i].job?.status == .running {
            saved[i].job?.status = .failed
            saved[i].job?.summary = "Interrupted when Desk closed"
        }
        self.messages = saved
        voiceDone.onDone = { [weak self] in Task { @MainActor in self?.playNext() } }
        synth.delegate = voiceDone
    }

    /// Steps in the latest answer still waiting for the user's OK.
    var pendingApproval: (messageID: UUID, steps: [StepRun])? {
        guard let m = messages.last, m.role == .assistant else { return nil }
        let p = m.steps.filter { $0.status == .pending }
        return p.isEmpty ? nil : (m.id, p)
    }

    /// A job Emma offered to do on the screen, waiting for the user's OK.
    var pendingJob: (messageID: UUID, goal: String)? {
        guard let m = messages.last, m.role == .assistant, let j = m.job, j.status == .offered else { return nil }
        return (m.id, j.goal)
    }

    var jobRunning: Bool { messages.contains { $0.job?.status == .running } }

    /// The Mac can be driven by Autopilot (older Macs can't), so Emma may offer to do the clicking.
    var canUseAutopilot: Bool { session.isConnected && session.welcome?.features?.contains("autopilot") == true }

    var busy: Bool { thinking || jobRunning || messages.last?.steps.contains { $0.status == .running } == true }

    var canSend: Bool { !thinking && !jobRunning && !messages.contains { $0.steps.contains { $0.status == .running } } }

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
                if let j = m.job { c += "\n\nJob I offered to do on the screen with Autopilot: \(j.goal)" }
                turns.append(.init(role: "assistant", content: c))
                if let j = m.job, j.status == .done || j.status == .failed {
                    let did = j.steps.isEmpty ? "" : "\nSteps it took: " + j.steps.joined(separator: "; ")
                    turns.append(.init(role: "user", content:
                        "Autopilot \(j.status == .done ? "finished" : "didn't finish") the job: \(j.summary)\(did)\n(Look at the screenshot to check.)"))
                }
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
                                                    screenshotJPEG: shot, live: live, autopilot: canUseAutopilot,
                                                    accountToken: BillingStore.shared.accountToken)
            BillingStore.shared.noteEmmaMessage()
            var msg = GeekMessage(role: .assistant, text: r.reply, done: r.done)
            msg.steps = r.steps.map { step in
                var run = StepRun(step: step)
                if step.blocked == true { run.status = .rejected; run.output = "Blocked by Desk for safety." }
                return run
            }
            if let goal = r.autopilot?.trimmingCharacters(in: .whitespacesAndNewlines), !goal.isEmpty, r.steps.isEmpty,
               canUseAutopilot {
                msg.job = ScreenJob(goal: goal)
            }
            messages.append(msg)
            persist()
            if live || UserDefaults.standard.bool(forKey: Prefs.voiceReplies) { speak(r.spoken.isEmpty ? r.reply : r.spoken) }
            await runSafeStepsAutomatically(messageID: msg.id)
        } catch let e as DeskAPI.APIError where e.code == "free_limit_reached" {
            stopSpeaking()
            messages.append(GeekMessage(role: .error, text: e.errorDescription ?? "Free limit reached."))
            persist()
            BillingStore.shared.noteEmmaLimitReached()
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

    // MARK: Autopilot

    /// The user said yes: Autopilot does the job on the Mac's screen, then Emma reads how it went and carries on.
    func startJob(in messageID: UUID) {
        guard let mi = messages.firstIndex(where: { $0.id == messageID }), let job = messages[mi].job,
              job.status == .offered else { return }
        guard session.isConnected else {
            messages.append(GeekMessage(role: .error, text: "Connect to your Mac first, then try again."))
            persist()
            return
        }
        messages[mi].job?.status = .running
        persist()
        autopilot.start(job.goal, on: session, byEmma: true) { [weak self] outcome in
            self?.jobFinished(messageID, outcome)
        }
    }

    /// "I'll do it": Emma explains where to click instead.
    func declineJob(in messageID: UUID) {
        guard let mi = messages.firstIndex(where: { $0.id == messageID }), messages[mi].job?.status == .offered else { return }
        messages[mi].job?.status = .declined
        persist()
        send("I'll do it myself. Tell me exactly where to click.")
    }

    func stopJob() { autopilot.stop() }

    private func jobFinished(_ messageID: UUID, _ o: Autopilot.Outcome) {
        guard let mi = messages.firstIndex(where: { $0.id == messageID }) else { return }
        messages[mi].job?.status = o.ok ? .done : .failed
        messages[mi].job?.summary = o.summary
        messages[mi].job?.steps = o.steps
        persist()
        // Emma checks the result and keeps going, unless you stopped it yourself.
        guard !o.byUser, messages.last?.id == messageID, autoTurns < 8 else { return }
        autoTurns += 1
        Task {
            // Let the Mac's picture catch up with the last click before Emma looks.
            try? await Task.sleep(nanoseconds: 800_000_000)
            await ask()
        }
    }

    private func index(_ stepID: UUID, _ messageID: UUID) -> (Int, Int)? {
        guard let mi = messages.firstIndex(where: { $0.id == messageID }),
              let si = messages[mi].steps.firstIndex(where: { $0.id == stepID }) else { return nil }
        return (mi, si)
    }

    private func persist() { GeekSquadStore.save(messages, macID: session.mac.id) }

    // MARK: Voice (ElevenLabs via the Desk server, Apple voice as fallback)

    /// Speaks after anything already being said (on a call, replies can arrive back to back).
    func speak(_ text: String) {
        let t = text.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !t.isEmpty else { return }
        speechQueue.append(t)
        if !speaking { playNext() }
    }

    private func playNext() {
        guard !speechQueue.isEmpty else { speaking = false; return }
        let text = speechQueue.removeFirst()
        speaking = true
        lastSpoken = text
        speechTask = Task {
            do {
                let audio = try await DeskAPI.shared.speak(deviceID: DeviceIdentity.id, text: text)
                guard !Task.isCancelled else { return }
                try AVAudioSession.sharedInstance().setCategory(.playback, mode: .spokenAudio)
                try AVAudioSession.sharedInstance().setActive(true)
                let p = try AVAudioPlayer(data: audio)
                p.delegate = voiceDone
                player = p
                if !p.play() { playNext() }
            } catch {
                guard !Task.isCancelled else { return }
                try? AVAudioSession.sharedInstance().setCategory(.playback, mode: .spokenAudio)
                try? AVAudioSession.sharedInstance().setActive(true)
                let u = AVSpeechUtterance(string: text)
                u.voice = AVSpeechSynthesisVoice(language: AVSpeechSynthesisVoice.currentLanguageCode())
                u.rate = AVSpeechUtteranceDefaultSpeechRate * 1.05
                synth.speak(u)
            }
        }
    }

    func stopSpeaking() {
        speechQueue.removeAll()
        speechTask?.cancel()
        player?.stop()
        player = nil
        synth.stopSpeaking(at: .immediate)
        speaking = false
    }
}

/// Tells the model when a reply has finished playing (ElevenLabs audio or the Apple voice).
private final class VoiceDoneRelay: NSObject, AVAudioPlayerDelegate, AVSpeechSynthesizerDelegate {
    var onDone: (() -> Void)?
    func audioPlayerDidFinishPlaying(_ player: AVAudioPlayer, successfully flag: Bool) { onDone?() }
    func audioPlayerDecodeErrorDidOccur(_ player: AVAudioPlayer, error: Error?) { onDone?() }
    func speechSynthesizer(_ synthesizer: AVSpeechSynthesizer, didFinish utterance: AVSpeechUtterance) { onDone?() }
}

/// Emma, Desk's AI Mac technician: a chat with a face, compact activity rows for the checks it runs by itself,
/// and a clear approval card for anything that would change the Mac.
struct GeekSquadView: View {
    @StateObject private var model: GeekSquadModel
    @StateObject private var dictation = Dictation()
    @State private var draft = ""
    @State private var showAllSuggestions = false
    @State private var inCall = false
    @FocusState private var focused: Bool
    @AppStorage(Prefs.voiceReplies) private var voiceReplies = true
    @AppStorage(Prefs.shareScreenWithAI) private var shareScreen = true
    @Environment(\.dismiss) private var dismiss
    @ObservedObject private var billing = BillingStore.shared
    @State private var showPaywall = false

    init(session: SessionController) {
        _model = StateObject(wrappedValue: GeekSquadModel(session: session))
    }

    var body: some View {
        VStack(spacing: 0) {
            header
            ScrollViewReader { proxy in
                ScrollView {
                    LazyVStack(alignment: .leading, spacing: 12) {
                        if model.messages.isEmpty { intro }
                        ForEach(Array(model.messages.enumerated()), id: \.element.id) { i, m in
                            MessageView(message: m, model: model,
                                        showAvatar: i == model.messages.count - 1 || model.messages[i + 1].role != .assistant)
                                .id(m.id)
                        }
                        if model.thinking {
                            TypingRow(text: model.statusLine).id("thinking")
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
        .background(DeskTheme.background.ignoresSafeArea())
        .preferredColorScheme(.dark)
        .fullScreenCover(isPresented: $inCall) {
            EmmaCallView(model: model) { inCall = false }
        }
        .onChange(of: billing.limitReason) { _, reason in
            guard reason != nil else { return }
            inCall = false
            Task { try? await Task.sleep(for: .milliseconds(500)); showPaywall = true }
        }
        .sheet(isPresented: $showPaywall, onDismiss: { billing.limitReason = nil }) {
            PaywallView(reason: billing.limitReason)
        }
    }

    private func startCall() {
        focused = false
        dictation.cancel()
        model.stopSpeaking()
        inCall = true
    }

    // MARK: Header

    private var header: some View {
        HStack(spacing: 10) {
            EmmaAvatar(size: 32)
            VStack(alignment: .leading, spacing: 1) {
                HStack(alignment: .firstTextBaseline, spacing: 5) {
                    Text(EmmaAvatar.name).font(.system(size: 16, weight: .semibold)).foregroundStyle(DeskTheme.textPrimary)
                    Text("AI").font(DeskType.label).foregroundStyle(DeskTheme.geek)
                        .accessibilityLabel("AI assistant")
                }
                HStack(spacing: 6) {
                    DeskDot(model.session.isConnected ? DeskTheme.success : DeskTheme.textTertiary, size: 6)
                    Text(model.headerStatus)
                        .font(DeskType.meta).foregroundStyle(DeskTheme.textTertiary).lineLimit(1)
                }
            }
            .accessibilityElement(children: .combine)
            Spacer(minLength: 4)
            Button(action: startCall) { PlainIcon(symbol: "phone") }
                .accessibilityLabel("Call \(EmmaAvatar.name)")
            Menu {
                Toggle(isOn: $voiceReplies) { Label("Speak replies", systemImage: "speaker.wave.2") }
                Toggle(isOn: $shareScreen) { Label("Let Emma see my screen", systemImage: "eye") }
                Divider()
                Button(role: .destructive) { model.newChat() } label: { Label("Start over", systemImage: "arrow.counterclockwise") }
            } label: {
                PlainIcon(symbol: "ellipsis")
            }
            .accessibilityLabel("Options")
            Button { model.stopSpeaking(); dismiss() } label: { PlainIcon(symbol: "xmark") }
                .accessibilityLabel("Close")
        }
        .padding(.leading, 16).padding(.trailing, 6).padding(.vertical, 6)
        .overlay(alignment: .bottom) { Rectangle().fill(DeskTheme.hairline).frame(height: 1) }
    }

    // MARK: Intro

    private var intro: some View {
        VStack(alignment: .leading, spacing: 22) {
            VStack(spacing: 6) {
                EmmaPhoto(height: 150).padding(.bottom, 8)
                Text("Hi, I’m \(EmmaAvatar.name)").font(.system(size: 30, weight: .light)).tracking(-0.6)
                    .foregroundStyle(DeskTheme.textPrimary)
                    .accessibilityAddTraits(.isHeader)
                Text("Meet your personal Mac expert. From everyday hiccups to unexpected issues, she’ll find out what’s wrong and only make changes with your permission.")
                    .font(.system(size: 15)).foregroundStyle(DeskTheme.textSecondary)
                    .multilineTextAlignment(.center)
                    .fixedSize(horizontal: false, vertical: true)
                    .frame(maxWidth: 300)
                Button(action: startCall) {
                    Label("Start a voice call", systemImage: "phone")
                        .font(.system(size: 15, weight: .medium))
                        .padding(.horizontal, 18).frame(minHeight: 44)
                        .background(DeskTheme.panelRaised, in: Capsule())
                        .overlay(Capsule().strokeBorder(DeskTheme.hairlineStrong))
                        .foregroundStyle(DeskTheme.textPrimary)
                }
                .buttonStyle(.plain)
                .padding(.top, 10)
            }
            .frame(maxWidth: .infinity)

            VStack(alignment: .leading, spacing: 8) {
                DeskSectionLabel("Common issues")
                    .padding(.leading, 4)
                let items = showAllSuggestions ? GeekSquadModel.suggestionItems : Array(GeekSquadModel.suggestionItems.prefix(5))
                VStack(spacing: 0) {
                    ForEach(Array(items.enumerated()), id: \.element.text) { i, s in
                        Button { model.send(s.text) } label: {
                            HStack(spacing: 14) {
                                Image(systemName: s.symbol)
                                    .font(.system(size: 16))
                                    .foregroundStyle(DeskTheme.textSecondary)
                                    .frame(width: 22)
                                HStack {
                                    Text(s.text).font(.system(size: 16)).foregroundStyle(DeskTheme.textPrimary)
                                    Spacer()
                                    Image(systemName: "chevron.right")
                                        .font(.system(size: 13, weight: .semibold)).foregroundStyle(DeskTheme.textTertiary)
                                }
                                .frame(minHeight: 50)
                                .overlay(alignment: .bottom) {
                                    if i < items.count - 1 { Rectangle().fill(DeskTheme.hairline).frame(height: 1) }
                                }
                            }
                            .padding(.leading, 14).padding(.trailing, 12)
                            .contentShape(Rectangle())
                        }
                        .buttonStyle(.plain)
                    }
                }
                .background(DeskTheme.panel, in: RoundedRectangle(cornerRadius: DeskTheme.radiusCard, style: .continuous))
                .overlay(RoundedRectangle(cornerRadius: DeskTheme.radiusCard, style: .continuous).strokeBorder(DeskTheme.hairline))
                if !showAllSuggestions {
                    Button { withAnimation { showAllSuggestions = true } } label: {
                        Text("More topics")
                            .font(.system(size: 15)).foregroundStyle(DeskTheme.textSecondary)
                            .frame(maxWidth: .infinity, minHeight: 44)
                    }
                }
            }
        }
        .padding(.top, 8)
    }

    // MARK: Composer

    private var composer: some View {
        HStack(spacing: 4) {
            TextField(dictation.isListening ? (dictation.transcript.isEmpty ? "Listening…" : dictation.transcript) : "Message \(EmmaAvatar.name)",
                      text: $draft, axis: .vertical)
                .lineLimit(1...5)
                .font(.system(size: 16))
                .focused($focused)
                .padding(.leading, 16).padding(.vertical, 12)
            Button {
                dictation.toggle { text in draft = draft.isEmpty ? text : draft + " " + text }
            } label: {
                Image(systemName: dictation.isListening ? "waveform" : "mic")
                    .font(.system(size: 18, weight: .medium))
                    .foregroundStyle(dictation.isListening ? DeskTheme.danger : DeskTheme.textPrimary)
                    .symbolEffect(.variableColor.iterative, isActive: dictation.isListening)
                    .frame(width: 44, height: 44)
            }
            .accessibilityLabel(dictation.isListening ? "Stop talking" : "Talk to \(EmmaAvatar.name)")
            Button {
                model.send(draft)
                draft = ""
            } label: {
                Image(systemName: "arrow.up")
                    .font(.system(size: 17, weight: .bold))
                    .foregroundStyle(canSend ? DeskTheme.background : DeskTheme.textTertiary)
                    .frame(width: 44, height: 44)
                    .background(canSend ? DeskTheme.textPrimary : DeskTheme.panelRaised, in: Circle())
            }
            .disabled(!canSend)
            .accessibilityLabel("Send")
        }
        .padding(4)
        .background(DeskTheme.panel, in: RoundedRectangle(cornerRadius: 26, style: .continuous))
        .overlay(RoundedRectangle(cornerRadius: 26, style: .continuous).strokeBorder(DeskTheme.hairlineStrong))
        .padding(.horizontal, 12).padding(.top, 8).padding(.bottom, 10)
        .overlay(alignment: .top) { Rectangle().fill(DeskTheme.hairline).frame(height: 1) }
    }

    private var canSend: Bool { model.canSend && !draft.trimmingCharacters(in: .whitespaces).isEmpty }
}

extension GeekSquadModel {
    struct Suggestion { let text: String; let symbol: String; let tint: Color }

    static let suggestionItems: [Suggestion] = [
        .init(text: "My Mac is running slow", symbol: "gauge.with.dots.needle.33percent", tint: DeskTheme.warning),
        .init(text: "Wi-Fi keeps dropping", symbol: "wifi", tint: DeskTheme.accent),
        .init(text: "Free up disk space", symbol: "internaldrive", tint: Color(red: 0.37, green: 0.36, blue: 0.90)),
        .init(text: "Check for macOS updates", symbol: "arrow.down.circle", tint: Color(red: 0.19, green: 0.69, blue: 0.78)),
        .init(text: "Check my Mac's health", symbol: "heart.text.square", tint: Color(red: 1, green: 0.22, blue: 0.37)),
        .init(text: "An app keeps crashing", symbol: "exclamationmark.octagon", tint: DeskTheme.danger),
        .init(text: "Bluetooth isn't working", symbol: "dot.radiowaves.left.and.right", tint: DeskTheme.accent),
        .init(text: "Printer won't print", symbol: "printer", tint: Color.gray),
    ]

    /// Under the name in the header.
    var headerStatus: String {
        if messages.last?.steps.contains(where: { $0.status == .running }) == true { return "Working on your Mac…" }
        if thinking { return "Thinking…" }
        if messages.last?.steps.contains(where: { $0.status == .pending }) == true { return "Waiting for your OK" }
        return session.isConnected ? "Connected" : "Not connected"
    }

    /// Beside the typing dots.
    var statusLine: String {
        if jobRunning { return "Autopilot is working on your Mac" }
        if let last = messages.last, last.role == .assistant, last.steps.contains(where: { $0.status == .done }) {
            return "\(EmmaAvatar.name) is reading the results"
        }
        return "\(EmmaAvatar.name) is thinking"
    }
}

/// A borderless header icon with a 44 pt touch target.
private struct PlainIcon: View {
    let symbol: String
    var body: some View {
        Image(systemName: symbol)
            .font(.system(size: 17, weight: .regular))
            .foregroundStyle(DeskTheme.textPrimary)
            .frame(width: 44, height: 44)
            .contentShape(Rectangle())
    }
}

/// Emma's face. The "AI" label next to her name, and her own answer if asked, make clear she is an AI assistant.
struct EmmaAvatar: View {
    static let name = "Emma"
    var size: CGFloat = 36
    var online: Bool? = nil

    var body: some View {
        Image("EmmaFace")
            .resizable()
            .scaledToFill()
        .frame(width: size, height: size)
        .clipShape(Circle())
        .overlay(alignment: .bottomTrailing) {
            if let online {
                Circle().fill(online ? DeskTheme.success : DeskTheme.textTertiary)
                    .frame(width: size * 0.28, height: size * 0.28)
                    .overlay(Circle().stroke(DeskTheme.background, lineWidth: 2.5))
            }
        }
        .accessibilityHidden(true)
    }
}

/// Emma's photo in a circle, cropped to her head and shoulders, for the welcome screen and calls.
struct EmmaPortrait: View {
    var size: CGFloat

    var body: some View {
        Image("EmmaFace")
            .resizable()
            .scaledToFill()
            .frame(width: size, height: size)
            .clipShape(Circle())
            .accessibilityHidden(true)
    }
}

/// Emma's whole photo in a circle, for the welcome screen.
struct EmmaPhoto: View {
    var height: CGFloat
    var body: some View {
        // The whole photo, head and upper body, in a circle.
        Image("Emma")
            .resizable()
            .scaledToFill()
            .frame(width: height, height: height)
            .clipShape(Circle())
            .accessibilityHidden(true)
    }
}

/// Emma typing: three pulsing dots and what Emma is doing.
private struct TypingRow: View {
    let text: String
    var body: some View {
        HStack(alignment: .bottom, spacing: 8) {
            EmmaAvatar(size: 28)
            VStack(alignment: .leading, spacing: 4) {
                TimelineView(.animation(minimumInterval: 0.2)) { ctx in
                    let t = ctx.date.timeIntervalSinceReferenceDate
                    HStack(spacing: 6) {
                        ForEach(0..<3, id: \.self) { i in
                            let phase = (sin(t * 5 - Double(i) * 0.9) + 1) / 2
                            Circle().fill(Color.white.opacity(0.35 + 0.5 * phase)).frame(width: 7, height: 7)
                        }
                    }
                    .padding(.horizontal, 14).padding(.vertical, 13)
                    .background(DeskTheme.panel, in: UnevenRoundedRectangle(topLeadingRadius: 18, bottomLeadingRadius: 6,
                                                                           bottomTrailingRadius: 18, topTrailingRadius: 18))
                }
                Text(text).font(DeskType.meta).foregroundStyle(DeskTheme.textTertiary).padding(.leading, 4)
            }
        }
        .accessibilityElement(children: .ignore)
        .accessibilityLabel(text)
    }
}

private struct MessageView: View {
    let message: GeekMessage
    @ObservedObject var model: GeekSquadModel
    let showAvatar: Bool

    var body: some View {
        switch message.role {
        case .user:
            HStack {
                Spacer(minLength: 60)
                Text(message.text)
                    .font(.system(size: 16))
                    .padding(.horizontal, 14).padding(.vertical, 10)
                    .background(DeskTheme.panelRaised, in: UnevenRoundedRectangle(topLeadingRadius: 18, bottomLeadingRadius: 18,
                                                                                 bottomTrailingRadius: 6, topTrailingRadius: 18))
                    .overlay(UnevenRoundedRectangle(topLeadingRadius: 18, bottomLeadingRadius: 18,
                                                    bottomTrailingRadius: 6, topTrailingRadius: 18).stroke(DeskTheme.hairlineStrong, lineWidth: 1))
                    .foregroundStyle(DeskTheme.textPrimary)
            }
        case .error:
            HStack(alignment: .top, spacing: 8) {
                Image(systemName: "exclamationmark.triangle.fill").foregroundStyle(DeskTheme.warning)
                Text(message.text).font(.system(size: 14)).foregroundStyle(DeskTheme.textSecondary)
            }
            .padding(12)
            .frame(maxWidth: .infinity, alignment: .leading)
            .background(DeskTheme.warning.opacity(0.10), in: RoundedRectangle(cornerRadius: 14, style: .continuous))
            .overlay(RoundedRectangle(cornerRadius: 14, style: .continuous).strokeBorder(DeskTheme.warning.opacity(0.25)))
        case .assistant:
            VStack(alignment: .leading, spacing: 8) {
                HStack(alignment: .bottom, spacing: 8) {
                    if showAvatar || message.steps.isEmpty { EmmaAvatar(size: 28) } else { Color.clear.frame(width: 28, height: 1) }
                    Text(message.text)
                        .font(.system(size: 16))
                        .foregroundStyle(DeskTheme.textPrimary)
                        .lineSpacing(2)
                        .padding(.horizontal, 14).padding(.vertical, 10)
                        .background(DeskTheme.panel, in: UnevenRoundedRectangle(topLeadingRadius: 18, bottomLeadingRadius: 6,
                                                                               bottomTrailingRadius: 18, topTrailingRadius: 18))
                        .overlay(UnevenRoundedRectangle(topLeadingRadius: 18, bottomLeadingRadius: 6,
                                                        bottomTrailingRadius: 18, topTrailingRadius: 18).stroke(DeskTheme.hairline, lineWidth: 1))
                        .contextMenu {
                            Button { model.speak(message.text) } label: { Label("Read aloud", systemImage: "speaker.wave.2") }
                            Button { UIPasteboard.general.string = message.text } label: { Label("Copy", systemImage: "doc.on.doc") }
                        }
                    Spacer(minLength: 24)
                }
                VStack(spacing: 6) {
                    ForEach(message.steps) { run in
                        if run.status == .pending && needsApproval(run) {
                            ApprovalCard(run: run,
                                         onRun: { Task { await model.run(stepID: run.id, in: message.id) } },
                                         onSkip: { model.skip(stepID: run.id, in: message.id) })
                        } else {
                            ActivityRow(run: run,
                                        onRun: { Task { await model.run(stepID: run.id, in: message.id) } },
                                        onSkip: { model.skip(stepID: run.id, in: message.id) })
                        }
                    }
                    if message.steps.filter({ $0.status == .pending }).count > 1 {
                        Button { Task { await model.runAll(in: message.id) } } label: {
                            Text("Allow all \(message.steps.filter { $0.status == .pending }.count)")
                                .font(.system(size: 15, weight: .semibold))
                                .frame(maxWidth: .infinity, minHeight: 44)
                                .background(DeskTheme.textPrimary, in: Capsule())
                                .contentShape(Capsule())
                        }
                        .buttonStyle(.plain)
                        .foregroundStyle(DeskTheme.background)
                    }
                }
                .padding(.leading, 36)
                if let job = message.job {
                    ScreenJobCard(job: job, messageID: message.id, model: model).padding(.leading, 36)
                }
                if message.done {
                    Label("\(EmmaAvatar.name) wrapped this one up", systemImage: "checkmark.seal.fill")
                        .font(.system(size: 13, weight: .semibold)).foregroundStyle(DeskTheme.success)
                        .padding(.leading, 36)
                }
            }
        }
    }

    private func needsApproval(_ run: StepRun) -> Bool {
        run.step.riskLevel != .readOnly || run.step.needs_admin
    }
}

/// A check Emma ran (or is running, or that was skipped): one line, tap to see what the Mac said.
private struct ActivityRow: View {
    let run: StepRun
    let onRun: () -> Void
    let onSkip: () -> Void
    @State private var showOutput = false

    var body: some View {
        VStack(alignment: .leading, spacing: 0) {
            Button { if run.status == .done || run.status == .rejected { withAnimation(.snappy) { showOutput.toggle() } } } label: {
                HStack(spacing: 10) {
                    status
                    VStack(alignment: .leading, spacing: 1) {
                        Text(run.step.purpose).font(.system(size: 14, weight: .semibold)).foregroundStyle(DeskTheme.textPrimary)
                            .multilineTextAlignment(.leading)
                        Text(subtitle).font(DeskType.meta).foregroundStyle(DeskTheme.textTertiary).lineLimit(1)
                    }
                    Spacer(minLength: 4)
                    if run.status == .done || run.status == .rejected {
                        Image(systemName: "chevron.right").font(.system(size: 12, weight: .bold)).foregroundStyle(DeskTheme.textTertiary)
                            .rotationEffect(.degrees(showOutput ? 90 : 0))
                    }
                }
                .padding(.horizontal, 12).frame(minHeight: 50)
                .contentShape(Rectangle())
            }
            .buttonStyle(.plain)
            if run.status == .pending {
                // Cancel on the left, confirm on the right, same as every Emma decision.
                HStack(spacing: 8) {
                    Button(action: onSkip) {
                        Text("Skip").font(.system(size: 15, weight: .semibold)).foregroundStyle(DeskTheme.textPrimary)
                            .frame(maxWidth: .infinity, minHeight: 48)
                            .background(DeskTheme.panelRaised, in: Capsule())
                            .overlay(Capsule().strokeBorder(DeskTheme.hairlineStrong))
                            .contentShape(Capsule())
                    }
                    .buttonStyle(.plain)
                    Button(action: onRun) {
                        Text("Run check").font(.system(size: 15, weight: .semibold)).foregroundStyle(DeskTheme.background)
                            .frame(maxWidth: .infinity, minHeight: 48)
                            .background(DeskTheme.textPrimary, in: Capsule())
                            .contentShape(Capsule())
                    }
                    .buttonStyle(.plain)
                }
                .padding([.horizontal, .bottom], 10)
            }
            if showOutput {
                ScrollView {
                    Text(run.output.isEmpty ? "(no output)" : run.output)
                        .font(.system(size: 12, design: .monospaced))
                        .foregroundStyle(DeskTheme.textSecondary)
                        .textSelection(.enabled)
                        .frame(maxWidth: .infinity, alignment: .leading)
                        .padding(10)
                }
                .frame(maxHeight: 220)
                .background(DeskTheme.background, in: RoundedRectangle(cornerRadius: 10, style: .continuous))
                .overlay(RoundedRectangle(cornerRadius: 10, style: .continuous).strokeBorder(DeskTheme.hairline))
                .padding([.horizontal, .bottom], 10)
            }
        }
        .background(DeskTheme.panel, in: RoundedRectangle(cornerRadius: 14, style: .continuous))
        .overlay(RoundedRectangle(cornerRadius: 14, style: .continuous).strokeBorder(DeskTheme.hairline))
    }

    private var subtitle: String {
        switch run.status {
        case .skipped: return "Skipped · \(run.step.command)"
        case .rejected: return run.output.isEmpty ? "Not run" : run.output
        case .done where run.exitCode != 0: return "Exit \(run.exitCode ?? -1) · \(run.step.command)"
        default: return run.step.command
        }
    }

    @ViewBuilder private var status: some View {
        switch run.status {
        case .running:
            ProgressView().controlSize(.small).tint(DeskTheme.dotBlue).frame(width: 22, height: 22)
        case .done:
            Image(systemName: run.exitCode == 0 ? "checkmark" : "exclamationmark")
                .font(.system(size: 11, weight: .heavy)).foregroundStyle(DeskTheme.background)
                .frame(width: 22, height: 22)
                .background(run.exitCode == 0 ? DeskTheme.success : DeskTheme.warning, in: Circle())
        case .skipped:
            Image(systemName: "forward.end.fill").font(.system(size: 10)).foregroundStyle(DeskTheme.textSecondary)
                .frame(width: 22, height: 22).background(DeskTheme.panelRaised, in: Circle())
        case .rejected:
            Image(systemName: "hand.raised.fill").font(.system(size: 10)).foregroundStyle(DeskTheme.background)
                .frame(width: 22, height: 22).background(DeskTheme.warning, in: Circle())
        case .pending:
            Image(systemName: "magnifyingglass").font(.system(size: 10, weight: .bold)).foregroundStyle(DeskTheme.textSecondary)
                .frame(width: 22, height: 22).background(DeskTheme.panelRaised, in: Circle())
        }
    }
}

/// Something that would change the Mac: plain-language title, what to expect, and Allow / Not now.
private struct ApprovalCard: View {
    let run: StepRun
    let onRun: () -> Void
    let onSkip: () -> Void
    @State private var showCommand = false

    private var high: Bool { run.step.riskLevel == .high }

    var body: some View {
        VStack(alignment: .leading, spacing: 10) {
            VStack(alignment: .leading, spacing: 2) {
                Text("\(EmmaAvatar.name) would like to")
                    .font(DeskType.label)
                    .foregroundStyle(high ? DeskTheme.danger : DeskTheme.geek)
                Text(run.step.purpose)
                    .font(.system(size: 16, weight: .semibold))
                    .foregroundStyle(DeskTheme.textPrimary)
                    .fixedSize(horizontal: false, vertical: true)
            }
            VStack(alignment: .leading, spacing: 6) {
                note(high ? "exclamationmark.triangle.fill" : "slider.horizontal.3",
                     high ? "This is a bigger change and may be hard to undo." : "This changes settings or files on your Mac.",
                     high ? DeskTheme.danger : DeskTheme.warning)
                if run.step.needs_admin {
                    note("key.fill", "Your Mac will ask for its password. Type it with the Desk keyboard.", DeskTheme.warning)
                }
            }
            // Always [Not now] [Allow]: cancel left, confirm right, equal widths, so the buttons never move.
            HStack(spacing: 8) {
                Button(action: onSkip) {
                    Text("Not now").font(.system(size: 16, weight: .semibold)).foregroundStyle(DeskTheme.textPrimary)
                        .frame(maxWidth: .infinity, minHeight: 48)
                        .background(DeskTheme.panelRaised, in: Capsule())
                        .overlay(Capsule().strokeBorder(DeskTheme.hairlineStrong))
                        .contentShape(Capsule())
                }
                .buttonStyle(.plain)
                Button(action: onRun) {
                    Text("Allow").font(.system(size: 16, weight: .semibold))
                        .foregroundStyle(high ? Color.white : DeskTheme.background)
                        .frame(maxWidth: .infinity, minHeight: 48)
                        .background(high ? DeskTheme.danger : DeskTheme.textPrimary, in: Capsule())
                        .contentShape(Capsule())
                }
                .buttonStyle(.plain)
            }
            Button { withAnimation(.snappy) { showCommand.toggle() } } label: {
                Label(showCommand ? "Hide the command" : "See the command", systemImage: "terminal")
                    .font(.system(size: 13)).foregroundStyle(DeskTheme.textSecondary)
                    .frame(minHeight: 32)
            }
            if showCommand {
                Text(run.step.command)
                    .font(.system(size: 13, design: .monospaced)).foregroundStyle(DeskTheme.textSecondary)
                    .textSelection(.enabled)
                    .frame(maxWidth: .infinity, alignment: .leading)
                    .padding(10)
                    .background(DeskTheme.background, in: RoundedRectangle(cornerRadius: 10, style: .continuous))
                    .overlay(RoundedRectangle(cornerRadius: 10, style: .continuous).strokeBorder(DeskTheme.hairline))
            }
        }
        .padding(14)
        .background(DeskTheme.panel, in: RoundedRectangle(cornerRadius: DeskTheme.radiusCard, style: .continuous))
        .overlay(RoundedRectangle(cornerRadius: DeskTheme.radiusCard, style: .continuous)
            .strokeBorder((high ? DeskTheme.danger : DeskTheme.geek).opacity(0.4), lineWidth: 1))
    }

    private func note(_ symbol: String, _ text: String, _ tint: Color) -> some View {
        HStack(alignment: .top, spacing: 8) {
            Image(systemName: symbol).font(.system(size: 13)).foregroundStyle(tint).frame(width: 18)
            Text(text).font(.system(size: 13)).foregroundStyle(DeskTheme.textSecondary).fixedSize(horizontal: false, vertical: true)
        }
    }
}

/// Emma's hand-off to Autopilot, in her chat and on a call: the offer, the job while it runs, and how it went.
struct ScreenJobCard: View {
    let job: ScreenJob
    let messageID: UUID
    @ObservedObject var model: GeekSquadModel

    var body: some View {
        switch job.status {
        case .offered:
            VStack(alignment: .leading, spacing: 10) {
                badge("Autopilot can do this for you")
                Text(job.goal).font(.system(size: 16, weight: .medium)).foregroundStyle(DeskTheme.textPrimary)
                    .fixedSize(horizontal: false, vertical: true)
                Text("\(EmmaAvatar.name) does the clicking on your Mac while you watch. It asks before anything final, and you can stop it any time.")
                    .font(.system(size: 13)).foregroundStyle(DeskTheme.textSecondary)
                    .fixedSize(horizontal: false, vertical: true)
                HStack(spacing: 10) {
                    Button { model.declineJob(in: messageID) } label: {
                        Text("I\u{2019}ll do it").font(.system(size: 15, weight: .semibold))
                            .frame(maxWidth: .infinity, minHeight: 44)
                            .background(DeskTheme.panelRaised, in: Capsule())
                            .overlay(Capsule().strokeBorder(DeskTheme.hairlineStrong))
                            .contentShape(Capsule())
                    }
                    .buttonStyle(.plain)
                    .foregroundStyle(DeskTheme.textPrimary)
                    Button { model.startJob(in: messageID) } label: {
                        Text("Do it for me").font(.system(size: 15, weight: .semibold))
                            .frame(maxWidth: .infinity, minHeight: 44)
                            .background(DeskTheme.textPrimary, in: Capsule())
                            .contentShape(Capsule())
                    }
                    .buttonStyle(.plain)
                    .foregroundStyle(DeskTheme.background)
                    .disabled(!model.canUseAutopilot)
                }
            }
            .padding(14)
            .background(DeskTheme.panel, in: RoundedRectangle(cornerRadius: 16, style: .continuous))
            .overlay(RoundedRectangle(cornerRadius: 16, style: .continuous).strokeBorder(DeskTheme.geek.opacity(0.35)))
        case .running:
            RunningScreenJob(goal: job.goal, session: model.session, autopilot: model.autopilot)
        case .done, .failed:
            HStack(alignment: .top, spacing: 10) {
                Image(systemName: job.status == .done ? "checkmark.circle.fill" : "exclamationmark.triangle.fill")
                    .foregroundStyle(job.status == .done ? DeskTheme.success : DeskTheme.warning)
                VStack(alignment: .leading, spacing: 3) {
                    Text(job.summary.isEmpty ? job.goal : job.summary).font(.system(size: 14)).foregroundStyle(DeskTheme.textPrimary)
                        .fixedSize(horizontal: false, vertical: true)
                    Text("Autopilot · \(job.steps.count) step\(job.steps.count == 1 ? "" : "s")")
                        .font(DeskType.meta).foregroundStyle(DeskTheme.textTertiary)
                }
                Spacer(minLength: 0)
            }
            .padding(12)
            .background(DeskTheme.panel, in: RoundedRectangle(cornerRadius: 14, style: .continuous))
            .overlay(RoundedRectangle(cornerRadius: 14, style: .continuous).strokeBorder(DeskTheme.hairline))
        case .declined:
            Text("You\u{2019}re doing this one yourself").font(DeskType.meta).foregroundStyle(DeskTheme.textTertiary)
        }
    }

    private func badge(_ text: String) -> some View {
        HStack(spacing: 6) {
            DeskDot(DeskTheme.geek, size: 7)
            Text(text).font(DeskType.label).foregroundStyle(DeskTheme.geek)
        }
    }
}

/// The job while Autopilot works: the Mac's live picture, what it's doing now, its question when it needs you, and Stop.
/// Kept separate so only this card redraws with every new frame.
private struct RunningScreenJob: View {
    let goal: String
    @ObservedObject var session: SessionController
    @ObservedObject var autopilot: Autopilot

    var body: some View {
        VStack(alignment: .leading, spacing: 10) {
            HStack(spacing: 8) {
                DeskDot(autopilot.isWaiting ? DeskTheme.dotYellow : DeskTheme.geek, size: 7)
                Text(autopilot.isWaiting ? "Autopilot · needs you" : "Autopilot · step \(autopilot.stepNumber) of \(autopilot.stepTotal)")
                    .font(DeskType.label).foregroundStyle(autopilot.isWaiting ? DeskTheme.dotYellow : DeskTheme.geek)
                Spacer(minLength: 4)
                TimelineView(.periodic(from: .now, by: 1)) { ctx in
                    let s = max(0, Int(ctx.date.timeIntervalSince(autopilot.startedAt)))
                    Text("\(s / 60):" + String(format: "%02d", s % 60))
                        .font(DeskType.meta).foregroundStyle(DeskTheme.textTertiary).monospacedDigit()
                }
            }
            if let image = session.frame {
                Image(uiImage: image).resizable().scaledToFit()
                    .clipShape(RoundedRectangle(cornerRadius: 10, style: .continuous))
                    .overlay(RoundedRectangle(cornerRadius: 10, style: .continuous)
                        .strokeBorder((autopilot.isWaiting ? DeskTheme.dotYellow : DeskTheme.geek).opacity(0.6), lineWidth: 1.5))
                    .frame(maxHeight: 200)
                    .accessibilityLabel("Your Mac's screen")
            }
            Text(autopilot.isActive ? (autopilot.steps.last?.label ?? "Looking at the screen\u{2026}") : "Starting\u{2026}")
                .font(.system(size: 15, weight: .medium)).foregroundStyle(DeskTheme.textPrimary)
                .lineLimit(2)
            if case .waiting(let question, let detail, let since) = autopilot.phase {
                AutopilotQuestion(question: question, detail: detail, since: since, autopilot: autopilot)
            }
            Button { autopilot.stop() } label: {
                Label("Stop Autopilot", systemImage: "stop.fill").font(.system(size: 15, weight: .semibold))
                    .frame(maxWidth: .infinity, minHeight: 44)
                    .background(DeskTheme.danger.opacity(0.15), in: Capsule())
                    .overlay(Capsule().strokeBorder(DeskTheme.danger.opacity(0.5)))
                    .contentShape(Capsule())
            }
            .buttonStyle(.plain)
            .foregroundStyle(DeskTheme.danger)
        }
        .padding(14)
        .background(DeskTheme.panel, in: RoundedRectangle(cornerRadius: 16, style: .continuous))
        .overlay(RoundedRectangle(cornerRadius: 16, style: .continuous).strokeBorder(DeskTheme.geek.opacity(0.35)))
    }
}
