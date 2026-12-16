import Foundation
import LearningDomain
import LearningFeature
import Testing
@testable import ASLearner

// A01, A02 and A04 guard fixed regressions. A03 still reproduces a prototype limitation.
@MainActor
struct BaselineRegressionTests {
    private let awards = GamificationService(progressService: .init())

    // Unlock prerequisites in the real path, keeping each award probe on an isolated profile.
    private func completeThrough(_ id: String) throws -> LearningNode {
        let path = LocalLearningFlowService(modules: PrototypeCourse.modules)
        let module = "basic-gestures"
        for node in path.nodes(in: module).prefix(while: { $0.id != id }) {
            _ = try #require(path.markNodeCompleted(node.id, in: module))
        }
        return try #require(path.markNodeCompleted(id, in: module))
    }

    @Test("A01 · Skipping practice earns no credit and an accepted retry pays once")
    func skipAndRetryPractice() throws {
        let fixture = ProgressFixture()
        defer { fixture.cleanUp() }
        let app = fixture.launch()
        app.applyLearningNodeAward(app.learningFlow.nodes[0])
        let node = app.learningFlow.nodes[1]
        let before = app.progress
        app.finishPractice(node, outcome: .skipped(UUID()))
        #expect(app.progress == before)
        let first = try #require(app.finishPractice(node, outcome: fixture.accepted(node, id: UUID())))
        #expect(first.gainedXP == 25)
        #expect(first.updatedProgress.recognizedGestures == [.yes])
        #expect(first.updatedProgress.unlockedAchievementIDs.contains("first-recognition"))
        let replay = try #require(app.finishPractice(node, outcome: fixture.accepted(node, id: UUID())))
        #expect(replay.gainedXP == 0)
        #expect(replay.unlockedAchievements.isEmpty)
    }

    @Test("A02 · Persist actual answers, mistakes and a skipped camera check before retaking")
    func quizHistoryRetainsActualScores() async throws {
        let fixture = ProgressFixture()
        defer { fixture.cleanUp() }
        let app = fixture.launch()
        app.applyLearningNodeAward(app.learningFlow.nodes[0])
        let practice = app.learningFlow.nodes[1]
        app.finishPractice(practice, outcome: try fixture.accepted(practice, id: UUID()))
        let node = app.learningFlow.nodes[2]
        let service = AdaptiveQuizGenerationService(
            localLLMService: LlamaCppLocalLLMService(runtime: UnavailableLlamaCppRuntime()), source: .prototype
        )

        func attempt(correct: Bool) async throws -> LearningQuizSessionViewModel {
            let session = LearningQuizSessionViewModel(node: node)
            await session.generateQuestions(service: service, gestures: PrototypeGestures.gestures, context: .empty)
            try #require(session.questions.count == 3)
            for question in session.questions {
                #expect(!session.canMoveForward)
                let choice = try #require(question.answers.first { $0.isCorrect == correct })
                session.select(choice, for: question)
                session.moveForward()
            }
            #expect(session.currentPage == .practice)
            #expect(!session.canMoveForward)
            session.completePractice()
            session.moveForward()
            #expect(session.isResultPage)
            return session
        }

        let wrong = try await attempt(correct: false)
        #expect(wrong.correctAnswersCount == 0)
        let id = UUID()
        app.finishQuiz(node, submissionID: id, questions: wrong.questions,
                       selectedAnswers: wrong.selectedAnswers, outcome: .skipped(id))
        let restored = fixture.launch()
        #expect(restored.snapshot == app.snapshot)
        #expect(restored.progress.xp == 35)
        #expect(restored.progress.quizScores.map(\.correctAnswers) == [0])
        #expect(restored.progress.quizScores.map(\.totalQuestions) == [3])
        #expect(restored.snapshot.pendingSkips == [node.id])
        #expect(!restored.progress.quizMistakes.isEmpty)
        #expect(!restored.progress.unlockedAchievementIDs.contains("quiz-master"))
        let correct = try await attempt(correct: true)
        #expect(correct.correctAnswersCount == 3)
        let retake = UUID()
        let result = try fixture.accepted(node, id: UUID(), submission: retake)
        let reward = restored.finishQuiz(node, submissionID: retake, questions: correct.questions,
                                         selectedAnswers: correct.selectedAnswers, outcome: result)
        #expect(reward?.gainedXP == 15)
        #expect(restored.progress.quizScores.map(\.correctAnswers) == [0, 3])
        #expect(restored.progress.unlockedAchievementIDs.contains("quiz-master"))
        #expect(restored.snapshot.pendingSkips.isEmpty)
        #expect(fixture.launch().snapshot == restored.snapshot)
    }

