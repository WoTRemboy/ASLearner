import LearningDomain
import QuizGeneration

struct AdaptiveQuizGenerationService: QuizGenerationServiceProtocol {
    let localLLMService: any LocalLLMServiceProtocol

    func generateQuiz(topic: String, gestures: [GestureModel], context: QuizGenerationContext) async -> [QuizQuestion] {
        let prepared = try? await prepare(gestures: gestures, context: context)
        return (prepared ?? []).map { item in
            let question = item.question
            return QuizQuestion(
                id: question.id, type: question.type, prompt: question.prompt, gesture: question.gesture,
                answers: question.answers.shuffled(), hint: question.hint,
                knowledgeArea: question.knowledgeArea, sourceNodeID: question.sourceNodeID
            )
        }
    }

    /// The supplied catalogue is authoritative, even if the saved context contains a removed sign.
    func prepare(gestures: [GestureModel], context: QuizGenerationContext) async throws -> [PreparedQuestion] {
        let types = Set(context.learnedGestures.map(\.type))
        let learned = types.isEmpty ? Array(gestures.prefix(4)) : gestures.filter { types.contains($0.type) }
        // Starter references allow a first quiz but don't qualify as learned material for review.
        let mistakes = types.isEmpty ? context.mistakes.filter { $0.gesture == nil } : context.mistakes
        let provider = LocalDraftProvider(service: localLLMService, learned: learned)
        let generator = QuizGenerator(
            references: learned.map {
                QuizGesture(type: $0.type, name: $0.russianName, executionDescription: $0.executionDescription)
            },
            drafts: provider
        )
        return try await generator.prepare(
            gestures: learned.map(\.type), materials: context.studyMaterials, mistakes: mistakes
        )
    }
}

@MainActor
private struct LocalDraftProvider: DraftProviding {
    let service: any LocalLLMServiceProtocol
    let learned: [GestureModel]

    func draft(for template: QuizQuestion, material: QuizStudyMaterial?) async throws -> QuestionDraft? {
        guard let correct = template.correctAnswer,
              let subject = material?.title ?? learned.first(where: { $0.type == template.gesture })?.russianName
        else { return nil }
        let request = LocalLLMQuizRequest(
            prompt: template.prompt,
            alternatePrompt: QuizGenerator.alternativePrompt(for: template, subject: subject),
            hint: template.hint,
            correctAnswer: correct.title,
            wrongAnswers: template.answers.filter { !$0.isCorrect }.map(\.title)
        )
        return try await service.generateQuizQuestionDraft(for: request)
    }
}
