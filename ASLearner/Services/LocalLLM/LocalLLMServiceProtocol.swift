import Foundation
import LearningDomain

struct LocalLLMQuizRequest {
    let topic: String
    let quizType: QuizType
    let targetGesture: GestureModel?
    let studyMaterial: QuizStudyMaterial?
    let relatedMistake: QuizMistakeRecord?
    let learnedGestures: [GestureModel]
    let correctAnswer: String
    let wrongAnswers: [String]
}

protocol LocalLLMServiceProtocol {
    func generateHint(for gesture: GestureType) async -> String
    func generateQuiz(topic: String) async -> String
    func generateQuizQuestionDraft(for request: LocalLLMQuizRequest) async -> QuestionDraft?
}
