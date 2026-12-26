import AVFoundation
import UIKit

/// Points are upright, unmirrored and normalized from the top left by MotionVision.
nonisolated struct LandmarkFrame: Sendable {
    let points: [MotionPoint?]
    let size: CGSize

    func projected(in bounds: CGRect, aspectFill: Bool, mirrored: Bool) -> [CGPoint?] {
        guard size.width > 0, size.height > 0, !bounds.isEmpty else { return [] }
        let sx = bounds.width / size.width
        let sy = bounds.height / size.height
        let scale = aspectFill ? max(sx, sy) : min(sx, sy)
        return points.map { point in
            guard let point, (0...1).contains(point.x), (0...1).contains(point.y) else { return nil }
            let x = mirrored ? 1 - point.x : point.x
            return CGPoint(x: bounds.midX + (x - 0.5) * size.width * scale,
                           y: bounds.midY + (point.y - 0.5) * size.height * scale)
        }
    }

    // Match MotionSignals slot order. Never join adjacent fingers or bridge missing joints.
    static let chains: [[Int]] = [0, 21].flatMap { base in
        [[0, 1, 2, 3, 4], [0, 5, 9, 13, 17, 0], [5, 6, 7, 8], [9, 10, 11, 12],
         [13, 14, 15, 16], [17, 18, 19, 20]].map { chain in chain.map { $0 + base } }
    } + [[42, 43, 44, 45, 46], [43, 47, 48, 49], [55, 57, 56, 58, 55]]
}

private actor LandmarkDetector {
    private lazy var vision = MotionVision()

    func read(_ frame: MotionSample) -> [MotionPoint?]? {
        try? vision.read(frame.image, mirrored: frame.mirrored, allowPartialPose: true)
    }
}

/// Own at most one buffer while Vision is working. A new session can never display
/// an old result, even if the previous task completes after a rapid stop/retry.
@MainActor
final class CameraLandmarks {
    static let preference = "camera.showLandmarks"
    private var detector: LandmarkDetector?
    private weak var surface: LandmarkView?
    private var generation = UUID()
    private var busy = false
    private var expiry: Task<Void, Never>?

    func attach(_ view: LandmarkView) {
        guard surface !== view else { return }
        reset()
        surface = view
    }

    func detach(_ view: LandmarkView) {
        guard surface === view else { return }
        reset()
        surface = nil
    }

    func reset() {
        generation = UUID()
        // The reusable Vision requests hold their last observations. Release
        // them at the session boundary, including when only the toggle changes.
        detector = nil
        clear()
    }

    private func clear() {
        expiry?.cancel()
        expiry = nil
        surface?.frameData = nil
    }

    func consume(_ sample: CMSampleBuffer, mirrored: Bool, rotation: CGFloat) {
        guard surface != nil, !busy,
              let frame = MotionSample(sample, mirrored: mirrored, rotation: rotation),
              let report = reporter(for: frame) else { return }
        let detector = self.detector ?? LandmarkDetector()
        self.detector = detector
        busy = true
        Task {
            let points = await detector.read(frame)
            busy = false
            report(points)
        }
    }

    // The private research path can share its existing Vision pass. The callback
    // retains only geometry and a session token, never the capture buffer.
    func reporter(for frame: MotionSample) -> (@Sendable ([MotionPoint?]?) -> Void)? {
        guard surface != nil else { return nil }
        let size = CGSize(width: CVPixelBufferGetWidth(frame.image), height: CVPixelBufferGetHeight(frame.image))
        let id = generation
        let deadline = ContinuousClock.now + .milliseconds(300)
        return { [weak self] points in
            Task { @MainActor [weak self] in
                guard let self, self.generation == id, .now < deadline else { return }
                self.clear()
                guard let points, points.contains(where: { $0 != nil }) else { return }
                self.surface?.frameData = LandmarkFrame(points: points, size: size)
                self.expiry = Task { [weak self] in
                    try? await Task.sleep(until: deadline, clock: .continuous)
                    guard !Task.isCancelled else { return }
                    self?.clear()
                }
            }
        }
    }
}

final class LandmarkView: UIView {
    weak var preview: AVCaptureVideoPreviewLayer?
    var frameData: LandmarkFrame? {
        didSet { setNeedsDisplay() }
    }

    override init(frame: CGRect) {
        super.init(frame: frame)
        backgroundColor = .clear
        isOpaque = false
        isUserInteractionEnabled = false
        accessibilityElementsHidden = true
        contentMode = .redraw
    }

    required init?(coder: NSCoder) { nil }

    override func draw(_ rect: CGRect) {
        guard let preview, let frameData, let context = UIGraphicsGetCurrentContext() else { return }
        let points = frameData.projected(in: bounds, aspectFill: preview.videoGravity == .resizeAspectFill,
                                         mirrored: preview.connection?.isVideoMirrored == true)
        guard points.count == 59 else { return }
        context.setLineCap(.round)
        context.setLineJoin(.round)
        for (range, color) in [(42..<50, UIColor.systemMint), (50..<59, .white),
                               (0..<21, .cyan), (21..<42, .systemYellow)] {
            let lines = CGMutablePath()
            for chain in LandmarkFrame.chains where range.contains(chain[0]) {
                for (a, b) in zip(chain, chain.dropFirst()) {
                    guard let start = points[a], let end = points[b] else { continue }
                    lines.move(to: start)
                    lines.addLine(to: end)
                }
            }
            let radius: CGFloat = range.lowerBound == 50 ? 1.8 : 2.8
            let dots = CGMutablePath()
            for point in points[range].compactMap({ $0 }) {
                dots.addEllipse(in: CGRect(x: point.x - radius, y: point.y - radius,
                                           width: radius * 2, height: radius * 2))
            }
            // Dark outlines keep the overlay readable against a light wall or sleeve.
            context.setStrokeColor(UIColor.black.withAlphaComponent(0.65).cgColor)
            context.setLineWidth(3.6)
            context.addPath(lines)
            context.strokePath()
            context.setLineWidth(2.4)
            context.addPath(dots)
            context.strokePath()
            context.setStrokeColor(color.cgColor)
            context.setLineWidth(1.6)
            context.addPath(lines)
            context.strokePath()
            context.setFillColor(color.cgColor)
            context.addPath(dots)
            context.fillPath()
        }
    }
}
