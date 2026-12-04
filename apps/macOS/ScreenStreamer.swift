import AppKit
import ScreenCaptureKit
import CoreImage
import CoreMedia
import ImageIO

/// Captures one display with ScreenCaptureKit and hands out JPEG frames, at most `maxInFlight` unacknowledged,
/// so a slow network never builds a backlog (the phone always sees the latest screen).
final class ScreenStreamer: NSObject, SCStreamOutput, SCStreamDelegate {
    var onFrame: ((VideoFrame) -> Void)?
    var onStop: ((Error?) -> Void)?

    private(set) var displayID: CGDirectDisplayID = CGMainDisplayID()
    private var settings = StreamSettings()
    private var stream: SCStream?
    private let captureQueue = DispatchQueue(label: "desk.capture", qos: .userInteractive)
    private let ciContext = CIContext(options: [.cacheIntermediates: false])
    private let colorSpace = CGColorSpace(name: CGColorSpace.sRGB)!

    // Flow control (touched only on captureQueue)
    private let maxInFlight = 2
    private var inFlight = 0
    private var seq: UInt32 = 0
    private var pending: CVPixelBuffer?

    static var hasPermission: Bool { CGPreflightScreenCaptureAccess() }
    static func requestPermission() { _ = CGRequestScreenCaptureAccess() }

    /// After Desk is replaced by a new build, macOS can keep showing the Screen Recording switch as on while it no
    /// longer applies to the new copy. Clearing Desk's entry and asking again makes macOS ask afresh.
    static func repairPermission() {
        if let id = Bundle.main.bundleIdentifier {
            _ = MacSystem.run(["/usr/bin/tccutil", "reset", "ScreenCapture", id])
        }
        _ = CGRequestScreenCaptureAccess()
        if let u = URL(string: "x-apple.systempreferences:com.apple.preference.security?Privacy_ScreenCapture") {
            NSWorkspace.shared.open(u)
        }
    }

    static func displays() async -> [DisplayInfo] {
        guard let content = try? await SCShareableContent.excludingDesktopWindows(false, onScreenWindowsOnly: true) else { return [] }
        return content.displays.enumerated().map { idx, d in
            let isMain = d.displayID == CGMainDisplayID()
            let name = isMain ? "Main display" : "Display \(idx + 1)"
            return DisplayInfo(id: d.displayID, name: name, width: d.width, height: d.height,
                               isVirtual: VirtualDisplayManager.shared.isVirtual(d.displayID))
        }
    }

    func start(displayID: CGDirectDisplayID, settings: StreamSettings) async throws {
        self.settings = settings.clamped
        let content = try await SCShareableContent.excludingDesktopWindows(false, onScreenWindowsOnly: true)
        guard let display = content.displays.first(where: { $0.displayID == displayID }) ?? content.displays.first else {
            throw DeskError.malformed("No display to share. Connect a display or turn on the virtual display.")
        }
        self.displayID = display.displayID
        let filter = SCContentFilter(display: display, excludingApplications: [], exceptingWindows: [])
        let config = makeConfig(filter: filter)
        let s = SCStream(filter: filter, configuration: config, delegate: self)
        try s.addStreamOutput(self, type: .screen, sampleHandlerQueue: captureQueue)
        try await s.startCapture()
        stream = s
    }

    private func makeConfig(filter: SCContentFilter) -> SCStreamConfiguration {
        let scale = CGFloat(filter.pointPixelScale)
        let pw = filter.contentRect.width * scale
        let ph = filter.contentRect.height * scale
        let fit = min(1, CGFloat(settings.maxDimension) / max(pw, ph))
        let config = SCStreamConfiguration()
        config.width = max(2, Int((pw * fit / 2).rounded()) * 2)
        config.height = max(2, Int((ph * fit / 2).rounded()) * 2)
        config.minimumFrameInterval = CMTime(value: 1, timescale: CMTimeScale(settings.fps))
        config.pixelFormat = kCVPixelFormatType_32BGRA
        config.showsCursor = true
        config.queueDepth = 5
        config.colorSpaceName = CGColorSpace.sRGB
        return config
    }

