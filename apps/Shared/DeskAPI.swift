import Foundation

/// Client for the Desk server endpoint (Supabase Edge Function "desk-api").
/// Only the publishable key ships in the app; OpenAI and ElevenLabs keys stay on the server.
public final class DeskAPI {
    public static let shared = DeskAPI()

    public static let endpoint = URL(string: "https://qxicmbqqyedtggaowvrr.supabase.co/functions/v1/desk-api")!
    public static let publishableKey = "sb_publishable_2DraoIRP7pOVEWa6syJeFQ_iA6qyw5M"

    private let session: URLSession
    public init(session: URLSession = .shared) { self.session = session }

    public struct APIError: Error, LocalizedError {
        public let code: String
        public let status: Int
        public var errorDescription: String? {
            switch code {
            case "not_found": return "No Mac with that Desk ID. Open Desk on the Mac and check the number."
            case "daily_limit_reached": return "You've reached today's limit for Emma. Try again tomorrow."
            case "free_limit_reached": return "You've used today's free messages with Emma. Get a plan or a 24-hour pass to keep going."
            case "openai_not_configured": return "The AI service isn't set up on the server yet."
            case "elevenlabs_not_configured": return "Voice isn't set up on the server yet."
            case "desk_id_taken": return "That Desk ID belongs to another Mac."
            case "offline": return "You're offline."
            default: return "Desk server error (\(code))."
            }
        }
    }

    public func call<T: Decodable>(_ body: [String: Any], as type: T.Type, timeout: TimeInterval = 45) async throws -> T {
        var req = URLRequest(url: DeskAPI.endpoint, timeoutInterval: timeout)
        req.httpMethod = "POST"
        req.setValue("application/json", forHTTPHeaderField: "Content-Type")
        req.setValue(DeskAPI.publishableKey, forHTTPHeaderField: "apikey")
        req.httpBody = try JSONSerialization.data(withJSONObject: body)
        let data: Data
        let response: URLResponse
        do {
            (data, response) = try await session.data(for: req)
        } catch {
            throw APIError(code: "offline", status: 0)
        }
        let status = (response as? HTTPURLResponse)?.statusCode ?? 0
        if !(200..<300).contains(status) {
            let code = (try? JSONSerialization.jsonObject(with: data) as? [String: Any])?["error"] as? String ?? "http_\(status)"
            throw APIError(code: code, status: status)
        }
        return try JSONDecoder().decode(T.self, from: data)
    }

    // MARK: Registry

    public struct HostRecord: Decodable, Equatable {
        public let desk_id: String
        public let name: String
        public let addresses: [String]
        public let port: Int
        public let updated_at: String?
    }

    private struct ResolveResponse: Decodable { let host: HostRecord }
    private struct OK: Decodable { let ok: Bool }

    public func resolve(deskID: String) async throws -> HostRecord {
        try await call(["action": "resolve", "desk_id": DeskID.normalize(deskID)], as: ResolveResponse.self).host
    }

    public func register(deskID: String, secret: String, name: String, addresses: [String], port: UInt16, appVersion: String) async throws {
        _ = try await call(["action": "register", "desk_id": deskID, "secret": secret, "name": name,
                            "addresses": addresses, "port": Int(port), "app_version": appVersion], as: OK.self)
    }

    // MARK: Geek Squad

    public struct AssistStep: Codable, Equatable, Identifiable {
        public var id: String { command + purpose }
        public let command: String
        public let purpose: String
        public let risk: String
        public let needs_admin: Bool
        public let blocked: Bool?

        public var riskLevel: CommandSafety.Risk { CommandSafety.Risk(rawValue: risk) ?? .medium }
        public init(command: String, purpose: String, risk: String, needs_admin: Bool, blocked: Bool?) {
            self.command = command; self.purpose = purpose; self.risk = risk; self.needs_admin = needs_admin; self.blocked = blocked
        }
    }

    public struct AssistResult: Codable, Equatable {
        public let reply: String
        public let spoken: String
        public let steps: [AssistStep]
        public let done: Bool
        /// A job Emma wants Autopilot to do on the Mac's screen; nil or empty when none (and from older servers).
        public var autopilot: String? = nil
    }

