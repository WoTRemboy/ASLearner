import Foundation
import LearningDomain
import LearningProgress

typealias UserProgressModel = ProgressState
typealias DayStreakUpdate = LearningProgress.DayStreakUpdate

extension ProgressState {
    static let demo = ProgressState()
}

struct AchievementModel: Identifiable, Hashable {
    let id: String
    let title: String
    let description: String
    let symbolName: String
    var isUnlocked: Bool
}

struct GamificationUpdate {
    let updatedProgress: UserProgressModel
    let gainedXP: Int
    let didLevelUp: Bool
    let streakUpdate: DayStreakUpdate?
    let unlockedAchievements: [AchievementModel]
    let message: String
}

nonisolated struct LessonModel: Identifiable, Hashable, Sendable {
    let id: String
    let title: String
    let subtitle: String
    let gestureTypes: [GestureType]
    let estimatedMinutes: Int
    let accentSymbolName: String
}
