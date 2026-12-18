import SwiftUI

/// One line in the voice feed: words typed on the Mac, or something done there.
struct VoiceEntry: Identifiable, Equatable {
    enum Kind: Equatable {
        case typed(where: String)
        case action(previousBundleID: String)
        case failed
        /// An Autopilot job: the steps it did, how long it took, and whether it finished.
        case autopilot(steps: [String], seconds: Int, ok: Bool)
    }
    let id = UUID()
    var kind: Kind
    /// Typed: the words. Action: what was done ("Opened Claude"). Failed: what went wrong.
    var title: String
    /// What you said.
    var said: String
    var symbol: String
}

/// A question the voice panel puts to you before doing anything.
enum VoicePrompt: Equatable {
    case noTextBox(said: String, app: String)
    case confirm(VoiceIntent, said: String)
    case note(String, said: String)
}

/// Voice: each phrase is typed on the Mac or, in Smart mode, carried out when it's a command ("open Claude", "new tab").
@MainActor
final class VoiceTyper: ObservableObject {
    let dictation = Dictation()
    /// Text typed on the Mac, phrase by phrase ("\n" for a new line). Newest last. For backspace and undo.
    @Published private(set) var typed: [String] = []
    @Published private(set) var entries: [VoiceEntry] = []
    /// A phrase being worked out right now.
    @Published private(set) var pending: String?
    @Published var prompt: VoicePrompt?
    @Published var smart: Bool = UserDefaults.standard.object(forKey: "voice.smart") as? Bool ?? true {
        didSet { UserDefaults.standard.set(smart, forKey: "voice.smart") }
    }
    private weak var session: SessionController?
    private var chain: Task<Void, Never>?
    /// Jobs with several steps that need the screen ("find flights to Lisbon in March").
    let autopilot = Autopilot()

    init() {
        autopilot.onFinish = { [weak self] o in
            self?.add(VoiceEntry(kind: .autopilot(steps: o.steps, seconds: o.seconds, ok: o.ok), title: o.summary,
                                 said: o.goal, symbol: o.ok ? "sparkles" : "exclamationmark.triangle"))
        }
    }

    var lastTyped: String? { typed.last == "\n" ? nil : typed.last }

    func start(_ session: SessionController) {
        self.session = session
        // Dictation hands phrases over on the main thread.
        dictation.startTyping { [weak self] phrase in MainActor.assumeIsolated { self?.enqueue(phrase) } }
    }

    func stop() { dictation.stop() }

    func toggle(_ session: SessionController) {
        if dictation.isListening { stop() } else { start(session) }
    }

    /// Phrases are handled one at a time, in the order spoken.
    private func enqueue(_ phrase: String) {
        let previous = chain
        chain = Task { [weak self] in
            await previous?.value
            await self?.handle(phrase)
        }
    }

    private func handle(_ phrase: String) async {
        guard let action = VoiceText.action(for: phrase) else { return }
        switch action {
        case .newLine: newLine(); return
        case .deleteLast: undoPhrase(); return
        case .type(let text):
            // While Autopilot works, the mic is for steering it, not for typing.
            if autopilot.isActive { steer(text); return }
            if let job = Self.autopilotJob(text), let session { prompt = nil; autopilot.start(job, on: session); return }
            guard smart, let session else { typeWords(text, said: text); return }
            prompt = nil
            pending = text
            let focus = await session.refreshFocus()
            var intent = VoiceIntent.local(text, focus: focus)
            if intent == nil {
                intent = try? await DeskAPI.shared.voiceIntent(deviceID: DeviceIdentity.id, text: text, focus: focus,
                                                                recent: recentContext())
            }
            pending = nil
            // Offline or the server failed: type it, as plain voice typing would.
            await carryOut(intent ?? .type(text), said: text, focus: focus)
        }
    }

    /// "Stop", "yes, send it", or a change to the job while Autopilot runs.
    private func steer(_ phrase: String) {
        let words = phrase.lowercased().trimmingCharacters(in: .punctuationCharacters.union(.whitespaces))
        let stop = ["stop", "stop it", "cancel", "stop autopilot", "never mind", "nevermind", "abort", "halt"]
        let yes = ["yes", "yeah", "yep", "ok", "okay", "sure", "do it", "go ahead", "send it", "send", "confirm", "yes send it"]
        let no = ["no", "nope", "don't", "do not", "don't send", "don't send it", "skip"]
        if stop.contains(words) { autopilot.stop(); return }
        if autopilot.isWaiting {
            if yes.contains(words) { autopilot.answer(.allow) } else if no.contains(words) { autopilot.answer(.deny) }
            return
        }
        autopilot.change(phrase)
    }

    /// "Autopilot, …" always starts a job, without asking the server.
    static func autopilotJob(_ phrase: String) -> String? {
        let t = phrase.trimmingCharacters(in: .whitespaces)
        guard t.lowercased().hasPrefix("autopilot") else { return nil }
        let job = t.dropFirst("autopilot".count).trimmingCharacters(in: .punctuationCharacters.union(.whitespaces))
        return job.isEmpty ? nil : job
    }

