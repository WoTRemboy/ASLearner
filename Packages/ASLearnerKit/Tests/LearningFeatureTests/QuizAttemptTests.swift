import Foundation
import LearningDomain
import LearningFeature
import Testing

@MainActor
struct QuizAttemptTests {
    private let batch = (1...3).map { index in
        QuizQuestion(
            type: .theory, prompt: "Question \(index)", gesture: nil,
            answers: [QuizAnswer(title: "A", isCorrect: true), QuizAnswer(title: "B", isCorrect: false)],
            hint: "Explanation \(index)"
        )
    }

    @Test func leavingDuringPreparationRejectsDelayedDelivery() async {
        let quiz = QuizAttempt()
        let first = quiz.begin()
        #expect(quiz.phase == .preparing)
        // This provider ignores cancellation and returns only after the current actor yields.
        let delayed = Task { @MainActor in quiz.receive(batch, for: first) }
        quiz.cancel(first)
        #expect(await delayed.value == false)
        #expect(quiz.phase == .idle)
        #expect(quiz.prompts.isEmpty)
        #expect(quiz.submit(first) == nil)
    }

    @Test func retryRejectsStaleBatchesBeforeAndAfterTheNewResponse() async {
        let quiz = QuizAttempt()
        let first = quiz.begin()
        let delayed = Task { @MainActor in quiz.receive(batch, for: first) }
        let retry = quiz.begin()
        quiz.cancel(first)
        #expect(await delayed.value == false)
        #expect(quiz.phase == .preparing)
        #expect(quiz.receive(batch, for: retry))
        #expect(!quiz.receive([], for: first))
        #expect(!quiz.receive(batch, for: retry))
        #expect(quiz.phase == .answering)
        #expect(quiz.prompts.count == batch.count)
    }

    @Test func cancelledProducerCannotStartTiming() async {
        let quiz = QuizAttempt()
        let id = quiz.begin()
        let work = Task { @MainActor in quiz.receive(batch, for: id) }
        work.cancel()
        #expect(await work.value == false)
        #expect(quiz.phase == .idle)
        #expect(quiz.prompts.isEmpty)
    }

    @Test func shortBatchAllowsOnlyAnExplicitRetry() {
        let quiz = QuizAttempt()
        let id = quiz.begin()
        #expect(!quiz.receive(Array(batch.prefix(2)), for: id))
        #expect(quiz.phase == .unavailable)
        #expect(!quiz.receive(batch, for: id))
        #expect(quiz.submit(id) == nil)
        let retry = quiz.begin()
        #expect(quiz.receive(batch, for: retry))
    }

    @Test func reusedQuestionsRejectStaleTapsAndSubmissions() throws {
        let quiz = QuizAttempt()
        let old = quiz.begin()
        try #require(quiz.receive(batch, for: old))
        let stale = try #require(quiz.prompts.first)
        quiz.select(stale.choices[0].id, for: stale.id)
        quiz.cancel(old)
        #expect(quiz.prompts.isEmpty)
        let retry = quiz.begin()
        try #require(quiz.receive(batch, for: retry))
        #expect(!quiz.select(stale.choices[1].id, for: stale.id))
        #expect(quiz.prompts.allSatisfy { $0.feedback == nil })
        for prompt in quiz.prompts {
            #expect(quiz.select(prompt.choices[0].id, for: prompt.id))
        }
        #expect(quiz.submit(old) == nil)
        #expect(quiz.canSubmit)
        quiz.cancel(retry)
        #expect(quiz.submit(retry) == nil)
    }

    @Test func firstChoiceLocksOnlyItsOwnFeedbackAndCompleteBatchSubmitsOnce() throws {
        let quiz = QuizAttempt()
        let id = quiz.begin()
        try #require(quiz.receive(batch, for: id))
        #expect(quiz.prompts.allSatisfy { $0.feedback == nil })
        #expect(quiz.submit(id) == nil)
        let first = try #require(quiz.prompts.first)
        #expect(!quiz.select(batch[1].answers[0].id, for: first.id))
        #expect(quiz.prompts[0].feedback == nil)
        #expect(quiz.select(first.choices[1].id, for: first.id))
        #expect(!quiz.select(first.choices[0].id, for: first.id))
        let feedback = try #require(quiz.prompts[0].feedback)
        #expect(feedback.selectedID == first.choices[1].id)
        #expect(!feedback.isCorrect)
        #expect(feedback.correctID == first.choices[0].id)
        #expect(feedback.explanation == batch[0].hint)
        #expect(quiz.prompts.dropFirst().allSatisfy { $0.feedback == nil })
        #expect(quiz.submit(id) == nil)
        for prompt in quiz.prompts.dropFirst() {
            #expect(quiz.select(prompt.choices[0].id, for: prompt.id))
        }
        #expect(quiz.prompts[1].feedback?.isCorrect == true)
        let payload = try #require(quiz.submit(id))
        #expect(payload.attemptID == id)
        #expect(payload.questions == batch)
        #expect(payload.selectedAnswerIDs.count == 3)
        #expect(payload.selectedAnswerIDs[batch[0].id] == first.choices[1].id)
        #expect(quiz.phase == .submitted)
        #expect(quiz.submit(id) == nil)
        #expect(!quiz.select(first.choices[0].id, for: first.id))
    }
}
