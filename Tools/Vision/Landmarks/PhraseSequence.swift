import Foundation

/// One complete observation stream. The caller owns the prompt and attempt identity.
/// This input carries neither a target label nor a recognition decision.
struct PhraseSequence {
    static let schema = "rsl-phrase-2d-v1"
    let samples: [Sample]

    fileprivate init(samples: [Sample]) {
        self.samples = samples
    }
}

/// Use one instance on a serial worker per attempt. Capture its ID when scheduling work.
final class PhraseAttempt {
    enum Failure: Error {
        case stale, closed, tooManySamples, invalidSignals, insufficientEvidence
    }

    // A separate memory bound also covers dense timestamps within Timeline's duration limit.
    static let sampleLimit = 3_600
    let id = UUID()
    private var timeline = Timeline()
    private var closed = false

    func append(_ sample: Sample, for attempt: UUID) throws {
        try checkActive(attempt)
        do {
            guard timeline.samples.count < Self.sampleLimit else { throw Failure.tooManySamples }
            let signals = sample.signals
            guard signals.points.count == 59, signals.mask.count == 59,
                  zip(signals.points, signals.mask).allSatisfy({ point, visible in
                      guard let point else { return !visible }
                      return visible && (0...1).contains(point.x) && (0...1).contains(point.y)
                  }) else { throw Failure.invalidSignals }
            try timeline.append(sample)
        } catch {
            close()
            throw error
        }
    }

    /// Only a confirmed end of input can produce a sequence. Abort failed decodes and interruptions.
    func finish(for attempt: UUID, completed: Bool) throws -> PhraseSequence? {
        try checkActive(attempt)
        defer { close() }
        guard completed else { return nil }

        // Keep masked observations between detections. Two observations are a structural
        // minimum for motion, never sufficient evidence of a correct phrase.
        let observed = timeline.samples.lazy.filter {
            $0.signals.mask.prefix(2 * Signals.hand.count).contains(true)
        }
        guard observed.prefix(2).count == 2 else { throw Failure.insufficientEvidence }
        return PhraseSequence(samples: timeline.samples)
    }

    private func checkActive(_ attempt: UUID) throws {
        guard attempt == id else { throw Failure.stale }
        guard !closed else { throw Failure.closed }
    }

    private func close() {
        closed = true
        timeline = Timeline()
    }
}
