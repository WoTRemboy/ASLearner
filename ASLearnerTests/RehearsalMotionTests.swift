import AVFoundation
import LearningDomain
import Synchronization
import Testing
@testable import ASLearner

@Suite(.serialized)
@MainActor
struct RehearsalMotionTests {
    private let camera = CameraFrameProvider(authorization: { .denied }, requestPermission: { _ in
        Issue.record("Synthetic motion tests must never ask for permission")
    })
    private let motion = RehearsalMotion()

    private func prepare(_ factory: MotionFactory?) {
        motion.prepare(for: GestureRepository.gesture(for: .rslHello),
                       catalogue: GestureRepository.gestures, camera: camera, factory: factory)
    }

    private func start(_ probe: RehearsalProbe) async throws {
        prepare(probe.factory)
        let ready = try #require(camera.onReady)
        ready()
        try await until { !motion.busy }
        try #require(motion.evidence == .uncertain(candidate: nil))
    }

    private func until(_ condition: () -> Bool) async throws {
        let deadline = ContinuousClock.now + .seconds(5)
        while !condition() && ContinuousClock.now < deadline {
            try Task.checkCancellation()
            await Task.yield()
        }
        try #require(condition())
    }

    private func sample(_ ms: Int64 = 123) throws -> CMSampleBuffer {
        var buffer: CVPixelBuffer?
        let status = CVPixelBufferCreate(nil, 2, 2, kCVPixelFormatType_32BGRA, nil, &buffer)
        try #require(status == kCVReturnSuccess)
        let image = try #require(buffer)
        return try CMSampleBuffer(
            imageBuffer: image, formatDescription: CMVideoFormatDescription(imageBuffer: image),
            sampleTiming: CMSampleTimingInfo(
                duration: .invalid, presentationTimeStamp: CMTime(value: ms, timescale: 1_000),
                decodeTimeStamp: .invalid
            )
        )
    }

    private func expectDetached() {
        #expect(camera.onReady == nil)
        #expect(camera.motionFrame == nil)
        #expect(camera.motionStopped == nil)
        #expect(motion.evidence == .unavailable)
    }

    @Test func missingProviderAndFailedLoadLeavePreviewIndependent() async throws {
        prepare(nil)
        expectDetached()
        var previewCalls = 0
        camera.frameHandler = { _, _ in previewCalls += 1 }
        prepare { throw RehearsalFailure.synthetic }
        let ready = try #require(camera.onReady)
        ready()
        try await until { !motion.busy }
        expectDetached()
        camera.frameHandler?(try sample(), .now)
        #expect(previewCalls == 1)
    }

    @Test func onlyReadyStartsWorkAndEvenMatchingEvidenceIsUngraded() async throws {
        let probe = RehearsalProbe()
        prepare(probe.factory)
        let receive = try #require(camera.motionFrame)
        let ready = try #require(camera.onReady)
        receive(try sample(1), false, 90)
        #expect(!motion.busy)
        #expect(probe.loads == 0)
        #expect(motion.evidence == .unavailable)
        ready()
        #expect(camera.onReady == nil)
        ready()
        try await until { !motion.busy }
        #expect(probe.loads == 1)
        #expect(probe.frames.isEmpty)
        receive(try sample(), true, 90)
        try await until { !motion.busy }
        #expect(probe.frames == [.init(us: 123_000, mirrored: true)])
        #expect(motion.evidence == .uncertain(candidate: .rslHello))
        motion.cancel()
        motion.cancel()
        expectDetached()
        receive(try sample(150), false, 90)
        ready()
        #expect(!motion.busy)
        #expect(probe.loads == 1)
        #expect(probe.frames.count == 1)
    }

    @Test func stopDuringStartupLoadsOnlyTheLastReadyReplacement() async throws {
        let old = RehearsalProbe(hold: .load)
        let skipped = RehearsalProbe()
        let latest = RehearsalProbe(label: "900")
        defer { old.release() }
        prepare(old.factory)
        let oldReady = try #require(camera.onReady)
        let oldReceive = try #require(camera.motionFrame)
        let oldStop = try #require(camera.motionStopped)
        oldReady()
        try await until { old.loads == 1 }
        oldReceive(try sample(), true, 90)
        camera.stop()
        expectDetached()
        #expect(motion.busy)
        prepare(skipped.factory)
        camera.onReady?()
        camera.stop()
        prepare(latest.factory)
        let ready = try #require(camera.onReady)
        ready()
        oldReady()
        oldStop()
        #expect(motion.busy)
        #expect(latest.loads == 0)
        old.release()
        try await until { !motion.busy }
        #expect(old.loads == 1)
        #expect(old.frames.isEmpty)
        #expect(skipped.loads == 0)
        #expect(latest.loads == 1)
        oldReceive(try sample(5), true, 90)
        oldStop()
        #expect(!motion.busy)
        let receive = try #require(camera.motionFrame)
        receive(try sample(6), false, 90)
        try await until { !motion.busy }
        #expect(latest.frames == [.init(us: 6_000, mirrored: false)])
        #expect(motion.evidence == .uncertain(candidate: .rslYes))
    }