    /// Asks Autopilot to put things back the way they were before a job.
    func undo(_ entry: VoiceEntry) {
        guard case .autopilot(let steps, _, _) = entry.kind, let session else { return }
        let done = steps.isEmpty ? "" : " Steps it took: " + steps.joined(separator: "; ") + "."
        autopilot.start("Undo this earlier job, putting things back how they were: \"\(entry.said)\".\(done)", on: session)
    }

    private func carryOut(_ intent: VoiceIntent, said: String, focus: FocusInfo?) async {
        switch intent.kind {
        case .autopilot:
            guard let session else { return }
            autopilot.start(intent.text.isEmpty ? said : intent.text, on: session)
        case .type:
            let words = intent.text.isEmpty ? said : intent.text
            if focus?.textField == false {
                prompt = .noTextBox(said: words, app: focus?.appName ?? "The Mac")
            } else {
                typeWords(words, said: said)
            }
        case .action:
            if intent.steps.isEmpty {
                prompt = .note(intent.question.isEmpty ? "I couldn't work out how to do that." : intent.question, said: said)
            } else if intent.risky {
                prompt = .confirm(intent, said: said)
            } else {
                await run(intent, said: said, focus: focus)
            }
        case .ask:
            if focus?.textField == false && intent.question.isEmpty {
                prompt = .noTextBox(said: said, app: focus?.appName ?? "The Mac")
            } else {
                prompt = .note(intent.question.isEmpty ? "I didn't catch what to do." : intent.question, said: said)
            }
        }
    }

    private func run(_ intent: VoiceIntent, said: String, focus: FocusInfo?) async {
        guard let session else { return }
        var symbol = "checkmark"
        for step in intent.steps {
            switch step.type {
            case "open_app", "quit_app", "open_url":
                let action: MacAction = step.type == "open_app" ? .openApp(step.value)
                    : step.type == "quit_app" ? .quitApp(step.value) : .openURL(step.value)
                symbol = step.type == "open_url" ? "safari" : step.type == "quit_app" ? "xmark.app" : "app"
                let r = await session.perform(action)
                if !r.ok {
                    add(VoiceEntry(kind: .failed, title: r.detail, said: said, symbol: "exclamationmark.triangle"))
                    return
                }
            case "keys":
                if let combo = KeyCombo.parse(step.value) {
                    session.keyTap(combo.code, combo.modifiers)
                    if symbol == "checkmark" { symbol = "command" }
                }
            case "type":
                session.send(.typeText(step.value))
                remember(step.value)
            case "wait":
                let ms = min(max(Int(step.value) ?? 500, 0), 3000)
                try? await Task.sleep(nanoseconds: UInt64(ms) * 1_000_000)
            default: break
            }
            try? await Task.sleep(nanoseconds: 120_000_000)
        }
        let title = intent.title.isEmpty ? "Done" : intent.title
        add(VoiceEntry(kind: .action(previousBundleID: focus?.bundleID ?? ""), title: title, said: said, symbol: symbol))
        _ = await session.refreshFocus()
    }

    // MARK: Prompt answers

    func confirm() {
        guard case .confirm(let intent, let said) = prompt else { return }
        prompt = nil
        Task { await run(intent, said: said, focus: session?.focus) }
    }

    /// Types what you said even though no text box seemed to be selected.
    func typeAnyway() {
        guard case .noTextBox(let said, _) = prompt else { return }
        prompt = nil
        typeWords(said, said: said)
    }

    func putInNotes() {
        guard case .noTextBox(let said, _) = prompt, let session else { return }
        prompt = nil
        Task {
            let r = await session.perform(.openApp("Notes"))
            guard r.ok else { add(VoiceEntry(kind: .failed, title: r.detail, said: said, symbol: "exclamationmark.triangle")); return }
            try? await Task.sleep(nanoseconds: 1_000_000_000)
            session.keyTap(MacKey.n, [.command])
            try? await Task.sleep(nanoseconds: 800_000_000)
            typed = []
            typeWords(said, said: said, place: "Notes")
        }
    }

    /// The last command was meant as words: go back to the app you were in and type them.
    func typeInstead(_ entry: VoiceEntry) {
        guard case .action(let previous) = entry.kind, let session else { return }
        entries.removeAll { $0.id == entry.id }
        Task {
            if !previous.isEmpty {
                session.send(.launchApp(bundleID: previous))
                try? await Task.sleep(nanoseconds: 700_000_000)
            }
            typeWords(entry.said, said: entry.said)
        }
    }

    // MARK: Typing

    private func typeWords(_ words: String, said: String, place: String? = nil) {
        let text = VoiceText.join(previous: lastTyped, next: words)
        type(text)
        let whereTyped = place ?? session?.focus?.appName ?? ""
        if case .typed(let w)? = entries.last?.kind, w == whereTyped, var last = entries.popLast() {
            last.title += text
            entries.append(last)
        } else {
            add(VoiceEntry(kind: .typed(where: whereTyped), title: text.trimmingCharacters(in: .whitespaces), said: said, symbol: "textformat"))
        }
    }

