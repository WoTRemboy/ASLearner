import AVFoundation
import LearningDomain
import PracticeFeature
import Testing
@testable import ASLearner

@MainActor
struct PracticeFeatureIntegrationTests {
    @Test("Permission denial surfaces a typed failure and retry creates a fresh attempt")
    func denialAndRetry() async throws {
        let provider = CameraFrameProvider(authorization: { .denied })
        var starts = 0
        let recognition = LiveGestureRecognitionViewModel(targetGesture: .yes, cameraProvider: provider) { camera in
            starts += 1
            if starts == 1 { camera.requestAccessAndStart() }
        }
        recognition.configure(service: PracticeRecognitionStub())
        recognition.start()
        defer { recognition.stop() }
        let first = try #require(recognition.practice.activeAttempt)
        try await waitUntil { recognition.practice.failure == .denied }
        #expect(!recognition.isScanning)
        #expect(!recognition.isPreparing)
        #expect(recognition.feedback == CameraFrameProviderError.permissionDenied.localizedDescription)
        #expect(recognition.practice.accepted == nil)

        recognition.toggleScanning()
        try await waitUntil { recognition.isScanning }
        let retry = try #require(recognition.practice.activeAttempt)
        #expect(first.id != retry.id)
        #expect(starts == 2)
        #expect(recognition.errorMessage == nil)
        #expect(recognition.practice.failure == nil)
    }

    @Test("A cancelled permission request cannot affect a later session or stop completion")
    func cancelledPermission() async throws {
        var reply: ((Bool) -> Void)?
        let provider = CameraFrameProvider(authorization: { .notDetermined }, requestPermission: { reply = $0 })
        let recognition = LiveGestureRecognitionViewModel(targetGesture: .yes, cameraProvider: provider)
        recognition.configure(service: PracticeRecognitionStub())
        recognition.start()
        try await waitUntil { reply != nil }
        let stale = try #require(reply)
        reply = nil
        var completions = 0
        recognition.stopBeforeTransition { completions += 1 }
        recognition.stopBeforeTransition { completions += 1 }
        recognition.start()
        #expect(recognition.practice.activeAttempt == nil)
        try await waitUntil { completions == 1 }
        recognition.start()
        defer { recognition.stop() }
        try await waitUntil { reply != nil }
        stale(false)
        // Flush the callback's main queue delivery before asserting.
        await withCheckedContinuation { continuation in
            DispatchQueue.main.async { continuation.resume() }
        }
        #expect(completions == 1)
        #expect(recognition.isScanning)
        #expect(recognition.errorMessage == nil)
        #expect(recognition.practice.failure == nil)
    }

    @Test("A queued recognition and queued frame are stale after stop and retry")
    func staleResult() async throws {
        let service = PracticeRecognitionStub()
        let recognition = LiveGestureRecognitionViewModel(targetGesture: .yes, startCamera: { _ in })
        recognition.configure(service: service)
        recognition.start()
        defer { recognition.stop() }
        try await waitUntil { recognition.isScanning }
        let oldHandler = try #require(recognition.cameraProvider.frameHandler)
        let sample = try syntheticFrame()
        let oldTime = ContinuousClock.now - .seconds(1)
        recognition.handle(sampleBuffer: sample, receivedAt: oldTime)
        try await waitUntil { recognition.currentResultID != nil }
        let stale = try #require(recognition.result)
        recognition.stop()
        #expect(recognition.currentResultID == nil)
        recognition.start()
        try await waitUntil { recognition.isScanning }
        var accepted: [PracticeResult] = []
        recognition.submit(stale) { accepted.append($0) }
        // An old delegate may receive its first callback only after a restart.
        oldHandler(sample, .now)
        recognition.handle(sampleBuffer: sample, receivedAt: oldTime)
        #expect(accepted.isEmpty)
        #expect(recognition.practice.observation == nil)
        // Different presentation times distinguish a stale frame processed on retry
        // from the intended one even if both would return a new result UUID.
        let currentSample = try syntheticFrame(seconds: 1)
        recognition.handle(sampleBuffer: currentSample, receivedAt: .now)
        try await waitUntil { recognition.currentResultID != nil }
        let fresh = try #require(recognition.result)
        #expect(fresh.id != stale.id)
        #expect(service.timestamps == [0, 1_000])
        recognition.submit(fresh) { accepted.append($0) }
        recognition.submit(fresh) { accepted.append($0) }
        #expect(accepted.count == 1)
        #expect(accepted.first?.attempt == recognition.practice.activeAttempt)
        #expect(accepted.first?.attempt.origin == .dictionary)
        #expect(recognition.practice.observation?.evidence == .detected(.yes, method: .pose, confidence: 0.9))
    }

    private func waitUntil(_ condition: () -> Bool) async throws {
        let deadline = ContinuousClock.now + .seconds(3)
        while !condition() && ContinuousClock.now < deadline {
            try await Task.sleep(for: .milliseconds(5))
        }
        try #require(condition())
    }

    private func syntheticFrame(seconds: Int64 = 0) throws -> CMSampleBuffer {
        var buffer: CVPixelBuffer?
        let status = CVPixelBufferCreate(nil, 2, 2, kCVPixelFormatType_32BGRA, nil, &buffer)
        try #require(status == kCVReturnSuccess)
        let image = try #require(buffer)
        return try CMSampleBuffer(
            imageBuffer: image, formatDescription: CMVideoFormatDescription(imageBuffer: image),
            sampleTiming: CMSampleTimingInfo(
                duration: .invalid,
                presentationTimeStamp: CMTime(value: seconds, timescale: 1),
                decodeTimeStamp: .invalid
            )
        )
    }
}

@MainActor
private final class PracticeRecognitionStub: GestureRecognitionServiceProtocol {
    private(set) var timestamps: [Int] = []

    func recognize(frame: GestureRecognitionFrame, target: GestureType?) async -> GestureRecognitionResult? {
        timestamps.append(frame.timestampInMilliseconds)
        return await recognize(target: target)
    }

    func recognize(target: GestureType?) async -> GestureRecognitionResult {
        GestureRecognitionResult(gestureID: "yes", gestureName: "Да", confidence: 0.9, timestamp: .now, status: .recognized)
    }
}
