import Foundation
import LearningDomain

nonisolated enum GestureDifficulty: String, CaseIterable, Sendable {
    case beginner = "Начальный"
    case medium = "Средний"
    case advanced = "Сложный"
}

nonisolated struct GestureModel: Identifiable, Hashable, Sendable {
    let id: String
    let type: GestureType
    let englishName: String
    let russianName: String
    let executionDescription: String
    let difficulty: GestureDifficulty
    let category: String
    let symbolName: String
    let clip: String?
}

enum RecognitionStatus: String {
    case recognized
    case lowConfidence
    case notDetected

    var title: String {
        switch self {
        case .recognized:
            "Распознан"
        case .lowConfidence:
            "Низкая уверенность"
        case .notDetected:
            "Не найден"
        }
    }
}

struct GestureRecognitionResult: Identifiable, Equatable {
    let id = UUID()
    let gestureID: String
    let gestureName: String
    let confidence: Double
    let timestamp: Date
    let status: RecognitionStatus
}
