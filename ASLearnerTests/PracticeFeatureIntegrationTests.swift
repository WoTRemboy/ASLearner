import AVFoundation
import LearningDomain
import PracticeFeature
import SwiftUI
import Testing
@testable import ASLearner

@MainActor
struct PracticeFeatureIntegrationTests {
    @Test("Only the current ready callback starts scanning, Stop works throughout setup")
    func readyGate() async throws {
        var starts = 0
        let service = PracticeRecognitionStub()
        let recognition = LiveGestureRecognitionViewModel(targetGesture: .yes) { _ in starts += 1 }
        recognition.configure(service: service)
        let provider = recognition.cameraProvider
        #expect(starts == 0)
        #expect(recognition.practice.phase == .idle)
        recognition.start()
        defer { recognition.stop() }
        try await waitUntil { starts == 1 }
        let first = try #require(recognition.practice.activeAttempt)
        let staleReady = try #require(provider.onReady)
        let staleError = try #require(provider.onFailure)
        #expect(recognition.isPreparing)
        #expect(!recognition.isScanning)
        #expect(recognition.actionTitle == Texts.CameraPage.stopRecognition)
        recognition.start()
        provider.frameHandler?(try syntheticFrame(), .now)
        await Task.yield()
        #expect(service.timestamps.isEmpty)
        #expect(starts == 1)

        recognition.toggleScanning()
        #expect(recognition.practice.phase == .idle)
        #expect(provider.frameHandler == nil)
        recognition.toggleScanning()
        try await waitUntil { starts == 2 }
        let retry = try #require(recognition.practice.activeAttempt)
        #expect(first.id != retry.id)
        staleReady()
        staleError(CameraFrameProviderError.noCamera)
        #expect(recognition.practice.phase == .preparing(retry))
        provider.onReady?()
        #expect(recognition.practice.phase == .scanning(retry))
        #expect(recognition.previewTitle == Texts.CameraPage.cameraRunning)
        #expect(recognition.practice.accepted == nil)
    }

    @Test("Restriction and unavailable hardware each keep capture off and allow retry")
    func setupFailures() async throws {
        let provider = CameraFrameProvider(authorization: { .restricted })
        var starts = 0
        let recognition = LiveGestureRecognitionViewModel(targetGesture: .yes, cameraProvider: provider) { camera in
            starts += 1
            if starts == 1 {
                camera.requestAccessAndStart()
            } else {
                camera.onFailure?(CameraFrameProviderError.noCamera)
            }
        }
        recognition.configure(service: PracticeRecognitionStub())
        recognition.start()
        try await waitUntil { recognition.practice.failure == .restricted }
        #expect(recognition.feedback == Texts.CameraPage.restricted)
        #expect(recognition.actionTitle == Texts.CameraPage.retry)
        recognition.toggleScanning()
        try await waitUntil { recognition.practice.failure == .unavailable }
        #expect(recognition.feedback == Texts.CameraPage.noCamera)
        #expect(!recognition.isScanning)
        #expect(!provider.isRunning)
        #expect(provider.frameHandler == nil)
        #expect(recognition.practice.accepted == nil)
    }

    @Test("Background revokes a delayed grant and active use never restarts an old attempt")
    func backgroundDuringPermission() async throws {
        var reply: ((Bool) -> Void)?
        let provider = CameraFrameProvider(authorization: { .notDetermined }, requestPermission: { reply = $0 })
        let recognition = LiveGestureRecognitionViewModel(targetGesture: .yes, cameraProvider: provider)
        recognition.configure(service: PracticeRecognitionStub())
        recognition.start()
        try await waitUntil { reply != nil }
        recognition.updateActivity(.inactive)
        #expect(!provider.isRunning)
        #expect(provider.isAwaitingPermission)
        recognition.updateActivity(.background)
        #expect(!provider.isAwaitingPermission)
        #expect(recognition.practice.failure == .interrupted)
        reply?(true)
        await withCheckedContinuation { continuation in
            DispatchQueue.main.async { continuation.resume() }
        }
        recognition.start()
        recognition.updateActivity(.active)
        #expect(!provider.isRunning)
        #expect(provider.frameHandler == nil)
        #expect(recognition.practice.activeAttempt == nil)
        #expect(recognition.practice.accepted == nil)
        #expect(recognition.practice.failure == .interrupted)
    }

