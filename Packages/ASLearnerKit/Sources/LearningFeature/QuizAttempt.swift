import Foundation
import LearningDomain

/// Interaction state for a standalone quiz. The host owns generation work, timing and storage.
@MainActor
public final class QuizAttempt {
    public enum Phase: Equatable {
        case idle, preparing, unavailable, answering, submitted
    }

    public struct Prompt: Identifiable {
        public struct ID: Hashable {
            let attempt: UUID
            let question: UUID
        }

        public struct Choice: Identifiable {
            public let id: UUID
            public let title: String
        }

        public struct Feedback {
            public let selectedID: UUID
            public let correctID: UUID
            public let explanation: String
            public var isCorrect: Bool { selectedID == correctID }
        }

        public let id: ID
        public let type: QuizType
        public let text: String
        public let choices: [Choice]
        public let feedback: Feedback?
    }

    public struct Submission {
        public let attemptID: UUID
        public let questions: [QuizQuestion]
        public let selectedAnswerIDs: [UUID: UUID]
    }

    public private(set) var phase: Phase = .idle
    private var attemptID: UUID?
    private var questions: [QuizQuestion] = []
    private var selections: [UUID: UUID] = [:]

    public init() {}

    /// Call synchronously before launching work. Every retry supersedes the old request.
    public func begin() -> UUID {
        let id = UUID()
        attemptID = id
        questions = []
        selections = [:]
        phase = .preparing
        return id
    }

    /// Cancel, exit and background all revoke the captured ID, even for uncooperative providers.
    public func cancel(_ id: UUID) {
        guard id == attemptID else { return }
        attemptID = nil
        questions = []
        selections = [:]
        phase = .idle
    }

    /// Only the first accepted delivery can signal the host to start timing.
    public func receive(_ batch: [QuizQuestion], for id: UUID) -> Bool {
        guard id == attemptID, phase == .preparing else { return false }
        guard !Task.isCancelled else {
            cancel(id)
            return false
        }
        guard LearningQuizSessionViewModel.canPlay(batch) else {
            phase = .unavailable
            return false
        }
        questions = batch
        phase = .answering
        return true
    }

    /// A presenter cannot read the key or hint from an unanswered prompt.
    public var prompts: [Prompt] {
        guard let attemptID else { return [] }
        return questions.map { question in
            let feedback = selections[question.id].flatMap { selected in
                question.correctAnswer.map { correct in
                    Prompt.Feedback(selectedID: selected, correctID: correct.id, explanation: question.hint)
                }
            }
            return Prompt(
                id: Prompt.ID(attempt: attemptID, question: question.id),
                type: question.type,
                text: question.prompt,
                choices: question.answers.map { Prompt.Choice(id: $0.id, title: $0.title) },
                feedback: feedback
            )
        }
    }

    @discardableResult
    public func select(_ answerID: UUID, for prompt: Prompt.ID) -> Bool {
        guard phase == .answering, prompt.attempt == attemptID, selections[prompt.question] == nil,
              let question = questions.first(where: { $0.id == prompt.question }),
              question.answers.contains(where: { $0.id == answerID }) else { return false }
        selections[question.id] = answerID
        return true
    }

    public var canSubmit: Bool {
        phase == .answering && !questions.isEmpty && selections.count == questions.count
    }

    /// The host can retry a failed save with the same payload and stable attempt ID.
    public func submit(_ id: UUID) -> Submission? {
        guard id == attemptID, canSubmit else { return nil }
        phase = .submitted
        return Submission(attemptID: id, questions: questions, selectedAnswerIDs: selections)
    }
}
