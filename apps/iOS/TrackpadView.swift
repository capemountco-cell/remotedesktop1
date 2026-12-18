import SwiftUI
import UIKit

/// The dark trackpad well from the reference design.
/// One finger moves, tap clicks, double tap double-clicks, two-finger tap right-clicks,
/// two fingers scroll, press-and-hold then move drags.
struct TrackpadView: UIViewRepresentable {
    let session: SessionController
    @AppStorage(Prefs.sensitivity) private var sensitivity = 2.6
    @AppStorage(Prefs.naturalScroll) private var naturalScroll = true
    @AppStorage(Prefs.haptics) private var haptics = true

    func makeUIView(context: Context) -> TrackpadSurface {
        let v = TrackpadSurface()
        v.session = session
        return v
    }

    func updateUIView(_ v: TrackpadSurface, context: Context) {
        v.session = session
        v.sensitivity = CGFloat(sensitivity)
        v.naturalScroll = naturalScroll
        v.haptics = haptics
    }
}

final class TrackpadSurface: UIView, UIGestureRecognizerDelegate {
    weak var session: SessionController?
    var sensitivity: CGFloat = 2.6
    var naturalScroll = true
    var haptics = true

    private var clicks = ClickCounter()
    private var lastPan = CGPoint.zero
    private var lastScroll = CGPoint.zero
    private var residual = CGVector.zero
    private var moveGesture: UIPanGestureRecognizer?
    private var holdGesture: UILongPressGestureRecognizer?
    private let tapFeedback = UIImpactFeedbackGenerator(style: .light)
    private let dragFeedback = UIImpactFeedbackGenerator(style: .medium)

