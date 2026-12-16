import LearningFeature
import AVFoundation
import LearningDomain
import Testing
@testable import ASLearner

@MainActor
struct PracticeHelpTests {
    @Test("The same practice reference supplies a diagram or an explicit text fallback")
    func diagramAndFallback() throws {
        let nodes = LocalLearningFlowService(modules: PrototypeCourse.modules).nodes(in: "basic-gestures")
        let node = try #require(nodes.first { $0.id == "basic-02-practice-yes" })
        let yes = PrototypeGestures.gesture(for: .yes)
        let reference = LearningTaskReferencePage.practice(node: node, gesture: yes)
        #expect(reference.text == yes.executionDescription)
        #expect(reference.title.contains(yes.englishName))
        #expect(reference.notes.first == yes.russianName)

        let example = LearningNode(
            id: "missing-diagram", title: "", subtitle: "", type: .gesturePractice,
            status: .available, order: 1, xpReward: 0, gestureId: .please, quizId: nil
        )
        let please = PrototypeGestures.gesture(for: .please)
        let fallback = LearningTaskReferencePage.practice(node: example, gesture: please)
        #expect(fallback.symbolName == please.symbolName)
        #expect(fallback.text.hasPrefix(Texts.LearningFlowPage.missingGestureDiagram))
        #expect(fallback.text.contains(please.executionDescription))
    }

    @Test("Cancelled and repeated dismissals keep the same idle attempt")
    func idleAttempt() throws {
        var starts = 0
        let recognition = LiveGestureRecognitionViewModel(targetGesture: .yes) { camera in
            starts += 1
            camera.onReady?()
        }
        let service = HelpRecognitionSpy()
        recognition.configure(service: service)
        let attempt = PracticeAttempt(recognition: recognition)
        let originalID = attempt.id
        let camera = recognition.cameraSession
        let id = try #require(attempt.openHelp())
        recognition.toggleScanning()
        #expect(!recognition.isPreparing)
        #expect(attempt.openHelp() == nil)
        // A short drag never commits a dismissal. The later explicit return still works.
        #expect(!attempt.completeHelpDismissal(id: id))
        #expect(attempt.helpID == id)
        #expect(attempt.requestHelpDismissal(id: id))
        #expect(!attempt.requestHelpDismissal(id: id))
        #expect(attempt.openHelp() == nil)
        #expect(recognition.isRecognitionPaused)
        #expect(attempt.completeHelpDismissal(id: id))
        #expect(!attempt.completeHelpDismissal(id: id))
        let reopened = try #require(attempt.openHelp())
        #expect(reopened != id)
        #expect(!attempt.requestHelpDismissal(id: id))
        #expect(!attempt.completeHelpDismissal(id: id))
        #expect(attempt.helpID == reopened)
        #expect(attempt.requestHelpDismissal(id: reopened))
        #expect(attempt.completeHelpDismissal(id: reopened))
        #expect(attempt.id == originalID)
        #expect(recognition.cameraSession === camera)
        #expect(!recognition.isRecognitionPaused)
        #expect(!recognition.isScanning)
        #expect(recognition.result == nil)
        #expect(starts == 0)
        #expect(service.starts == 0)
        #expect(service.stops == 0)
    }

