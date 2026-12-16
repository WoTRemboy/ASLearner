import LearningDomain

struct LocalLLMQuizRequest {
    let prompt: String
    let alternatePrompt: String
    let hint: String
    let correctAnswer: String
    let wrongAnswers: [String]
}

protocol LocalLLMServiceProtocol {
    func generateHint(for gesture: GestureType) async -> String
    func generateQuiz(topic: String) async -> String
    func generateQuizQuestionDraft(for request: LocalLLMQuizRequest) async throws -> QuestionDraft?
}
