import Foundation
import CoreGraphics

/// Trackpad pointer acceleration, scaled to the Mac's screen so the small phone trackpad reaches every edge.
public enum PointerAcceleration {
    /// - Parameters:
    ///   - delta: finger movement since last event, in points
    ///   - velocity: finger speed in points/second
    ///   - sensitivity: user setting, 0.5 ... 3 (default 2.6; 1.2 is the neutral point of the curve)
    ///   - reach: Mac screen width ÷ trackpad width, both in points
    ///
    /// At the default speed a calm swipe across the trackpad moves the pointer about the width of the
    /// Mac's screen; a quicker one goes about twice as far; very slow movement stays precise for small targets.
    public static func apply(delta: CGVector, velocity: CGFloat, sensitivity: CGFloat, reach: CGFloat = 1) -> CGVector {
        let speed = abs(velocity)
        let reach = max(reach, 1)
        let gain: CGFloat
        if speed < 80 {
            // Fine control: from 0.45x to 0.9x of reach.
            gain = reach * (0.45 + 0.45 * speed / 80)
        } else {
            // 0.9x reach at 80 pt/s, rising to 2.3x at 1200 pt/s and above.
            let t = min((speed - 80) / 1120, 1)
            gain = reach * (0.9 + 1.4 * t)
        }
        let g = gain * sensitivity / 1.2
        return CGVector(dx: delta.dx * g, dy: delta.dy * g)
    }

    /// How far the trackpad needs to reach on this Mac.
    public static func reach(macWidth: CGFloat, padWidth: CGFloat) -> CGFloat {
        guard macWidth > 0, padWidth > 40 else { return 4 }
        return min(max(macWidth / padWidth, 1.5), 14)
    }
}

/// Two-finger scroll scaling and direction.
public enum ScrollMath {
    public static func scroll(delta: CGVector, natural: Bool, speed: CGFloat = 1.5) -> CGVector {
        let s: CGFloat = natural ? 1 : -1
        return CGVector(dx: delta.dx * speed * s, dy: delta.dy * speed * s)
    }
}

/// Maps a touch on the phone's screen view to a normalized (0...1) point on the Mac display.
public enum ScreenMapping {
    /// Rect the image occupies inside a view with aspect-fit.
    public static func aspectFitRect(image: CGSize, in bounds: CGSize) -> CGRect {
        guard image.width > 0, image.height > 0, bounds.width > 0, bounds.height > 0 else { return .zero }
        let scale = min(bounds.width / image.width, bounds.height / image.height)
        let size = CGSize(width: image.width * scale, height: image.height * scale)
        return CGRect(x: (bounds.width - size.width) / 2, y: (bounds.height - size.height) / 2,
                      width: size.width, height: size.height)
    }

    /// nil when the touch is outside the picture (letterbox area).
    public static func normalized(point: CGPoint, image: CGSize, in bounds: CGSize) -> CGPoint? {
        let r = aspectFitRect(image: image, in: bounds)
        guard r.width > 0, r.contains(point) else { return nil }
        return CGPoint(x: (point.x - r.minX) / r.width, y: (point.y - r.minY) / r.height)
    }
}

/// Turns a stream of taps into click counts (1 = click, 2 = double click, 3 = triple click).
public struct ClickCounter {
    public var interval: TimeInterval
    public var maxDistance: CGFloat
    private var lastTime: TimeInterval = -1
    private var lastPoint: CGPoint = .zero
    private var count = 0

    public init(interval: TimeInterval = 0.4, maxDistance: CGFloat = 30) {
        self.interval = interval
        self.maxDistance = maxDistance
    }

    public mutating func register(at point: CGPoint, time: TimeInterval) -> Int {
        let dist = hypot(point.x - lastPoint.x, point.y - lastPoint.y)
        if lastTime >= 0, time - lastTime <= interval, dist <= maxDistance, count < 3 {
            count += 1
        } else {
            count = 1
        }
        lastTime = time
        lastPoint = point
        return count
    }
}

/// Rolling frames-per-second / bandwidth meter.
public struct RateMeter {
    private var samples: [(TimeInterval, Int)] = []
    public let window: TimeInterval
    public init(window: TimeInterval = 2) { self.window = window }

    public mutating func add(bytes: Int, at time: TimeInterval) {
        samples.append((time, bytes))
        samples.removeAll { time - $0.0 > window }
    }

    public func fps(now: TimeInterval) -> Double {
        let recent = samples.filter { now - $0.0 <= window }
        return Double(recent.count) / window
    }

    public func kilobitsPerSecond(now: TimeInterval) -> Double {
        let recent = samples.filter { now - $0.0 <= window }
        return Double(recent.reduce(0) { $0 + $1.1 }) * 8 / 1000 / window
    }
}

