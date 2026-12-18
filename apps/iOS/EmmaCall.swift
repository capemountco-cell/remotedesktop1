import SwiftUI
import Combine

/// A live voice call with Emma: you talk, she answers out loud (ElevenLabs), runs the checks she needs,
/// and asks before changing anything ("say yes or tap Allow"). The microphone is off while she speaks,
/// so she never hears herself.
@MainActor
final class EmmaCall: ObservableObject {
    enum Phase { case listening, thinking, speaking, approval }

    @Published private(set) var phase: Phase = .speaking
    @Published var muted = false { didSet { update() } }
    /// Your last phrase, shown as a caption.
    @Published private(set) var youSaid = ""
    let started = Date()
    let model: GeekSquadModel
    let dictation = Dictation()
    private var bag = Set<AnyCancellable>()
    private var active = false

    init(model: GeekSquadModel) {
        self.model = model
        dictation.pause = 0.9
    }

    func begin() {
        guard !active else { return }
        active = true
        model.live = true
        model.stopSpeaking()
        // @Published fires before the value changes: look again on the next run-loop pass.
        Publishers.Merge3(model.$thinking.map { _ in () }, model.$speaking.map { _ in () }, model.$messages.map { _ in () })
            .receive(on: RunLoop.main)
            .sink { [weak self] in self?.update() }
            .store(in: &bag)
        dictation.$problem
            .receive(on: RunLoop.main)
            .sink { [weak self] _ in self?.objectWillChange.send() }
            .store(in: &bag)
        let name = model.session.mac.name
        model.speak(model.messages.isEmpty
                    ? "Hi, I'm Emma. I can see \(name). What's going on with it?"
                    : "Hi, it's Emma again. What would you like to look at next?")
        update()
    }

    func end() {
        guard active else { return }
        active = false
        bag.removeAll()
        dictation.cancel()
        model.stopSpeaking()
        model.live = false
    }

    /// Stop Emma mid-sentence and talk.
    func interrupt() {
        model.stopSpeaking()
        update()
    }

    func retryMic() {
        dictation.problem = nil
        update()
    }

    func allow() {
        if let j = model.pendingJob { model.startJob(in: j.messageID); return }
        guard let p = model.pendingApproval else { return }
        Task { await model.runAll(in: p.messageID) }
    }

    func decline() {
        if let j = model.pendingJob { model.declineJob(in: j.messageID); return }
        guard let p = model.pendingApproval else { return }
        for s in p.steps { model.skip(stepID: s.id, in: p.messageID) }
        model.send("No, let's not do that right now.")
    }

    private func update() {
        guard active else { return }
        let next: Phase = model.speaking ? .speaking
            : model.busy ? .thinking
            : model.pendingApproval != nil || model.pendingJob != nil ? .approval : .listening
        if next != phase { phase = next }
        let micOn = (next == .listening || next == .approval) && !muted && dictation.problem == nil
        if micOn {
            dictation.startTyping { [weak self] phrase in self?.heard(phrase) }
        } else {
            dictation.cancel()
        }
    }

    private func heard(_ phrase: String) {
        youSaid = phrase
        if model.pendingApproval != nil || model.pendingJob != nil, let yes = VoiceReply.parse(phrase) {
            dictation.cancel()
            if yes { allow() } else { decline() }
            return
        }
        dictation.cancel()
        model.send(phrase)
    }
}

struct EmmaCallView: View {
    @StateObject private var call: EmmaCall
    let onEnd: () -> Void

    init(model: GeekSquadModel, onEnd: @escaping () -> Void) {
        _call = StateObject(wrappedValue: EmmaCall(model: model))
        self.onEnd = onEnd
    }

    var body: some View {
        CallScreen(call: call, model: call.model, dictation: call.dictation, onEnd: {
            call.end()
            onEnd()
        })
        .onAppear { call.begin() }
        .onDisappear { call.end() }
    }
}

private struct CallScreen: View {
    @ObservedObject var call: EmmaCall
    @ObservedObject var model: GeekSquadModel
    @ObservedObject var dictation: Dictation
    let onEnd: () -> Void
    @Environment(\.scenePhase) private var scenePhase

    var body: some View {
        VStack(spacing: 0) {
            topBar
            Spacer(minLength: 12)
            portrait
            VStack(spacing: 4) {
                Text(EmmaAvatar.name).font(.system(size: 34, weight: .light)).tracking(-0.8)
                HStack(spacing: 6) {
                    DeskDot(statusColor, size: 7)
                    Text(status)
                        .font(DeskType.meta)
                        .foregroundStyle(statusColor)
                }
                    .contentTransition(.opacity)
                    .animation(.easeInOut(duration: 0.2), value: status)
            }
            .padding(.top, 10)
            .accessibilityElement(children: .combine)
            Spacer(minLength: 12)
            if let problem = dictation.problem {
                problemCard(problem)
            } else if call.phase == .approval, let j = model.pendingJob, let job = model.messages.last?.job {
                ScreenJobCard(job: job, messageID: j.messageID, model: model)
            } else if call.phase == .approval, let p = model.pendingApproval {
                approvalCard(p.steps)
            } else if let m = model.messages.last(where: { $0.job?.status == .running }), let job = m.job {
                ScreenJobCard(job: job, messageID: m.id, model: model)
            } else {
                caption
            }
            Spacer(minLength: 12)
            controls
        }
        .padding(.horizontal, 20)
        .padding(.bottom, 12)
        .foregroundStyle(DeskTheme.textPrimary)
        .background(background.ignoresSafeArea())
        .preferredColorScheme(.dark)
        .onChange(of: scenePhase) { _, p in if p == .background { onEnd() } }
    }