    @Test("A02 · A checklist cannot create a quiz score or mastery")
    func checkpointIsNotAQuiz() throws {
        let node = try completeThrough("basic-10-checkpoint")
        let result = awards.awardLearningNode(node, progress: .demo)
        #expect(result.gainedXP == 40)
        #expect(result.updatedProgress.quizScores.isEmpty)
        #expect(!result.updatedProgress.unlockedAchievementIDs.contains("quiz-master"))
    }

    @Test("A03 · A single pose clears the numeric checks for a reference requiring movement")
    func fistMeetsThresholdWithoutMotion() {
        // Synthetic classifier output only. The private panel callback and live camera are outside this probe.
        let config = GestureRecognitionConfiguration.mediaPipeDefault
        func fist(_ confidence: Double, target: GestureType = .yes) -> GestureRecognitionResult {
            GestureRecognitionResultMapper.result(
                label: "Closed_Fist", confidence: confidence, target: target,
                lowConfidenceThreshold: config.lowConfidenceThreshold, recognizedThreshold: config.recognizedThreshold
            )
        }

        #expect(PrototypeGestures.gesture(for: .yes).executionDescription.contains("вверх-вниз"))
        #expect(fist(0.98, target: .no).status == .lowConfidence)
        let below = fist(0.899)
        #expect(below.status == .recognized)
        #expect(below.confidence < config.exerciseCompletionThreshold)
        let boundary = fist(0.90)
        #expect(boundary.status == .recognized)
        #expect(boundary.confidence >= config.exerciseCompletionThreshold)
    }

    @Test("A04 · A synthetic draft cannot replace the source key or repeat a distractor")
    func draftPreservesAnswerKey() async throws {
        let gesture = PrototypeGestures.gesture(for: .yes)
        func executionQuestion(using runtime: LlamaCppRuntimeProtocol) async throws -> QuizQuestion {
            let generator = AdaptiveQuizGenerationService(
                localLLMService: LlamaCppLocalLLMService(runtime: runtime), source: .prototype
            )
            let questions = await generator.generateQuiz(topic: "Да", gestures: [gesture], context: .empty)
            return try #require(questions.first { $0.type == .chooseGesture })
        }

        let fallback = try await executionQuestion(using: UnavailableLlamaCppRuntime())
        #expect(fallback.correctAnswer?.title == gesture.executionDescription)
        #expect(Set(fallback.answers.map(\.title)).count == 4)

        let falseKey = "Спрятать обе руки за спиной."
        let distractor = "Раскрыть ладонь и отвести её от лба наружу."
        let draft = FixedDraftRuntime(response: """
            {"prompt":"Как нужно выполнить жест «Да»?", "correctAnswer":"\(falseKey)",
             "wrongAnswers":["\(distractor)"], "hint":"Вспомните движение руки."}
            """)
        let generated = try await executionQuestion(using: draft)
        #expect(generated.correctAnswer?.title == gesture.executionDescription)
        #expect(generated.answers.filter(\.isCorrect).count == 1)
        #expect(Set(generated.answers.map(\.title)) == Set(fallback.answers.map(\.title)))
        #expect(generated.answers.count == 4)
        #expect(generated.answers.filter { $0.title == distractor }.count == 1)
    }
}

struct FixedDraftRuntime: LlamaCppRuntimeProtocol {
    let response: String

    nonisolated func complete(prompt: String, options: LlamaCppGenerationOptions) async throws -> String {
        response
    }
}
