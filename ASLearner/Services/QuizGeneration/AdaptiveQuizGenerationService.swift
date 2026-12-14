import LearningDomain
import QuizGeneration

struct AdaptiveQuizGenerationService: QuizGenerationServiceProtocol {
    let localLLMService: any LocalLLMServiceProtocol

    func generateQuiz(topic: String, gestures: [GestureModel], context: QuizGenerationContext) async -> [QuizQuestion] {
        let learned = context.learnedGestures.isEmpty ? Array(gestures.prefix(4)) : context.learnedGestures
        // Starter references allow a first quiz but don't qualify as learned material for review.
        let mistakes = context.learnedGestures.isEmpty
            ? context.mistakes.filter { $0.gesture == nil }
            : context.mistakes
        let provider = LocalDraftProvider(service: localLLMService, topic: topic, learned: learned)
        let generator = QuizGenerator(
            references: learned.map {
                QuizGesture(type: $0.type, name: $0.russianName, executionDescription: $0.executionDescription)
            },
            drafts: provider
        )
        let questions = try? await generator.questions(
            gestures: learned.map(\.type), materials: context.studyMaterials, mistakes: mistakes
        )
        // Keep the prototype's randomized presentation separate from deterministic assembly.
        return (questions ?? []).map { question in
            QuizQuestion(
                id: question.id, type: question.type, prompt: question.prompt, gesture: question.gesture,
                answers: question.answers.shuffled(), hint: question.hint,
                knowledgeArea: question.knowledgeArea, sourceNodeID: question.sourceNodeID
            )
        }
    }
}

@MainActor
private struct LocalDraftProvider: DraftProviding {
    let service: any LocalLLMServiceProtocol
    let topic: String
    let learned: [GestureModel]

    func draft(for template: QuizQuestion, material: QuizStudyMaterial?) async throws -> QuestionDraft? {
        guard let correct = template.correctAnswer else { return nil }
        let request = LocalLLMQuizRequest(
            topic: topic,
            quizType: template.type,
            targetGesture: learned.first { $0.type == template.gesture },
            studyMaterial: material,
            relatedMistake: nil,
            learnedGestures: learned,
            correctAnswer: correct.title,
            wrongAnswers: template.answers.filter { !$0.isCorrect }.map(\.title)
        )
        return await service.generateQuizQuestionDraft(for: request)
    }
}
