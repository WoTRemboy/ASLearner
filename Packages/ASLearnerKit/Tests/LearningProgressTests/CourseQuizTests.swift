import Foundation
import LearningDomain
import LearningProgress
import Testing

struct CourseQuizTests {
    private let step = StepID(rawValue: "quiz")
    private let service = ProgressService { Date(timeIntervalSince1970: 1_800_000_000) }

    private func submit(_ id: QuizSubmissionID, _ correct: Int, of total: Int = 3) throws -> QuizSubmission {
        try #require(QuizSubmission(id: id, correct: correct, total: total, elapsed: 9.25))
    }

    private func record(_ answers: QuizSubmission, in state: ProgressState) throws -> RewardTransition {
        try #require(service.record(answers, target: .yes, evidence: .motion, nominalXP: 25, in: state))
    }

    private func check(
        _ origin: ExerciseAttempt.Origin, id: UUID = UUID(), skip: Bool = false,
        target: GestureType = .yes, method: EvidenceKind = .motion
    ) throws -> PracticeResult {
        let attempt = ExerciseAttempt(id: id, origin: origin, target: target, requiredEvidence: method)
        let observation = CameraObservation(
            attemptID: id, evidence: .detected(target, method: method, confidence: 1)
        )
        return try #require(PracticeResult(attempt: attempt, outcome: skip ? .skipped : .assessed(.accepted, observation)))
    }

    private func reload(_ state: ProgressState) throws -> ProgressState {
        try JSONDecoder().decode(ProgressState.self, from: JSONEncoder().encode(state))
    }

    @Test("P7 and P8 · A camera retry consumes one reward and adds no grade", arguments: [0, 2])
    func retry(correct: Int) throws {
        let key = QuizSubmissionID(step: step)
        let answers = try submit(key, correct)
        let saved = try record(answers, in: ProgressState())
        #expect(saved.gainedXP == 0)
        #expect(saved.progress.quizScores.first?.course?.answerTime == 9.25)
        #expect(saved.progress.pendingQuizReward(for: step) == nil)
        let skip = try check(.quiz(key), skip: true)
        let skipped = try #require(service.record(skip, for: key, activeAttempt: skip.attempt, in: saved.progress))
        let state = try reload(skipped.progress)
        #expect(skipped.gainedXP == 0)
        #expect(state.pendingQuizReward(for: step) == .quiz(key, xp: 25))
        #expect(state.quizScores.map(\.correctAnswers) == [correct])
        #expect(state.quizScores.map(\.totalQuestions) == [3])
        #expect(state.recognizedGestures.isEmpty && state.unlockedAchievementIDs.isEmpty)
        #expect(state.streak == 0 && state.completedLearningNodeIDs.isEmpty)
        let stale = try check(.quiz(key), id: skip.attempt.id)
        #expect(service.record(stale, for: key, activeAttempt: stale.attempt, in: state) == nil)
        #expect(service.record(answers, target: .yes, evidence: .motion, nominalXP: 25, in: state) == nil)

        let success = try check(.quiz(key))
        let credited = try #require(service.record(success, for: key, activeAttempt: success.attempt, in: state))
        let restored = try reload(credited.progress)
        #expect(credited.gainedXP == 25)
        #expect(restored.pendingQuizReward(for: step) == nil)
        #expect(restored.completedLearningNodeIDs == [step.rawValue])
        #expect(restored.quizScores.count == 1)
        #expect(restored.quizScores.first?.course?.checks.map(\.outcome) == [.skipped, .accepted])
        #expect(restored.meanQuizScore == Double(correct) / 3)
        #expect(restored.recognizedGestures == [.yes])
        #expect(restored.streak == 1)
        #expect(service.record(success, for: key, activeAttempt: success.attempt, in: restored) == nil)
        #expect(service.record(skip, for: key, activeAttempt: skip.attempt, in: restored) == nil)
    }

    @Test func cancelledAttemptCannotPayDuringSameSubmissionRetry() throws {
        let key = QuizSubmissionID(step: step)
        let state = try record(submit(key, 2), in: ProgressState()).progress
        let delayed = try check(.quiz(key))
        let cancelled = try #require(PracticeResult(attempt: delayed.attempt, outcome: .cancelled))
        #expect(service.record(cancelled, for: key, activeAttempt: delayed.attempt, in: state) == nil)

        let retry = ExerciseAttempt(origin: .quiz(key), target: .yes, requiredEvidence: .motion)
        #expect(service.record(delayed, for: key, activeAttempt: retry, in: state) == nil)
        let current = try check(.quiz(key), id: retry.id)
        let change = try #require(service.record(current, for: key, activeAttempt: retry, in: state))
        #expect(change.gainedXP == 25)
        #expect(change.progress.quizScores.count == 1)
        #expect(change.progress.quizScores.first?.course?.checks.first?.attemptID == retry.id)
        #expect(service.record(current, for: key, activeAttempt: retry, in: change.progress) == nil)
    }

    @Test func retakesKeepIndependentScoresAndOneStepReward() throws {
        var state = ProgressState()
        #expect(state.meanQuizScore == nil)
        for (index, counts) in [(0, 3), (3, 5), (4, 5), (3, 3)].enumerated() {
            let key = QuizSubmissionID(step: step)
            let graded = try record(submit(key, counts.0, of: counts.1), in: state)
            #expect(graded.newAchievementIDs == (index == 2 ? ["quiz-master"] : []))
            let outcome = try check(.quiz(key), skip: index == 2)
            let result = try #require(service.record(outcome, for: key, activeAttempt: outcome.attempt, in: graded.progress))
            #expect(result.gainedXP == (index == 0 ? 25 : 0))
            state = try reload(result.progress)
            #expect(state.pendingQuizReward(for: step) == nil)
        }
        #expect(state.xp == 25)
        #expect(state.quizScores.map(\.correctAnswers) == [0, 3, 4, 3])
        #expect(state.quizScores.map(\.totalQuestions) == [3, 5, 5, 3])
        #expect(state.meanQuizScore == 0.6)
    }

    @Test func rejectMismatchedAttemptsAndPreserveLegacyHistory() throws {
        let key = QuizSubmissionID(step: step)
        let other = QuizSubmissionID(step: step)
        #expect(QuizSubmission(id: key, correct: 0, total: 0, elapsed: 0) == nil)
        #expect(QuizSubmission(id: key, correct: 4, total: 3, elapsed: 1) == nil)
        #expect(QuizSubmission(id: key, correct: 1, total: 3, elapsed: .infinity) == nil)
        var old = ProgressState()
        old.quizScores.append(QuizScore(date: .now, correctAnswers: 1, totalQuestions: 3))
        let state = try record(submit(key, 2), in: reload(old)).progress
        #expect(state.quizScores.first == old.quizScores.first)
        for result in try [
            check(.course(step)), check(.dictionary), check(.quiz(other)), check(.quiz(key), target: .no),
            check(.quiz(key), method: .pose), check(.quiz(key), id: key.id)
        ] {
            #expect(service.record(result, for: key, activeAttempt: result.attempt, in: state) == nil)
        }
    }
}
