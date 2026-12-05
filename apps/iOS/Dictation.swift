import Foundation
import Speech
import AVFoundation
import UIKit

/// Speech to text (Apple Speech framework).
/// Two ways to use it:
///  - `toggle(onFinish:)`: one phrase, handed back when you stop (Emma's composer).
///  - `startTyping(onPhrase:)`: voice typing. Each phrase is handed over as soon as you pause, and listening carries on.
final class Dictation: ObservableObject {
    enum Problem: Equatable {
        case speechDenied, micDenied, unavailable, failed(String)

        var title: String {
            switch self {
            case .speechDenied: return "Speech Recognition is off for Desk"
            case .micDenied: return "Desk can't use the microphone"
            case .unavailable: return "Voice typing isn't available right now"
            case .failed: return "Voice typing stopped"
            }
        }

        var detail: String {
            switch self {
            case .speechDenied: return "Turn on Speech Recognition for Desk in Settings, then try again."
            case .micDenied: return "Turn on Microphone for Desk in Settings, then try again."
            case .unavailable: return "Check your internet connection, or add your language under Settings › General › Keyboard › Dictation."
            case .failed(let why): return why
            }
        }

        var needsSettings: Bool { self == .speechDenied || self == .micDenied }
    }

    @Published private(set) var isListening = false
    /// What's being heard right now, not yet typed.
    @Published private(set) var transcript = ""
    /// Microphone loudness, 0…1, for the level meter.
    @Published private(set) var level: Float = 0
    @Published var problem: Problem?

    /// One-line message for the session's notice capsule.
    var error: String? { problem.map { $0.title } }

    private let recognizer = SFSpeechRecognizer(locale: Locale.current) ?? SFSpeechRecognizer(locale: Locale(identifier: "en-US"))
    private var engine: AVAudioEngine?
    private let requestLock = NSLock()
    private var request: SFSpeechAudioBufferRecognitionRequest?
    private var task: SFSpeechRecognitionTask?
    private var generation = 0
    private var pauseTimer: DispatchWorkItem?
    private var levelStamp = Date.distantPast
    private var failuresInARow = 0
    private var starting = false

    private var onFinish: ((String) -> Void)?
    private var onPhrase: ((String) -> Void)?
    private var continuous: Bool { onPhrase != nil }

    /// Seconds of silence that end a phrase in voice typing.
    var pause: TimeInterval = 1.1

    // MARK: Public

    func toggle(onFinish: @escaping (String) -> Void) {
        if isListening { stop() } else { start(onFinish: onFinish) }
    }

    func start(onFinish: @escaping (String) -> Void) {
        self.onFinish = onFinish
        onPhrase = nil
        authorizeThenBegin()
    }

    func startTyping(onPhrase: @escaping (String) -> Void) {
        guard !isListening && !starting else { return }
        onFinish = nil
        self.onPhrase = onPhrase
        authorizeThenBegin()
    }

    /// Stops listening. In voice typing, whatever was heard so far is typed first.
    func stop() {
        guard isListening else { return }
        if continuous {
            commitPhrase(restart: false)
            tearDown()
            onPhrase = nil
            return
        }
        requestLock.withLock { request?.endAudio() }
        // The recognizer delivers its final result, then finish() runs.
        let gen = generation
        DispatchQueue.main.asyncAfter(deadline: .now() + 1.2) { [weak self] in
            guard let self, self.generation == gen, self.isListening else { return }
            self.finishOneShot()
        }
    }

    /// Stops listening and drops whatever was heard but not yet handed over.
    func cancel() {
        starting = false
        guard isListening else { return }
        tearDown()
        onPhrase = nil
        onFinish = nil
    }

    /// Types what's been heard so far now, without waiting for a pause.
    func commitNow() { if continuous { commitPhrase(restart: true) } }

    func openSettings() {
        if let url = URL(string: UIApplication.openSettingsURLString) { UIApplication.shared.open(url) }
    }

    // MARK: Permissions

    private func authorizeThenBegin() {
        problem = nil
        starting = true
        SFSpeechRecognizer.requestAuthorization { status in
            DispatchQueue.main.async {
                guard status == .authorized else { self.fail(.speechDenied); return }
                AVAudioApplication.requestRecordPermission { granted in
                    DispatchQueue.main.async {
                        guard granted else { self.fail(.micDenied); return }
                        self.beginAudio()
                    }
                }
            }
        }
    }

    // MARK: Audio

