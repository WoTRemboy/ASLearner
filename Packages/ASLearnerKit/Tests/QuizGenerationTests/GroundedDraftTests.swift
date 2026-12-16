import LearningDomain
import QuizGeneration
import Testing

struct GroundedDraftTests {
    private let reference = QuizGesture(
        type: .yes, name: "Да", executionDescription: "Сожмите кулак и слегка качните им вверх-вниз."
    )

    @Test func onlySourceBoundWordingCanReplaceTheTemplate() async throws {
        let baseline = try await prepare(.empty)
        let variants = try await prepare(.variant)
        try #require(variants.count == 3 && baseline.count == 3)
        #expect(variants.allSatisfy { $0.source == .draft })
        #expect(Set(variants.map(\.question.prompt)).count == 3)
        for (candidate, fallback) in zip(variants, baseline) {
            #expect(candidate.question.prompt != fallback.question.prompt)
            #expect(candidate.question.hint == fallback.question.hint)
            #expect(candidate.question.answers.map(\.title) == fallback.question.answers.map(\.title))
            #expect(candidate.question.correctAnswer?.title == fallback.question.correctAnswer?.title)
        }

        let rejected: [(Fixture, QuizDraftFailure)] = [
            (.empty, .empty), (.changedKey, .answerKey), (.extraCorrect, .choices),
            (.wrongHint, .wording), (.negated, .wording), (.repeatedOptions, .choices)
        ]
        for (fixture, expected) in rejected {
            let batch = try await prepare(fixture)
            #expect(batch.map(\.question.prompt) == baseline.map(\.question.prompt))
            #expect(batch.map(\.question.hint) == baseline.map(\.question.hint))
            #expect(batch.map(\.question.answers).map { $0.map(\.title) } ==
                    baseline.map(\.question.answers).map { $0.map(\.title) })
            #expect(batch.allSatisfy { $0.source == .template(expected) })
            #expect(batch.allSatisfy { $0.question.answers.filter(\.isCorrect).count == 1 })
        }
    }

    @Test func partialOrAmbiguousSourceSetsDoNotProduceAQuiz() async throws {
        func topic(_ title: String, facts: [String]) -> QuizStudyMaterial {
            QuizStudyMaterial(id: title, title: title, summary: "Подготовьте камеру.", keyFacts: facts, area: .cameraFraming)
        }
        let facts = [
            topic("Свет", facts: ["Осветите руки."]),
            topic("Фон", facts: ["Выберите спокойный фон."]),
            topic("Темп", facts: ["Двигайтесь плавно.", "Руки можно держать за пределами кадра."])
        ]
        let invalid = QuizGesture(type: .yes, name: "Да", executionDescription: "  ")
        for references in [[reference, reference], [invalid], []] {
            let generator = QuizGenerator(references: references, drafts: Fixture.variant)
            let batch = try await generator.prepare(gestures: [.yes], materials: facts, mistakes: [])
            #expect(batch.isEmpty)
        }
    }

    @Test func timeoutRefillsAndStopsRequestingDrafts() async throws {
        let slow = SlowProvider()
        let generator = QuizGenerator(references: [reference], drafts: slow, draftBudgetNanoseconds: 30_000_000)
        let batch = try await generator.prepare(gestures: [.yes], materials: [], mistakes: [])
        #expect(batch.count == 3)
        #expect(batch.allSatisfy { $0.source == .template(.timeout) })
        #expect(await slow.calls <= 1)
    }

    private func prepare(_ fixture: Fixture) async throws -> [PreparedQuestion] {
        try await QuizGenerator(references: [reference], drafts: fixture)
            .prepare(gestures: [.yes], materials: [], mistakes: [])
    }

    private actor SlowProvider: DraftProviding {
        private(set) var calls = 0

        func draft(for template: QuizQuestion, material: QuizStudyMaterial?) async throws -> QuestionDraft? {
            calls += 1
            try await Task.sleep(nanoseconds: 1_000_000_000)
            return nil
        }
    }

    private enum Fixture: DraftProviding {
        case variant, empty, changedKey, extraCorrect, wrongHint, negated, repeatedOptions

        func draft(for template: QuizQuestion, material: QuizStudyMaterial?) async throws -> QuestionDraft? {
            var prompt = QuizGenerator.alternativePrompt(for: template, subject: "Да")
            var wrong = template.answers.filter { !$0.isCorrect }.map(\.title)
            var answer = template.correctAnswer?.title
            var hint = template.hint
            switch self {
            case .variant: wrong.reverse()
            case .empty: return nil
            case .changedKey: answer = wrong[0]
            case .extraCorrect: wrong[0] = answer ?? ""
            case .wrongHint: hint = "Спрячьте руку за спиной."
            case .negated: prompt = "Что НЕ следует делать?"
            case .repeatedOptions: wrong[0] = wrong[1]
            }
            return QuestionDraft(prompt: prompt, correctAnswer: answer, wrongAnswers: wrong, hint: hint)
        }
    }
}
