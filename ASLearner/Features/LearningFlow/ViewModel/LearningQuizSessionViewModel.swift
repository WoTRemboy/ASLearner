import LearningDomain
import LearningFeature
import SwiftUI

extension LearningQuizSessionViewModel {
    func generateQuestions(
        service: QuizGenerationServiceProtocol,
        gestures: [GestureModel],
        context: QuizGenerationContext
    ) async {
        await generateQuestions(stepDelay: .milliseconds(240)) { node in
            // Practice follows the questions. Do not silently restore a missing
            // camera target from the prototype repository.
            guard gestures.contains(where: { $0.type == (node.gestureId ?? .hello) }) else { return [] }
            if node.quizId == "quiz-first-gestures" {
                guard let lesson = GestureRepository.lessons.first(where: { $0.id == "answers-core" }) else { return [] }
                let scope = gestures.filter { lesson.gestureTypes.contains($0.type) }
                let mistakes = context.mistakes.filter { mistake in
                    scope.contains { $0.type == mistake.gesture }
                }
                return await service.generateQuiz(
                    topic: node.title, gestures: scope,
                    context: QuizGenerationContext(
                        learnedGestures: scope, studyMaterials: [], mistakes: mistakes,
                        completedLearningNodeIDs: context.completedLearningNodeIDs
                    )
                )
            }
            let target = gestures.first { $0.type == node.gestureId }
            return await service.generateQuiz(
                topic: node.title,
                gestures: gestures,
                context: quizContext(from: context, target: target)
            )
        }
    }

    func answerTint(_ answer: QuizAnswer, for question: QuizQuestion) -> Color {
        guard let selectedAnswer = selectedAnswers[question.id] else { return .clear }
        guard selectedAnswer.id == answer.id || answer.isCorrect else {
            return Color.gray.opacity(0.18)
        }
        return answer.isCorrect ? LiquidGlassTheme.success.opacity(0.28) : Color.red.opacity(0.28)
    }

    private func quizContext(from baseContext: QuizGenerationContext, target: GestureModel?) -> QuizGenerationContext {
        if let gesture = target {
            let relatedMistakes = baseContext.mistakes.filter { $0.gesture == gesture.type }
            return QuizGenerationContext(
                learnedGestures: [gesture],
                studyMaterials: [],
                mistakes: relatedMistakes,
                completedLearningNodeIDs: baseContext.completedLearningNodeIDs.union([node.id])
            )
        }

        return baseContext
    }
}