    private struct AssistResponse: Decodable { let result: AssistResult }

    public struct ChatTurn: Codable, Equatable {
        public let role: String
        public let content: String
        public init(role: String, content: String) { self.role = role; self.content = content }
    }

    public func assist(deviceID: String, messages: [ChatTurn], systemInfo: String, screenshotJPEG: Data?, live: Bool = false,
                       autopilot: Bool = false, accountToken: String? = nil) async throws -> AssistResult {
        var body: [String: Any] = [
            "action": "assist",
            "device_id": deviceID,
            "system_info": systemInfo,
            "messages": messages.map { ["role": $0.role, "content": $0.content] },
        ]
        if let shot = screenshotJPEG { body["screenshot_jpeg"] = shot.base64EncodedString() }
        if live { body["live"] = true }
        if autopilot { body["autopilot"] = true }
        if let accountToken { body["token"] = accountToken }
        return try await call(body, as: AssistResponse.self, timeout: 90).result
    }

    private struct IntentResponse: Decodable { let result: VoiceIntent }

    /// Voice commands: decides whether a phrase is text to type or something to do, given what's in front on the Mac.
    public func voiceIntent(deviceID: String, text: String, focus: FocusInfo?, recent: [String]) async throws -> VoiceIntent {
        // "autopilot": this app can take jobs for Autopilot, so the server may answer kind "autopilot".
        var body: [String: Any] = ["action": "voice_intent", "device_id": deviceID, "text": text, "recent": recent,
                                   "autopilot": true]
        if let f = focus {
            body["focus"] = ["appName": f.appName, "windowTitle": f.windowTitle, "textField": f.textField,
                             "runningApps": f.runningApps, "installedApps": f.installedApps]
        }
        return try await call(body, as: IntentResponse.self, timeout: 8).result
    }

    // MARK: Autopilot

    /// One action Autopilot asked for. Coordinates are a 0...1000 grid over the screenshot.
    public struct AutopilotAction: Codable, Equatable {
        public var type: String
        public var x: Int
        public var y: Int
        public var text: String
        public var amount: Int
        public init(type: String, x: Int = 0, y: Int = 0, text: String = "", amount: Int = 0) {
            self.type = type; self.x = x; self.y = y; self.text = text; self.amount = amount
        }
    }

    /// What to do next: `act`, `confirm` (ask first), `done` or `stuck`.
    public struct AutopilotStep: Codable, Equatable {
        public var status: String
        public var label: String
        public var plan: [String]
        public var action: AutopilotAction
        public var question: String
        public var detail: String
        public var summary: String
    }

    private struct AutopilotResponse: Decodable { let result: AutopilotStep }

    public func autopilotStep(deviceID: String, goal: String, step: Int, history: [String], screenshotJPEG: Data,
                              focus: FocusInfo?, accountToken: String?) async throws -> AutopilotStep {
        var body: [String: Any] = [
            "action": "autopilot_step", "device_id": deviceID, "goal": goal, "step": step, "history": history,
            "screenshot_jpeg": screenshotJPEG.base64EncodedString(),
        ]
        if let f = focus {
            body["focus"] = ["appName": f.appName, "windowTitle": f.windowTitle, "textField": f.textField,
                             "runningApps": f.runningApps, "installedApps": f.installedApps]
        }
        if let accountToken { body["token"] = accountToken }
        return try await call(body, as: AutopilotResponse.self, timeout: 40).result
    }

    private struct SpeakResponse: Decodable { let audio_mp3: String }

    /// Emma's voice: ElevenLabs "Hope - Smooth talker".
    public static let emmaVoice = "WAhoMTNdLdMoq1j3wf3I"

    public func speak(deviceID: String, text: String) async throws -> Data {
        let r = try await call(["action": "speak", "device_id": deviceID, "text": text, "voice_id": DeskAPI.emmaVoice],
                               as: SpeakResponse.self)
        guard let d = Data(base64Encoded: r.audio_mp3) else { throw APIError(code: "bad_audio", status: 200) }
        return d
    }
}