/// Pixel size of the "iPhone-sized" virtual display on the Mac for each orientation.
public enum PhoneDisplayMath {
    /// Landscape: the phone's full screen turned sideways. Portrait: the area the Mac screen gets in the
    /// session screen (`portraitArea`, in points, times `scale`), or about the top 72% of the phone when unknown.
    public static func size(nativePortrait: CGSize, landscape: Bool,
                            portraitArea: CGSize? = nil, scale: CGFloat = 3) -> (width: Int, height: Int) {
        let short = Int(min(nativePortrait.width, nativePortrait.height))
        let long = Int(max(nativePortrait.width, nativePortrait.height))
        func even(_ v: Int) -> Int { max(640, v - v % 2) }
        if landscape { return (even(long), even(short)) }
        if let a = portraitArea, a.width > 50, a.height > 50 {
            return (even(Int(a.width * scale)), even(Int(a.height * scale)))
        }
        return (even(short), even(Int(Double(long) * 0.72)))
    }
}

/// Picks the SF Symbol for a Mac from what it reports about itself and its name.
/// Apple silicon Macs report bare identifiers like "Mac16,12", so the Mac also says whether it
/// runs on battery ("MacBook (Mac16,12)"); the name ("Nick's MacBook Neo") is the fallback.
public enum MacIcon {
    public static func symbol(model: String?, name: String) -> String {
        for text in [model ?? "", name].map({ $0.lowercased() }) {
            if text.contains("macbook") || text.contains("laptop") { return "laptopcomputer" }
            if text.contains("imac") { return "desktopcomputer" }
            if text.contains("mini") { return "macmini" }
            if text.contains("studio") { return "macstudio" }
            if text.contains("mac pro") || text.contains("macpro") { return "macpro.gen3" }
        }
        return "laptopcomputer"
    }
}

/// Where to zoom the Mac's screen while typing, so the focused text field fills the width and the cursor stays in view.
public enum TypingZoom {
    public static let maxZoom: CGFloat = 4

    /// The area to show, in picture points (the picture at zoom 1 is `picture` big; the view is `view` big).
    /// field and caret are 0...1 on the picture. nil when there's nothing worth zooming to.
    public static func target(field: CGRect?, caret: CGRect?, picture: CGSize, view: CGSize) -> CGRect? {
        guard picture.width > 1, picture.height > 1, view.width > 1, view.height > 1 else { return nil }
        // A huge "field" is a whole document or web page: zoom around the cursor instead.
        var region: CGRect
        if let f = field, f.width <= 0.55, f.height <= 0.5 {
            region = f
        } else if let c = caret {
            let w: CGFloat = 0.4, h = max(c.height * 4, 0.08)
            region = CGRect(x: c.midX - w / 2, y: c.midY - h / 2, width: w, height: h)
        } else {
            return nil
        }
        region = CGRect(x: region.minX * picture.width, y: region.minY * picture.height,
                        width: max(region.width * picture.width, 1), height: max(region.height * picture.height, 1))
        // Field width fills about 92% of the view; never so far its height overflows; never past maxZoom or below 1.
        var zoom = min(view.width * 0.92 / region.width, view.height * 0.8 / region.height, maxZoom)
        zoom = max(zoom, 1)
        if zoom < 1.15 { return nil }   // already readable: don't jiggle the picture for nothing
        let size = CGSize(width: view.width / zoom, height: view.height / zoom)
        var center = CGPoint(x: region.midX, y: region.midY)
        if let c = caret {
            let cp = CGPoint(x: c.midX * picture.width, y: c.midY * picture.height)
            // The field is wider than what fits: follow the cursor across it.
            if region.width > size.width { center.x = cp.x }
            if region.height > size.height { center.y = cp.y }
        }
        let x = min(max(center.x - size.width / 2, 0), max(picture.width - size.width, 0))
        let y = min(max(center.y - size.height / 2, 0), max(picture.height - size.height, 0))
        return CGRect(origin: CGPoint(x: x, y: y), size: size)
    }

    /// Whether moving from what's shown to `target` is worth an animation: a different zoom, or the cursor
    /// leaving the middle of what's shown.
    public static func shouldMove(visible: CGRect, target: CGRect, caret: CGPoint?) -> Bool {
        guard visible.width > 0, target.width > 0 else { return true }
        if abs(visible.width / target.width - 1) > 0.12 { return true }
        if let c = caret { return !visible.insetBy(dx: visible.width * 0.12, dy: visible.height * 0.12).contains(c) }
        return !visible.insetBy(dx: -visible.width * 0.05, dy: -visible.height * 0.05).contains(target)
    }
}
