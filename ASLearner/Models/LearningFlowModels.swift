import Foundation
import LearningDomain
import LearningProgress

typealias LearningNodeStatus = StepStatus

extension StepKind {
    var title: String {
        switch self {
        case .theoreticalLesson:
            "Теория"
        case .gesturePractice:
            "Практика"
        case .quiz:
            "Тест"
        case .checkpoint:
            "Итог"
        }
    }

    var symbolName: String {
        switch self {
        case .theoreticalLesson:
            "book.pages.fill"
        case .gesturePractice:
            "hand.raised.fill"
        case .quiz:
            "checklist.checked"
        case .checkpoint:
            "flag.checkered"
        }
    }
}

nonisolated struct LearningNode: CourseStep, Hashable {
    let id: String
    let title: String
    let subtitle: String
    let type: StepKind
    var status: LearningNodeStatus
    let order: Int
    let xpReward: Int
    let gestureId: GestureType?
    let quizId: String?
}

struct LearningModule: Identifiable, Hashable {
    let id: String
    let title: String
    let description: String
    var nodes: [LearningNode]
}

struct LearningSection: Identifiable, Hashable {
    let id: String
    let title: String
    let subtitle: String
    let progress: Double
    let completedCount: Int
    let totalCount: Int
    let isLocked: Bool
    let isComingSoon: Bool
}
