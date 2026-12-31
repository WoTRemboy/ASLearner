import AVFoundation
import CoreImage
import Testing
import UIKit
@testable import ASLearner

@MainActor
struct CameraLandmarksTests {
    private let provider = CameraFrameProvider(authorization: { .notDetermined }, requestPermission: { _ in
        Issue.record("Changing the overlay must never ask for camera access")
    })

    @Test func visionUsesUprightCoordinatesAndReturnsUnmirroredBufferPoints() {
        // Transform an asymmetric point with Core Image, independently of
        // the app's inverse formula. Core Image's origin is bottom left.
        let image = CIImage(color: .black).cropped(to: CGRect(x: 0, y: 0, width: 160, height: 240))
        let source = MotionPoint(x: 0.125, y: 0.625)
        for horizon: CGFloat in [-90, 0, 90, 180, 270, 360] {
            let rotation = LandmarkRotation(horizon: horizon, bufferAngle: 90)
            for mirrored in [false, true] {
                let orientation = rotation.orientation(mirrored: mirrored)
                let pixel = CGPoint(x: (mirrored ? 1 - source.x : source.x) * image.extent.width,
                                    y: (1 - source.y) * image.extent.height)
                let upright = pixel.applying(image.orientationTransform(for: orientation))
                let extent = image.oriented(orientation).extent
                let normalized = MotionPoint(x: (upright.x - extent.minX) / extent.width,
                                             y: 1 - (upright.y - extent.minY) / extent.height)
                #expect(rotation.bufferPoint(normalized) == source)
            }
        }
        #expect(LandmarkRotation(horizon: 0, bufferAngle: 90).orientation(mirrored: false) == .left)
        #expect(LandmarkRotation(horizon: 180, bufferAngle: 90).orientation(mirrored: false) == .right)
    }

    @Test func rotationDropsPreviousDetectionWithoutRestartingCapture() async throws {
        let view = LandmarkView()
        let landmarks = provider.landmarks
        landmarks.attach(view)
        let frame = try sample()
        let first = try #require(landmarks.reporter(for: frame))
        let points = [MotionPoint?](repeating: MotionPoint(x: 0.125, y: 0.625), count: 59)
        landmarks.orient(view, horizon: 0)
        first(points)
        await drain()
        #expect(view.frameData == nil)
        let next = try #require(landmarks.reporter(for: frame))
        landmarks.orient(view, horizon: 360)
        next(points)
        await drain()
        #expect(view.frameData?.points == points)
        landmarks.orient(view, horizon: 180)
        #expect(view.frameData == nil)
        #expect(provider.session.inputs.isEmpty)
    }

    @Test func cameraGuidanceOnlyAsksForFullScreenWhenRequiredByTheSystem() {
        func reason(_ reason: AVCaptureSession.InterruptionReason) -> CameraFrameProviderError {
            .interruption(Notification(name: AVCaptureSession.wasInterruptedNotification,
                                       userInfo: [AVCaptureSessionInterruptionReasonKey: reason.rawValue]))
        }
        #expect(reason(.videoDeviceNotAvailableWithMultipleForegroundApps) == .multitaskingUnavailable)
        #expect(reason(.videoDeviceInUseByAnotherClient) == .interrupted)
        #expect(CameraFrameProviderError.interruption(Notification(name: AVCaptureSession.runtimeErrorNotification)) == .interrupted)
    }

    @Test func portraitFitAndFillMirrorOnlyTheHorizontalAxis() {
        let frame = LandmarkFrame(points: [MotionPoint(x: 0.25, y: 0.375), nil, MotionPoint(x: .nan, y: 1)],
                                  size: CGSize(width: 100, height: 200))
        let bounds = CGRect(x: 10, y: 20, width: 200, height: 200)
        #expect(frame.projected(in: bounds, aspectFill: true, mirrored: false) == [CGPoint(x: 60, y: 70), nil, nil])
        #expect(frame.projected(in: bounds, aspectFill: true, mirrored: true) == [CGPoint(x: 160, y: 70), nil, nil])
        #expect(frame.projected(in: bounds, aspectFill: false, mirrored: false) == [CGPoint(x: 85, y: 95), nil, nil])
        #expect(frame.projected(in: bounds, aspectFill: false, mirrored: true) == [CGPoint(x: 135, y: 95), nil, nil])
        #expect(frame.projected(in: .zero, aspectFill: true, mirrored: true).isEmpty)
    }

