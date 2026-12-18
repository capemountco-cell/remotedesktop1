import SwiftUI
import UIKit
import UIKit.UIGestureRecognizerSubclass

/// The Mac's screen. Pinch to zoom, drag to pan when zoomed, tap to click exactly where you touch,
/// double tap to double-click, press and hold to right-click.
struct ScreenView: UIViewRepresentable {
    @ObservedObject var session: SessionController
    var fill: Bool

    func makeUIView(context: Context) -> ScreenSurface {
        let v = ScreenSurface()
        v.session = session
        return v
    }

    func updateUIView(_ v: ScreenSurface, context: Context) {
        v.session = session
        v.fill = fill
        v.update(image: session.frame, size: session.frameSize)
    }
}

/// Stands in for the Mac's screen until the first picture arrives, so a problem never looks like a black box.
struct ScreenPlaceholder: View {
    @ObservedObject var session: SessionController

    var body: some View {
        if session.frame == nil {
            VStack(spacing: 12) {
                if let hint = session.screenHint {
                    Image(systemName: "exclamationmark.triangle.fill").font(.title).foregroundStyle(DeskTheme.dotYellow)
                    Text(hint).font(.body.weight(.medium)).multilineTextAlignment(.center)
                } else {
                    ProgressView().controlSize(.large).tint(DeskTheme.textPrimary)
                    Text("Waiting for your Mac's screen…").font(DeskType.meta).foregroundStyle(DeskTheme.textSecondary)
                }
            }
            .foregroundStyle(DeskTheme.textPrimary)
            .padding(24)
            .frame(maxWidth: .infinity, maxHeight: .infinity)
            .allowsHitTesting(false)
            .accessibilityElement(children: .combine)
        }
    }
}

final class ScreenSurface: UIView, UIScrollViewDelegate {
    weak var session: SessionController?
    var fill = false { didSet { if fill != oldValue { setNeedsLayout() } } }
    private let scroll = UIScrollView()
    private let imageView = UIImageView()
    private var imageSize = CGSize(width: 16, height: 10)
    private var clicks = ClickCounter(interval: 0.4, maxDistance: 24) // Mac points
    private let haptic = UIImpactFeedbackGenerator(style: .light)