    func type(_ text: String) {
        guard !text.isEmpty, let session else { return }
        session.send(.typeText(text))
        remember(text)
    }

    /// Punctuation and space keys join the phrase before them.
    func typeKey(_ text: String) {
        guard let session else { return }
        session.send(.typeText(text))
        if let last = typed.last, last != "\n" { typed[typed.count - 1] = last + text } else { remember(text) }
    }

    func newLine() {
        session?.keyTap(MacKey.returnKey)
        remember("\n")
    }

    func backspace() {
        session?.keyTap(MacKey.delete)
        guard var last = typed.popLast() else { return }
        last.removeLast()
        if !last.isEmpty { typed.append(last) }
    }

    /// Deletes the last phrase on the Mac, one backspace per character.
    func undoPhrase() {
        guard let session, let last = typed.popLast() else { return }
        for _ in 0..<min(last.count, 400) { session.keyTap(MacKey.delete) }
        if case .typed? = entries.last?.kind, var e = entries.popLast() {
            let trimmed = last.trimmingCharacters(in: .whitespaces)
            if e.title.hasSuffix(trimmed) { e.title = String(e.title.dropLast(trimmed.count)).trimmingCharacters(in: .whitespaces) }
            if !e.title.isEmpty { entries.append(e) }
        }
    }

    private func remember(_ text: String) {
        typed.append(text)
        if typed.count > 40 { typed.removeFirst(typed.count - 40) }
    }

    private func add(_ e: VoiceEntry) {
        entries.append(e)
        if entries.count > 30 { entries.removeFirst(entries.count - 30) }
    }

    private func recentContext() -> [String] {
        entries.suffix(6).map { e in
            switch e.kind {
            case .typed(let w): return "typed in \(w.isEmpty ? "the front app" : w): \(e.title.suffix(120))"
            case .action: return "did \(e.title) (said \"\(e.said)\")"
            case .failed: return "failed: \(e.title)"
            case .autopilot: return "Autopilot: \(e.title) (asked \"\(e.said)\")"
            }
        }
    }
}

/// The Voice panel: what you said and what Desk did with it, a big mic, and the keys you need between phrases.
struct VoicePanel: View {
    @ObservedObject var session: SessionController
    @ObservedObject var voice: VoiceTyper
    @ObservedObject var dictation: Dictation
    @ObservedObject var autopilot: Autopilot
    let onKeyboard: () -> Void
    @Environment(\.scenePhase) private var scenePhase
    var compact = false

    init(session: SessionController, voice: VoiceTyper, compact: Bool = false, onKeyboard: @escaping () -> Void) {
        self.session = session
        self.voice = voice
        self.dictation = voice.dictation
        self.autopilot = voice.autopilot
        self.compact = compact
        self.onKeyboard = onKeyboard
    }

    var body: some View {
        VStack(spacing: 14) {
            if let problem = dictation.problem {
                ProblemCard(problem: problem, onSettings: dictation.openSettings, onRetry: { voice.start(session) })
            } else {
                FeedCard(session: session, voice: voice, dictation: dictation, autopilot: autopilot)
            }
            controls
        }
        .onAppear { if !dictation.isListening && dictation.problem == nil { voice.start(session) } }
        .onDisappear { voice.stop() }
        .onChange(of: scenePhase) { _, phase in if phase != .active { voice.stop() } }
        .onChange(of: session.isConnected) { _, connected in if !connected { voice.stop() } }
        .task {
            // Keep "In front:" current while the panel is open.
            while !Task.isCancelled {
                if voice.smart && voice.pending == nil && !autopilot.isActive { _ = await session.refreshFocus() }
                try? await Task.sleep(nanoseconds: 4_000_000_000)
            }
        }
    }

    private var controls: some View {
        HStack(spacing: 10) {
            VoiceKey(symbol: "delete.left", label: "Delete", action: voice.backspace)
            VoiceKey(symbol: "arrow.uturn.backward", label: "Delete last phrase", action: voice.undoPhrase)
                .disabled(voice.typed.isEmpty)
            Spacer(minLength: 4)
            if autopilot.isActive {
                AutopilotStopButton { autopilot.stop() }
            } else {
                MicButton(listening: dictation.isListening, level: dictation.level) { voice.toggle(session) }
            }
            Spacer(minLength: 4)
            VoiceKey(symbol: "return", label: "Return", action: voice.newLine)
            VoiceKey(symbol: "keyboard", label: "Switch to keyboard", action: onKeyboard)
        }
    }
}

/// Status and mode, what's in front on the Mac, then the feed: typed words, things done, and any question.
private struct FeedCard: View {
    @ObservedObject var session: SessionController
    @ObservedObject var voice: VoiceTyper
    @ObservedObject var dictation: Dictation
    @ObservedObject var autopilot: Autopilot