    private var background: some View {
        LinearGradient(colors: [DeskTheme.geek.opacity(0.10), DeskTheme.background, DeskTheme.background],
                       startPoint: .top, endPoint: .bottom)
            .background(DeskTheme.background)
    }

    private var topBar: some View {
        HStack(spacing: 8) {
            Text("AI")
                .font(DeskType.label)
                .foregroundStyle(DeskTheme.geek)
                .padding(.horizontal, 6).padding(.vertical, 2)
                .background(DeskTheme.panelRaised, in: RoundedRectangle(cornerRadius: 6, style: .continuous))
                .overlay(RoundedRectangle(cornerRadius: 6, style: .continuous).strokeBorder(DeskTheme.hairlineStrong))
                .accessibilityLabel("AI assistant")
            Text("live call · \(model.session.mac.name)")
                .font(DeskType.meta).foregroundStyle(DeskTheme.textTertiary).lineLimit(1)
            Spacer()
            TimelineView(.periodic(from: call.started, by: 1)) { ctx in
                Text(Self.clock(ctx.date.timeIntervalSince(call.started)))
                    .font(DeskType.meta)
                    .foregroundStyle(DeskTheme.success)
            }
        }
        .frame(minHeight: DeskTheme.minTouch)
    }

    private var portrait: some View {
        let speaking = call.phase == .speaking
        let listening = (call.phase == .listening || call.phase == .approval) && dictation.isListening
        let h: CGFloat = min(240, UIScreen.main.bounds.height * (call.phase == .approval ? 0.22 : 0.29))
        let w = h
        let shape = Circle()
        return ZStack {
            TimelineView(.animation(minimumInterval: 1 / 30, paused: !speaking)) { ctx in
                let t = ctx.date.timeIntervalSinceReferenceDate
                ZStack {
                    ForEach(0..<2, id: \.self) { i in
                        let phase = (t * 0.8 + Double(i) * 0.5).truncatingRemainder(dividingBy: 1)
                        Circle()
                            .stroke(DeskTheme.success.opacity(speaking ? 0.45 * (1 - phase) : 0), lineWidth: 3)
                            .frame(width: w + phase * 36, height: h + phase * 36)
                    }
                }
            }
            shape
                .fill(DeskTheme.dotBlue.opacity(listening ? 0.18 : 0))
                .frame(width: w + 16, height: h + 16)
                .scaleEffect(listening ? 1 + CGFloat(dictation.level) * 0.06 : 1)
                .animation(.easeOut(duration: 0.12), value: dictation.level)
            EmmaPortrait(size: h)
                .overlay(shape.stroke(speaking ? DeskTheme.success : listening ? DeskTheme.dotBlue : DeskTheme.hairlineStrong,
                                      lineWidth: 3))
        }
        .frame(width: w + 40, height: h + 40)
        .contentShape(Rectangle())
        .onTapGesture { if speaking { call.interrupt() } }
        .accessibilityElement()
        .accessibilityLabel(speaking ? "Emma is speaking. Tap to interrupt." : "Emma")
        .accessibilityAddTraits(speaking ? .isButton : [])
    }

    private var status: String {
        if dictation.problem != nil { return "Microphone is off" }
        switch call.phase {
        case .speaking: return "Speaking… tap her to interrupt"
        case .thinking: return model.statusLine
        case .approval:
            if call.muted { return "Muted" }
            return model.pendingJob != nil ? "Say “yes” and Autopilot does it" : "Say “yes” or tap Allow"
        case .listening:
            if call.muted { return "Muted" }
            return dictation.transcript.isEmpty ? "Listening…" : "Hearing you…"
        }
    }

    private var statusColor: Color {
        switch call.phase {
        case .speaking: return DeskTheme.success
        case .listening, .approval: return call.muted ? DeskTheme.dotYellow : DeskTheme.dotBlue
        case .thinking: return DeskTheme.textSecondary
        }
    }

    /// Emma's words while she speaks; yours while you talk.
    private var caption: some View {
        let live = dictation.transcript
        let mine = call.phase == .listening && !live.isEmpty
        let text = mine ? live : (call.phase == .thinking && !call.youSaid.isEmpty ? call.youSaid : model.lastSpoken)
        let who = (mine || (call.phase == .thinking && !call.youSaid.isEmpty)) ? "You" : EmmaAvatar.name
        return VStack(spacing: 6) {
            if !text.isEmpty {
                Text(who.lowercased())
                    .font(DeskType.label)
                    .foregroundStyle(DeskTheme.textTertiary)
                Text(text)
                    .font(.system(.title3, weight: .medium))
                    .foregroundStyle(who == "You" ? DeskTheme.textSecondary : DeskTheme.textPrimary)
                    .multilineTextAlignment(.center)
                    .lineLimit(5)
                    .minimumScaleFactor(0.8)
            }
        }
        .frame(maxWidth: .infinity, minHeight: 120)
        .animation(.easeInOut(duration: 0.2), value: text)
    }

