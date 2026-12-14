import Combine
import InformationScreens
import LearningDomain

/// One presentation can contain several camera attempts. A retry retains the
/// origin (including a quiz submission key) but never reuses a capture ID.
@MainActor
public final class PracticeSession: ObservableObject {
    private let origin: ExerciseAttempt.Origin
    private let target: GestureType
    private let requiredEvidence: EvidenceKind
    private let threshold: Double
    private let acceptance = InformationScreenActions<PracticeResult>()

    public enum Phase: Equatable {
        case idle
        case preparing(ExerciseAttempt)
        case scanning(ExerciseAttempt)
        case failed(CameraObservation.Failure)
    }

    @Published public private(set) var phase: Phase = .idle

    public var activeAttempt: ExerciseAttempt? {
        switch phase {
        case let .preparing(attempt), let .scanning(attempt): attempt
        case .idle, .failed: nil
        }
    }

    public var failure: CameraObservation.Failure? {
        guard case let .failed(reason) = phase else { return nil }
        return reason
    }

    @Published public private(set) var observation: CameraObservation?
    @Published public private(set) var accepted: PracticeResult?

    public init(
        origin: ExerciseAttempt.Origin,
        target: GestureType,
        requiredEvidence: EvidenceKind,
        threshold: Double
    ) {
        self.origin = origin
        self.target = target
        self.requiredEvidence = requiredEvidence
        self.threshold = threshold
    }

    @discardableResult
    public func begin() -> ExerciseAttempt {
        let attempt = ExerciseAttempt(origin: origin, target: target, requiredEvidence: requiredEvidence)
        observation = nil
        phase = .preparing(attempt)
        return attempt
    }

    /// Permission alone does not make a camera live. The host reports a
    /// running session for the same attempt that requested it.
    public func cameraReady(for attempt: ExerciseAttempt) {
        guard phase == .preparing(attempt) else { return }
        phase = .scanning(attempt)
    }

    /// Keep the last visible feedback when capture ends. Only observations
    /// belonging to a currently active attempt can change the outcome.
    @discardableResult
    public func cancel() -> PracticeResult? {
        guard let attempt = activeAttempt else { return nil }
        phase = .idle
        guard accepted?.attempt.id != attempt.id else { return nil }
        return PracticeResult(attempt: attempt, outcome: .cancelled)
    }

    public func receive(_ event: CameraObservation, onAccepted: (PracticeResult) -> Void) {
        guard let attempt = activeAttempt, attempt.id == event.attemptID else { return }
        if case let .unavailable(reason) = event.evidence {
            phase = .failed(reason)
            return
        }

        guard case .scanning = phase else { return }
        observation = event
        guard case let .detected(_, _, confidence) = event.evidence,
              confidence >= threshold,
              let result = PracticeResult(attempt: attempt, outcome: .assessed(.accepted, event))
        else { return }

        acceptance.send(result) { result in
            accepted = result
            onAccepted(result)
        }
    }
}
