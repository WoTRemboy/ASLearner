import LearningDomain
import LearningFeature
import UIKit
import QuizGeneration
import Testing
@testable import ASLearner

extension AdaptiveQuizGenerationService.Source {
    static var prototype: Self { .legacyFixture(miniQuiz: [.yes, .no, .hello, .thankYou]) }
}

@MainActor
struct QuizGenerationIntegrationTests {
    @Test func allPreparationStepsHaveAnAvailableSymbol() {
        for step in QuizGenerationProgressView.defaultSteps {
            #expect(UIImage(systemName: step.systemImage) != nil)
        }
    }

    @Test func everySlovoLessonStaysUngradedEvenWithRetiredHistory() async throws {
        let service = AdaptiveQuizGenerationService(localLLMService: MockLocalLLMService())
        let archive = PrototypeGestures.gestures
        let oldFacts = Array(PrototypeCourse.content.materials.values)
        let entries = GestureRepository.gestures
        #expect(entries.count == 50)
        let context = QuizGenerationContext(
            learnedGestures: archive + entries, studyMaterials: oldFacts,
            mistakes: [QuizMistakeRecord(
                gesture: .yes, knowledgeArea: .gestureExecution, questionPrompt: "Old",
                selectedAnswerTitle: "A", correctAnswerTitle: "B", sourceNodeID: "basic-03-quiz-yes"
            )], completedLearningNodeIDs: Set(GestureRepository.lessons.map(\.id))
        )
        for lesson in GestureRepository.lessons {
            let local = entries.filter { lesson.gestureTypes.contains($0.type) }
            #expect(local.count == 5)
            for catalogue in [local, entries, archive + entries, archive, []] {
                let batch = try await service.prepare(topic: lesson.id, gestures: catalogue, context: context)
                #expect(batch.isEmpty)
            }
        }
        let node = try #require(PrototypeCourse.modules.flatMap(\.nodes).first { $0.quizId == "quiz-yes" })
        let session = LearningQuizSessionViewModel(node: node)
        await session.generateQuestions(service: service, gestures: entries, context: context)
        #expect(session.currentPage == .unavailable)
        #expect(!session.canMoveForward)
        #expect(!session.didPractice)
        #expect(session.selectedAnswers.isEmpty)
    }