    override init(frame: CGRect) {
        super.init(frame: frame)
        backgroundColor = .black
        clipsToBounds = true
        scroll.delegate = self
        scroll.minimumZoomScale = 1
        scroll.maximumZoomScale = 5
        scroll.showsVerticalScrollIndicator = false
        scroll.showsHorizontalScrollIndicator = false
        scroll.bouncesZoom = true
        scroll.contentInsetAdjustmentBehavior = .never
        addSubview(scroll)
        imageView.contentMode = .scaleToFill
        imageView.isUserInteractionEnabled = true
        imageView.accessibilityLabel = "Mac screen"
        scroll.addSubview(imageView)

        // A tap that tolerates a finger that rolls a little, and fires the moment the finger lifts.
        let tap = ClickGestureRecognizer(target: self, action: #selector(onTap(_:)))
        tap.delegate = self
        tap.onDown = { [weak self] p in self?.aim(at: p) }
        let hold = UILongPressGestureRecognizer(target: self, action: #selector(onHold(_:)))
        hold.minimumPressDuration = 0.5
        hold.allowableMovement = ClickGestureRecognizer.slop
        tap.require(toFail: hold)
        imageView.addGestureRecognizer(tap)
        imageView.addGestureRecognizer(hold)
        tapGesture = tap
        holdGesture = hold
        // A tap must never move the picture. The scroll view's pan starts after ~10 pt of travel but a tap allows
        // 12 pt of finger roll, so an ordinary tap both clicked and dragged the view (most visibly when the picture
        // fills the screen and can scroll without zooming). Panning now waits until the touch is clearly not a tap
        // Pinch is untouched: a second finger fails the tap at once. Panning used to wait for the hold too, so a pan
        // only started after 12 pt of travel and then jumped; now a drag that starts panning cancels the hold
        // (scrollViewWillBeginDragging), and the tap gives way after ~6 pt when the finger is clearly dragging.
        scroll.panGestureRecognizer.require(toFail: tap)
    }

    required init?(coder: NSCoder) { fatalError("init(coder:) has not been implemented") }

    func update(image: UIImage?, size: CGSize) {
        imageView.image = image
        if size != imageSize {
            imageSize = size
            setNeedsLayout()
        }
    }

    override func layoutSubviews() {
        super.layoutSubviews()
        scroll.frame = bounds
        let fit = ScreenMapping.aspectFitRect(image: imageSize, in: bounds.size)
        let base: CGSize
        if fill, imageSize.width > 0, imageSize.height > 0 {
            let scale = max(bounds.width / imageSize.width, bounds.height / imageSize.height)
            base = CGSize(width: imageSize.width * scale, height: imageSize.height * scale)
        } else {
            base = fit.size
        }
        let z = scroll.zoomScale
        scroll.zoomScale = 1
        imageView.frame = CGRect(origin: .zero, size: base)
        scroll.contentSize = base
        scroll.zoomScale = z
        centerImage()
        // Not zoomed in: keep the picture centred. Without this a change of picture size (such as switching to the
        // iPhone-sized display) left the old scroll position behind and the picture sat off to one side.
        if scroll.zoomScale <= scroll.minimumZoomScale + 0.01 {
            scroll.contentOffset = CGPoint(x: -scroll.contentInset.left, y: -scroll.contentInset.top)
        }
    }

    private weak var tapGesture: ClickGestureRecognizer?
    private weak var holdGesture: UILongPressGestureRecognizer?

    func viewForZooming(in scrollView: UIScrollView) -> UIView? { imageView }

    /// A pan or pinch has begun: this touch is not a right-click.
    func scrollViewWillBeginDragging(_ scrollView: UIScrollView) {
        if let hold = holdGesture, hold.state == .possible { hold.isEnabled = false; hold.isEnabled = true }
    }

    /// The finger just came down: move the Mac's pointer there now, so it is already in place (and the app under
    /// it has seen it arrive) when the finger lifts and the click is sent. Not for the second tap of a double
    /// click: that one must land exactly where the first did.
    private func aim(at pointInImage: CGPoint) {
        session?.onUserTouch?()
        guard let n = normalized(point: pointInImage) else { return }
        let now = ProcessInfo.processInfo.systemUptime
        if clicks.peek(at: macPoint(n), time: now) > 1 { return }
        session?.send(.mouseMoveTo(x: Double(n.x), y: Double(n.y)))
        aimed = n
    }

    /// Where the pointer was last sent by `aim`, so the click doesn't send it again.
    private var aimed: CGPoint?
    func scrollViewDidZoom(_ scrollView: UIScrollView) { centerImage() }

    private func centerImage() {
        let w = scroll.contentSize.width, h = scroll.contentSize.height
        let insetX = max(0, (bounds.width - w) / 2), insetY = max(0, (bounds.height - h) / 2)
        scroll.contentInset = UIEdgeInsets(top: insetY, left: insetX, bottom: insetY, right: insetX)
    }

    private func normalized(_ g: UIGestureRecognizer) -> CGPoint? { normalized(point: g.location(in: imageView)) }

    private func normalized(point p: CGPoint) -> CGPoint? {
        let s = imageView.bounds.size
        guard s.width > 0, s.height > 0 else { return nil }
        let x = p.x / s.width, y = p.y / s.height
        guard (0...1).contains(x), (0...1).contains(y) else { return nil }
        return CGPoint(x: x, y: y)
    }

    @objc private func onTap(_ g: ClickGestureRecognizer) {
        guard let n = normalized(g) else { return }
        ripple(at: g.location(in: self))
        let count = clicks.peek(at: macPoint(n), time: ProcessInfo.processInfo.systemUptime)
        // The pointer is already there (sent when the finger came down) unless this is a double click's second tap,
        // which stays on the first tap's spot.
        if count == 1, aimed != n { session?.send(.mouseMoveTo(x: Double(n.x), y: Double(n.y))) }
        aimed = nil
        // Count double clicks by distance on the Mac, not on the phone: at normal size one phone point covers
        // about four Mac points, so two taps on neighbouring icons used to turn into a double-click on the second.
        _ = clicks.register(at: macPoint(n), time: ProcessInfo.processInfo.systemUptime)
        session?.send(.click(.left, count: count))
        if UserDefaults.standard.bool(forKey: Prefs.haptics) { haptic.impactOccurred() }
    }

    /// A normalized point in the active Mac display's points.
    private func macPoint(_ n: CGPoint) -> CGPoint {
        let d = session.flatMap { s in s.displays.first { $0.id == s.activeDisplay } }
        let w = CGFloat(d?.width ?? 1512), h = CGFloat(d?.height ?? 982)
        return CGPoint(x: n.x * w, y: n.y * h)
    }

    @objc private func onHold(_ g: UILongPressGestureRecognizer) {
        guard g.state == .began, let n = normalized(g) else { return }
        ripple(at: g.location(in: self))
        session?.send(.mouseMoveTo(x: Double(n.x), y: Double(n.y)))
        session?.send(.click(.right, count: 1))
        if UserDefaults.standard.bool(forKey: Prefs.haptics) { haptic.impactOccurred() }
    }
}

extension ScreenSurface: UIGestureRecognizerDelegate {
    /// Let a tap be recognised alongside the scroll view's pan and pinch; it fails by itself if the finger travels.
    func gestureRecognizer(_ g: UIGestureRecognizer, shouldRecognizeSimultaneouslyWith other: UIGestureRecognizer) -> Bool {
        g is ClickGestureRecognizer && !(other is UILongPressGestureRecognizer)
    }

    /// Instant feedback where the finger touched, so a tap feels answered before the Mac's picture catches up.
    fileprivate func ripple(at p: CGPoint) {
        let size: CGFloat = 36
        let ring = CAShapeLayer()
        ring.path = UIBezierPath(ovalIn: CGRect(x: -size / 2, y: -size / 2, width: size, height: size)).cgPath
        ring.position = p
        ring.fillColor = UIColor.white.withAlphaComponent(0.25).cgColor
        ring.strokeColor = UIColor.white.withAlphaComponent(0.8).cgColor
        ring.lineWidth = 1.5
        layer.addSublayer(ring)
        let grow = CABasicAnimation(keyPath: "transform.scale")
        grow.fromValue = 0.4; grow.toValue = 1.2
        let fade = CABasicAnimation(keyPath: "opacity")
        fade.fromValue = 1; fade.toValue = 0
        let group = CAAnimationGroup()
        group.animations = [grow, fade]
        group.duration = 0.35
        group.timingFunction = CAMediaTimingFunction(name: .easeOut)
        CATransaction.begin()
        CATransaction.setCompletionBlock { ring.removeFromSuperlayer() }
        ring.opacity = 0
        ring.add(group, forKey: "ripple")
        CATransaction.commit()
    }
}

/// One finger down and up, quickly, without travelling far: a click. Unlike UITapGestureRecognizer it allows
/// a little more finger roll and reports where the finger first landed, which is where the person aimed.
final class ClickGestureRecognizer: UIGestureRecognizer {
    static let slop: CGFloat = 12
    private var start: CGPoint = .zero
    private var startTime: TimeInterval = 0
    private(set) var downPoint: CGPoint = .zero
    /// Called the moment the finger comes down, with where it landed in the recognizer's view.
    var onDown: ((CGPoint) -> Void)?

    override func touchesBegan(_ touches: Set<UITouch>, with event: UIEvent) {
        guard touches.count == 1, numberOfTouches <= 1, let t = touches.first, let v = view else { state = .failed; return }
        start = t.location(in: v.window)
        downPoint = t.location(in: v)
        startTime = t.timestamp
        onDown?(downPoint)
    }

    override func touchesMoved(_ touches: Set<UITouch>, with event: UIEvent) {
        guard let t = touches.first, let v = view else { return }
        let p = t.location(in: v.window)
        let travel = hypot(p.x - start.x, p.y - start.y)
        // A tap's roll is short and quick. Still moving 6 pt away after 0.12 s is a drag: give way to panning
        // now rather than after the full slop, so panning a zoomed picture doesn't feel stuck.
        if travel > Self.slop || (travel > 6 && t.timestamp - startTime > 0.12) { state = .failed }
    }

    override func touchesEnded(_ touches: Set<UITouch>, with event: UIEvent) {
        guard let t = touches.first, state == .possible else { return }
        state = t.timestamp - startTime < 0.5 ? .recognized : .failed
    }

    override func touchesCancelled(_ touches: Set<UITouch>, with event: UIEvent) { state = .failed }

    override func reset() { super.reset(); start = .zero; downPoint = .zero }

    /// Where the finger first came down, in the given view's coordinates.
    override func location(in view: UIView?) -> CGPoint {
        guard let own = self.view else { return super.location(in: view) }
        return own.convert(downPoint, to: view)
    }
}
