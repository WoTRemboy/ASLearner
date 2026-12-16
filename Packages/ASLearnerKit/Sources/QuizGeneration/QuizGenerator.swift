import Foundation
import LearningDomain

/// The app resolves lesson content before asking for questions.
public struct QuizGesture: Sendable {
    let type: GestureType
    let name: String
    let executionDescription: String

    struct Execution {
        let lessonID: String
        let hint: String
        let distractors: [String]
    }
    let reviewedExecution: Execution?

    /// Historical fixtures only. A raw label or an observation cue cannot authorise a Slovo question.
    public init(type: GestureType, name: String, executionDescription: String) {
        self.type = type
        self.name = name
        self.executionDescription = executionDescription
        self.reviewedExecution = nil
    }

    /// The host matches the reviewed item to its current recording and lesson before construction.
    public init(reference: SignReview.Reference, lessonID: String, hint: String, distractors: [String]) {
        self.type = reference.sign
        self.name = reference.meaning
        self.executionDescription = reference.movement
        let accepted = Set(reference.acceptedVariants.map(key))
        guard reference.sign.isSlovo, accepted.isDisjoint(with: distractors.map(key)) else {
            self.reviewedExecution = nil
            return
        }
        self.reviewedExecution = Execution(lessonID: lessonID, hint: hint, distractors: distractors)
    }
}

/// Transient evidence only. No prompts, history, runtime messages or learner identifiers.
public enum QuizDraftFailure: Error, Equatable, Sendable {
    case unavailable, timeout, empty, malformed, answerKey, choices, repeatedPrompt, wording
}

public struct PreparedQuestion: Sendable {
    public enum Source: Equatable, Sendable {
        case draft
        case template(QuizDraftFailure)
    }

    public let question: QuizQuestion
    public let source: Source
}

public struct QuizGenerator: QuestionProviding {
    private let references: [QuizGesture]
    private let drafts: any DraftProviding
    private let now: @Sendable () -> Date
    private let draftBudgetNanoseconds: UInt64

    public init(
        references: [QuizGesture],
        drafts: any DraftProviding,
        draftBudgetNanoseconds: UInt64 = 5_000_000_000,
        now: @escaping @Sendable () -> Date = { Date() }
    ) {
        self.references = references
        self.drafts = drafts
        self.draftBudgetNanoseconds = draftBudgetNanoseconds
        self.now = now
    }

    /// The caller scopes eligible inputs to the step. The source of a fact can be an earlier lesson.
    public func questions(
        for _: StepID,
        gestures: [GestureType],
        materials: [QuizStudyMaterial],
        mistakes: [QuizMistakeRecord]
    ) async throws -> [QuizQuestion] {
        try await questions(gestures: gestures, materials: materials, mistakes: mistakes)
    }

    /// Standalone practice has no course step.
    public func questions(
        gestures: [GestureType],
        materials: [QuizStudyMaterial],
        mistakes: [QuizMistakeRecord]
    ) async throws -> [QuizQuestion] {
        try await prepare(gestures: gestures, materials: materials, mistakes: mistakes).map(\.question)
    }

    public func prepare(
        gestures: [GestureType],
        materials: [QuizStudyMaterial],
        mistakes: [QuizMistakeRecord]
    ) async throws -> [PreparedQuestion] {
        try Task.checkCancellation()
        let byType = Dictionary(grouping: references, by: \.type)
        let learned = gestures.compactMap { type -> QuizGesture? in
            guard let matches = byType[type], matches.count == 1, let match = matches.first,
                  !type.isSlovo || match.reviewedExecution != nil else { return nil }
            return match
        }
        let isSlovo = gestures.contains(where: \.isSlovo)
        if isSlovo {
            guard gestures.allSatisfy(\.isSlovo),
                  Set(learned.compactMap { $0.reviewedExecution?.lessonID }).count == 1 else { return [] }
        }
        let templates = QuestionTemplate.select(
            gestures: learned, materials: isSlovo ? [] : materials, mistakes: mistakes, now: now()
        )
        guard templates.count >= 3 else { return [] }

        // Reserve future templates, so a draft cannot displace a fallback prompt.
        let reserved = Set(templates.map { key($0.question.prompt) })
        var used = Set<String>()
        var prepared: [PreparedQuestion] = []
        var bypass: QuizDraftFailure?
        let start = DispatchTime.now().uptimeNanoseconds
        for template in templates {
            try Task.checkCancellation()
            let result: PreparedQuestion
            do {
                if let bypass { throw bypass }
                let elapsed = DispatchTime.now().uptimeNanoseconds - start
                guard elapsed < draftBudgetNanoseconds else { throw QuizDraftFailure.timeout }
                let draft = try await request(template, remaining: draftBudgetNanoseconds - elapsed)
                let question = try validated(draft, for: template, reserved: reserved, used: used)
                result = PreparedQuestion(question: question, source: .draft)
            } catch is CancellationError {
                throw CancellationError()
            } catch {
                let reason = error as? QuizDraftFailure ?? .unavailable
                if reason == .timeout || reason == .unavailable { bypass = reason }
                result = PreparedQuestion(question: template.question, source: .template(reason))
            }
            used.insert(key(result.question.prompt))
            prepared.append(result)
        }
        try Task.checkCancellation()
        return prepared
    }

