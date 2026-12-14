import LearningDomain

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
