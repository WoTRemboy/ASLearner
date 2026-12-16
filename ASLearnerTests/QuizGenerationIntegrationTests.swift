import LearningDomain
import LearningFeature
import UIKit
import QuizGeneration
import Testing
@testable import ASLearner

@MainActor
struct QuizGenerationIntegrationTests {
    @Test func allPreparationStepsHaveAnAvailableSymbol() {
        for step in QuizGenerationProgressView.defaultSteps {
            #expect(UIImage(systemName: step.systemImage) != nil)
        }
    }

    @Test func introductoryQuizIgnoresUnrelatedDictionaryHistoryAndNeedsItsPracticeTarget() async throws {
        let node = try #require(LocalLearningFlowService().nodes(in: "basic-gestures").first {
            $0.quizId == "quiz-first-gestures"
        })
        let history = QuizGenerationContext(
            learnedGestures: [GestureRepository.gesture(for: .good)], studyMaterials: [],
            mistakes: [], completedLearningNodeIDs: []
        )
        let service = AdaptiveQuizGenerationService(localLLMService: MockLocalLLMService())
        let session = LearningQuizSessionViewModel(node: node)
        let all = GestureRepository.gestures
        await session.generateQuestions(service: service, gestures: all.filter { $0.type != .hello }, context: history)
        #expect(session.currentPage == .unavailable)
        await session.generateQuestions(service: service, gestures: all, context: history)
        let covered: Set<GestureType> = [.yes, .no, .hello, .thankYou]
        #expect(session.questions.count >= 3)
        #expect(Set(session.questions.compactMap(\.gesture)) == covered)
    }

    private func generate(using runtime: any LlamaCppRuntimeProtocol) async -> [QuizQuestion] {
        let service = AdaptiveQuizGenerationService(localLLMService: LlamaCppLocalLLMService(runtime: runtime))
        return await service.generateQuiz(topic: "Да", gestures: [GestureRepository.gesture(for: .yes)])
    }

    @Test func unavailableRuntimePreservesPrototypeFallback() async throws {
        let questions = await generate(using: UnavailableLlamaCppRuntime())
        try #require(questions.count == 3)
        #expect(questions.map(\.prompt) == [
            "Что лучше всего описывает механику жеста «Да»?",
            "В какой ситуации уместно использовать жест «Да»?",
            "Что важно для распознавания жеста «Да» камерой?"
        ])
        let execution = GestureRepository.gesture(for: .yes).executionDescription
        #expect(questions.map { $0.correctAnswer?.title } == [
            execution,
            "Чтобы подтвердить согласие или ответить утвердительно.",
            "Держать руку в кадре и выполнять движение плавно."
        ])
        #expect(questions.map(\.hint) == [
            "Вспомните форму ладони и направление движения.",
            "Подумайте о коммуникативной задаче жеста.",
            "Камере нужны видимая ладонь, спокойный темп и ровное освещение."
        ])
        for question in questions {
            #expect(question.gesture == .yes)
            #expect(question.hint != execution)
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
        let yes = GestureRepository.gesture(for: .yes)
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

    @Test func runtimeDiagnosticsDistinguishMissingEmptyAndMalformedDrafts() async throws {
        let yes = GestureRepository.gesture(for: .yes)
        let scenarios: [(any LlamaCppRuntimeProtocol, QuizDraftFailure)] = [
            (UnavailableLlamaCppRuntime(), .unavailable),
            (FixedDraftRuntime(response: "   "), .empty),
            (FixedDraftRuntime(response: "{broken"), .malformed)
        ]
        for (runtime, reason) in scenarios {
            let service = AdaptiveQuizGenerationService(localLLMService: LlamaCppLocalLLMService(runtime: runtime))
            let items = try await service.prepare(gestures: [yes], context: .empty)
            #expect(items.count == 3)
            #expect(items.allSatisfy { $0.source == .template(reason) })
        }
    }

    @Test func removedReferenceCannotBeReintroducedBySavedContext() async {
        let yes = GestureRepository.gesture(for: .yes)
        let context = QuizGenerationContext(
            learnedGestures: [yes], studyMaterials: [], mistakes: [], completedLearningNodeIDs: []
        )
        let service = AdaptiveQuizGenerationService(localLLMService: MockLocalLLMService())
        let questions = await service.generateQuiz(topic: "Да", gestures: [], context: context)
        #expect(questions.isEmpty)
    }

    @Test func validRuntimeFixtureReachesThePackageWithoutChangingTheSourceAnswers() async throws {
        let execution = GestureRepository.gesture(for: .yes).executionDescription
        let draft = FixedDraftRuntime(response: """
            {"prompt":"Как выполнить жест «Да»?", "correctAnswer":"\(execution)",
             "wrongAnswers":["Раскрыть ладонь и отвести её от лба наружу.",
                             "Свести два пальца с большим пальцем несколько раз.",
                             "Коснуться подбородка пальцами и отвести руку вперёд."],
             "hint":"Вспомните форму ладони и направление движения."}
            """)
        let questions = await generate(using: draft)
        let first = try #require(questions.first)
        #expect(first.prompt == "Как выполнить жест «Да»?")
        #expect(first.hint == "Вспомните форму ладони и направление движения.")
        #expect(first.correctAnswer?.title == execution)
        #expect(Set(questions.map(\.prompt)).count == 3)
        #expect(questions.dropFirst().allSatisfy { $0.hint != first.hint })
    }
}