    var body: some View {
        VStack(alignment: .leading, spacing: 4) {
            HStack(spacing: 8) {
                if autopilot.isActive {
                    DeskDot(autopilot.isWaiting ? DeskTheme.dotYellow : DeskTheme.geek, size: 8)
                    Text(autopilot.isWaiting ? "Autopilot · needs you" : "Autopilot · step \(autopilot.stepNumber) of \(autopilot.stepTotal)")
                        .font(DeskType.meta).foregroundStyle(DeskTheme.textSecondary)
                    Spacer(minLength: 4)
                    TimelineView(.periodic(from: .now, by: 1)) { ctx in
                        Text(Self.clock(ctx.date.timeIntervalSince(autopilot.startedAt)))
                            .font(DeskType.meta).foregroundStyle(DeskTheme.textTertiary).monospacedDigit()
                    }
                } else {
                    DeskDot(dictation.isListening ? DeskTheme.danger : DeskTheme.textTertiary, size: 8)
                    Text(status).font(DeskType.meta).foregroundStyle(DeskTheme.textSecondary)
                    Spacer(minLength: 4)
                    ModeSwitch(smart: $voice.smart)
                }
            }
            .frame(minHeight: DeskTheme.minTouch)
            if voice.smart, let f = session.focus, !f.appName.isEmpty {
                (Text("In front: ").foregroundStyle(DeskTheme.textTertiary)
                 + Text(f.appName).foregroundStyle(DeskTheme.textPrimary).fontWeight(.semibold)
                 + Text(f.textField ? " · text box selected" : " · no text box").foregroundStyle(DeskTheme.textTertiary))
                    .font(DeskType.meta).lineLimit(1)
            }
            ScrollViewReader { proxy in
                ScrollView(showsIndicators: false) {
                    VStack(alignment: .leading, spacing: 0) {
                        if voice.entries.isEmpty && voice.pending == nil && dictation.transcript.isEmpty && voice.prompt == nil {
                            Hint(smart: voice.smart)
                        }
                        ForEach(Array(voice.entries.enumerated()), id: \.element.id) { i, e in
                            if i > 0 { Rectangle().fill(DeskTheme.hairline).frame(height: 1) }
                            EntryRow(entry: e, onTypeInstead: { voice.typeInstead(e) }, onUndo: { voice.undo(e) })
                        }
                        if autopilot.isActive {
                            AutopilotCard(autopilot: autopilot).padding(.top, voice.entries.isEmpty ? 0 : 8)
                        }
                        if let p = voice.pending {
                            LiveText(text: p, note: "Working out what you mean…", spinning: true)
                        } else if !dictation.transcript.isEmpty {
                            LiveText(text: dictation.transcript, note: voice.smart ? nil : "Typing when you pause…", spinning: false)
                        }
                        if let prompt = voice.prompt {
                            PromptCard(prompt: prompt, voice: voice).padding(.top, 8)
                        }
                        Color.clear.frame(height: 1).id("end")
                    }
                    .frame(maxWidth: .infinity, alignment: .leading)
                    .padding(.top, 4)
                }
                .onChange(of: dictation.transcript) { _, _ in proxy.scrollTo("end", anchor: .bottom) }
                .onChange(of: voice.entries) { _, _ in withAnimation { proxy.scrollTo("end", anchor: .bottom) } }
                .onChange(of: voice.prompt) { _, _ in withAnimation { proxy.scrollTo("end", anchor: .bottom) } }
                .onChange(of: voice.pending) { _, _ in proxy.scrollTo("end", anchor: .bottom) }
                .onChange(of: autopilot.steps) { _, _ in withAnimation { proxy.scrollTo("end", anchor: .bottom) } }
                .onChange(of: autopilot.phase) { _, _ in withAnimation { proxy.scrollTo("end", anchor: .bottom) } }
            }
        }
        // Top inset so the Smart / Type only switch sits as far from the top edge as from the right.
        .padding(.horizontal, 14).padding(.top, 9).padding(.bottom, 12)
        .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .topLeading)
        .background(DeskTheme.panel, in: RoundedRectangle(cornerRadius: DeskTheme.radius, style: .continuous))
        .overlay(RoundedRectangle(cornerRadius: DeskTheme.radius, style: .continuous).strokeBorder(DeskTheme.hairline))
    }

    static func clock(_ t: TimeInterval) -> String {
        let s = max(0, Int(t))
        return "\(s / 60):" + String(format: "%02d", s % 60)
    }

    private var status: String {
        if voice.pending != nil { return "Hearing you…" }
        if !dictation.isListening { return voice.entries.isEmpty ? "Tap the mic to talk" : "Paused" }
        return dictation.transcript.isEmpty ? "Listening…" : "Hearing you…"
    }
}

private struct ModeSwitch: View {
    @Binding var smart: Bool
    var body: some View {
        HStack(spacing: 0) {
            segment("Smart", on: smart) { smart = true }
            segment("Type only", on: !smart) { smart = false }
        }
        .padding(.horizontal, 2)
        .frame(height: 34)
        .background(DeskTheme.background, in: Capsule())
        .overlay(Capsule().strokeBorder(DeskTheme.hairline))
        .accessibilityElement(children: .contain)
        .accessibilityLabel("Voice mode")
    }