    @Test func isolatedPointAndMissingMiddleJointDoNotCreateALine() throws {
        let view = LandmarkView(frame: CGRect(x: 0, y: 0, width: 100, height: 100))
        view.preview = provider.previewLayer
        var points = [MotionPoint?](repeating: nil, count: 59)
        points[5] = MotionPoint(x: 0.2, y: 0.5)
        points[7] = MotionPoint(x: 0.8, y: 0.5)
        func alpha(at x: Int) throws -> UInt8 {
            view.frameData = LandmarkFrame(points: points, size: view.bounds.size)
            let context = try #require(CGContext(data: nil, width: 100, height: 100, bitsPerComponent: 8,
                                                 bytesPerRow: 400, space: CGColorSpaceCreateDeviceRGB(),
                                                 bitmapInfo: CGImageAlphaInfo.premultipliedLast.rawValue))
            UIGraphicsPushContext(context)
            defer { UIGraphicsPopContext() }
            view.draw(view.bounds)
            let pixels = try #require(context.data).assumingMemoryBound(to: UInt8.self)
            return pixels[50 * 400 + x * 4 + 3]
        }
        #expect(try alpha(at: 20) > 0)
        #expect(try alpha(at: 40) == 0)
        points[6] = MotionPoint(x: 0.5, y: 0.5)
        #expect(try alpha(at: 40) > 0)
    }

    @Test func toggleAndRemountKeepOnePassiveSurfaceAndDoNotStartCapture() throws {
        let first = PreviewContainerView()
        let second = PreviewContainerView()
        let preview = provider.previewLayer
        first.mount(preview)
        #expect(first.subviews.isEmpty)
        first.mount(preview, landmarks: provider.landmarks)
        first.mount(preview, landmarks: provider.landmarks)
        #expect(first.subviews.count == 1)
        let overlay = try #require(first.subviews.first as? LandmarkView)
        #expect(!overlay.isUserInteractionEnabled)
        #expect(overlay.accessibilityElementsHidden)
        second.mount(preview, landmarks: provider.landmarks)
        first.unmount()
        #expect(preview.superlayer === second.layer)
        #expect(provider.landmarks.reporter(for: try sample()) != nil)
        second.mount(preview)
        #expect(provider.landmarks.reporter(for: try sample()) == nil)
        #expect(second.subviews.isEmpty)
        #expect(preview.superlayer === second.layer)
        #expect(provider.session.inputs.isEmpty)
        #expect(!provider.isAwaitingPermission)
        #expect(provider.motionFrame == nil)
        second.unmount()
    }

    @Test func staleCallbacksAfterStopBackgroundAndDisableCannotRedraw() async throws {
        let view = LandmarkView()
        let landmarks = provider.landmarks
        landmarks.attach(view)
        let frame = try sample()
        let points = [MotionPoint?](repeating: MotionPoint(x: 0.5, y: 0.5), count: 59)
        let stopped = try #require(landmarks.reporter(for: frame))
        provider.stop()
        stopped(points)
        await drain()
        #expect(view.frameData == nil)
        let inactive = try #require(landmarks.reporter(for: frame))
        provider.setActive(false)
        provider.setActive(true)
        inactive(points)
        await drain()
        #expect(view.frameData == nil)
        let disabled = try #require(landmarks.reporter(for: frame))
        landmarks.detach(view)
        landmarks.attach(view)
        disabled(points)
        await drain()
        #expect(view.frameData == nil)
        let current = try #require(landmarks.reporter(for: frame))
        current(points)
        await drain()
        #expect(view.frameData?.points == points)
        current(nil)
        await drain()
        #expect(view.frameData == nil)
        current(points)
        await drain()
        #expect(view.frameData != nil)
        provider.stop()
        #expect(view.frameData == nil)
    }

    @Test func frozenFeedExpiresAndOverdueResultCannotReappear() async throws {
        let view = LandmarkView()
        provider.landmarks.attach(view)
        let frame = try sample()
        let report = try #require(provider.landmarks.reporter(for: frame))
        let points = [MotionPoint?](repeating: MotionPoint(x: 0.5, y: 0.5), count: 59)
        report(points)
        await drain()
        #expect(view.frameData != nil)
        try await Task.sleep(for: .milliseconds(410))
        #expect(view.frameData == nil)
        report(points)
        await drain()
        #expect(view.frameData == nil)
    }

    private func drain() async {
        // Wait for the main-actor delivery enqueued by the Vision callback.
        await Task { @MainActor in }.value
    }

    private func sample() throws -> MotionSample {
        var buffer: CVPixelBuffer?
        let status = CVPixelBufferCreate(nil, 2, 4, kCVPixelFormatType_32BGRA, nil, &buffer)
        try #require(status == kCVReturnSuccess)
        let image = try #require(buffer)
        let sample = try CMSampleBuffer(
            imageBuffer: image, formatDescription: CMVideoFormatDescription(imageBuffer: image),
            sampleTiming: CMSampleTimingInfo(duration: .invalid, presentationTimeStamp: .zero, decodeTimeStamp: .invalid)
        )
        return try #require(MotionSample(sample, mirrored: true, rotation: 90))
    }
}