    @Test("Background and interruption during capture require an explicit retry")
    func interruptionAndRetry() async throws {
        var starts = 0
        let service = PracticeRecognitionStub()
        let recognition = LiveGestureRecognitionViewModel(targetGesture: .yes) { camera in
            starts += 1
            camera.onReady?()
        }
        recognition.configure(service: service)
        recognition.start()
        try await waitUntil { recognition.isScanning }
        let provider = recognition.cameraProvider
        let handler = try #require(provider.frameHandler)
        let sample = try syntheticFrame()
        handler(sample, .now)
        try await waitUntil { recognition.currentResultID != nil }
        let staleResult = try #require(recognition.result)
        recognition.updateActivity(.inactive)
        recognition.updateActivity(.background)
        recognition.updateActivity(.active)
        #expect(recognition.practice.failure == .interrupted)
        #expect(recognition.result == nil)
        #expect(starts == 1)
        #expect(service.stops == 1)
        recognition.start()
        try await waitUntil { recognition.isScanning }
        handler(sample, .now)
        recognition.submit(staleResult) { _ in Issue.record("Unexpected credit from a previous session") }
        await Task.yield()
        #expect(service.timestamps == [0])
        #expect(recognition.result == nil)
        provider.onFailure?(CameraFrameProviderError.interrupted)
        #expect(recognition.practice.failure == .interrupted)
        #expect(service.stops == 2)
        #expect(recognition.practice.accepted == nil)
        #expect(!recognition.isScanning)
    }

    @Test("Permission denial surfaces a typed failure and retry creates a fresh attempt")
    func denialAndRetry() async throws {
        let provider = CameraFrameProvider(authorization: { .denied })
        var starts = 0
        let recognition = LiveGestureRecognitionViewModel(targetGesture: .yes, cameraProvider: provider) { camera in
            starts += 1
            if starts == 1 {
                camera.requestAccessAndStart()
            } else {
                camera.onReady?()
            }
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

    @Test("A prediction that finishes after Stop cannot replace the result of a retry")
    func delayedPrediction() async throws {
        let service = PracticeRecognitionStub()
        service.holdFirstFrame = true
        let recognition = LiveGestureRecognitionViewModel(targetGesture: .yes, startCamera: { $0.onReady?() })
        recognition.configure(service: service)
        recognition.start()
        defer {
            service.releaseFrame()
            recognition.stop()
        }
        try await waitUntil { recognition.isScanning }
        recognition.handle(sampleBuffer: try syntheticFrame(), receivedAt: .now)
        try await waitUntil { service.isWaiting }
        recognition.stop()
        recognition.start()
        try await waitUntil { recognition.isScanning }
        recognition.handle(sampleBuffer: try syntheticFrame(seconds: 1), receivedAt: .now)
        try await waitUntil { recognition.result != nil }
        let latest = try #require(recognition.result)
        service.releaseFrame()
        try await waitUntil { service.returned == 2 }
        #expect(recognition.result == latest)
        #expect(recognition.currentResultID == latest.id)
        #expect(recognition.practice.accepted == nil)
        #expect(service.timestamps == [0, 1_000])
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
        stale(true)
        // Flush the callback's main queue delivery before asserting.
        await withCheckedContinuation { continuation in
            DispatchQueue.main.async { continuation.resume() }
        }
        #expect(completions == 1)
        #expect(!recognition.isScanning)
        #expect(recognition.isPreparing)
        #expect(provider.isAwaitingPermission)
        #expect(!provider.isRunning)
        #expect(recognition.errorMessage == nil)
        #expect(recognition.practice.failure == nil)
    }

    @Test("A queued recognition and queued frame are stale after stop and retry")
    func staleResult() async throws {
        let service = PracticeRecognitionStub()
        let recognition = LiveGestureRecognitionViewModel(targetGesture: .yes, startCamera: { $0.onReady?() })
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
    private(set) var stops = 0
    private(set) var returned = 0
    var holdFirstFrame = false
    private var pendingFrame: CheckedContinuation<Void, Never>?
    var isWaiting: Bool { pendingFrame != nil }

    func releaseFrame() {
        pendingFrame?.resume()
        pendingFrame = nil
    }

    func stopSession() { stops += 1 }

    func recognize(frame: GestureRecognitionFrame, target: GestureType?) async -> GestureRecognitionResult? {
        timestamps.append(frame.timestampInMilliseconds)
        if holdFirstFrame && timestamps.count == 1 {
            await withCheckedContinuation { pendingFrame = $0 }
        }
        defer { returned += 1 }
        return await recognize(target: target)
    }

    func recognize(target: GestureType?) async -> GestureRecognitionResult {
        GestureRecognitionResult(gestureID: "yes", gestureName: "Да", confidence: 0.9, timestamp: .now, status: .recognized)
    }
}