    // A native call can ignore cancellation. Stop waiting at the quiz deadline and discard late output.
    private func request(_ item: QuestionTemplate, remaining: UInt64) async throws -> QuestionDraft {
        let (stream, completion) = AsyncStream<Result<QuestionDraft?, Error>>.makeStream(
            bufferingPolicy: .bufferingOldest(1)
        )
        let work = Task {
            do {
                let draft = try await drafts.draft(for: item.question, material: item.material)
                completion.yield(.success(draft))
            } catch {
                completion.yield(.failure(error))
            }
        }
        let timer = Task {
            try await Task.sleep(nanoseconds: remaining)
            completion.yield(.failure(QuizDraftFailure.timeout))
        }
        defer {
            completion.finish()
            work.cancel()
            timer.cancel()
        }
        var replies = stream.makeAsyncIterator()
        guard let reply = await replies.next() else { throw CancellationError() }
        try Task.checkCancellation()
        guard let draft = try reply.get() else { throw QuizDraftFailure.empty }
        return draft
    }

    private func validated(
        _ draft: QuestionDraft,
        for template: QuestionTemplate,
        reserved: Set<String>,
        used: Set<String>
    ) throws -> QuizQuestion {
        let original = template.question
        guard let correct = draft.correctAnswer, let wrong = draft.wrongAnswers else {
            throw QuizDraftFailure.malformed
        }
        guard correct == original.correctAnswer?.title else { throw QuizDraftFailure.answerKey }
        let distractors = original.answers.filter { !$0.isCorrect }.map(\.title)
        guard wrong.sorted() == distractors.sorted() else { throw QuizDraftFailure.choices }

        let prompt = key(draft.prompt)
        guard !used.contains(prompt), prompt == key(original.prompt) || !reserved.contains(prompt) else {
            throw QuizDraftFailure.repeatedPrompt
        }
        // Keep the approved hint and choices. Open-ended rephrasing can reverse a question's meaning.
        let alternate = Self.alternativePrompt(for: original, subject: template.subject)
        guard draft.hint == original.hint, draft.prompt == original.prompt || draft.prompt == alternate else {
            throw QuizDraftFailure.wording
        }
        return QuizQuestion(
            id: original.id, type: original.type, prompt: draft.prompt, gesture: original.gesture,
            answers: original.answers, hint: original.hint, knowledgeArea: original.knowledgeArea,
            sourceNodeID: original.sourceNodeID
        )
    }

    public static func alternativePrompt(for question: QuizQuestion, subject: String) -> String {
        guard question.gesture != nil else { return "Что верно по теме «\(subject)»?" }
        switch question.knowledgeArea {
        case .gestureExecution: return "Как выполнить жест «\(subject)»?"
        case .gestureMeaning: return "Когда уместен жест «\(subject)»?"
        case .cameraFraming: return "Как показать жест «\(subject)» перед камерой?"
        case .signLanguageBasics: return question.prompt
        }
    }
}

func key(_ value: String) -> String {
    value.lowercased()
        .replacingOccurrences(of: "ё", with: "е")
        .split(whereSeparator: \.isWhitespace)
        .joined(separator: " ")
        .trimmingCharacters(in: .punctuationCharacters.union(.whitespacesAndNewlines))
}
