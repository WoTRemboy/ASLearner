import Foundation
import LearningDomain

extension QuizType {
    var title: String {
        switch self {
        case .chooseTranslation:
            "Перевод"
        case .chooseGesture:
            "Жест"
        case .performGesture:
            "Камера"
        case .theory:
            "Теория"
        }
    }
}

extension QuizKnowledgeArea {
    var title: String {
        switch self {
        case .gestureMeaning:
            "значение жеста"
        case .gestureExecution:
            "выполнение жеста"
        case .cameraFraming:
            "работа с камерой"
        case .signLanguageBasics:
            "основы жестового языка"
        }
    }
}

extension QuizMistakeRecord {
    var priorityScore: Double {
        Double(attempts) + max(0, 1 - Date().timeIntervalSince(lastMistakeDate) / 86_400)
    }
}

struct QuizGenerationContext {
    let learnedGestures: [GestureModel]
    let studyMaterials: [QuizStudyMaterial]
    let mistakes: [QuizMistakeRecord]
    let completedLearningNodeIDs: Set<String>

    static let empty = QuizGenerationContext(
        learnedGestures: [],
        studyMaterials: [],
        mistakes: [],
        completedLearningNodeIDs: []
    )
}

struct QuizScore: Identifiable, Hashable {
    let id = UUID()
    let date: Date
    let correctAnswers: Int
    let totalQuestions: Int

    var percentage: Double {
        guard totalQuestions > 0 else { return 0 }
        return Double(correctAnswers) / Double(totalQuestions)
    }
}
