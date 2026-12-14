import Foundation
import LearningDomain
import LearningProgress

struct GamificationService: GamificationServiceProtocol {
    let progressService: ProgressService

    private let achievementTemplates: [AchievementModel] = [
        AchievementModel(id: "first-lesson", title: "Первый урок", description: "Завершите первый шаг обучения.", symbolName: "flag.checkered", isUnlocked: false),
        AchievementModel(id: "first-recognition", title: "Первый жест", description: "Успешно выполните жест перед камерой.", symbolName: "camera.viewfinder", isUnlocked: false),
        AchievementModel(id: "five-gestures", title: "Коллекционер", description: "Распознайте пять разных жестов.", symbolName: "hand.raised.fill", isUnlocked: false),
        AchievementModel(id: "level-two", title: "Новый уровень", description: "Достигните 2 уровня через практику.", symbolName: "arrow.up.circle.fill", isUnlocked: false),
        AchievementModel(id: "quiz-master", title: "Мастер тестов", description: "Наберите не меньше 80% в тесте.", symbolName: "brain.head.profile", isUnlocked: false)
    ]

    func allAchievements(progress: UserProgressModel) -> [AchievementModel] {
        achievementTemplates.map { template in
            var updated = template
            updated.isUnlocked = progress.unlockedAchievementIDs.contains(template.id)
            return updated
        }
    }

    func awardCorrectGesture(_ gesture: GestureType, progress: UserProgressModel, lessonID: String?) -> GamificationUpdate {
        let change = progressService.apply(.gesture(gesture, lessonID: lessonID), to: progress)
        return update(change, message: "Отлично! Жест принят, прогресс обновлён.")
    }

    func awardQuiz(correctAnswers: Int, totalQuestions: Int, progress: UserProgressModel) -> GamificationUpdate {
        let change = progressService.apply(.quiz(correct: correctAnswers, total: totalQuestions), to: progress)
        return update(change, message: "Тест завершён: \(correctAnswers)/\(totalQuestions) верных ответов.")
    }

    func awardLearningNode(_ node: LearningNode, progress: UserProgressModel) -> GamificationUpdate {
        let event = RewardEvent.node(
            StepID(rawValue: node.id), kind: node.type, gesture: node.gestureId, xp: node.xpReward
        )
        let change = progressService.apply(event, to: progress)
        return update(change, message: change.isReplay ? "Шаг уже завершён." : "Шаг завершён, прогресс обновлён.")
    }

    private func update(_ change: RewardTransition, message: String) -> GamificationUpdate {
        let badges = allAchievements(progress: change.progress).filter { change.newAchievementIDs.contains($0.id) }
        return GamificationUpdate(
            updatedProgress: change.progress,
            gainedXP: change.gainedXP,
            didLevelUp: change.didLevelUp,
            streakUpdate: change.streakUpdate,
            unlockedAchievements: badges,
            message: message
        )
    }
}
