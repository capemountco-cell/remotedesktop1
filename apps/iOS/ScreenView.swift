import SwiftUI
import UIKit
import UIKit.UIGestureRecognizerSubclass

/// The Mac's screen. Pinch to zoom, drag to pan when zoomed, tap to click exactly where you touch,
/// double tap to double-click, press and hold to right-click.
struct ScreenView: UIViewRepresentable {
    @ObservedObject var session: SessionController
    var fill: Bool
    /// The Mac keyboard is open and "Zoom in while typing" is on.
    var typing = false

    func makeUIView(context: Context) -> ScreenSurface {
        let v = ScreenSurface()
        v.session = session
        return v
    }

    func updateUIView(_ v: ScreenSurface, context: Context) {
        v.session = session
        v.fill = fill
        v.update(image: session.frame, size: session.frameSize)
        v.updateTyping(active: typing, focus: session.focus)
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
    private var clicks = ClickCounter()
    private let haptic = UIImpactFeedbackGenerator(style: .light)
    private let showAll = UIButton(type: .system)
    private var typingActive = false
    private var lastFocus: FocusInfo?
    /// The view is zoomed in on a text field by Desk (not by the person).
    private var autoZoomed = false { didSet { setShowAll(visible: autoZoomed) } }
    /// The person pinched or panned while typing: leave the zoom to them until the keyboard closes.
    private var userTookOver = false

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
        let hold = UILongPressGestureRecognizer(target: self, action: #selector(onHold(_:)))
        hold.minimumPressDuration = 0.5
        hold.allowableMovement = ClickGestureRecognizer.slop
        tap.require(toFail: hold)
        imageView.addGestureRecognizer(tap)
        imageView.addGestureRecognizer(hold)

        var c = UIButton.Configuration.filled()
        c.title = "Show all"
        c.image = UIImage(systemName: "minus.magnifyingglass", withConfiguration: UIImage.SymbolConfiguration(pointSize: 12, weight: .semibold))
        c.imagePadding = 6
        c.cornerStyle = .capsule
        c.baseBackgroundColor = UIColor(red: 0.055, green: 0.055, blue: 0.06, alpha: 0.82)
        c.baseForegroundColor = UIColor(red: 0.93, green: 0.93, blue: 0.94, alpha: 1)
        c.contentInsets = NSDirectionalEdgeInsets(top: 8, leading: 12, bottom: 8, trailing: 12)
        c.titleTextAttributesTransformer = UIConfigurationTextAttributesTransformer { a in
            var a = a; a.font = UIFont.systemFont(ofSize: 13, weight: .medium); return a
        }
        showAll.configuration = c
        showAll.accessibilityHint = "Zooms back out to the whole Mac screen"
        showAll.addTarget(self, action: #selector(onShowAll), for: .touchUpInside)
        showAll.alpha = 0
        showAll.isHidden = true
        addSubview(showAll)
    }

    // MARK: Typing zoom

    func updateTyping(active: Bool, focus: FocusInfo?) {
        if active != typingActive {
            typingActive = active
            userTookOver = false
            lastFocus = focus   // only answers to keys typed from now on move the view
            if !active, autoZoomed { zoomOut() }
            return
        }
        guard active, !userTookOver, let focus, focus != lastFocus else { return }
        lastFocus = focus
        guard focus.textField else { return }
        let picture = imageView.bounds.size
        guard let target = TypingZoom.target(field: focus.textFrame?.cgRect, caret: focus.caret?.cgRect,
                                             picture: picture, view: bounds.size) else { return }
        let caretPoint = focus.caret.map { CGPoint(x: $0.cgRect.midX * picture.width, y: $0.cgRect.midY * picture.height) }
        let visible = scroll.convert(scroll.bounds, to: imageView)
        guard !autoZoomed || TypingZoom.shouldMove(visible: visible, target: target, caret: caretPoint) else { return }
        autoZoomed = true
        UIView.animate(withDuration: 0.32, delay: 0, options: [.curveEaseInOut, .beginFromCurrentState, .allowUserInteraction]) {
            self.scroll.zoom(to: target, animated: false)
        }
    }

    private func zoomOut() {
        autoZoomed = false
        UIView.animate(withDuration: 0.3, delay: 0, options: [.curveEaseInOut, .beginFromCurrentState]) {
            self.scroll.setZoomScale(1, animated: false)
            self.setNeedsLayout()
            self.layoutIfNeeded()
        }
    }

    @objc private func onShowAll() {
        userTookOver = true
        zoomOut()
    }

    private func setShowAll(visible: Bool) {
        if visible { showAll.isHidden = false }
        UIView.animate(withDuration: 0.2, animations: { self.showAll.alpha = visible ? 1 : 0 }) { _ in
            if !self.autoZoomed { self.showAll.isHidden = true }
        }
    }

    func scrollViewWillBeginDragging(_ scrollView: UIScrollView) { personMoved() }
    func scrollViewWillBeginZooming(_ scrollView: UIScrollView, with view: UIView?) {
        if scrollView.pinchGestureRecognizer?.state == .began { personMoved() }
    }

    private func personMoved() {
        guard typingActive else { return }
        userTookOver = true
        autoZoomed = false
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
        let size = showAll.sizeThatFits(CGSize(width: 200, height: 44))
        showAll.frame = CGRect(x: bounds.width - size.width - 10, y: 10, width: size.width, height: max(size.height, 32))
        bringSubviewToFront(showAll)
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

    func viewForZooming(in scrollView: UIScrollView) -> UIView? { imageView }
    func scrollViewDidZoom(_ scrollView: UIScrollView) { centerImage() }

    private func centerImage() {
        let w = scroll.contentSize.width, h = scroll.contentSize.height
        let insetX = max(0, (bounds.width - w) / 2), insetY = max(0, (bounds.height - h) / 2)
        scroll.contentInset = UIEdgeInsets(top: insetY, left: insetX, bottom: insetY, right: insetX)
    }

    private func normalized(_ g: UIGestureRecognizer) -> CGPoint? {
        let p = g.location(in: imageView)
        let s = imageView.bounds.size
        guard s.width > 0, s.height > 0 else { return nil }
        let x = p.x / s.width, y = p.y / s.height
        guard (0...1).contains(x), (0...1).contains(y) else { return nil }
        return CGPoint(x: x, y: y)
    }

    @objc private func onTap(_ g: ClickGestureRecognizer) {
        guard let n = normalized(g) else { return }
        ripple(at: g.location(in: self))
        session?.send(.mouseMoveTo(x: Double(n.x), y: Double(n.y)))
        let count = clicks.register(at: g.location(in: self), time: ProcessInfo.processInfo.systemUptime)
        session?.send(.click(.left, count: count))
        if UserDefaults.standard.bool(forKey: Prefs.haptics) { haptic.impactOccurred() }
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
    static let slop: CGFloat = 18
    private var start: CGPoint = .zero
    private var startTime: TimeInterval = 0
    private(set) var downPoint: CGPoint = .zero

    override func touchesBegan(_ touches: Set<UITouch>, with event: UIEvent) {
        guard touches.count == 1, numberOfTouches <= 1, let t = touches.first, let v = view else { state = .failed; return }
        start = t.location(in: v.window)
        downPoint = t.location(in: v)
        startTime = t.timestamp
    }

    override func touchesMoved(_ touches: Set<UITouch>, with event: UIEvent) {
        guard let t = touches.first, let v = view else { return }
        let p = t.location(in: v.window)
        if hypot(p.x - start.x, p.y - start.y) > Self.slop { state = .failed }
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
