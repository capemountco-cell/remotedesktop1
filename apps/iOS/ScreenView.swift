import SwiftUI
import UIKit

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
                    Image(systemName: "exclamationmark.triangle.fill").font(.title).foregroundStyle(.yellow)
                    Text(hint).font(.body.weight(.medium)).multilineTextAlignment(.center)
                } else {
                    ProgressView().controlSize(.large).tint(.white)
                    Text("Waiting for your Mac's screen…").font(.body.weight(.medium))
                }
            }
            .foregroundStyle(.white)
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

        let tap = UITapGestureRecognizer(target: self, action: #selector(onTap(_:)))
        let hold = UILongPressGestureRecognizer(target: self, action: #selector(onHold(_:)))
        hold.minimumPressDuration = 0.45
        tap.require(toFail: hold)
        imageView.addGestureRecognizer(tap)
        imageView.addGestureRecognizer(hold)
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

    @objc private func onTap(_ g: UITapGestureRecognizer) {
        guard let n = normalized(g) else { return }
        session?.send(.mouseMoveTo(x: Double(n.x), y: Double(n.y)))
        let count = clicks.register(at: g.location(in: self), time: ProcessInfo.processInfo.systemUptime)
        session?.send(.click(.left, count: count))
        if UserDefaults.standard.bool(forKey: Prefs.haptics) { haptic.impactOccurred() }
    }

    @objc private func onHold(_ g: UILongPressGestureRecognizer) {
        guard g.state == .began, let n = normalized(g) else { return }
        session?.send(.mouseMoveTo(x: Double(n.x), y: Double(n.y)))
        session?.send(.click(.right, count: 1))
        if UserDefaults.standard.bool(forKey: Prefs.haptics) { haptic.impactOccurred() }
    }
}
