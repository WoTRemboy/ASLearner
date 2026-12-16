import LearningDomain
import Testing
@testable import ASLearner

@MainActor
struct QuizGenerationIntegrationTests {
    private func generate(using runtime: any LlamaCppRuntimeProtocol) async -> [QuizQuestion] {
        let service = AdaptiveQuizGenerationService(localLLMService: LlamaCppLocalLLMService(runtime: runtime))
        return await service.generateQuiz(topic: "Да", gestures: [PrototypeGestures.gesture(for: .yes)])
    }

    @Test func unavailableRuntimePreservesPrototypeFallback() async throws {
        let questions = await generate(using: UnavailableLlamaCppRuntime())
        try #require(questions.count == 3)
        #expect(questions.map(\.prompt) == [
            "Как нужно выполнить жест «Да», чтобы камера считала его уверенно?",
            "Какая ситуация лучше всего подходит для жеста «Да»?",
            "Что важно учитывать при распознавании жеста «Да»?"
        ])
        let execution = PrototypeGestures.gesture(for: .yes).executionDescription
        #expect(questions.map { $0.correctAnswer?.title } == [
            execution,
            "Чтобы подтвердить согласие или ответить утвердительно.",
            "Держать руку в кадре и выполнять движение плавно."
        ])
        for question in questions {
            #expect(question.gesture == .yes)
            #expect(question.hint == execution)
            #expect(question.answers.filter(\.isCorrect).count == 1)
            #expect(Set(question.answers.map(\.title)).count == 4)
        }
    }

    @Test func aStarterReferenceDoesNotMakeOldMistakesEligibleForReview() async {
        let mistake = QuizMistakeRecord(
            gesture: .yes, knowledgeArea: .gestureMeaning, questionPrompt: "Review",
            selectedAnswerTitle: "A", correctAnswerTitle: "B", sourceNodeID: "previous"
        )
        let service = AdaptiveQuizGenerationService(localLLMService: MockLocalLLMService())
        let yes = PrototypeGestures.gesture(for: .yes)
        func firstQuestion(learned: [GestureModel]) async -> QuizQuestion? {
            let context = QuizGenerationContext(
                learnedGestures: learned, studyMaterials: [], mistakes: [mistake], completedLearningNodeIDs: []
            )
            return await service.generateQuiz(topic: "Да", gestures: [yes], context: context).first
        }
        let starter = await firstQuestion(learned: [])
        let review = await firstQuestion(learned: [yes])
        #expect(starter?.knowledgeArea == .gestureExecution)
        #expect(starter?.sourceNodeID == nil)
        #expect(review?.knowledgeArea == .gestureMeaning)
        #expect(review?.sourceNodeID == "previous")
    }

    @Test func malformedJSONUsesTheSameLocalFallbackAsUnavailableWeights() async {
        let missing = await generate(using: UnavailableLlamaCppRuntime())
        let malformed = await generate(using: FixedDraftRuntime(response: "{broken"))
        #expect(malformed.map(\.prompt) == missing.map(\.prompt))
        #expect(malformed.map(\.hint) == missing.map(\.hint))
        #expect(malformed.map { $0.correctAnswer?.title } == missing.map { $0.correctAnswer?.title })
        #expect(malformed.map { Set($0.answers.map(\.title)) } == missing.map { Set($0.answers.map(\.title)) })
    }

    @Test func validRuntimeFixtureReachesThePackageWithoutChangingTheSourceAnswers() async throws {
        let execution = PrototypeGestures.gesture(for: .yes).executionDescription
        let draft = FixedDraftRuntime(response: """
            {"prompt":"Как выполнить жест «Да»?", "correctAnswer":"\(execution)",
             "wrongAnswers":["Раскрыть ладонь и отвести её от лба наружу.",
                             "Свести два пальца с большим пальцем несколько раз.",
                             "Коснуться подбородка пальцами и отвести руку вперёд."],
             "hint":"Вспомните движение кулака."}
            """)
        let questions = await generate(using: draft)
        let first = try #require(questions.first)
        #expect(first.prompt == "Как выполнить жест «Да»?")
        #expect(first.hint == "Вспомните движение кулака.")
        #expect(first.correctAnswer?.title == execution)
        #expect(Set(questions.map(\.prompt)).count == 3)
        #expect(questions.dropFirst().allSatisfy { $0.hint != first.hint })
    }
}
