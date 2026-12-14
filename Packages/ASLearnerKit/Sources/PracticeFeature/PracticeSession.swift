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

    public private(set) var activeAttempt: ExerciseAttempt?
    @Published public private(set) var observation: CameraObservation?
    @Published public private(set) var failure: CameraObservation.Failure?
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
        activeAttempt = attempt
        failure = nil
        return attempt
    }

    /// Keep the last visible feedback when capture ends. Only observations
    /// belonging to a currently active attempt can change the outcome.
    @discardableResult
    public func cancel() -> PracticeResult? {
        guard let attempt = activeAttempt else { return nil }
        activeAttempt = nil
        guard accepted?.attempt.id != attempt.id else { return nil }
        return PracticeResult(attempt: attempt, outcome: .cancelled)
    }

    public func receive(_ event: CameraObservation, onAccepted: (PracticeResult) -> Void) {
        guard let attempt = activeAttempt, attempt.id == event.attemptID else { return }
        if case let .unavailable(reason) = event.evidence {
            activeAttempt = nil
            failure = reason
            return
        }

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