    private func segment(_ label: String, on: Bool, action: @escaping () -> Void) -> some View {
        Button(action: action) {
            Text(label)
                .font(.system(size: 13, weight: .semibold))
                .foregroundStyle(on ? DeskTheme.textPrimary : DeskTheme.textSecondary)
                .padding(.horizontal, 12).frame(height: 30)
                .background(on ? DeskTheme.panelRaised : .clear, in: Capsule())
                .overlay(Capsule().strokeBorder(on ? DeskTheme.hairlineStrong : .clear))
                .frame(minHeight: DeskTheme.minTouch)
                .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .accessibilityAddTraits(on ? .isSelected : [])
    }
}

private struct Hint: View {
    let smart: Bool
    var body: some View {
        VStack(alignment: .leading, spacing: 0) {
            Text(smart ? "Say what to type, or tell your Mac what to do." : "Talk, then pause. Desk types it on your Mac.")
                .font(.system(size: 17)).foregroundStyle(DeskTheme.textSecondary)
                .fixedSize(horizontal: false, vertical: true)
                .padding(.vertical, 8)
            let examples: [(String, String)] = smart
                ? [("Open Safari", "opens the app"), ("New tab", "presses ⌘T"),
                   ("Find flights to Lisbon in March", "Autopilot"), ("Type: open the door", "types the words")]
                : [("New line", "presses Return"), ("Scratch that", "deletes the last phrase")]
            ForEach(Array(examples.enumerated()), id: \.offset) { i, ex in
                if i > 0 { Rectangle().fill(DeskTheme.hairline).frame(height: 1) }
                HStack(alignment: .firstTextBaseline, spacing: 12) {
                    Text("“\(ex.0)”").foregroundStyle(DeskTheme.textPrimary)
                    Spacer(minLength: 8)
                    if ex.1 == "Autopilot" {
                        HStack(spacing: 6) { DeskDot(DeskTheme.geek, size: 7); Text("Autopilot").foregroundStyle(DeskTheme.geek) }
                    } else {
                        Text(ex.1).foregroundStyle(DeskTheme.textSecondary)
                    }
                }
                .font(.system(size: 15))
                .padding(.vertical, 10)
            }
            if smart {
                Text("Jobs with several steps go to Autopilot. It watches the screen and does each one.")
                    .font(DeskType.meta).foregroundStyle(DeskTheme.textTertiary)
                    .fixedSize(horizontal: false, vertical: true)
                    .padding(.top, 6)
            }
        }
    }
}

private struct EntryRow: View {
    let entry: VoiceEntry
    let onTypeInstead: () -> Void
    let onUndo: () -> Void

    var body: some View {
        HStack(alignment: isTyped ? .top : .center, spacing: 12) {
            Image(systemName: entry.symbol)
                .font(.system(size: 16, weight: .medium))
                .foregroundStyle(isFailed ? DeskTheme.warning : isTyped ? DeskTheme.textSecondary : DeskTheme.textPrimary)
                .frame(width: 36, height: 36)
                .background(DeskTheme.panelRaised, in: RoundedRectangle(cornerRadius: 10, style: .continuous))
                .overlay(RoundedRectangle(cornerRadius: 10, style: .continuous).strokeBorder(DeskTheme.hairlineStrong))
            VStack(alignment: .leading, spacing: 2) {
                if isTyped {
                    Text(entry.title).font(.system(size: 17)).foregroundStyle(DeskTheme.textPrimary)
                        .fixedSize(horizontal: false, vertical: true)
                    Text(typedWhere).font(DeskType.meta).foregroundStyle(DeskTheme.textTertiary)
                } else {
                    HStack(spacing: 6) {
                        Text(entry.title).font(.system(size: 16, weight: .semibold)).foregroundStyle(DeskTheme.textPrimary)
                            .lineLimit(2)
                        if !isFailed {
                            Image(systemName: "checkmark").font(.system(size: 12, weight: .bold)).foregroundStyle(DeskTheme.success)
                                .accessibilityLabel("Done")
                        }
                    }
                    if case .autopilot(let steps, let seconds, _) = entry.kind {
                        Text("Autopilot · \(steps.count) step\(steps.count == 1 ? "" : "s") · \(FeedCard.clock(TimeInterval(seconds)))")
                            .font(DeskType.meta).foregroundStyle(DeskTheme.textTertiary)
                        ForEach(Array(steps.suffix(6).enumerated()), id: \.offset) { i, step in
                            Text("\(i + 1)  \(step)").font(DeskType.meta).foregroundStyle(DeskTheme.textSecondary).lineLimit(1)
                        }
                        .padding(.top, 2)
                    } else {
                        Text("“\(entry.said)”").font(DeskType.meta).foregroundStyle(DeskTheme.textTertiary).lineLimit(2)
                    }
                }
            }
            Spacer(minLength: 4)
            if case .autopilot(let steps, _, _) = entry.kind, !steps.isEmpty {
                Button("Undo", action: onUndo)
                    .font(.system(size: 14, weight: .medium))
                    .foregroundStyle(DeskTheme.textPrimary)
                    .frame(minHeight: DeskTheme.minTouch)
                    .accessibilityHint("Asks Autopilot to put things back")
            }
            if case .action = entry.kind {
                Button("Type it instead", action: onTypeInstead)
                    .font(.system(size: 14, weight: .medium))
                    .foregroundStyle(DeskTheme.textSecondary)
                    .frame(minHeight: DeskTheme.minTouch)
            }
        }
        .padding(.vertical, 8)
    }

