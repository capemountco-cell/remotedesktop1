import Foundation
import CoreGraphics

/// Trackpad pointer acceleration: slow finger movements stay precise, fast flicks cross the screen.
public enum PointerAcceleration {
    /// - Parameters:
    ///   - delta: finger movement since last event, in points
    ///   - velocity: finger speed in points/second
    ///   - sensitivity: user setting, 0.5 ... 3
    public static func apply(delta: CGVector, velocity: CGFloat, sensitivity: CGFloat) -> CGVector {
        let speed = abs(velocity)
        // 1x below 150 pt/s, ramping to 2.6x at 1500 pt/s and above.
        let t = min(max((speed - 150) / 1350, 0), 1)
        let gain = (1 + 1.6 * t) * sensitivity * 1.6
        return CGVector(dx: delta.dx * gain, dy: delta.dy * gain)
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
