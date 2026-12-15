import LearningFeature
import Foundation
import LearningDomain
import LearningProgress

@MainActor
protocol RestorableCourse: LearningFlowServiceProtocol {
    func restore(_ snapshot: ProgressSnapshot)
}

final class LocalLearningFlowService: RestorableCourse {
    private let catalogue: [LearningModule]
    private var storedModules: [LearningModule]
    private let progressService: ProgressService

    init(
        modules: [LearningModule] = LocalLearningFlowService.defaultModules,
        progressService: ProgressService = ProgressService()
    ) {
        self.progressService = progressService
        // Projection and completion must use the same sequence as the roadmap.
        self.catalogue = modules.map { module in
            var ordered = module
            ordered.nodes.sort { $0.order < $1.order }
            return ordered
        }
        self.storedModules = catalogue
    }

    /// Project stable IDs onto today's catalogue. A skip unlocks the successor
    /// but stays available for retry and never enters the completed count.
    func restore(_ snapshot: ProgressSnapshot) {
        storedModules = catalogue
        for index in storedModules.indices {
            var nodes = storedModules[index].nodes
            for i in nodes.indices {
                if snapshot.progress.completedLearningNodeIDs.contains(nodes[i].id) {
                    nodes[i].status = .completed
                } else if snapshot.pendingSkips.contains(nodes[i].id) {
                    nodes[i].status = .skipped
                } else {
                    continue
                }
                if nodes.indices.contains(i + 1), nodes[i + 1].status == .locked {
                    nodes[i + 1].status = .available
                }
            }
            storedModules[index].nodes = nodes
        }
    }

    func modules() -> [LearningModule] {
        storedModules
    }

    func nodes(in moduleID: String) -> [LearningNode] {
        module(for: moduleID)?.nodes ?? []
    }

    func currentAvailableNode(in moduleID: String) -> LearningNode? {
        let steps = nodes(in: moduleID)
        return steps.first { $0.status == .available } ?? steps.first { $0.status == .skipped }
    }

    @discardableResult
    func markNodeCompleted(_ nodeID: String, in moduleID: String) -> LearningNode? {
        guard let index = storedModules.firstIndex(where: { $0.id == moduleID }) else { return nil }
        return progressService.complete(StepID(rawValue: nodeID), in: &storedModules[index].nodes)
    }

    func progress(for moduleID: String) -> Double {
        progressService.completionRatio(for: nodes(in: moduleID))
    }

    private func module(for moduleID: String) -> LearningModule? {
        storedModules.first { $0.id == moduleID }
    }
}

extension LocalLearningFlowService {
    nonisolated static let defaultModules: [LearningModule] = [
        LearningModule(
            id: "basic-gestures",
            title: "Базовые жесты",
            description: "Первые слова и простые жесты для начала общения",
            nodes: [
                LearningNode(
                    id: "basic-01-theory-sign-language",
                    title: "Что такое жестовый язык",
                    subtitle: "Короткое введение в визуальное общение",
                    type: .theoreticalLesson,
                    status: .available,
                    order: 1,
                    xpReward: 10,
                    gestureId: nil,
                    quizId: nil
                ),
                LearningNode(
                    id: "basic-02-practice-yes",
                    title: "Жест «Да»",
                    subtitle: "Подтверждение в диалоге",
                    type: .gesturePractice,
                    status: .locked,
                    order: 2,
                    xpReward: 25,
                    gestureId: .yes,
                    quizId: nil
                ),
                LearningNode(
                    id: "basic-03-quiz-yes",
                    title: "Проверь: «Да»",
                    subtitle: "Закрепи первый короткий ответ",
                    type: .quiz,
                    status: .locked,
                    order: 3,
                    xpReward: 15,
                    gestureId: .yes,
                    quizId: "quiz-yes"
                ),
                LearningNode(
                    id: "basic-04-theory-camera",
                    title: "Как правильно держать руки в кадре",
                    subtitle: "Поза, свет и границы кадра",
                    type: .theoreticalLesson,
                    status: .locked,
                    order: 4,
                    xpReward: 10,
                    gestureId: nil,
                    quizId: nil
                ),
                LearningNode(
                    id: "basic-05-practice-no",
                    title: "Жест «Нет»",
                    subtitle: "Отрицание в диалоге",
                    type: .gesturePractice,
                    status: .locked,
                    order: 5,
                    xpReward: 25,
                    gestureId: .no,
                    quizId: nil
                ),
                LearningNode(
                    id: "basic-06-quiz-no",
                    title: "Проверь: «Нет»",
                    subtitle: "Закрепи отрицательный ответ",
                    type: .quiz,
                    status: .locked,
                    order: 6,
                    xpReward: 15,
                    gestureId: .no,
                    quizId: "quiz-no"
                ),
                LearningNode(
                    id: "basic-07-practice-hello",
                    title: "Жест «Привет»",
                    subtitle: "Покажи приветствие перед камерой",
                    type: .gesturePractice,
                    status: .locked,
                    order: 7,
                    xpReward: 25,
                    gestureId: .hello,
                    quizId: nil
                ),
                LearningNode(
                    id: "basic-08-practice-thank-you",
                    title: "Жест «Спасибо»",
                    subtitle: "Отработай благодарность",
                    type: .gesturePractice,
                    status: .locked,
                    order: 8,
                    xpReward: 25,
                    gestureId: .thankYou,
                    quizId: nil
                ),
                LearningNode(
                    id: "basic-09-mini-quiz",
                    title: "Мини-тест: первые жесты",
                    subtitle: "Да, нет, привет и спасибо",
                    type: .quiz,
                    status: .locked,
                    order: 9,
                    xpReward: 20,
                    gestureId: nil,
                    quizId: "quiz-first-gestures"
                ),
                LearningNode(
                    id: "basic-10-checkpoint",
                    title: "Итог модуля",
                    subtitle: "Финальная проверка базовых жестов",
                    type: .checkpoint,
                    status: .locked,
                    order: 10,
                    xpReward: 40,
                    gestureId: nil,
                    quizId: "checkpoint-basic-gestures"
                )
            ]
        )
    ]
}