    private var isTyped: Bool { if case .typed = entry.kind { return true }; return false }
    private var isFailed: Bool {
        if case .autopilot(_, _, let ok) = entry.kind { return !ok }
        return entry.kind == .failed
    }
    private var typedWhere: String {
        if case .typed(let w) = entry.kind, !w.isEmpty { return "Typed in \(w)" }
        return "Typed on your Mac"
    }
}

private struct LiveText: View {
    let text: String
    let note: String?
    let spinning: Bool
    var body: some View {
        VStack(alignment: .leading, spacing: 8) {
            Text(text).font(.system(size: 22, weight: .medium)).foregroundStyle(DeskTheme.textPrimary)
                .fixedSize(horizontal: false, vertical: true)
            if let note {
                HStack(spacing: 8) {
                    if spinning { ProgressView().controlSize(.small).tint(DeskTheme.textSecondary) }
                    Text(note).font(DeskType.meta).foregroundStyle(DeskTheme.textTertiary)
                }
            }
        }
        .padding(.vertical, 10)
    }
}

private struct PromptCard: View {
    let prompt: VoicePrompt
    @ObservedObject var voice: VoiceTyper

    var body: some View {
        VStack(alignment: .leading, spacing: 12) {
            Text("You said “\(said)”").font(DeskType.meta).foregroundStyle(DeskTheme.textTertiary).lineLimit(2)
            HStack(alignment: .top, spacing: 10) {
                Image(systemName: symbol).font(.system(size: 18, weight: .semibold)).foregroundStyle(DeskTheme.warning)
                VStack(alignment: .leading, spacing: 4) {
                    Text(title).font(.system(size: 16, weight: .semibold)).foregroundStyle(DeskTheme.textPrimary)
                    if let detail {
                        Text(detail).font(.system(size: 14)).foregroundStyle(DeskTheme.textSecondary)
                            .fixedSize(horizontal: false, vertical: true)
                    }
                }
            }
            buttons
        }
        .padding(14)
        .background(DeskTheme.panelRaised, in: RoundedRectangle(cornerRadius: 14, style: .continuous))
        .overlay(RoundedRectangle(cornerRadius: 14, style: .continuous).strokeBorder(DeskTheme.hairlineStrong))
    }

    @ViewBuilder private var buttons: some View {
        switch prompt {
        case .noTextBox:
            HStack(spacing: 10) {
                PromptButton(label: "Not now", primary: false) { voice.prompt = nil }
                PromptButton(label: "Put it in Notes", primary: true, action: voice.putInNotes)
            }
            Button("Type it anyway", action: voice.typeAnyway)
                .font(.system(size: 14, weight: .medium)).foregroundStyle(DeskTheme.textSecondary)
                .frame(maxWidth: .infinity, minHeight: DeskTheme.minTouch)
        case .confirm(let intent, _):
            HStack(spacing: 10) {
                PromptButton(label: "Not now", primary: false) { voice.prompt = nil }
                // Quitting an app can lose unsaved work, so it gets the red confirm.
                let quits = intent.steps.contains { $0.type == "quit_app" }
                PromptButton(label: quits ? "Quit" : "Do it", primary: true, risky: quits, action: voice.confirm)
            }
        case .note:
            PromptButton(label: "OK", primary: false) { voice.prompt = nil }
        }
    }

    private var said: String {
        switch prompt {
        case .noTextBox(let s, _), .confirm(_, let s), .note(_, let s): return s
        }
    }
    private var symbol: String {
        switch prompt {
        case .noTextBox: return "character.cursor.ibeam"
        case .confirm: return "exclamationmark.triangle"
        case .note: return "questionmark.circle"
        }
    }
    private var title: String {
        switch prompt {
        case .noTextBox: return "Nothing to type into"
        case .confirm(let i, _): return i.question.isEmpty ? "Do this on your Mac?" : i.question
        case .note(let q, _): return q
        }
    }
    private var detail: String? {
        switch prompt {
        case .noTextBox(_, let app): return "\(app) is in front and no text box is selected. Click into one, or I can put it in a new note."
        case .confirm: return "Anything you haven’t saved may be lost."
        case .note: return nil
        }
    }
}

/// Decision buttons, laid out [Not now] [confirm]: equal widths, 48pt, the same look as Emma's Allow / Not now.
private struct PromptButton: View {
    let label: String
    let primary: Bool
    var risky = false
    let action: () -> Void
    var body: some View {
        Button(action: action) {
            Text(label).font(.system(size: 15, weight: .semibold))
                .frame(maxWidth: .infinity, minHeight: 48)
                .background(primary ? (risky ? DeskTheme.danger : DeskTheme.textPrimary) : DeskTheme.panel, in: Capsule())
                .overlay(Capsule().strokeBorder(primary ? Color.clear : DeskTheme.hairlineStrong))
                .foregroundStyle(primary ? (risky ? Color.white : DeskTheme.background) : DeskTheme.textPrimary)
                .contentShape(Capsule())
        }
        .buttonStyle(.plain)
    }
}

private struct ProblemCard: View {
    let problem: Dictation.Problem
    let onSettings: () -> Void
    let onRetry: () -> Void

