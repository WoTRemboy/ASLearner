import Foundation
import LearningDomain
import Testing

private func fixedID(_ suffix: UInt8) -> UUID {
    UUID(uuid: (0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, suffix))
}

struct LearningDomainTests {
    private let step = StepID(rawValue: "basic-03-quiz-yes")

    @Test func observationsCannotSubstituteForAssessment() async throws {
        let attempt = ExerciseAttempt(id: fixedID(1), origin: .dictionary, target: .no, requiredEvidence: .motion)
        let camera = ScriptedCamera(events: [
            .unavailable(.denied), .noDetection, .unknownClass(confidence: 0.98),
            .uncertain(candidate: .no, confidence: 0.4),
            .detected(.yes, method: .motion, confidence: 0.98),
            .detected(.no, method: .pose, confidence: 1),
            .detected(.no, method: .motion, confidence: 1.1)
        ])
        var received: [CameraObservation.Evidence] = []
        for await observation in await camera.observations(for: attempt) {
            received.append(observation.evidence)
            #expect(observation.attemptID == attempt.id)
            #expect(PracticeResult(attempt: attempt, outcome: .assessed(.accepted, observation)) == nil)
        }
        await camera.stop(attemptID: attempt.id)
        #expect(received == camera.events)

        let match = CameraObservation(attemptID: attempt.id, evidence: .detected(.no, method: .motion, confidence: 0.9))
        for decision in [PracticeResult.Decision.rejected, .accepted] {
            let outcome = PracticeResult.Outcome.assessed(decision, match)
            let result = try #require(PracticeResult(attempt: attempt, outcome: outcome))
            #expect(result.outcome == outcome)
            #expect(result.attempt.origin == .dictionary)
        }
    }

    @Test func endingPracticeWithoutAnAssessmentPreservesReason() throws {
        let attempt = ExerciseAttempt(id: fixedID(2), origin: .course(step), target: .yes, requiredEvidence: .pose)
        for outcome in [PracticeResult.Outcome.cancelled, .skipped, .unassessed] {
            let result = try #require(PracticeResult(attempt: attempt, outcome: outcome))
            #expect(result.attempt == attempt)
            #expect(result.outcome == outcome)
        }
    }

    @Test func invalidScoresAndNegativeElapsedTimeHaveNoSubmission() {
        let key = QuizSubmissionID(step: step, id: fixedID(3))
        for (correct, total) in [(0, 0), (0, -1), (-1, 3), (4, 3)] {
            #expect(QuizSubmission(id: key, correct: correct, total: total, elapsed: 0) == nil)
        }
        for elapsed in [-1.0, Double.infinity, Double.nan] {
            #expect(QuizSubmission(id: key, correct: 0, total: 3, elapsed: elapsed) == nil)
        }
    }

    @Test(arguments: [0, 2])
    func retryReusesTheSubmissionAndRetakeCreatesAnother(correct: Int) async throws {
        let key = QuizSubmissionID(step: step, id: fixedID(3))
        let score = try #require(QuizSubmission(id: key, correct: correct, total: 3, elapsed: 8))
        let original = ExerciseAttempt(id: fixedID(4), origin: .quiz(key), target: .yes, requiredEvidence: .motion)
        let retry = ExerciseAttempt(id: fixedID(5), origin: .quiz(key), target: .yes, requiredEvidence: .motion)
        let skipped = try #require(PracticeResult(attempt: original, outcome: .skipped))
        let progress = QuizProgress()
        _ = await progress.apply(.quiz(score), nominalXP: 15)
        _ = await progress.apply(.quiz(score), nominalXP: 15)
        let pending = await progress.apply(.practice(skipped), nominalXP: 15)
        #expect(pending.pendingReward == .quiz(score.id, xp: 15))
        #expect(pending.completedStep == nil)
        #expect(pending.awardedXP == 0)

        let evidence = CameraObservation.Evidence.detected(.yes, method: .motion, confidence: 0.98)
        let stale = CameraObservation(attemptID: original.id, evidence: evidence)
        #expect(PracticeResult(attempt: retry, outcome: .assessed(.accepted, stale)) == nil)
        // An old callback still names the original attempt. Its terminal skip wins.
        let late = try #require(PracticeResult(attempt: original, outcome: .assessed(.accepted, stale)))
        let ignored = await progress.apply(.practice(late), nominalXP: 15)
        #expect(ignored.completedStep == nil && ignored.awardedXP == 0)
        let fresh = CameraObservation(attemptID: retry.id, evidence: evidence)
        let accepted = try #require(PracticeResult(attempt: retry, outcome: .assessed(.accepted, fresh)))
        let paid = await progress.apply(.practice(accepted), nominalXP: 15)
        let replay = await progress.apply(.practice(accepted), nominalXP: 15)
        #expect(paid.completedStep == step)
        #expect(paid.pendingReward == nil)
        #expect(paid.awardedXP == 15)
        #expect(replay.awardedXP == 0)
        let staleSkip = await progress.apply(.practice(skipped), nominalXP: 15)
        #expect(staleSkip.pendingReward == nil && staleSkip.awardedXP == 0)
        let scores = await progress.scores
        #expect(scores == [score])
        #expect(score.correct == correct && score.total == 3 && score.elapsed == 8)

        let secondKey = QuizSubmissionID(step: step, id: fixedID(6))
        let retake = try #require(QuizSubmission(id: secondKey, correct: 3, total: 3, elapsed: 5))
        _ = await progress.apply(.quiz(retake), nominalXP: 15)
        let history = await progress.scores
        #expect(history.map(\.id) == [key, secondKey])
    }