    override init(frame: CGRect) {
        super.init(frame: frame)
        isMultipleTouchEnabled = true
        backgroundColor = .clear
        accessibilityLabel = "Trackpad"
        accessibilityHint = "Move one finger to move the pointer. Tap to click. Tap with two fingers to right-click."

        let move = UIPanGestureRecognizer(target: self, action: #selector(onMove(_:)))
        move.maximumNumberOfTouches = 1
        let scroll = UIPanGestureRecognizer(target: self, action: #selector(onScroll(_:)))
        scroll.minimumNumberOfTouches = 2
        scroll.maximumNumberOfTouches = 2
        let tap = UITapGestureRecognizer(target: self, action: #selector(onTap(_:)))
        let twoTap = UITapGestureRecognizer(target: self, action: #selector(onTwoFingerTap(_:)))
        twoTap.numberOfTouchesRequired = 2
        let threeTap = UITapGestureRecognizer(target: self, action: #selector(onThreeFingerTap(_:)))
        threeTap.numberOfTouchesRequired = 3
        let hold = UILongPressGestureRecognizer(target: self, action: #selector(onHold(_:)))
        // Long enough that a slow tap, or a finger resting before it moves, is never taken as "press the button".
        // At 0.32 s an ordinary tap often became a press, and the finger's roll then dragged the window under the
        // pointer across the Mac's screen.
        hold.minimumPressDuration = 0.55
        hold.allowableMovement = 8

        // The pointer moves the moment the finger does. Moves used to wait for press-and-hold to fail
        // (up to 0.32 s), and the travel in that wait was dropped, so the pointer lagged, then jumped.
        // Hold now runs alongside move: holding still presses the button, and the same pan drags.
        moveGesture = move
        holdGesture = hold
        tap.require(toFail: twoTap)
        twoTap.require(toFail: threeTap)
        for g in [move, scroll, tap, twoTap, threeTap, hold] as [UIGestureRecognizer] {
            g.delegate = self
            addGestureRecognizer(g)
        }
    }

    required init?(coder: NSCoder) { fatalError("init(coder:) has not been implemented") }

    func gestureRecognizer(_ g: UIGestureRecognizer, shouldRecognizeSimultaneouslyWith other: UIGestureRecognizer) -> Bool {
        let pair: [UIGestureRecognizer] = [moveGesture, holdGesture].compactMap { $0 }
        return g !== other && pair.contains { $0 === g } && pair.contains { $0 === other }
    }

    private func feedback(_ g: UIImpactFeedbackGenerator) { if haptics { g.impactOccurred() } }

    /// Accumulates sub-pixel movement so slow, careful moves aren't lost.
    private func sendMove(_ delta: CGVector, velocity: CGPoint) {
        let speed = hypot(velocity.x, velocity.y)
        let macWidth = session.flatMap { s in s.displays.first { $0.id == s.activeDisplay } }.map { CGFloat($0.width) } ?? 1512
        let reach = PointerAcceleration.reach(macWidth: macWidth, padWidth: bounds.width)
        var d = PointerAcceleration.apply(delta: delta, velocity: speed, sensitivity: sensitivity, reach: reach)
        d.dx += residual.dx
        d.dy += residual.dy
        let ix = d.dx.rounded(.towardZero), iy = d.dy.rounded(.towardZero)
        residual = CGVector(dx: d.dx - ix, dy: d.dy - iy)
        if ix != 0 || iy != 0 { session?.send(.mouseMove(dx: Double(ix), dy: Double(iy))) }
    }

    @objc private func onMove(_ g: UIPanGestureRecognizer) {
        let p = g.translation(in: self)
        switch g.state {
        case .began:
            // Translation already holds the travel it took to recognise the pan: send it, don't drop it.
            lastPan = .zero
            residual = .zero
            sendMove(CGVector(dx: p.x, dy: p.y), velocity: g.velocity(in: self))
            lastPan = p
        case .changed:
            sendMove(CGVector(dx: p.x - lastPan.x, dy: p.y - lastPan.y), velocity: g.velocity(in: self))
            lastPan = p
        default: break
        }
    }

    @objc private func onScroll(_ g: UIPanGestureRecognizer) {
        let p = g.translation(in: self)
        switch g.state {
        case .began: lastScroll = p
        case .changed:
            let d = ScrollMath.scroll(delta: CGVector(dx: p.x - lastScroll.x, dy: p.y - lastScroll.y), natural: naturalScroll)
            session?.send(.scroll(dx: Double(d.dx), dy: Double(d.dy)))
            lastScroll = p
        default: break
        }
    }

    @objc private func onTap(_ g: UITapGestureRecognizer) {
        let count = clicks.register(at: g.location(in: self), time: ProcessInfo.processInfo.systemUptime)
        session?.send(.click(.left, count: count))
        feedback(tapFeedback)
    }

    @objc private func onTwoFingerTap(_ g: UITapGestureRecognizer) {
        session?.send(.click(.right, count: 1))
        feedback(tapFeedback)
    }

    @objc private func onThreeFingerTap(_ g: UITapGestureRecognizer) {
        session?.send(.media(.missionControl))
        feedback(tapFeedback)
    }

    /// Any touch on the trackpad means you're driving: Autopilot stops.
    override func touchesBegan(_ touches: Set<UITouch>, with event: UIEvent?) {
        super.touchesBegan(touches, with: event)
        session?.onUserTouch?()
    }

    /// Whether this touch has pressed the Mac's button, so the release is sent exactly once.
    private var pressed = false

    @objc private func onHold(_ g: UILongPressGestureRecognizer) {
        switch g.state {
        case .began:
            // The finger already moved the pointer before resting: it's pointing, not starting a drag.
            if let m = moveGesture, m.state == .began || m.state == .changed { return }
            pressed = true
            session?.send(.mouseButton(.left, down: true))
            feedback(dragFeedback)
        case .changed:
            break // The move gesture runs alongside and does the dragging.
        case .ended, .cancelled, .failed:
            if pressed { session?.send(.mouseButton(.left, down: false)) }
            pressed = false
        default: break
        }
    }

    /// The trackpad leaves the screen (keyboard shown, session closed) mid-drag: let go of the Mac's button.
    override func willMove(toWindow newWindow: UIWindow?) {
        super.willMove(toWindow: newWindow)
        if newWindow == nil, pressed {
            session?.send(.mouseButton(.left, down: false))
            pressed = false
        }
    }
}