    @Test("A result in flight and queued frames cannot leak across help")
    func activeAttempt() async throws {
        var starts = 0
        let recognition = LiveGestureRecognitionViewModel(targetGesture: .yes) { camera in
            starts += 1
            camera.onReady?()
        }
        let service = HelpRecognitionSpy()
        recognition.configure(service: service)
        let attempt = PracticeAttempt(recognition: recognition)
        let originalID = attempt.id
        let camera = recognition.cameraSession
        recognition.start()
        defer {
            service.release()
            recognition.stop()
        }
        try await waitUntil { recognition.isScanning }
        let feedback = recognition.feedback
        let sample = try Self.syntheticFrame()
        // Keep the first frame outside the throttle window of the queued frame.
        recognition.handle(sampleBuffer: sample, receivedAt: .now - .seconds(1))
        try await waitUntil { service.isWaiting }
        let id = try #require(attempt.openHelp())
        let behindSheet = ContinuousClock.now
        recognition.handle(sampleBuffer: sample, receivedAt: behindSheet)
        #expect(attempt.requestHelpDismissal(id: id))
        #expect(recognition.isRecognitionPaused)
        #expect(attempt.completeHelpDismissal(id: id))
        service.release()
        try await waitUntil { service.returned == 1 }
        recognition.handle(sampleBuffer: sample, receivedAt: behindSheet)
        await Task.yield()
        #expect(service.frames == 1)
        #expect(recognition.result == nil)
        #expect(recognition.feedback == feedback)
        #expect(recognition.isScanning)
        #expect(recognition.cameraSession === camera)
        #expect(attempt.id == originalID)

        recognition.handle(sampleBuffer: sample, receivedAt: .now)
        try await waitUntil { recognition.result != nil }
        let accepted = try #require(recognition.result)
        #expect(accepted.status == .recognized)
        #expect(accepted.id == service.lastResult?.id)
        #expect(accepted.id != service.staleID)
        let reopened = try #require(attempt.openHelp())
        #expect(attempt.requestHelpDismissal(id: reopened))
        #expect(attempt.completeHelpDismissal(id: reopened))
        #expect(recognition.result == accepted)
        #expect(recognition.isScanning)
        #expect(service.frames == 2)
        #expect(starts == 1)
        #expect(service.starts == 1)
        #expect(service.stops == 0)
    }

    @Test("Preparing capture blocks help, and an explicit stop is not undone by returning")
    func explicitStop() async throws {
        var starts = 0
        let recognition = LiveGestureRecognitionViewModel(targetGesture: .yes) { camera in
            starts += 1
            camera.onReady?()
        }
        let service = HelpRecognitionSpy()
        recognition.configure(service: service)
        let attempt = PracticeAttempt(recognition: recognition)
        recognition.start()
        #expect(attempt.openHelp() == nil)
        try await waitUntil { recognition.isScanning }
        let id = try #require(attempt.openHelp())
        recognition.stop()
        #expect(attempt.isPresentingHelp)
        #expect(attempt.requestHelpDismissal(id: id))
        #expect(attempt.completeHelpDismissal(id: id))
        #expect(!recognition.isScanning)
        #expect(starts == 1)
        #expect(service.stops == 1)
    }

    private func waitUntil(_ condition: () -> Bool) async throws {
        let deadline = ContinuousClock.now + .seconds(3)
        while !condition() && ContinuousClock.now < deadline {
            try await Task.sleep(for: .milliseconds(5))
        }
        try #require(condition())
    }

    // The stub ignores the pixels. No camera access or real recording is needed.
    private static func syntheticFrame() throws -> CMSampleBuffer {
        var buffer: CVPixelBuffer?
        let status = CVPixelBufferCreate(nil, 2, 2, kCVPixelFormatType_32BGRA, nil, &buffer)
        try #require(status == kCVReturnSuccess)
        let image = try #require(buffer)
        let description = try CMVideoFormatDescription(imageBuffer: image)
        return try CMSampleBuffer(
            imageBuffer: image, formatDescription: description,
            sampleTiming: CMSampleTimingInfo(duration: .invalid, presentationTimeStamp: .zero, decodeTimeStamp: .invalid)
        )
    }
}

@MainActor
private final class HelpRecognitionSpy: GestureRecognitionServiceProtocol {
    var starts = 0
    var stops = 0
    var frames = 0
    var returned = 0
    var lastResult: GestureRecognitionResult?
    var staleID: UUID?
    private var pending: CheckedContinuation<Void, Never>?
    var isWaiting: Bool { pending != nil }

    func startSession(target: GestureType?) async throws { starts += 1 }
    func stopSession() { stops += 1 }

    func release() {
        pending?.resume()
        pending = nil
    }

    func recognize(frame: GestureRecognitionFrame, target: GestureType?) async -> GestureRecognitionResult? {
        frames += 1
        if frames == 1 {
            await withCheckedContinuation { pending = $0 }
        }
        let result = await recognize(target: target)
        if frames == 1 { staleID = result.id }
        lastResult = result
        returned += 1
        return result
    }

    func recognize(target: GestureType?) async -> GestureRecognitionResult {
        GestureRecognitionResult(gestureID: "yes", gestureName: "Да", confidence: 1, timestamp: .now, status: .recognized)
    }
}