    @Test func missingDraftKeepsTheTemplateAndItsAnswerIDs() async throws {
        let questions: any QuestionProviding = FixedQuestions(drafts: FixedDraft(value: nil))
        let result = try await questions.questions(for: step, gestures: [.yes], materials: [], mistakes: [])
        let question = try #require(result.first)
        #expect(question.sourceNodeID == step.rawValue)
        #expect(question.gesture == .yes)
        #expect(question.prompt == "Choose the translation")
        #expect(question.correctAnswer?.id == fixedID(8))
        #expect(question.answers.map(\.id) == [fixedID(8), fixedID(9)])
    }

    @Test func aDraftCanSupplyWordingWithoutReplacingTheAnswerKey() async throws {
        let draft = QuestionDraft(prompt: "New wording", correctAnswer: "No", wrongAnswers: ["Yes"], hint: "Try again")
        let provider = FixedQuestions(drafts: FixedDraft(value: draft))
        let questions = try await provider.questions(for: step, gestures: [.yes], materials: [], mistakes: [])
        let question = try #require(questions.first)
        #expect(question.prompt == draft.prompt)
        #expect(question.correctAnswer?.title == "Yes")
        #expect(question.id == fixedID(7))
    }

    @Test func legacyMistakesRetainRawValuesDatesAndMissingOptionals() throws {
        let data = Data("""
        [
          {"id":"00000000-0000-0000-0000-000000000001","gesture":"thankYou",
           "knowledgeArea":"gestureExecution","questionPrompt":"Movement","selectedAnswerTitle":"A",
           "correctAnswerTitle":"B","sourceNodeID":"basic-08-practice-thank-you","attempts":2,"lastMistakeDate":123.5},
          {"id":"00000000-0000-0000-0000-000000000002","knowledgeArea":"signLanguageBasics",
           "questionPrompt":"Theory","selectedAnswerTitle":"B","correctAnswerTitle":"A","attempts":1,"lastMistakeDate":0}
        ]
        """.utf8)
        let records = try JSONDecoder().decode([QuizMistakeRecord].self, from: data)
        try #require(records.count == 2)
        #expect(records[0].id == fixedID(1))
        #expect(records[0].gesture == .thankYou)
        #expect(records[0].knowledgeArea == .gestureExecution)
        #expect(records[0].sourceNodeID == "basic-08-practice-thank-you")
        #expect(records[0].lastMistakeDate == Date(timeIntervalSinceReferenceDate: 123.5))
        #expect(records[1].gesture == nil && records[1].sourceNodeID == nil)
        let encoded = try JSONEncoder().encode(records)
        let legacy = try JSONSerialization.jsonObject(with: data) as? NSArray
        let saved = try JSONSerialization.jsonObject(with: encoded) as? NSArray
        #expect(saved == legacy)
    }
}

private struct ScriptedCamera: CameraProviding {
    let events: [CameraObservation.Evidence]

    func observations(for attempt: ExerciseAttempt) async -> AsyncStream<CameraObservation> {
        AsyncStream { stream in
            for event in events {
                stream.yield(CameraObservation(attemptID: attempt.id, evidence: event))
            }
            stream.finish()
        }
    }

    func stop(attemptID: UUID) async {}
}

// Proposed D6 behaviour for this fixture only.
private actor QuizProgress: ProgressProviding {
    private(set) var scores: [QuizSubmission] = []
    private var finished: Set<UUID> = []
    private var paid: Set<QuizSubmissionID> = []

    func apply(_ event: ProgressEvent, nominalXP: Int) async -> ProgressChange {
        if case let .quiz(score) = event, !scores.contains(where: { $0.id == score.id }) {
            scores.append(score)
        }
        if case let .practice(result) = event, case let .quiz(key) = result.attempt.origin,
           scores.contains(where: { $0.id == key }), finished.insert(result.attempt.id).inserted {
            if result.outcome == .skipped, !paid.contains(key) {
                return ProgressChange(completedStep: nil, unlockedStep: nil, awardedXP: 0,
                                      pendingReward: .quiz(key, xp: nominalXP))
            }
            if case .assessed(.accepted, _) = result.outcome, paid.insert(key).inserted {
                return ProgressChange(completedStep: key.step, unlockedStep: nil,
                                      awardedXP: nominalXP, pendingReward: nil)
            }
        }
        return ProgressChange(completedStep: nil, unlockedStep: nil, awardedXP: 0, pendingReward: nil)
    }
}

private struct FixedDraft: DraftProviding {
    let value: QuestionDraft?

    func draft(for template: QuizQuestion, material: QuizStudyMaterial?) async throws -> QuestionDraft? {
        value
    }
}

private struct FixedQuestions: QuestionProviding {
    let drafts: any DraftProviding

    func questions(for step: StepID, gestures: [GestureType], materials: [QuizStudyMaterial],
                   mistakes: [QuizMistakeRecord]) async throws -> [QuizQuestion] {
        let template = QuizQuestion(
            id: fixedID(7), type: .chooseTranslation, prompt: "Choose the translation", gesture: gestures.first,
            answers: [QuizAnswer(id: fixedID(8), title: "Yes", isCorrect: true),
                      QuizAnswer(id: fixedID(9), title: "No", isCorrect: false)],
            hint: "Repeat the gesture", sourceNodeID: step.rawValue
        )
        guard let draft = try await drafts.draft(for: template, material: materials.first) else {
            return [template]
        }
        return [QuizQuestion(
            id: template.id, type: template.type, prompt: draft.prompt, gesture: template.gesture,
            answers: template.answers, hint: draft.hint, sourceNodeID: template.sourceNodeID
        )]
    }
}
