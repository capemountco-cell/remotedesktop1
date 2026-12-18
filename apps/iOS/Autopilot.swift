import SwiftUI

/// Autopilot: a job you give Desk by voice ("find flights to Lisbon in March"), done on the Mac one step at a time.
/// Each turn sends the Mac's latest screen picture to the server, which answers with the single next action (click,
/// type, keys, scroll, open an app or a link). Anything that can't be undone waits for your answer first. Saying "stop",
/// touching the trackpad or the screen, or stopping it on the Mac ends the job at once.
@MainActor
final class Autopilot: ObservableObject {
    /// One Autopilot for the app, so the voice panel and Emma never drive the Mac at the same time.
    static let shared = Autopilot()

    enum Phase: Equatable {
        case idle
        case working
        /// Waiting for your OK before something that can't be undone.
        case waiting(question: String, detail: String, since: Date)
    }

    enum Answer { case allow, deny, edit }

    struct Step: Identifiable, Equatable {
        let id = UUID()
        var label: String
        var done = false
    }

    /// A finished job, for the voice feed.
    struct Outcome {
        var goal: String
        var summary: String
        var steps: [String]
        var ok: Bool
        var seconds: Int
        /// You stopped it yourself (Stop, "stop", or touching the Mac), rather than it finishing or giving up.
        var byUser = false
    }

    static let maxSteps = 30
    static let answerTimeout: TimeInterval = 60

    @Published private(set) var phase: Phase = .idle
    @Published private(set) var goal = ""
    @Published private(set) var steps: [Step] = []
    @Published private(set) var upcoming: [String] = []
    @Published private(set) var startedAt = Date()

    var isActive: Bool { phase != .idle }
    var isWaiting: Bool { if case .waiting = phase { return true }; return false }
    var stepNumber: Int { max(steps.count, 1) }
    var stepTotal: Int { max(steps.count + upcoming.count, stepNumber) }

    /// Called when a job ends, however it ends (unless the job was started with its own `onDone`).
    var onFinish: ((Outcome) -> Void)?
    /// Who started the current job: Emma's jobs show in her chat, not the voice feed.
    private(set) var startedByEmma = false
    private var onDone: ((Outcome) -> Void)?

    private weak var session: SessionController?
    private var job: Task<Void, Never>?
    private var decision: CheckedContinuation<Answer, Never>?
    private var history: [String] = []
    private var pillTimer: Task<Void, Never>?
    private var askToken = UUID()

    func start(_ goal: String, on session: SessionController, byEmma: Bool = false, onDone: ((Outcome) -> Void)? = nil) {
        if isActive { end("Stopped for a new job", ok: false) }
        self.startedByEmma = byEmma
        self.onDone = onDone
        self.session = session
        self.goal = goal
        steps = []
        upcoming = []
        history = []
        startedAt = Date()
        phase = .working
        pill("working", goal)
        job = Task { [weak self] in await self?.run() }
    }

    /// Something you said while it works: added to the job ("make it April").
    func change(_ text: String) {
        guard isActive else { return }
        history.append("The user added: \(text)")
        goal += ". Then: \(text)"
    }

    func stop(_ reason: String = "Stopped") {
        guard isActive else { return }
        end(reason, ok: false, byUser: true)
    }

    /// You touched the trackpad or the Mac's picture: you're driving now.
    func userTookOver() { stop("Stopped: you took over") }

    func answer(_ a: Answer) {
        let c = decision
        decision = nil
        c?.resume(returning: a)
    }

    // MARK: The loop

