import Foundation

/// The adapter owns capture, preview and the lifetime of its frame buffers.
public protocol CameraProviding: Sendable {
    func observations(for attempt: ExerciseAttempt) async -> AsyncStream<CameraObservation>
    func stop(attemptID: UUID) async
}

public protocol QuestionProviding: Sendable {
    func questions(
        for step: StepID,
        gestures: [GestureType],
        materials: [QuizStudyMaterial],
        mistakes: [QuizMistakeRecord]
    ) async throws -> [QuizQuestion]
}

/// A template supplies grounded answers. The generator must validate the draft
/// before replacing any template content. A missing draft permits fallback.
public protocol DraftProviding: Sendable {
    func draft(for template: QuizQuestion, material: QuizStudyMaterial?) async throws -> QuestionDraft?
}

public enum ProgressEvent: Equatable, Sendable {
    case lesson(step: StepID, attemptID: UUID)
    case quiz(QuizSubmission)
    case practice(PracticeResult)
}

public enum PendingReward: Equatable, Sendable {
    case course(StepID, xp: Int)
    case quiz(QuizSubmissionID, xp: Int)
}

public struct ProgressChange: Equatable, Sendable {
    public let completedStep: StepID?
    public let unlockedStep: StepID?
    public let awardedXP: Int
    public let pendingReward: PendingReward?

    public init(
        completedStep: StepID?,
        unlockedStep: StepID?,
        awardedXP: Int,
        pendingReward: PendingReward?
    ) {
        self.completedStep = completedStep
        self.unlockedStep = unlockedStep
        self.awardedXP = awardedXP
        self.pendingReward = pendingReward
    }
}

/// The injected implementation decides eligibility and handles replay by ID.
/// Nominal XP is course data. Only the returned delta represents an award.
public protocol ProgressProviding: Sendable {
    func apply(_ event: ProgressEvent, nominalXP: Int) async throws -> ProgressChange
}
