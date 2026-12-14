import Foundation

/// An opaque course key. Preserve existing identifiers and accept new modules.
public struct StepID: RawRepresentable, Hashable, Codable, Sendable {
    public let rawValue: String

    public init(rawValue: String) {
        self.rawValue = rawValue
    }
}

/// Reuse this key on a camera-only retry. Retaking the questions creates a new key.
public struct QuizSubmissionID: Hashable, Codable, Sendable {
    public let step: StepID
    public let id: UUID

    public init(step: StepID, id: UUID = UUID()) {
        self.step = step
        self.id = id
    }
}

public struct QuizSubmission: Identifiable, Equatable, Sendable {
    public let id: QuizSubmissionID
    public let correct: Int
    public let total: Int
    public let elapsed: TimeInterval

    /// An empty question set has no score. Elapsed time excludes generation.
    public init?(id: QuizSubmissionID, correct: Int, total: Int, elapsed: TimeInterval) {
        guard total > 0, (0...total).contains(correct), elapsed.isFinite, elapsed >= 0 else { return nil }
        self.id = id
        self.correct = correct
        self.total = total
        self.elapsed = elapsed
    }
}

public struct ExerciseAttempt: Identifiable, Equatable, Sendable {
    public enum Origin: Equatable, Sendable {
        case course(StepID)
        case dictionary
        case quiz(QuizSubmissionID)
    }

    public let id: UUID
    public let origin: Origin
    public let target: GestureType
    public let requiredEvidence: EvidenceKind

    public init(id: UUID = UUID(), origin: Origin, target: GestureType, requiredEvidence: EvidenceKind) {
        self.id = id
        self.origin = origin
        self.target = target
        self.requiredEvidence = requiredEvidence
    }
}

public enum EvidenceKind: Sendable {
    case pose
    case motion
}

public struct CameraObservation: Equatable, Sendable {
    public enum Failure: Sendable {
        case denied
        case restricted
        case interrupted
        case unavailable
    }

    /// The candidate comes from the adapter, never from the exercise target.
    public enum Evidence: Equatable, Sendable {
        case unavailable(Failure)
        case noDetection
        case unknownClass(confidence: Double)
        case uncertain(candidate: GestureType?, confidence: Double)
        case detected(GestureType, method: EvidenceKind, confidence: Double)
    }

    public let attemptID: UUID
    public let evidence: Evidence

    public init(attemptID: UUID, evidence: Evidence) {
        self.attemptID = attemptID
        self.evidence = evidence
    }
}

public struct PracticeResult: Equatable, Sendable {
    public enum Decision: Sendable {
        case accepted
        case rejected
    }

    public enum Outcome: Equatable, Sendable {
        case skipped
        case cancelled
        case unassessed
        case assessed(Decision, CameraObservation)
    }

    public let attempt: ExerciseAttempt
    public let outcome: Outcome

    /// The caller owns the confidence threshold. An observation alone never
    /// creates a result. Skip and cancellation carry no recognition credit.
    public init?(attempt: ExerciseAttempt, outcome: Outcome) {
        if case let .assessed(decision, observation) = outcome {
            guard observation.attemptID == attempt.id,
                  case let .detected(candidate, method, confidence) = observation.evidence,
                  (0...1).contains(confidence) else { return nil }
            if decision == .accepted {
                guard candidate == attempt.target, method == attempt.requiredEvidence else { return nil }
            }
        }
        self.attempt = attempt
        self.outcome = outcome
    }
}