    private func approvalCard(_ steps: [StepRun]) -> some View {
        VStack(alignment: .leading, spacing: 10) {
            Text("\(EmmaAvatar.name) would like to")
                .font(DeskType.label).foregroundStyle(DeskTheme.geek)
            ForEach(steps) { s in
                HStack(alignment: .firstTextBaseline, spacing: 8) {
                    Image(systemName: s.step.needs_admin ? "lock.fill" : "checkmark.circle")
                        .font(.system(.footnote, weight: .semibold))
                        .foregroundStyle(s.step.riskLevel == .high ? DeskTheme.danger : DeskTheme.warning)
                    Text(s.step.purpose).font(.body.weight(.medium))
                }
            }
            HStack(spacing: 10) {
                Button(action: call.decline) {
                    Text("Not now").font(.body.weight(.semibold))
                        .foregroundStyle(DeskTheme.textPrimary)
                        .frame(maxWidth: .infinity, minHeight: 48)
                        .background(DeskTheme.panelRaised, in: Capsule())
                        .overlay(Capsule().strokeBorder(DeskTheme.hairlineStrong))
                        .contentShape(Capsule())
                }
                .buttonStyle(.plain)
                Button(action: call.allow) {
                    let high = steps.contains { $0.step.riskLevel == .high }
                    Text("Allow").font(.body.weight(.semibold))
                        .foregroundStyle(high ? Color.white : DeskTheme.background)
                        .frame(maxWidth: .infinity, minHeight: 48)
                        .background(high ? DeskTheme.danger : DeskTheme.textPrimary, in: Capsule())
                        .contentShape(Capsule())
                }
                .buttonStyle(.plain)
            }
            .padding(.top, 2)
        }
        .deskCard()
    }

    private func problemCard(_ p: Dictation.Problem) -> some View {
        VStack(spacing: 8) {
            Text(p.title).font(.headline)
            Text(p.detail).font(.subheadline).foregroundStyle(DeskTheme.textSecondary).multilineTextAlignment(.center)
            Button(p.needsSettings ? "Open Settings" : "Try again") {
                if p.needsSettings { dictation.openSettings() } else { call.retryMic() }
            }
            .font(.body.weight(.semibold))
            .padding(.horizontal, 22).frame(minHeight: DeskTheme.minTouch)
            .background(DeskTheme.textPrimary, in: Capsule())
            .foregroundStyle(DeskTheme.background)
            if p.needsSettings {
                Button("I've turned it on", action: call.retryMic).font(.subheadline.weight(.medium))
                    .foregroundStyle(DeskTheme.textSecondary).frame(minHeight: DeskTheme.minTouch)
            }
        }
        .frame(maxWidth: .infinity)
        .deskCard()
    }

    private var controls: some View {
        HStack(alignment: .top) {
            CallButton(symbol: call.muted ? "mic.slash.fill" : "mic.fill", title: call.muted ? "Unmute" : "Mute",
                       fill: call.muted ? DeskTheme.textPrimary : DeskTheme.panelRaised,
                       ink: call.muted ? DeskTheme.background : DeskTheme.textPrimary) {
                call.muted.toggle()
            }
            Spacer()
            CallButton(symbol: "phone.down.fill", title: "End", fill: DeskTheme.danger, ink: .white, big: true, action: onEnd)
            Spacer()
            CallButton(symbol: "hand.raised.fill", title: "Interrupt", fill: DeskTheme.panelRaised, ink: DeskTheme.textPrimary) {
                call.interrupt()
            }
            .disabled(call.phase != .speaking)
            .opacity(call.phase == .speaking ? 1 : 0.4)
        }
        .padding(.horizontal, 12)
    }

    static func clock(_ t: TimeInterval) -> String {
        let s = max(0, Int(t))
        return String(format: "%d:%02d", s / 60, s % 60)
    }
}

private struct CallButton: View {
    let symbol: String
    let title: String
    let fill: Color
    let ink: Color
    var big = false
    let action: () -> Void

    var body: some View {
        Button(action: action) {
            VStack(spacing: 8) {
                Image(systemName: symbol)
                    .font(.system(size: big ? 28 : 22, weight: .semibold))
                    .foregroundStyle(ink)
                    .frame(width: big ? 76 : 64, height: big ? 76 : 64)
                    .background(fill, in: Circle())
                    .overlay(Circle().strokeBorder(DeskTheme.hairlineStrong))
                Text(title).font(DeskType.label).foregroundStyle(DeskTheme.textSecondary)
            }
        }
        .buttonStyle(.plain)
        .accessibilityLabel(title)
    }
}