    var body: some View {
        VStack(spacing: 10) {
            Image(systemName: "mic.slash.fill")
                .font(.system(size: 24, weight: .semibold))
                .foregroundStyle(DeskTheme.dotYellow)
                .frame(width: 52, height: 52)
                .background(DeskTheme.panelRaised, in: Circle())
                .overlay(Circle().strokeBorder(DeskTheme.hairlineStrong))
            Text(problem.title).font(.headline).foregroundStyle(DeskTheme.textPrimary).multilineTextAlignment(.center)
            Text(problem.detail).font(.subheadline).foregroundStyle(DeskTheme.textSecondary).multilineTextAlignment(.center)
            Button(action: problem.needsSettings ? onSettings : onRetry) {
                Text(problem.needsSettings ? "Open Settings" : "Try again")
                    .font(.system(.body, weight: .semibold))
                    .padding(.horizontal, 22).frame(minHeight: DeskTheme.minTouch)
                    .background(DeskTheme.textPrimary, in: Capsule())
            }
            .foregroundStyle(DeskTheme.background)
            if problem.needsSettings {
                Button("I've turned it on", action: onRetry).font(.subheadline.weight(.medium))
                    .foregroundStyle(DeskTheme.textSecondary).frame(minHeight: DeskTheme.minTouch)
            }
        }
        .padding(16)
        .frame(maxWidth: .infinity, maxHeight: .infinity)
        .background(DeskTheme.panel, in: RoundedRectangle(cornerRadius: DeskTheme.radius, style: .continuous))
        .overlay(RoundedRectangle(cornerRadius: DeskTheme.radius, style: .continuous).strokeBorder(DeskTheme.hairline))
    }
}

/// The job Autopilot is doing: what you asked, progress, the steps so far, and its question when it needs you.
private struct AutopilotCard: View {
    @ObservedObject var autopilot: Autopilot

    var body: some View {
        VStack(alignment: .leading, spacing: 10) {
            Text(autopilot.goal).font(.system(size: 21, weight: .medium)).foregroundStyle(DeskTheme.textPrimary)
                .fixedSize(horizontal: false, vertical: true)
            GeometryReader { g in
                ZStack(alignment: .leading) {
                    Capsule().fill(DeskTheme.panelRaised)
                    Capsule().fill(autopilot.isWaiting ? DeskTheme.dotYellow : DeskTheme.geek)
                        .frame(width: g.size.width * CGFloat(autopilot.steps.filter(\.done).count) / CGFloat(max(autopilot.stepTotal, 1)))
                }
            }
            .frame(height: 3)
            .animation(.easeOut(duration: 0.3), value: autopilot.steps)
            VStack(alignment: .leading, spacing: 2) {
                ForEach(autopilot.steps.suffix(5)) { step in row(step.label, state: step.done ? .done : .now) }
                ForEach(Array(autopilot.upcoming.prefix(3).enumerated()), id: \.offset) { _, label in row(label, state: .next) }
            }
            if case .waiting(let question, let detail, let since) = autopilot.phase {
                AutopilotQuestion(question: question, detail: detail, since: since, autopilot: autopilot)
            } else {
                Text("Still listening. Say “stop”, or change it: “make it April”.")
                    .font(DeskType.meta).foregroundStyle(DeskTheme.textTertiary)
                    .fixedSize(horizontal: false, vertical: true)
            }
        }
        .padding(.vertical, 8)
        .accessibilityElement(children: .contain)
    }

    private enum RowState { case done, now, next }

    private func row(_ label: String, state: RowState) -> some View {
        HStack(spacing: 12) {
            ZStack {
                switch state {
                case .done:
                    Circle().fill(DeskTheme.success.opacity(0.15))
                    Image(systemName: "checkmark").font(.system(size: 9, weight: .bold)).foregroundStyle(DeskTheme.success)
                case .now:
                    Circle().strokeBorder(DeskTheme.geek, lineWidth: 2)
                    Circle().fill(DeskTheme.geek).frame(width: 7, height: 7)
                case .next:
                    Circle().strokeBorder(Color.white.opacity(0.2), lineWidth: 1.5)
                }
            }
            .frame(width: 18, height: 18)
            .accessibilityHidden(true)
            Text(label).font(.system(size: 14.5))
                .foregroundStyle(state == .now ? DeskTheme.textPrimary : DeskTheme.textSecondary)
                .lineLimit(2)
        }
        .frame(minHeight: 30)
        .accessibilityLabel("\(state == .done ? "Done" : state == .now ? "Now" : "Next"): \(label)")
    }
}

/// Autopilot's question before something it can't undo. Nothing happens without a yes, and no answer in a minute is a no.
private struct AutopilotQuestion: View {
    let question: String
    let detail: String
    let since: Date
    @ObservedObject var autopilot: Autopilot

