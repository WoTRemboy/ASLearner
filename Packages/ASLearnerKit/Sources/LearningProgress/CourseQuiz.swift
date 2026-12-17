import Foundation
import LearningDomain

/// Metadata for a single graded submission. Camera retries never append another QuizScore.
public struct CourseQuiz: Codable, Hashable, Sendable {
    public struct Check: Codable, Hashable, Sendable {
        public enum Outcome: String, Codable, Sendable { case skipped, accepted }
        public let attemptID: UUID
        public let outcome: Outcome
    }

    public let step: StepID
    public let answerTime: TimeInterval
    public let target: GestureType
    public let requiresMotion: Bool
    public let nominalXP: Int
    public private(set) var checks: [Check] = []

    mutating func append(_ outcome: Check.Outcome, attemptID: UUID) {
        checks.append(Check(attemptID: attemptID, outcome: outcome))
    }
}

extension ProgressState {
    /// Each attempt has equal weight, independent of its number of questions.
    public var meanQuizScore: Double? {
        guard !quizScores.isEmpty else { return nil }
        return quizScores.reduce(0.0) { $0 + $1.percentage } / Double(quizScores.count)
    }

    /// At most one unpaid reward per step. A full retake cannot reopen a completed step.
    public func pendingQuizReward(for step: StepID) -> PendingReward? {
        guard !completedLearningNodeIDs.contains(step.rawValue),
              let score = quizScores.last(where: { $0.course?.step == step && $0.course?.checks.last?.outcome == .skipped }),
              let quiz = score.course else { return nil }
        return .quiz(QuizSubmissionID(step: step, id: score.id), xp: quiz.nominalXP)
    }

    func containsQuizEvent(_ id: UUID) -> Bool {
        quizScores.contains { $0.id == id || $0.course?.checks.contains { $0.attemptID == id } == true }
    }
}