    @Test func occupiedSlotDropsBurstsAndStalePredictionCannotReachRetry() async throws {
        let old = RehearsalProbe(hold: .prediction)
        let latest = RehearsalProbe(label: nil, hold: .load)
        defer { old.release(); latest.release() }
        try await start(old)
        let receive = try #require(camera.motionFrame)
        receive(try sample(1), false, 90)
        try await until { old.frames.count == 1 }
        for ms in 2...20 { receive(try sample(Int64(ms)), true, 90) }
        #expect(motion.busy)
        camera.stop()
        prepare(latest.factory)
        camera.onReady?()
        #expect(motion.busy)
        #expect(latest.loads == 0)
        old.release()
        try await until { latest.loads == 1 }
        #expect(motion.evidence == .unavailable)
        #expect(old.frames == [.init(us: 1_000, mirrored: false)])
        let current = try #require(camera.motionFrame)
        current(try sample(21), true, 90)
        latest.release()
        try await until { !motion.busy }
        receive(try sample(22), true, 90)
        current(try sample(23), false, 90)
        try await until { !motion.busy }
        #expect(latest.frames == [.init(us: 23_000, mirrored: false)])
        #expect(motion.evidence == .uncertain(candidate: nil))
    }

    @Test func reopeningAnotherCoverSharesWorkAndIgnoresTheOldOwner() async throws {
        let old = RehearsalProbe(hold: .prediction)
        defer { old.release() }
        try await start(old)
        camera.motionFrame?(try sample(), false, 90)
        try await until { old.frames.count == 1 }
        camera.setActive(false)
        expectDetached()
        let next = CameraFrameProvider(authorization: { .denied })
        let fresh = RehearsalProbe()
        motion.prepare(for: GestureRepository.gesture(for: .rslHello),
                       catalogue: GestureRepository.gestures, camera: next, factory: fresh.factory)
        next.onReady?()
        motion.cancel(for: camera)
        camera.stop()
        #expect(fresh.loads == 0)
        #expect(motion.busy)
        old.release()
        try await until { !motion.busy }
        #expect(fresh.loads == 1)
        #expect(motion.evidence == .uncertain(candidate: nil))
        next.stop()
        #expect(motion.evidence == .unavailable)
    }

    @Test func cancelWhilePredictingDiscardsLateResult() async throws {
        let probe = RehearsalProbe(hold: .prediction)
        defer { probe.release() }
        try await start(probe)
        camera.motionFrame?(try sample(), false, 90)
        try await until { probe.frames.count == 1 }
        motion.cancel()
        expectDetached()
        probe.release()
        try await until { !motion.busy }
        expectDetached()
    }

    @Test func unsupportedOrientationAndNegativeTimeFailBeforePrediction() async throws {
        let probe = RehearsalProbe()
        try await start(probe)
        camera.motionFrame?(try sample(), true, 270)
        expectDetached()
        try await start(probe)
        camera.motionFrame?(try sample(-1), false, 90)
        expectDetached()
        #expect(probe.frames.isEmpty)
    }

    @Test func unknownIdentityAndPredictionFailureDisableMotion() async throws {
        for probe in [RehearsalProbe(label: "999999"), RehearsalProbe(fail: true)] {
            try await start(probe)
            camera.motionFrame?(try sample(), true, 90)
            try await until { !motion.busy }
            #expect(probe.frames.count == 1)
            expectDetached()
        }
    }
}

private enum RehearsalFailure: Error { case synthetic }

// The factory and predictor are synchronous on background executors. A gate
// lets the main actor stop or retry at an observed point in either operation.
private final class RehearsalProbe: Sendable {
    struct Frame: Equatable, Sendable {
        let us: Int64
        let mirrored: Bool
    }
    enum Hold: Sendable { case load, prediction }
    let label: String?
    let hold: Hold?
    let fail: Bool
    private let gate = DispatchSemaphore(value: 0)
    private let starts = Mutex(0)
    private let samples = Mutex<[Frame]>([])

    init(label: String? = "476", hold: Hold? = nil, fail: Bool = false) {
        self.label = label
        self.hold = hold
        self.fail = fail
    }

    var loads: Int { starts.withLock { $0 } }
    var frames: [Frame] { samples.withLock { $0 } }
    func release() { gate.signal() }

    var factory: MotionFactory {
        { [self] in
            starts.withLock { $0 += 1 }
            try waitIfHeld(.load)
            return RehearsalProcessor(probe: self)
        }
    }

    func predict(_ sample: MotionSample) throws -> String? {
        samples.withLock { $0.append(Frame(us: sample.timeUS, mirrored: sample.mirrored)) }
        try waitIfHeld(.prediction)
        if fail { throw RehearsalFailure.synthetic }
        return label
    }

    private func waitIfHeld(_ stage: Hold) throws {
        if hold == stage, gate.wait(timeout: .now() + 10) == .timedOut {
            Issue.record("Test failed to release the motion gate")
            throw RehearsalFailure.synthetic
        }
    }
}

private actor RehearsalProcessor: MotionProcessing {
    let probe: RehearsalProbe
    init(probe: RehearsalProbe) { self.probe = probe }
    func predict(_ frame: MotionSample) throws -> String? { try probe.predict(frame) }
}
