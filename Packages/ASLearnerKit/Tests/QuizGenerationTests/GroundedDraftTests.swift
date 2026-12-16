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

    @Test func rawSlovoRowsCannotBorrowLegacyOrTheoryFallbacks() async throws {
        let pending = GestureType.allCases.filter(\.isSlovo)
        #expect(pending.count == 50)
        let raw = pending.map { QuizGesture(type: $0, name: $0.id, executionDescription: "Draft \($0.id)") }
        let stale = (1...3).map {
            QuizStudyMaterial(id: "old-\($0)", title: "Topic \($0)", summary: "Summary",
                              keyFacts: ["Fact \($0)"], area: .signLanguageBasics)
        }
        let generator = QuizGenerator(references: raw + [reference], drafts: Fixture.variant)
        let batch = try await generator.prepare(gestures: pending + [.yes], materials: stale, mistakes: [])
        #expect(batch.isEmpty)
    }

    @Test func reviewedSlovoQuestionsStayWithinOneLessonAndOneFactPerSign() async throws {
        func item(
            _ type: GestureType, lesson: String = "lesson", variant: String = "Example", duplicates: Bool = false
        ) throws -> QuizGesture {
            let reference = try #require(SignReview.Reference(
                sign: type, source: "Fixture", revision: "r1", meaning: type.id, movement: "Key \(type.id)",
                acceptedVariants: [variant], approval: "Test only", requiredEvidence: nil
            ))
            return QuizGesture(reference: reference, lessonID: lesson, hint: "Hint \(type.id)",
                               distractors: ["A", "B", duplicates ? " b " : "C"])
        }
        func prepare(_ rows: [QuizGesture], using provider: Fixture = .empty) async throws -> [PreparedQuestion] {
            try await QuizGenerator(references: rows, drafts: provider).prepare(
                gestures: [.rslI, .rslYou, .rslBye, .rslName], materials: [], mistakes: []
            )
        }
        let two = try [item(.rslI), item(.rslYou)]
        #expect(try await prepare(two).isEmpty)
        #expect(try await prepare(two + [item(.rslBye, lesson: "different")]).isEmpty)
        #expect(try await prepare(two + [item(.rslBye, duplicates: true)]).isEmpty)
        #expect(try await prepare(two + [item(.rslBye, variant: " a! ")]).isEmpty)
        let rows = try two + [item(.rslBye)]
        let partial = try await prepare(rows + [item(.rslName, variant: " a! ")])
        #expect(partial.map(\.question.gesture) == [.rslI, .rslYou, .rslBye])
        #expect(try await prepare(rows + [item(.rslName, lesson: "different")]).isEmpty)
        let mixed = try await QuizGenerator(references: rows + [reference], drafts: Fixture.empty)
            .prepare(gestures: [.rslI, .rslYou, .rslBye, .yes], materials: [], mistakes: [])
        #expect(mixed.isEmpty)
        let items = try await prepare(rows)
        let drafts = try await prepare(rows, using: .variant)
        #expect(drafts.count == 3 && drafts.allSatisfy { $0.source == .draft })
        #expect(items.map(\.question.correctAnswer?.title) == drafts.map(\.question.correctAnswer?.title))
        #expect(items.map(\.question.hint) == drafts.map(\.question.hint))
        let fabricated = try await prepare(rows, using: .changedKey)
        #expect(fabricated.count == 3 && fabricated.allSatisfy { $0.source == .template(.answerKey) })
        #expect(fabricated.map(\.question.prompt) == items.map(\.question.prompt))
        #expect(items.count == 3)
        #expect(items.map(\.question.gesture) == [.rslI, .rslYou, .rslBye])
        for item in items {
            let sign = try #require(item.question.gesture)
            #expect(item.question.knowledgeArea == .gestureExecution)
            #expect(item.question.correctAnswer?.title == "Key \(sign.id)")
            #expect(item.question.hint == "Hint \(sign.id)")
            #expect(item.question.sourceNodeID == "lesson")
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
            let subject = template.gesture.flatMap { $0.isSlovo ? $0.id : nil } ?? "Да"
            var prompt = QuizGenerator.alternativePrompt(for: template, subject: subject)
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
