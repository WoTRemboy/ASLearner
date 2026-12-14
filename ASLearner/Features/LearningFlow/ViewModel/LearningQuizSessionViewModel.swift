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
            let gestureMaterial = QuizStudyMaterial(
                id: "\(node.id)-gesture-material",
                title: "Жест «\(gesture.russianName)»",
                summary: "Жест «\(gesture.russianName)» нужно выполнять спокойно и держать руку в кадре, чтобы камера уверенно считала движение.",
                keyFacts: [
                    gesture.executionDescription,
                    "Жест «\(gesture.russianName)» используется для значения «\(gesture.russianName)».",
                    "Во время проверки рука должна оставаться в зоне камеры."
                ],
                area: .gestureExecution
            )

            return QuizGenerationContext(
                learnedGestures: [gesture],
                studyMaterials: [gestureMaterial],
                mistakes: relatedMistakes,
                completedLearningNodeIDs: baseContext.completedLearningNodeIDs.union([node.id])
            )
        }

        return baseContext
    }
}
