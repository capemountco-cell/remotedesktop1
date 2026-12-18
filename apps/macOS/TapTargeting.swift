import ApplicationServices
import CoreGraphics
import Foundation

/// Helps a fingertip hit small things on the Mac. A finger on a phone covers about four Mac points per phone point,
/// so a tap often lands a hair beside a button. When the tap is on empty space (a window's background, a toolbar,
/// a group) and a control is a few points away, the click moves onto that control. A tap that is already on
/// something, or on text, is never moved.
enum TapTargeting {
    /// What a person taps on purpose. Rows and cells are left out: missing a row is clicking empty list space.
    private static let targets: Set<String> = [
        "AXButton", "AXLink", "AXMenuItem", "AXMenuBarItem", "AXMenuButton", "AXCheckBox", "AXRadioButton",
        "AXPopUpButton", "AXComboBox", "AXTextField", "AXTextArea", "AXSlider", "AXIncrementor",
        "AXDisclosureTriangle", "AXDockItem", "AXColorWell", "AXSearchField",
    ]
    /// Things a tap means as they are: text to select, content to click into, scroll bars to grab.
    private static let leaveAlone: Set<String> = [
        "AXStaticText", "AXTextField", "AXTextArea", "AXScrollBar", "AXValueIndicator", "AXImage",
        "AXRow", "AXCell", "AXHeading", "AXWebArea",
    ]

    // No messaging timeout here: on the system-wide element it would apply to every Accessibility call Desk makes.
    // A time budget in `snap` keeps a slow app from holding up the click instead.
    private static let systemWide = AXUIElementCreateSystemWide()

    /// The point to click for a tap at `p` (global display coordinates, points).
    static func snap(_ p: CGPoint) -> CGPoint {
        guard AXIsProcessTrusted() else { return p }
        let started = ProcessInfo.processInfo.systemUptime
        guard let here = element(at: p) else { return p }
        // This app answers slowly: click where the finger was rather than wait on more questions.
        if ProcessInfo.processInfo.systemUptime - started > 0.02 { return p }
        if isTarget(here) || leaveAlone.contains(role(here)) { return p }

        var best: (point: CGPoint, distance: CGFloat)?
        var radius: CGFloat = -1
        for probe in TapSnap.probes(around: p) {
            let r = hypot(probe.x - p.x, probe.y - p.y)
            // Finished a ring with a hit: nearer rings win, so stop.
            if best != nil, r > radius + 0.5 { break }
            radius = r
            if ProcessInfo.processInfo.systemUptime - started > 0.04 { break }
            guard let e = element(at: probe), let hit = targetAncestor(e), let f = frame(hit) else { continue }
            let target = TapSnap.point(for: p, in: f)
            let d = hypot(target.x - p.x, target.y - p.y)
            if best == nil || d < best!.distance { best = (target, d) }
        }
        return best?.point ?? p
    }

    private static func element(at p: CGPoint) -> AXUIElement? {
        var e: AXUIElement?
        guard AXUIElementCopyElementAtPosition(systemWide, Float(p.x), Float(p.y), &e) == .success else { return nil }
        return e
    }

    /// The element, or its parent or grandparent (a link's text, a button's label), when it is a target.
    private static func targetAncestor(_ e: AXUIElement) -> AXUIElement? {
        var current: AXUIElement? = e
        for _ in 0..<3 {
            guard let c = current else { return nil }
            if isTarget(c) { return c }
            current = parent(c)
        }
        return nil
    }

    private static func isTarget(_ e: AXUIElement) -> Bool {
        if targets.contains(role(e)) { return true }
        // A link's text: the tap is already on the link.
        if role(e) == "AXStaticText", let up = parent(e), role(up) == "AXLink" {
            return true
        }
        return false
    }

    private static func parent(_ e: AXUIElement) -> AXUIElement? {
        guard let v = attribute(e, kAXParentAttribute), CFGetTypeID(v) == AXUIElementGetTypeID() else { return nil }
        return (v as! AXUIElement)
    }

    private static func role(_ e: AXUIElement) -> String { (attribute(e, kAXRoleAttribute) as? String) ?? "" }

    private static func frame(_ e: AXUIElement) -> CGRect? {
        guard let pv = attribute(e, kAXPositionAttribute), let sv = attribute(e, kAXSizeAttribute),
              CFGetTypeID(pv) == AXValueGetTypeID(), CFGetTypeID(sv) == AXValueGetTypeID() else { return nil }
        var origin = CGPoint.zero, size = CGSize.zero
        guard AXValueGetValue(pv as! AXValue, .cgPoint, &origin), AXValueGetValue(sv as! AXValue, .cgSize, &size) else { return nil }
        return CGRect(origin: origin, size: size)
    }

    private static func attribute(_ e: AXUIElement, _ name: String) -> CFTypeRef? {
        var v: CFTypeRef?
        return AXUIElementCopyAttributeValue(e, name as CFString, &v) == .success ? v : nil
    }
}
