import Foundation
import LearningDomain
import QuizGeneration
import Testing

struct QuizGenerationTests {
    private let now = Date(timeIntervalSince1970: 1_800_000_000)
    private let yes = QuizGesture(
        type: .yes, name: "Да", executionDescription: "Сожмите кулак и слегка качните им вверх-вниз."
    )
    private let material = QuizStudyMaterial(
        id: "lighting", title: "Свет", summary: "Держите ладонь на свету.",
        keyFacts: ["Осветите руку спереди."], area: .cameraFraming
    )

    private func generate(
        _ provider: Fixture, materials: [QuizStudyMaterial] = [], mistakes: [QuizMistakeRecord] = []
    ) async throws -> [QuizQuestion] {
        let service: any QuestionProviding = QuizGenerator(
            references: [yes], drafts: provider, now: { [now] in now }
        )
        return try await service.questions(
            for: StepID(rawValue: "quiz"), gestures: [.yes], materials: materials, mistakes: mistakes
        )
    }

    @Test func acceptsGroundedWordingAndRetainsMaterialProvenance() async throws {
        let questions = try await generate(.valid, materials: [material])
        try #require(questions.count == 3)
        let first = questions[0]
        #expect(first.prompt == "Как подготовить свет для камеры?")
        #expect(first.hint == "Вспомните направление света.")
        #expect(first.sourceNodeID == material.id)
        #expect(first.knowledgeArea == material.area)
        #expect(first.correctAnswer?.title == material.keyFacts.first)
        #expect(first.gesture == nil)
        #expect(questions[1].gesture == .yes)
    }

    @Test(arguments: [
        Fixture.malformed, .missingChoices, .contradiction, .duplicateChoices, .fabricatedChoice, .unavailable
    ])
    func rejectsTheWholeDraftAndMatchesMissingDraftFallback(_ input: Fixture) async throws {
        let fallback = try await generate(.missing)
        let actual = try await generate(input)
        try #require(actual.count == 3)
        #expect(actual.map(\.knowledgeArea) == [.gestureExecution, .gestureMeaning, .cameraFraming])
        #expect(actual.map(\.prompt) == fallback.map(\.prompt))
        #expect(actual.map(\.hint) == fallback.map(\.hint))
        #expect(actual.map { $0.answers.map(\.title) } == fallback.map { $0.answers.map(\.title) })
        #expect(actual.map { $0.correctAnswer?.title } == fallback.map { $0.correctAnswer?.title })
        for question in actual {
            #expect(Set(question.answers.map(\.title)).count == 4)
            #expect(question.answers.filter(\.isCorrect).count == 1)
        }
    }

    @Test func repeatedPromptFallsBackWithItsOwnHint() async throws {
        let fallback = try await generate(.missing)
        let questions = try await generate(.repeated)
        try #require(questions.count == 3)
        #expect(questions[0].prompt == "Как выполнить жест «Да»?")
        #expect(Set(questions.map(\.prompt)).count == 3)
        #expect(questions.dropFirst().map(\.prompt) == fallback.dropFirst().map(\.prompt))
        #expect(questions.dropFirst().map(\.hint) == fallback.dropFirst().map(\.hint))
    }

    @Test func aDraftCannotDisplaceALaterTemplate() async throws {
        let fallback = try await generate(.missing)
        let questions = try await generate(.futurePrompt)
        #expect(questions.map(\.prompt) == fallback.map(\.prompt))
        #expect(questions.map(\.hint) == fallback.map(\.hint))
    }

    @Test func onlyEligibleMistakesInfluenceReviewOrder() async throws {
        func mistake(_ gesture: GestureType, area: QuizKnowledgeArea, attempts: Int) -> QuizMistakeRecord {
            QuizMistakeRecord(
                gesture: gesture, knowledgeArea: area, questionPrompt: "Old question",
                selectedAnswerTitle: "Incorrect option", correctAnswerTitle: "Obsolete key",
                sourceNodeID: "earlier", attempts: attempts, lastMistakeDate: now
            )
        }
        let questions = try await generate(.missing, mistakes: [
            mistake(.no, area: .gestureExecution, attempts: 9),
            mistake(.yes, area: .gestureExecution, attempts: 1),
            mistake(.yes, area: .gestureMeaning, attempts: 3)
        ])
        #expect(questions.map(\.knowledgeArea) == [.gestureMeaning, .gestureExecution, .cameraFraming])
        #expect(questions.first?.sourceNodeID == "earlier")
        #expect(questions.allSatisfy { $0.gesture == .yes && $0.correctAnswer?.title != "Obsolete key" })
    }

    @Test func missingReferencesCannotGenerateUnrelatedQuestions() async throws {
        let generator = QuizGenerator(references: [], drafts: Fixture.missing)
        let questions = try await generator.questions(gestures: [.yes], materials: [], mistakes: [])
        #expect(questions.isEmpty)
    }

    @Test func cancellationIsDistinctFromUnavailableDrafts() async {
        await #expect(throws: CancellationError.self) {
            try await generate(.cancelled)
        }
    }

    enum Fixture: DraftProviding {
        case valid, malformed, missingChoices, contradiction, duplicateChoices, fabricatedChoice
        case repeated, futurePrompt, missing, unavailable, cancelled

        private enum Failure: Error { case unavailable }

        func draft(for template: QuizQuestion, material: QuizStudyMaterial?) async throws -> QuestionDraft? {
            var correct = template.correctAnswer?.title
            var choices = template.answers.filter { !$0.isCorrect }.map(\.title)
            var prompt = "Как выполнить жест «Да»?"
            var hint = "Вспомните движение кулака."
            switch self {
            case .valid:
                guard material?.id == "lighting" else { return nil }
                prompt = "Как подготовить свет для камеры?"
                hint = "Вспомните направление света."
                choices.reverse()
            case .malformed:
                prompt = "  \n "
            case .missingChoices:
                return QuestionDraft(prompt: prompt, correctAnswer: correct, wrongAnswers: nil, hint: hint)
            case .contradiction:
                correct = "Спрятать обе руки за спиной."
            case .duplicateChoices:
                choices[2] = "  " + choices[0].uppercased()
            case .fabricatedChoice:
                choices[1] = "Вариант, которого нет в исходном материале."
            case .repeated:
                if template.type != .chooseGesture {
                    prompt = "  КАК  выполнить жест «Да»? "
                }
            case .futurePrompt:
                guard template.type == .chooseGesture else { return nil }
                prompt = "Что важно для распознавания жеста «Да» камерой?"
            case .missing:
                return nil
            case .unavailable:
                throw Failure.unavailable
            case .cancelled:
                throw CancellationError()
            }
            return QuestionDraft(prompt: prompt, correctAnswer: correct, wrongAnswers: choices, hint: hint)
        }
    }
}
