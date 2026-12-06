import AppKit
import ApplicationServices

/// What's in front on this Mac, and the app/link actions voice commands use.
enum MacFocus {
    private static var appCache: (at: Date, names: [String], urls: [String: URL]) = (.distantPast, [], [:])

    /// Apps in the usual folders, by display name. Rescanned at most every five minutes.
    static func installedApps() -> (names: [String], urls: [String: URL]) {
        if Date().timeIntervalSince(appCache.at) < 300, !appCache.names.isEmpty { return (appCache.names, appCache.urls) }
        let fm = FileManager.default
        let home = fm.homeDirectoryForCurrentUser.path
        let dirs = ["/Applications", "/Applications/Utilities", "/System/Applications", "/System/Applications/Utilities",
                    "\(home)/Applications"]
        var urls: [String: URL] = [:]
        for dir in dirs {
            guard let items = try? fm.contentsOfDirectory(atPath: dir) else { continue }
            for item in items where item.hasSuffix(".app") {
                let name = String(item.dropLast(4))
                if urls[name] == nil { urls[name] = URL(fileURLWithPath: dir).appendingPathComponent(item) }
            }
        }
        let names = urls.keys.sorted()
        appCache = (Date(), names, urls)
        return (names, urls)
    }

    /// display: the streamed display's bounds (global points), so the text field's place can be sent relative to it.
    static func info(display: CGRect? = nil) -> FocusInfo {
        let front = NSWorkspace.shared.frontmostApplication
        let running = NSWorkspace.shared.runningApplications
            .filter { $0.activationPolicy == .regular }
            .compactMap { $0.localizedName }
        var title = ""
        var textField = false
        var textFrame: FocusRect?
        var caret: FocusRect?
        if AXIsProcessTrusted(), let pid = front?.processIdentifier {
            let app = AXUIElementCreateApplication(pid)
            enableWebAccessibility(app, pid: pid)
            if let window: AXUIElement = copy(app, kAXFocusedWindowAttribute) {
                title = (copy(window, kAXTitleAttribute) as String?) ?? ""
            }
            if let el: AXUIElement = copy(app, kAXFocusedUIElementAttribute) {
                textField = takesText(el)
                if textField, let display {
                    if let f = frame(of: el) { textFrame = FocusRect.normalized(f, in: display) }
                    if let c = caretBounds(of: el) { caret = FocusRect.normalized(c, in: display) }
                }
            }
        }
        return FocusInfo(appName: front?.localizedName ?? "", bundleID: front?.bundleIdentifier ?? "",
                         windowTitle: String(title.prefix(120)), textField: textField,
                         runningApps: Array(running.prefix(40)), installedApps: Array(installedApps().names.prefix(400)),
                         textFrame: textFrame, caret: caret)
    }

    /// The element's frame in global display points (top-left origin, like CGDisplayBounds).
    private static func frame(of el: AXUIElement) -> CGRect? {
        guard let pv: AXValue = copy(el, kAXPositionAttribute), let sv: AXValue = copy(el, kAXSizeAttribute) else { return nil }
        var p = CGPoint.zero, s = CGSize.zero
        guard AXValueGetValue(pv, .cgPoint, &p), AXValueGetValue(sv, .cgSize, &s), s.width > 0, s.height > 0 else { return nil }
        return CGRect(origin: p, size: s)
    }

    /// Where the text cursor is: the bounds of the selected range (zero length = the insertion point).
    private static func caretBounds(of el: AXUIElement) -> CGRect? {
        guard let rv: AXValue = copy(el, kAXSelectedTextRangeAttribute) else { return nil }
        var value: CFTypeRef?
        guard AXUIElementCopyParameterizedAttributeValue(el, kAXBoundsForRangeParameterizedAttribute as CFString, rv, &value) == .success,
              let v = value, CFGetTypeID(v) == AXValueGetTypeID() else { return nil }
        var r = CGRect.zero
        guard AXValueGetValue(v as! AXValue, .cgRect, &r), r.height > 0 else { return nil }
        return r
    }

    /// Chrome and Electron apps only build their accessibility tree when asked; without it a web form's
    /// text field has no position. Asked once per app.
    private static var webAccessibilityAsked = Set<pid_t>()
    private static func enableWebAccessibility(_ app: AXUIElement, pid: pid_t) {
        guard !webAccessibilityAsked.contains(pid) else { return }
        webAccessibilityAsked.insert(pid)
        AXUIElementSetAttributeValue(app, "AXManualAccessibility" as CFString, kCFBooleanTrue)
    }

    private static func takesText(_ el: AXUIElement) -> Bool {
        let role = (copy(el, kAXRoleAttribute) as String?) ?? ""
        if ["AXTextField", "AXTextArea", "AXComboBox", "AXSearchField"].contains(role) { return true }
        // Web pages and Electron apps (Notion, Slack): an editable area reports AXEditable or a settable value.
        if let editable: Bool = copy(el, "AXEditable" as CFString), editable { return true }
        var settable: DarwinBoolean = false
        if role == "AXWebArea" || role == "AXGroup",
           AXUIElementIsAttributeSettable(el, kAXValueAttribute as CFString, &settable) == .success, settable.boolValue {
            return true
        }
        let subrole = (copy(el, kAXSubroleAttribute) as String?) ?? ""
        return subrole == "AXSecureTextField"
    }

    private static func copy<T>(_ el: AXUIElement, _ attr: String) -> T? { copy(el, attr as CFString) }
    private static func copy<T>(_ el: AXUIElement, _ attr: CFString) -> T? {
        var value: CFTypeRef?
        guard AXUIElementCopyAttributeValue(el, attr, &value) == .success else { return nil }
        return value as? T
    }

    /// Runs on the main thread; calls back with whether it worked and a short detail.
    static func perform(_ action: MacAction, completion: @escaping (Bool, String) -> Void) {
        switch action {
        case .openApp(let name):
            let apps = installedApps()
            let running = NSWorkspace.shared.runningApplications.filter { $0.activationPolicy == .regular }
            let runningNames = running.compactMap { $0.localizedName }
            guard let match = VoiceIntent.matchApp(name, in: runningNames + apps.names) else {
                completion(false, "Couldn't find an app called \(name) on this Mac."); return
            }
            if let app = running.first(where: { $0.localizedName == match }), let id = app.bundleIdentifier {
                MacSystem.activate(bundleID: id) { ok in completion(ok, match) }
                return
            }
            guard let url = apps.urls[match] else { completion(false, "Couldn't open \(match)."); return }
            let config = NSWorkspace.OpenConfiguration()
            config.activates = true
            NSWorkspace.shared.openApplication(at: url, configuration: config) { _, error in
                DispatchQueue.main.async { completion(error == nil, error?.localizedDescription ?? match) }
            }
        case .quitApp(let name):
            let running = NSWorkspace.shared.runningApplications.filter { $0.activationPolicy == .regular }
            guard let match = VoiceIntent.matchApp(name, in: running.compactMap { $0.localizedName }),
                  let app = running.first(where: { $0.localizedName == match }) else {
                completion(false, "\(name) isn't open."); return
            }
            completion(app.terminate(), match)
        case .openURL(let text):
            guard let url = URL(string: text), ["http", "https"].contains(url.scheme?.lowercased() ?? "") else {
                completion(false, "That isn't a web link."); return
            }
            completion(NSWorkspace.shared.open(url), url.host ?? text)
        }
    }
}