    var body: some View {
        VStack(alignment: .leading, spacing: 10) {
            HStack(alignment: .top, spacing: 10) {
                Image(systemName: "exclamationmark.triangle").font(.system(size: 18, weight: .semibold)).foregroundStyle(DeskTheme.warning)
                VStack(alignment: .leading, spacing: 4) {
                    Text(question).font(.system(size: 16, weight: .semibold)).foregroundStyle(DeskTheme.textPrimary)
                    if !detail.isEmpty {
                        Text(detail).font(.system(size: 14)).foregroundStyle(DeskTheme.textSecondary)
                            .fixedSize(horizontal: false, vertical: true)
                    }
                }
            }
            PromptButton(label: "Yes, do it", primary: true) { autopilot.answer(.allow) }
            HStack(spacing: 10) {
                PromptButton(label: "I’ll do it", primary: false) { autopilot.answer(.edit) }
                PromptButton(label: "Don’t", primary: false) { autopilot.answer(.deny) }
            }
            TimelineView(.periodic(from: .now, by: 0.5)) { ctx in
                let left = max(0, 1 - ctx.date.timeIntervalSince(since) / Autopilot.answerTimeout)
                GeometryReader { g in
                    ZStack(alignment: .leading) {
                        Capsule().fill(DeskTheme.panel)
                        Capsule().fill(DeskTheme.dotYellow).frame(width: g.size.width * left)
                    }
                }
                .frame(height: 3)
            }
            .accessibilityHidden(true)
            Text("Or say “yes”. Nothing happens if you don’t answer within a minute.")
                .font(DeskType.meta).foregroundStyle(DeskTheme.textTertiary)
                .fixedSize(horizontal: false, vertical: true)
        }
        .padding(14)
        .background(DeskTheme.panelRaised, in: RoundedRectangle(cornerRadius: 14, style: .continuous))
        .overlay(RoundedRectangle(cornerRadius: 14, style: .continuous).strokeBorder(DeskTheme.hairlineStrong))
    }
}

/// While Autopilot works the big button stops it.
private struct AutopilotStopButton: View {
    let action: () -> Void
    var body: some View {
        Button(action: action) {
            VStack(spacing: 4) {
                ZStack {
                    Circle().fill(DeskTheme.danger.opacity(0.25)).frame(width: 84, height: 84)
                    Circle().fill(DeskTheme.danger).frame(width: 70, height: 70)
                    RoundedRectangle(cornerRadius: 4).fill(Color.white).frame(width: 20, height: 20)
                }
                Text("Stop").font(DeskType.label).foregroundStyle(DeskTheme.textPrimary)
            }
            .frame(width: 96)
            .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .accessibilityLabel("Stop Autopilot")
    }
}

private struct MicButton: View {
    let listening: Bool
    let level: Float
    let action: () -> Void

    var body: some View {
        Button(action: action) {
            ZStack {
                Circle()
                    .fill(DeskTheme.textPrimary.opacity(listening ? 0.14 : 0))
                    .frame(width: 84, height: 84)
                    .scaleEffect(listening ? 1 + CGFloat(level) * 0.35 : 0.8)
                    .animation(.easeOut(duration: 0.12), value: level)
                Circle()
                    .fill(listening ? DeskTheme.textPrimary : DeskTheme.panelRaised)
                    .overlay(Circle().strokeBorder(listening ? Color.clear : DeskTheme.hairlineStrong))
                    .frame(width: 72, height: 72)
                Image(systemName: listening ? "stop.fill" : "mic.fill")
                    .font(.system(size: listening ? 24 : 28, weight: .semibold))
                    .foregroundStyle(listening ? DeskTheme.background : DeskTheme.textPrimary)
            }
            .frame(width: 96, height: 96)
            .contentShape(Circle())
        }
        .buttonStyle(.plain)
        .accessibilityLabel(listening ? "Stop listening" : "Start talking")
        .sensoryFeedback(.impact(weight: .medium), trigger: listening)
    }
}

private struct VoiceKey: View {
    let symbol: String
    let label: String
    let action: () -> Void
    @Environment(\.isEnabled) private var enabled

    var body: some View {
        Button(action: action) {
            Image(systemName: symbol)
                .font(.system(size: 18, weight: .medium))
                .frame(width: 52, height: 52)
                .background(DeskTheme.panel, in: RoundedRectangle(cornerRadius: 14, style: .continuous))
                .overlay(RoundedRectangle(cornerRadius: 14, style: .continuous).strokeBorder(DeskTheme.hairline))
                .foregroundStyle(enabled ? DeskTheme.textPrimary : DeskTheme.textTertiary)
        }
        .accessibilityLabel(label)
    }
}
