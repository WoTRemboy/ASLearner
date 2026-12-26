import AVFoundation
import CryptoKit
import LearningDomain

/// The research adapter cannot express an accepted sign, a grade or a reward.
nonisolated enum MotionEvidence: Equatable, Sendable {
    case unavailable
    case uncertain(candidate: GestureType?)
}

/// A read-only reference to a single immutable capture buffer. Never queued behind another frame.
nonisolated struct MotionSample: @unchecked Sendable {
    let image: CVPixelBuffer
    let timeUS: Int64
    let mirrored: Bool
    var reportLandmarks: (@Sendable ([MotionPoint?]?) -> Void)?

    init?(_ sample: CMSampleBuffer, mirrored: Bool, rotation: CGFloat) {
        let pts = CMSampleBufferGetPresentationTimeStamp(sample)
        guard rotation == 90, pts.isNumeric, pts.epoch == 0,
              CMSampleBufferIsValid(sample), CMSampleBufferDataIsReady(sample),
              let image = CMSampleBufferGetImageBuffer(sample) else { return nil }
        let time = CMTimeConvertScale(pts, timescale: 1_000_000, method: .default)
        guard time.isNumeric, time.value >= 0 else { return nil }
        self.image = image
        self.timeUS = time.value
        self.mirrored = mirrored
    }
}

protocol MotionProcessing: Actor {
    func predict(_ frame: MotionSample) throws -> String?
}

typealias MotionFactory = @Sendable () throws -> any MotionProcessing

actor LocalMotionProcessor: MotionProcessing {
    private let vision = MotionVision()
    private var stream = MotionStream()
    private let scorer: MotionScorer

    init(folder: URL) throws {
        scorer = try MotionScorer.load(from: folder)
    }

    func predict(_ frame: MotionSample) throws -> String? {
        let points = try vision.read(frame.image, mirrored: frame.mirrored)
        frame.reportLandmarks?(points)
        return try stream.push(points, timeUS: frame.timeUS) { [scorer] prefix in
            try scorer.score(MotionFeatures.extract(prefix))
        }
    }

    /// A private Debug run requires both a launch argument and an authenticated
    /// local export. A normal run has no motion callback and needs no weights.
    nonisolated static var researchFactory: MotionFactory? {
        #if DEBUG
        guard ProcessInfo.processInfo.arguments.contains("-KAN104MotionStudy") else { return nil }
        return {
            let folder = URL.cachesDirectory.appending(path: "KAN104", directoryHint: .isDirectory)
            return try LocalMotionProcessor(folder: folder)
        }
        #else
        return nil
        #endif
    }
}

/// KAN-103 binds the class order. This separate pin binds each class to the
/// selected Maya take. Editing any reference requires a new reviewed binding.
nonisolated enum MotionCatalogue {
    static let version = "e81505d85daec057bffae79aec4aae13a08ddad6a99936c333b419168d9ce85a"

    static func supports(_ sign: GestureModel, in catalogue: [GestureModel]) -> Bool {
        guard sign.type.isSlovo, sign.id == sign.type.rawValue, sign.clip != nil,
              catalogue.count == 50, catalogue.contains(sign),
              Set(catalogue.map(\.type)).count == catalogue.count else { return false }
        var rows: [String] = []
        for entry in catalogue {
            guard let clip = entry.clip, entry.type.isSlovo, entry.id == entry.type.rawValue else { return false }
            rows.append(entry.id + ":" + clip)
        }
        let bytes = Data(rows.sorted().joined(separator: "\n").utf8)
        return SHA256.hash(data: bytes).map { String(format: "%02x", $0) }.joined() == version
    }

    static func evidence(for label: String?) -> MotionEvidence {
        guard let label else { return .uncertain(candidate: nil) }
        guard let sign = GestureType(rawValue: "slovo-" + label), sign.isSlovo else { return .unavailable }
        return .uncertain(candidate: sign)
    }
}

/// One slot covers model startup and inference, including across rapid restarts.
/// A replacement session waits only for that slot. Preview and Stop never wait.
@MainActor
final class RehearsalMotion {
    // A quick dismissal can leave a synchronous Vision/Core ML call running.
    // All rehearsal covers share the slot, even during a close and reopen.
    static let shared = RehearsalMotion()

    private var awaitingReady = false
    private weak var camera: CameraFrameProvider?
    private var session: UUID?
    private var pending: MotionFactory?
    private var processor: (any MotionProcessing)?
    private(set) var busy = false
    private(set) var evidence: MotionEvidence = .unavailable

    func prepare(for sign: GestureModel, catalogue: [GestureModel],
                 camera: CameraFrameProvider, factory: MotionFactory?) {
        cancel()
        guard let factory, MotionCatalogue.supports(sign, in: catalogue) else { return }
        let id = UUID()
        session = id
        awaitingReady = true
        self.camera = camera
        camera.onReady = { [weak self] in
            guard let self, self.session == id, self.awaitingReady,
                  self.camera?.isActive == true else { return }
            self.awaitingReady = false
            self.camera?.onReady = nil
            self.pending = factory
            self.loadIfReady()
        }
        camera.motionFrame = { [weak self] sample, mirrored, rotation in
            guard let self, self.session == id, self.camera?.isActive == true,
                  !self.busy, let processor = self.processor else { return }
            guard var frame = MotionSample(sample, mirrored: mirrored, rotation: rotation) else {
                self.cancel()
                return
            }
            frame.reportLandmarks = self.camera?.landmarks.reporter(for: frame)
            self.busy = true
            Task { [weak self] in
                guard self?.session == id else { self?.finishWork(); return }
                let result: MotionEvidence
                do {
                    result = MotionCatalogue.evidence(for: try await processor.predict(frame))
                } catch {
                    result = .unavailable
                }
                guard let self else { return }
                defer { self.finishWork() }
                guard self.session == id, self.camera?.isActive == true else { return }
                if result == .unavailable { self.cancel() }
                else { self.evidence = result }
            }
        }
        camera.motionStopped = { [weak self] in
            if self?.session == id { self?.cancel() }
        }
    }

    func cancel(for owner: CameraFrameProvider) {
        guard camera === owner else { return }
        cancel()
    }

    func cancel() {
        session = nil
        awaitingReady = false
        camera?.motionFrame = nil
        camera?.motionStopped = nil
        camera?.onReady = nil
        camera = nil
        pending = nil
        processor = nil
        evidence = .unavailable
    }

    private func finishWork() {
        busy = false
        loadIfReady()
    }

    private func loadIfReady() {
        guard !busy, let id = session, let factory = pending else { return }
        pending = nil
        busy = true
        let load = Task.detached(priority: .userInitiated) { try? factory() }
        Task { [weak self] in
            let loaded = await load.value
            guard let self else { return }
            defer { self.finishWork() }
            guard self.session == id else { return }
            guard let loaded, self.camera?.isActive == true else { self.cancel(); return }
            self.processor = loaded
            self.evidence = .uncertain(candidate: nil)
        }
    }
}