    func update(settings: StreamSettings) {
        self.settings = settings.clamped
        guard let stream else { return }
        Task {
            guard let content = try? await SCShareableContent.excludingDesktopWindows(false, onScreenWindowsOnly: true),
                  let display = content.displays.first(where: { $0.displayID == displayID }) else { return }
            let filter = SCContentFilter(display: display, excludingApplications: [], exceptingWindows: [])
            try? await stream.updateConfiguration(makeConfig(filter: filter))
        }
    }

    func switchDisplay(_ id: CGDirectDisplayID) async throws {
        await stop()
        try await start(displayID: id, settings: settings)
    }

    func stop() async {
        if let s = stream {
            stream = nil
            try? await s.stopCapture()
        }
    }

    /// Called when the phone acknowledges a frame.
    func acknowledge() {
        captureQueue.async { [weak self] in
            guard let self else { return }
            self.inFlight = max(0, self.inFlight - 1)
            if let pb = self.pending, self.inFlight < self.maxInFlight {
                self.pending = nil
                self.encode(pb)
            }
        }
    }

    /// Re-send the current screen (e.g. after reconnect, or when the phone asks).
    func resetFlow() {
        captureQueue.async { [weak self] in self?.inFlight = 0 }
    }

    // MARK: SCStreamOutput

    func stream(_ stream: SCStream, didOutputSampleBuffer sampleBuffer: CMSampleBuffer, of type: SCStreamOutputType) {
        guard type == .screen, sampleBuffer.isValid,
              let attachments = CMSampleBufferGetSampleAttachmentsArray(sampleBuffer, createIfNecessary: false) as? [[SCStreamFrameInfo: Any]],
              let statusRaw = attachments.first?[.status] as? Int,
              let status = SCFrameStatus(rawValue: statusRaw), status == .complete,
              let pb = sampleBuffer.imageBuffer else { return }
        if inFlight >= maxInFlight {
            pending = pb // newest wins; sent as soon as the phone catches up
            return
        }
        pending = nil
        encode(pb)
    }

    func stream(_ stream: SCStream, didStopWithError error: Error) {
        onStop?(error)
    }

    private func encode(_ pb: CVPixelBuffer) {
        let image = CIImage(cvPixelBuffer: pb)
        let options: [CIImageRepresentationOption: Any] = [
            CIImageRepresentationOption(rawValue: kCGImageDestinationLossyCompressionQuality as String): settings.quality,
        ]
        guard let jpeg = ciContext.jpegRepresentation(of: image, colorSpace: colorSpace, options: options) else { return }
        seq &+= 1
        inFlight += 1
        onFrame?(VideoFrame(seq: seq, width: UInt16(CVPixelBufferGetWidth(pb)),
                            height: UInt16(CVPixelBufferGetHeight(pb)), jpeg: jpeg))
    }

    /// Latest screen as a small JPEG for the Geek Squad assistant.
    static func snapshotJPEG(displayID: CGDirectDisplayID, maxDimension: Int = 1280) async -> Data? {
        guard let content = try? await SCShareableContent.excludingDesktopWindows(false, onScreenWindowsOnly: true),
              let display = content.displays.first(where: { $0.displayID == displayID }) ?? content.displays.first else { return nil }
        let filter = SCContentFilter(display: display, excludingApplications: [], exceptingWindows: [])
        let config = SCStreamConfiguration()
        let fit = min(1, Double(maxDimension) / Double(max(display.width, display.height)))
        config.width = Int(Double(display.width) * fit)
        config.height = Int(Double(display.height) * fit)
        guard let cg = try? await SCScreenshotManager.captureImage(contentFilter: filter, configuration: config) else { return nil }
        let rep = NSBitmapImageRep(cgImage: cg)
        return rep.representation(using: .jpeg, properties: [.compressionFactor: 0.6])
    }
}