    private func run() async {
        guard let session else { return }
        var seenFrames = session.frameCount
        var failures = 0
        for turn in 0..<Self.maxSteps {
            guard !Task.isCancelled, isActive else { return }
            guard let shot = await freshPicture(after: seenFrames) else {
                end("Lost the picture of your Mac", ok: false); return
            }
            let focus = await session.refreshFocus()
            let next: DeskAPI.AutopilotStep
            do {
                next = try await DeskAPI.shared.autopilotStep(
                    deviceID: DeviceIdentity.id, goal: goal, step: turn, history: history, screenshotJPEG: shot,
                    focus: focus, accountToken: BillingStore.shared.accountToken)
                failures = 0
            } catch {
                guard !Task.isCancelled, isActive else { return }
                let code = (error as? DeskAPI.APIError)?.code ?? ""
                failures += 1
                if ["offline", "daily_limit_reached", "free_limit_reached", "openai_not_configured"].contains(code) || failures >= 2 {
                    end(error.localizedDescription, ok: false); return
                }
                try? await Task.sleep(nanoseconds: 1_000_000_000)
                continue
            }
            guard !Task.isCancelled, isActive else { return }
            upcoming = next.plan

            switch next.status {
            case "done":
                markDone()
                end(next.summary.isEmpty ? "Done" : next.summary, ok: true); return
            case "stuck":
                end(next.summary.isEmpty ? "Autopilot couldn't finish this" : next.summary, ok: false); return
            case "confirm":
                begin(next.label)
                let question = next.question.isEmpty ? "\(next.label)?" : next.question
                phase = .waiting(question: question, detail: next.detail, since: Date())
                pill("waiting", question)
                let a = await ask()
                guard !Task.isCancelled, isActive else { return }
                switch a {
                case .allow:
                    history.append("The user said yes to: \(question)")
                    phase = .working
                    pill("working", goal)
                case .deny:
                    end("Stopped before: \(question)", ok: false); return
                case .edit:
                    end("Over to you: \(question)", ok: false); return
                }
            default:
                begin(next.label)
            }

            seenFrames = session.frameCount
            let ok = await perform(next.action)
            guard !Task.isCancelled, isActive else { return }
            history.append("\(turn + 1). \(next.label): \(describe(next.action))\(ok ? "" : " (didn't work)")")
            markDone()
            try? await Task.sleep(nanoseconds: settle(after: next.action))
        }
        end("Stopped after \(Self.maxSteps) steps. Try a smaller job.", ok: false)
    }

    private func ask() async -> Answer {
        let token = UUID()
        askToken = token
        return await withCheckedContinuation { (c: CheckedContinuation<Answer, Never>) in
            decision = c
            Task { [weak self] in
                try? await Task.sleep(nanoseconds: UInt64(Self.answerTimeout * 1_000_000_000))
                // Nothing happens without a yes. (Only for this question, not a later one.)
                guard let self, self.askToken == token, self.isWaiting else { return }
                self.answer(.deny)
            }
        }
    }

    /// The newest screen picture, after the last action had a chance to show (a still screen sends no new frames).
    private func freshPicture(after seen: Int) async -> Data? {
        guard let session else { return nil }
        let deadline = Date().addingTimeInterval(1.2)
        while session.frameCount <= seen, Date() < deadline, !Task.isCancelled {
            try? await Task.sleep(nanoseconds: 60_000_000)
        }
        return session.isConnected ? session.lastJPEG : nil
    }

    private func perform(_ a: DeskAPI.AutopilotAction) async -> Bool {
        guard let session, session.isConnected else { return false }
        let x = Double(min(max(a.x, 0), 1000)) / 1000, y = Double(min(max(a.y, 0), 1000)) / 1000
        switch a.type {
        case "click", "double_click", "right_click":
            session.send(.mouseMoveTo(x: x, y: y))
            try? await Task.sleep(nanoseconds: 40_000_000)
            if a.type == "right_click" {
                session.send(.click(.right, count: 1))
            } else {
                session.send(.click(.left, count: 1))
                if a.type == "double_click" {
                    try? await Task.sleep(nanoseconds: 70_000_000)
                    session.send(.click(.left, count: 2))
                }
            }
            return true
        case "type":
            guard !a.text.isEmpty else { return false }
            session.send(.typeText(a.text))
            return true
        case "keys":
            let combos = a.text.split(separator: " ").compactMap { KeyCombo.parse(String($0)) }
            guard !combos.isEmpty else { return false }
            for c in combos {
                session.keyTap(c.code, c.modifiers)
                try? await Task.sleep(nanoseconds: 80_000_000)
            }
            return true
        case "scroll":
            if a.x > 0 || a.y > 0 { session.send(.mouseMoveTo(x: x, y: y)) }
            // Positive means further down the page; the Mac's wheel goes the other way.
            var left = Double(-a.amount)
            while abs(left) >= 1 {
                let chunk = max(-120, min(120, left))
                session.send(.scroll(dx: 0, dy: chunk))
                left -= chunk
                try? await Task.sleep(nanoseconds: 16_000_000)
            }
            return true
        case "open_app":
            return await session.perform(.openApp(a.text)).ok
        case "open_url":
            guard a.text.lowercased().hasPrefix("https://") || a.text.lowercased().hasPrefix("http://") else { return false }
            return await session.perform(.openURL(a.text)).ok
        case "wait":
            try? await Task.sleep(nanoseconds: UInt64(min(max(a.amount, 0), 3000)) * 1_000_000)
            return true
        default:
            return true
        }
    }

    /// How long the Mac gets to react before the next look.
    private func settle(after a: DeskAPI.AutopilotAction) -> UInt64 {
        switch a.type {
        case "open_app": return 1_200_000_000
        case "open_url": return 1_500_000_000
        case "wait": return 100_000_000
        default: return 600_000_000
        }
    }

    private func describe(_ a: DeskAPI.AutopilotAction) -> String {
        switch a.type {
        case "click", "double_click", "right_click": return "\(a.type) at \(a.x),\(a.y)"
        case "type": return "typed \"\(a.text.prefix(80))\""
        case "keys": return "pressed \(a.text)"
        case "scroll": return "scrolled \(a.amount)"
        case "open_app": return "opened \(a.text)"
        case "open_url": return "opened \(a.text.prefix(120))"
        case "wait": return "waited \(a.amount) ms"
        default: return a.type
        }
    }

    private func begin(_ label: String) {
        steps.append(Step(label: label.isEmpty ? "Working…" : label))
    }

    private func markDone() {
        if let i = steps.indices.last { steps[i].done = true }
    }

    private func end(_ summary: String, ok: Bool, byUser: Bool = false) {
        guard isActive else { return }
        job?.cancel()
        job = nil
        let outcome = Outcome(goal: goal, summary: summary, steps: steps.filter(\.done).map(\.label), ok: ok,
                              seconds: Int(Date().timeIntervalSince(startedAt)), byUser: byUser)
        phase = .idle
        answer(.deny)
        upcoming = []
        pill(ok ? "done" : "off", summary)
        let done = onDone
        onDone = nil
        if let done { done(outcome) } else { onFinish?(outcome) }
    }

    /// The status pill on the Mac. A finished job's pill stays a moment, then goes.
    private func pill(_ state: String, _ text: String) {
        pillTimer?.cancel()
        session?.autopilotStatus(state, text)
        if state == "done" {
            pillTimer = Task { [weak self] in
                try? await Task.sleep(nanoseconds: 4_000_000_000)
                guard !Task.isCancelled, let self, !self.isActive else { return }
                self.session?.autopilotStatus("off", "")
            }
        }
    }
}