    private func beginAudio() {
        guard starting else { return }      // cancelled while asking for permission
        starting = false
        guard let recognizer, recognizer.isAvailable else { fail(.unavailable); return }
        do {
            let session = AVAudioSession.sharedInstance()
            try session.setCategory(.playAndRecord, mode: .default, options: [.defaultToSpeaker, .allowBluetooth])
            try session.setActive(true, options: .notifyOthersOnDeactivation)

            // A fresh engine each time: an old one keeps the format of a route that may have changed (AirPods in or out).
            let engine = AVAudioEngine()
            let input = engine.inputNode
            let format = input.inputFormat(forBus: 0)
            guard format.sampleRate > 0, format.channelCount > 0 else {
                throw NSError(domain: "Desk", code: 1, userInfo: [NSLocalizedDescriptionKey: "No microphone is available."])
            }
            input.installTap(onBus: 0, bufferSize: 1024, format: format) { [weak self] buffer, _ in
                guard let self else { return }
                self.requestLock.withLock { self.request?.append(buffer) }
                self.meter(buffer)
            }
            engine.prepare()
            try engine.start()
            self.engine = engine
            isListening = true
            failuresInARow = 0
            startRecognition()
        } catch {
            tearDown()
            fail(.failed("Couldn't start the microphone. \(error.localizedDescription)"))
        }
    }

    private func startRecognition() {
        guard let recognizer else { return }
        generation += 1
        let gen = generation
        let req = SFSpeechAudioBufferRecognitionRequest()
        req.shouldReportPartialResults = true
        req.addsPunctuation = true
        req.taskHint = .dictation
        // Server recognition when it can: forcing on-device fails silently when the language model isn't downloaded.
        req.requiresOnDeviceRecognition = false
        requestLock.withLock { request = req }
        transcript = ""
        task = recognizer.recognitionTask(with: req) { [weak self] result, error in
            DispatchQueue.main.async { self?.handle(result: result, error: error, generation: gen) }
        }
    }

    private func handle(result: SFSpeechRecognitionResult?, error: Error?, generation gen: Int) {
        guard gen == generation, isListening else { return }   // a phrase already handed over
        if let result {
            failuresInARow = 0
            transcript = result.bestTranscription.formattedString
            if continuous { schedulePauseCommit() }
            if result.isFinal {
                if continuous { commitPhrase(restart: true) } else { finishOneShot() }
                return
            }
        }
        guard let error else { return }
        let code = (error as NSError).code
        if continuous {
            if !transcript.isEmpty { commitPhrase(restart: true); return }
            // 1110: no speech heard; 301/216: request cancelled. Just listen again.
            if [1110, 301, 216, 203].contains(code) || failuresInARow < 3 {
                failuresInARow += 1
                startRecognition()
            } else {
                tearDown()
                fail(.failed("Speech recognition isn't responding. Check your internet connection and try again."))
            }
        } else {
            finishOneShot()
        }
    }

    private func schedulePauseCommit() {
        pauseTimer?.cancel()
        let gen = generation
        let work = DispatchWorkItem { [weak self] in
            guard let self, self.generation == gen else { return }
            self.commitPhrase(restart: true)
        }
        pauseTimer = work
        DispatchQueue.main.asyncAfter(deadline: .now() + pause, execute: work)
    }

    /// Hands the phrase heard so far to the caller and, if still listening, starts a new phrase on the running microphone.
    private func commitPhrase(restart: Bool) {
        pauseTimer?.cancel()
        let text = transcript.trimmingCharacters(in: .whitespacesAndNewlines)
        transcript = ""
        generation += 1            // ignore anything more from this phrase's task
        task?.cancel()
        task = nil
        requestLock.withLock { request?.endAudio(); request = nil }
        if !text.isEmpty { onPhrase?(text) }
        if restart && isListening { startRecognition() }
    }

    private func finishOneShot() {
        let text = transcript.trimmingCharacters(in: .whitespacesAndNewlines)
        tearDown()
        let cb = onFinish
        onFinish = nil
        if !text.isEmpty { cb?(text) }
    }

    private func tearDown() {
        pauseTimer?.cancel()
        generation += 1
        engine?.stop()
        engine?.inputNode.removeTap(onBus: 0)
        engine = nil
        task?.cancel()
        task = nil
        requestLock.withLock { request?.endAudio(); request = nil }
        isListening = false
        transcript = ""
        level = 0
        try? AVAudioSession.sharedInstance().setActive(false, options: .notifyOthersOnDeactivation)
    }

    private func fail(_ p: Problem) {
        starting = false
        problem = p
        isListening = false
    }

    private func meter(_ buffer: AVAudioPCMBuffer) {
        guard let data = buffer.floatChannelData?[0] else { return }
        let n = Int(buffer.frameLength)
        guard n > 0 else { return }
        var sum: Float = 0
        for i in 0..<n { sum += data[i] * data[i] }
        let rms = (sum / Float(n)).squareRoot()
        let db = 20 * log10(max(rms, 0.000_01))           // about -100…0
        let value = max(0, min(1, (db + 55) / 45))
        let now = Date()
        guard now.timeIntervalSince(levelStamp) > 0.06 else { return }
        levelStamp = now
        DispatchQueue.main.async { [weak self] in self?.level = value }
    }
}
