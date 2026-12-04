import SwiftUI

/// Voice typing: what you say is typed on the Mac each time you pause. Keeps a short history so a phrase can be taken back.
final class VoiceTyper: ObservableObject {
    let dictation = Dictation()
    /// Text typed on the Mac, phrase by phrase ("\n" for a new line). Newest last.
    @Published private(set) var typed: [String] = []
    private weak var session: SessionController?

    var lastTyped: String? { typed.last == "\n" ? nil : typed.last }

    func start(_ session: SessionController) {
        self.session = session
        dictation.startTyping { [weak self] phrase in self?.handle(phrase) }
    }

    func stop() { dictation.stop() }

    func toggle(_ session: SessionController) {
        if dictation.isListening { stop() } else { start(session) }
    }

    private func handle(_ phrase: String) {
        switch VoiceText.action(for: phrase) {
        case .type(let text): type(VoiceText.join(previous: lastTyped, next: text))
        case .newLine: newLine()
        case .deleteLast: undoPhrase()
        case nil: break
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
    }

    private func remember(_ text: String) {
        typed.append(text)
        if typed.count > 40 { typed.removeFirst(typed.count - 40) }
    }
}

/// The Voice input panel: a live transcript, a big mic, and the keys you need between phrases.
struct VoicePanel: View {
    @ObservedObject var session: SessionController
    @ObservedObject var voice: VoiceTyper
    @ObservedObject var dictation: Dictation
    let onKeyboard: () -> Void
    @Environment(\.scenePhase) private var scenePhase
    var compact = false

    init(session: SessionController, voice: VoiceTyper, compact: Bool = false, onKeyboard: @escaping () -> Void) {
        self.session = session
        self.voice = voice
        self.dictation = voice.dictation
        self.compact = compact
        self.onKeyboard = onKeyboard
    }

    var body: some View {
        VStack(spacing: 10) {
            if let problem = dictation.problem {
                ProblemCard(problem: problem, onSettings: dictation.openSettings, onRetry: { voice.start(session) })
            } else {
                TranscriptCard(voice: voice, dictation: dictation)
            }
            controls
            if !compact { punctuation }
        }
        .onAppear { if !dictation.isListening && dictation.problem == nil { voice.start(session) } }
        .onDisappear { voice.stop() }
        .onChange(of: scenePhase) { _, phase in if phase != .active { voice.stop() } }
        .onChange(of: session.isConnected) { _, connected in if !connected { voice.stop() } }
    }

    private var controls: some View {
        HStack(spacing: 10) {
            VoiceKey(symbol: "delete.left", label: "Delete", action: voice.backspace)
            VoiceKey(symbol: "arrow.uturn.backward", label: "Delete last phrase", action: voice.undoPhrase)
                .disabled(voice.typed.isEmpty)
            Spacer(minLength: 4)
            MicButton(listening: dictation.isListening, level: dictation.level) { voice.toggle(session) }
            Spacer(minLength: 4)
            VoiceKey(symbol: "return", label: "Return", action: voice.newLine)
            VoiceKey(symbol: "keyboard", label: "Switch to keyboard", action: onKeyboard)
        }
    }

    private var punctuation: some View {
        HStack(spacing: 6) {
            ForEach([".", ",", "?", "!", "'"], id: \.self) { mark in
                Button { voice.typeKey(mark) } label: {
                    Text(mark).font(.system(.title3, design: .rounded, weight: .semibold))
                        .frame(maxWidth: .infinity, minHeight: DeskTheme.minTouch)
                        .background(DeskTheme.panel, in: RoundedRectangle(cornerRadius: DeskTheme.radiusSmall, style: .continuous))
                }
                .accessibilityLabel(Self.names[mark] ?? mark)
            }
            Button { voice.typeKey(" ") } label: {
                Text("space").font(.system(.subheadline, weight: .medium))
                    .frame(maxWidth: .infinity, minHeight: DeskTheme.minTouch)
                    .background(DeskTheme.panel, in: RoundedRectangle(cornerRadius: DeskTheme.radiusSmall, style: .continuous))
            }
            .layoutPriority(1)
        }
        .foregroundStyle(DeskTheme.textPrimary)
    }

    private static let names = [".": "Full stop", ",": "Comma", "?": "Question mark", "!": "Exclamation mark", "'": "Apostrophe"]
}

/// Typed on the Mac (dim), then what's being heard right now (bright).
private struct TranscriptCard: View {
    @ObservedObject var voice: VoiceTyper
    @ObservedObject var dictation: Dictation

