import LearningDomain

struct MockQuizGenerationService: QuizGenerationServiceProtocol {
    func generateQuiz(topic: String, gestures: [GestureModel], context: QuizGenerationContext) async -> [QuizQuestion] {
        await AdaptiveQuizGenerationService(localLLMService: MockLocalLLMService())
            .generateQuiz(topic: topic, gestures: gestures, context: context)
    }
}
