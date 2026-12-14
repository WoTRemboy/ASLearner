import Foundation
import LearningDomain

/// The app resolves lesson content before asking for questions.
public struct QuizGesture: Sendable {
    let type: GestureType
    let name: String
    let executionDescription: String

    public init(type: GestureType, name: String, executionDescription: String) {
        self.type = type
        self.name = name
        self.executionDescription = executionDescription
    }
}

public struct QuizGenerator: QuestionProviding {
    private let references: [QuizGesture]
    private let drafts: any DraftProviding
    private let now: @Sendable () -> Date

    public init(
        references: [QuizGesture],
        drafts: any DraftProviding,
        now: @escaping @Sendable () -> Date = { Date() }
    ) {
        self.references = references
        self.drafts = drafts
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
        let learned = gestures.compactMap { type in references.first { $0.type == type } }
        let templates = QuestionTemplate.select(
            gestures: learned, materials: materials, mistakes: mistakes, now: now()
        )
        // Reserve even the later templates so a draft cannot take a future fallback prompt.
        let reserved = Set(templates.map { key($0.question.prompt) })
        var used = Set<String>()
        var questions: [QuizQuestion] = []
        for template in templates {
            try Task.checkCancellation()
            let original = template.question
            let draft: QuestionDraft?
            do {
                draft = try await drafts.draft(for: original, material: template.material)
            } catch is CancellationError {
                throw CancellationError()
            } catch {
                draft = nil
            }
            try Task.checkCancellation()
            let question = validated(draft, for: original, reserved: reserved, used: used)
            used.insert(key(question.prompt))
            questions.append(question)
        }
        return questions
    }

    private func validated(
        _ draft: QuestionDraft?,
        for template: QuizQuestion,
        reserved: Set<String>,
        used: Set<String>
    ) -> QuizQuestion {
        guard let draft, let correct = draft.correctAnswer, let wrong = draft.wrongAnswers,
              let approved = template.correctAnswer, key(correct) == key(approved.title) else {
            return template
        }
        let distractors = template.answers.filter { !$0.isCorrect }.map { key($0.title) }
        guard wrong.map(key).sorted() == distractors.sorted() else { return template }

        let prompt = draft.prompt.trimmingCharacters(in: .whitespacesAndNewlines)
        let hint = draft.hint.trimmingCharacters(in: .whitespacesAndNewlines)
        let promptKey = key(prompt)
        guard prompt.count >= 10, hint.count >= 8,
              !promptKey.contains("какой жест соответствует"),
              !promptKey.contains("выберите значение жеста"),
              !used.contains(promptKey),
              promptKey == key(template.prompt) || !reserved.contains(promptKey) else {
            return template
        }
        // Accept wording together. Keep the exact source choices, IDs and answer key.
        return QuizQuestion(
            id: template.id, type: template.type, prompt: prompt, gesture: template.gesture,
            answers: template.answers, hint: hint, knowledgeArea: template.knowledgeArea,
            sourceNodeID: template.sourceNodeID
        )
    }
}

func key(_ value: String) -> String {
    value.lowercased()
        .replacingOccurrences(of: "ё", with: "е")
        .split(whereSeparator: \.isWhitespace)
        .joined(separator: " ")
}