    var body: some View {
        VStack(alignment: .leading, spacing: 8) {
            HStack(spacing: 8) {
                Circle().fill(dictation.isListening ? DeskTheme.danger : DeskTheme.textTertiary).frame(width: 8, height: 8)
                Text(status).font(.system(.footnote, weight: .semibold)).foregroundStyle(DeskTheme.textSecondary)
                Spacer()
                if !dictation.transcript.isEmpty {
                    Button(action: dictation.commitNow) {
                        Label("Type now", systemImage: "arrow.up.circle.fill")
                            .font(.system(.footnote, weight: .semibold))
                            .padding(.horizontal, 12).frame(minHeight: 32)
                            .background(DeskTheme.accent.opacity(0.18), in: Capsule())
                    }
                    .foregroundStyle(DeskTheme.accent)
                    .frame(minHeight: DeskTheme.minTouch)
                }
            }
            .frame(minHeight: DeskTheme.minTouch)
            ScrollViewReader { proxy in
                ScrollView(showsIndicators: false) {
                    VStack(alignment: .leading, spacing: 0) {
                        if voice.typed.isEmpty && dictation.transcript.isEmpty {
                            Text(hint).font(.body).foregroundStyle(DeskTheme.textTertiary)
                        } else {
                            Text("\(Text(history).foregroundStyle(DeskTheme.textSecondary))\(Text(live).foregroundStyle(DeskTheme.textPrimary))")
                                .font(.system(.title3, weight: .medium))
                        }
                        Color.clear.frame(height: 1).id("end")
                    }
                    .frame(maxWidth: .infinity, alignment: .leading)
                }
                .onChange(of: dictation.transcript) { _, _ in proxy.scrollTo("end", anchor: .bottom) }
                .onChange(of: voice.typed) { _, _ in proxy.scrollTo("end", anchor: .bottom) }
            }
        }
        .padding(.horizontal, 14).padding(.bottom, 12)
        .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .topLeading)
        .background(DeskTheme.panel, in: RoundedRectangle(cornerRadius: DeskTheme.radius, style: .continuous))
        .accessibilityElement(children: .combine)
    }

    private var status: String {
        if !dictation.isListening { return voice.typed.isEmpty ? "Tap the mic to talk" : "Paused" }
        return dictation.transcript.isEmpty ? "Listening…" : "Hearing you…"
    }

    private var hint: String {
        "Talk, then pause. Desk types it on your Mac.\nSay “new line” or “scratch that” too."
    }

    private var history: String {
        voice.typed.suffix(12).joined().replacingOccurrences(of: "\n", with: " ↵\n")
    }

    private var live: String {
        let t = dictation.transcript
        guard !t.isEmpty else { return "" }
        return VoiceText.join(previous: voice.lastTyped, next: t)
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
                .foregroundStyle(DeskTheme.warning)
                .frame(width: 52, height: 52)
                .background(DeskTheme.warning.opacity(0.15), in: Circle())
            Text(problem.title).font(.headline).multilineTextAlignment(.center)
            Text(problem.detail).font(.subheadline).foregroundStyle(DeskTheme.textSecondary).multilineTextAlignment(.center)
            Button(action: problem.needsSettings ? onSettings : onRetry) {
                Text(problem.needsSettings ? "Open Settings" : "Try again")
                    .font(.system(.body, weight: .semibold))
                    .padding(.horizontal, 22).frame(minHeight: DeskTheme.minTouch)
                    .background(DeskTheme.accent, in: Capsule())
            }
            .foregroundStyle(.white)
            if problem.needsSettings {
                Button("I've turned it on", action: onRetry).font(.subheadline.weight(.medium)).frame(minHeight: DeskTheme.minTouch)
            }
        }
        .padding(16)
        .frame(maxWidth: .infinity, maxHeight: .infinity)
        .background(DeskTheme.panel, in: RoundedRectangle(cornerRadius: DeskTheme.radius, style: .continuous))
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
                    .fill(DeskTheme.accent.opacity(listening ? 0.22 : 0))
                    .frame(width: 84, height: 84)
                    .scaleEffect(listening ? 1 + CGFloat(level) * 0.35 : 0.8)
                    .animation(.easeOut(duration: 0.12), value: level)
                Circle()
                    .fill(listening ? DeskTheme.accent : DeskTheme.panelRaised)
                    .frame(width: 72, height: 72)
                Image(systemName: listening ? "stop.fill" : "mic.fill")
                    .font(.system(size: listening ? 24 : 28, weight: .semibold))
                    .foregroundStyle(.white)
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
                .foregroundStyle(enabled ? DeskTheme.textPrimary : DeskTheme.textTertiary)
        }
        .accessibilityLabel(label)
    }
}