    @Test func syntheticReviewedItemsRequireTheRecordedTakeAndCompletedLesson() async throws {
        typealias Service = AdaptiveQuizGenerationService
        let lesson = try #require(GestureRepository.topics.first)
        let signs = Array(lesson.signs.prefix(3))
        let other = try #require(GestureRepository.topics.last?.signs.first)
        let items = try (signs + [other]).map { sign in
            let reference = try #require(SignReview.Reference(
                sign: sign.type, source: "Synthetic", revision: "r1", meaning: sign.russianName,
                movement: "Key \(sign.id)", acceptedVariants: ["Example"],
                approval: "Test only", requiredEvidence: nil
            ))
            return Service.ReviewedItem(
                reference: reference, clip: try #require(sign.clip), hint: "Hint \(sign.id)",
                distractors: ["A", "B", "C"], quizApproval: "Test only"
            )
        }
        let decisions = items.map { SignReview.Decision.approved($0.reference) }
        let facts = SignReview(decisions: decisions)
        let catalogue = GestureRepository.gestures
        let context = QuizGenerationContext(
            learnedGestures: [other], studyMaterials: Array(PrototypeCourse.content.materials.values),
            mistakes: [], completedLearningNodeIDs: [lesson.lesson.id]
        )
        let runtime = LlamaCppLocalLLMService(runtime: UnavailableLlamaCppRuntime())
        func prepare(
            _ rows: [Service.ReviewedItem], review: SignReview, gestures: [GestureModel],
            history: QuizGenerationContext
        ) async throws -> [PreparedQuestion] {
            let service = Service(localLLMService: runtime, source: .reviewed(review, rows))
            return try await service.prepare(topic: lesson.lesson.id, gestures: gestures, context: history)
        }
        let batch = try await prepare(items, review: facts, gestures: catalogue, history: context)
        #expect(batch.map(\.question.gesture) == signs.map(\.type))
        #expect(batch.allSatisfy { $0.source == .template(.unavailable) })
        #expect(batch.allSatisfy { $0.question.sourceNodeID == lesson.lesson.id })
        #expect(batch.map(\.question.correctAnswer?.title) == signs.map { "Key \($0.id)" })
        let first = try #require(items.first)
        let changedClip = Service.ReviewedItem(
            reference: first.reference, clip: "different", hint: first.hint,
            distractors: first.distractors, quizApproval: first.quizApproval
        )
        let stale = [changedClip] + items.dropFirst()
        let ambiguous = SignReview(decisions: decisions + [.pending(first.reference.sign)])
        let invalid: [([Service.ReviewedItem], SignReview, [GestureModel], QuizGenerationContext)] = [
            (items, facts, catalogue, .empty),
            (items, GestureRepository.review, catalogue, context),
            (items, ambiguous, catalogue, context),
            (items, facts, Array(catalogue.dropFirst()), context),
            (items, facts, catalogue + signs, context),
            (items + [first], facts, catalogue, context),
            (stale, facts, catalogue, context)
        ]
        for (rows, review, gestures, history) in invalid {
            let result = try await prepare(rows, review: review, gestures: gestures, history: history)
            #expect(result.isEmpty)
        }
    }

    @Test func introductoryQuizIgnoresUnrelatedDictionaryHistoryAndNeedsItsPracticeTarget() async throws {
        let node = try #require(PrototypeCourse.modules.flatMap(\.nodes).first {
            $0.quizId == "quiz-first-gestures"
        })
        let history = QuizGenerationContext(
            learnedGestures: [PrototypeGestures.gesture(for: .good)], studyMaterials: [],
            mistakes: [], completedLearningNodeIDs: []
        )
        let service = AdaptiveQuizGenerationService(localLLMService: MockLocalLLMService(), source: .prototype)
        let session = LearningQuizSessionViewModel(node: node)
        let all = PrototypeGestures.gestures
        await session.generateQuestions(service: service, gestures: all.filter { $0.type != .hello }, context: history)
        #expect(session.currentPage == .unavailable)
        await session.generateQuestions(service: service, gestures: all, context: history)
        let covered: Set<GestureType> = [.yes, .no, .hello, .thankYou]
        #expect(session.questions.count >= 3)
        #expect(Set(session.questions.compactMap(\.gesture)) == covered)
    }

    private func generate(using runtime: any LlamaCppRuntimeProtocol) async -> [QuizQuestion] {
        let service = AdaptiveQuizGenerationService(
            localLLMService: LlamaCppLocalLLMService(runtime: runtime), source: .prototype
        )
        return await service.generateQuiz(topic: "Да", gestures: [PrototypeGestures.gesture(for: .yes)])
    }

    @Test func unavailableRuntimePreservesPrototypeFallback() async throws {
        let questions = await generate(using: UnavailableLlamaCppRuntime())
        try #require(questions.count == 3)
        #expect(questions.map(\.prompt) == [
            "Что лучше всего описывает механику жеста «Да»?",
            "В какой ситуации уместно использовать жест «Да»?",
            "Что важно для распознавания жеста «Да» камерой?"
        ])
        let execution = PrototypeGestures.gesture(for: .yes).executionDescription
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
        let service = AdaptiveQuizGenerationService(localLLMService: MockLocalLLMService(), source: .prototype)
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

    @Test func runtimeDiagnosticsDistinguishMissingEmptyAndMalformedDrafts() async throws {
        let yes = PrototypeGestures.gesture(for: .yes)
        let scenarios: [(any LlamaCppRuntimeProtocol, QuizDraftFailure)] = [
            (UnavailableLlamaCppRuntime(), .unavailable),
            (FixedDraftRuntime(response: "   "), .empty),
            (FixedDraftRuntime(response: "{broken"), .malformed)
        ]
        for (runtime, reason) in scenarios {
            let service = AdaptiveQuizGenerationService(
                localLLMService: LlamaCppLocalLLMService(runtime: runtime), source: .prototype
            )
            let items = try await service.prepare(topic: "Да", gestures: [yes], context: .empty)
            #expect(items.count == 3)
            #expect(items.allSatisfy { $0.source == .template(reason) })
        }
    }

    @Test func removedReferenceCannotBeReintroducedBySavedContext() async {
        let yes = PrototypeGestures.gesture(for: .yes)
        let context = QuizGenerationContext(
            learnedGestures: [yes], studyMaterials: [], mistakes: [], completedLearningNodeIDs: []
        )
        let service = AdaptiveQuizGenerationService(localLLMService: MockLocalLLMService(), source: .prototype)
        let questions = await service.generateQuiz(topic: "Да", gestures: [], context: context)
        #expect(questions.isEmpty)
    }

    @Test func validRuntimeFixtureReachesThePackageWithoutChangingTheSourceAnswers() async throws {
        let execution = PrototypeGestures.gesture(for: .yes).executionDescription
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
