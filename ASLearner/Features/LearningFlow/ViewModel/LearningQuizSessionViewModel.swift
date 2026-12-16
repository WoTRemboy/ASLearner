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
            // This route ends with a graded camera attempt. Current Slovo lessons are study-only.
            guard node.type == .quiz, !gestures.contains(where: { $0.type.isSlovo }),
                  gestures.contains(where: { $0.type == (node.gestureId ?? .hello) }) else { return [] }
            let target = gestures.first { $0.type == node.gestureId }
            return await service.generateQuiz(
                topic: node.quizId ?? node.id,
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
