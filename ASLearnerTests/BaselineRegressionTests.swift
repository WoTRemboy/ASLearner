import LearningDomain
import LearningFeature
import Testing
@testable import ASLearner

// A01–A03 reproduce prototype defects. A04 now guards the answer key fixed in KAN-19.
@MainActor
struct BaselineRegressionTests {
    private let awards = GamificationService(progressService: .init())

    // Unlock prerequisites in the real path, keeping each award probe on an isolated profile.
    private func completeThrough(_ id: String) throws -> LearningNode {
        let path = LocalLearningFlowService()
        let module = "basic-gestures"
        for node in path.nodes(in: module).prefix(while: { $0.id != id }) {
            _ = try #require(path.markNodeCompleted(node.id, in: module))
        }
        return try #require(path.markNodeCompleted(id, in: module))
    }

    @Test("A01 · The completion shared by Skip and recognition grants credit without camera evidence")
    func skipPathCreditsPractice() throws {
        // LearningGesturePracticeView sends the same completion after either choice.
        // This exercises its downstream contract only. D2 requires zero XP and no recognition on skip.
        let node = try completeThrough("basic-02-practice-yes")
        let first = awards.awardLearningNode(node, progress: .demo)
        #expect(first.gainedXP == 25)
        #expect(first.updatedProgress.recognizedGestures == [.yes])
        #expect(first.updatedProgress.unlockedAchievementIDs.contains("first-recognition"))

        let replay = awards.awardLearningNode(node, progress: first.updatedProgress)
        #expect(replay.gainedXP == 0)
        #expect(replay.unlockedAchievements.isEmpty)
    }

    @Test("A02 · A 0/3 quiz earns mastery and a 3/3 retake leaves the fabricated 1/1 unchanged")
    func quizCompletionFabricatesPerfectScore() async throws {
        let node = try completeThrough("basic-03-quiz-yes")
        let service = AdaptiveQuizGenerationService(
            localLLMService: LlamaCppLocalLLMService(runtime: UnavailableLlamaCppRuntime())
        )

        func attempt(correct: Bool) async throws -> Int {
            let session = LearningQuizSessionViewModel(node: node)
            await session.generateQuestions(service: service, gestures: GestureRepository.gestures, context: .empty)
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
            return session.correctAnswersCount
        }

        let wrong = try await attempt(correct: false)
        #expect(wrong == 0)
        // The path passes only the completed node to the award service, losing the actual result.
        let first = awards.awardLearningNode(node, progress: .demo)
        #expect(first.gainedXP == 15)
        #expect(first.updatedProgress.quizScores.map(\.correctAnswers) == [1])
        #expect(first.updatedProgress.quizScores.map(\.totalQuestions) == [1])
        #expect(first.updatedProgress.unlockedAchievementIDs.contains("quiz-master"))

        let correct = try await attempt(correct: true)
        #expect(correct == 3)
        let retry = awards.awardLearningNode(node, progress: first.updatedProgress)
        #expect(retry.gainedXP == 0)
        #expect(retry.updatedProgress.quizScores == first.updatedProgress.quizScores)
    }

    @Test("A02 · The ungraded checklist also earns 1/1 and quiz mastery")
    func checkpointFabricatesPerfectScore() throws {
        let node = try completeThrough("basic-10-checkpoint")
        let result = awards.awardLearningNode(node, progress: .demo)
        #expect(result.gainedXP == 40)
        #expect(result.updatedProgress.quizScores.map(\.correctAnswers) == [1])
        #expect(result.updatedProgress.quizScores.map(\.totalQuestions) == [1])
        #expect(result.updatedProgress.unlockedAchievementIDs.contains("quiz-master"))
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

        #expect(GestureRepository.gesture(for: .yes).executionDescription.contains("вверх-вниз"))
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
        let gesture = GestureRepository.gesture(for: .yes)
        func executionQuestion(using runtime: LlamaCppRuntimeProtocol) async throws -> QuizQuestion {
            let generator = AdaptiveQuizGenerationService(localLLMService: LlamaCppLocalLLMService(runtime: runtime))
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
