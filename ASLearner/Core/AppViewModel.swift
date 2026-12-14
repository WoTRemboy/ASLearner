import LearningFeature
import Foundation
import Combine
import LearningDomain
import LearningProgress

final class AppViewModel: ObservableObject {
    let container: AppContainer
    let learningFlow: LearningFlowViewModel
    private let course: any LearningFlowServiceProtocol
    let gestures: [GestureModel]
    let lessons: [LessonModel]
    private let defaults: UserDefaults

    @Published var hasCompletedOnboarding: Bool {
        didSet {
            defaults.set(hasCompletedOnboarding, forKey: Texts.UserDefaults.skipOnboarding)
        }
    }
    @Published var progress: UserProgressModel
    @Published var latestUpdate: GamificationUpdate?

    init(container: AppContainer = .demo, defaults: UserDefaults = .standard) {
        self.container = container
        self.defaults = defaults
        let course = container.makeCourse()
        self.course = course
        self.learningFlow = LearningFlowViewModel(service: course) { "Раздел \($0)" }
        self.gestures = container.gestures
        self.lessons = GestureRepository.lessons
        self.hasCompletedOnboarding = defaults.bool(forKey: Texts.UserDefaults.skipOnboarding)
        self.progress = .demo
        self.progress.quizMistakes = Self.loadPersistedQuizMistakes(from: defaults)
    }

    var achievements: [AchievementModel] {
        container.gamificationService.allAchievements(progress: progress)
    }

    var completedLessonRatio: Double {
        guard !lessons.isEmpty else { return 0 }
        return Double(progress.completedLessonIDs.count) / Double(lessons.count)
    }

    var averageQuizScore: Double {
        guard !progress.quizScores.isEmpty else { return 0 }
        let total = progress.quizScores.map(\.percentage).reduce(0, +)
        return total / Double(progress.quizScores.count)
    }

    var learningSections: [LearningSection] {
        let sections = learningFlow.sections
        var seen = Set(sections.map(\.id))
        return sections + container.upcomingSections(sections.count).filter { seen.insert($0.id).inserted }
    }

    var completedLearningStepCount: Int {
        let knownIDs = course.modules().flatMap(\.nodes).map(\.id)
        return progress.completedLearningNodeIDs.intersection(knownIDs).count
    }

    func destination(for node: LearningNode) -> LessonDestination {
        let module = course.modules().first { $0.nodes.contains { $0.id == node.id } }
        return container.lessonContent.destination(for: node, moduleTitle: module?.title ?? node.title)
    }

    var quizGenerationContext: QuizGenerationContext {
        let completedNodes = course.modules()
            .flatMap(\.nodes)
            .filter { progress.completedLearningNodeIDs.contains($0.id) }
        let learnedGestureTypes = Set(
            completedNodes.compactMap(\.gestureId) + Array(progress.recognizedGestures)
        )
        let learnedGestures = gestures.filter { learnedGestureTypes.contains($0.type) }
        let studyMaterials = completedNodes
            .filter { $0.type == .theoreticalLesson }
            .compactMap { container.lessonContent.materials[$0.id] }

        return QuizGenerationContext(
            learnedGestures: learnedGestures,
            studyMaterials: studyMaterials,
            mistakes: progress.quizMistakes,
            completedLearningNodeIDs: progress.completedLearningNodeIDs
        )
    }

    func completeOnboarding() {
        hasCompletedOnboarding = true
    }

    func gesture(for type: GestureType) -> GestureModel {
        gestures.first { $0.type == type } ?? GestureRepository.gesture(for: type)
    }

    @discardableResult
    func applyGestureAward(for gesture: GestureType, lessonID: String?) -> GamificationUpdate {
        let update = container.gamificationService.awardCorrectGesture(gesture, progress: progress, lessonID: lessonID)
        progress = update.updatedProgress
        latestUpdate = update
        presentAchievementToasts(from: update)
        return update
    }

    @discardableResult
    func applyQuizAward(correctAnswers: Int, totalQuestions: Int) -> GamificationUpdate {
        let update = container.gamificationService.awardQuiz(correctAnswers: correctAnswers, totalQuestions: totalQuestions, progress: progress)
        progress = update.updatedProgress
        latestUpdate = update
        presentAchievementToasts(from: update)
        return update
    }

    func recordQuizAttempt(questions: [QuizQuestion], selectedAnswerIDs: [UUID: UUID]) {
        let mistakes = questions.compactMap { question -> QuizMistakeRecord? in
            let selectedAnswer = selectedAnswerIDs[question.id].flatMap { selectedID in
                question.answers.first { $0.id == selectedID }
            }

            guard selectedAnswer?.isCorrect != true else { return nil }

            return QuizMistakeRecord(
                gesture: question.gesture,
                knowledgeArea: question.knowledgeArea,
                questionPrompt: question.prompt,
                selectedAnswerTitle: selectedAnswer?.title ?? "Нет ответа",
                correctAnswerTitle: question.correctAnswer?.title ?? "Верный ответ не найден",
                sourceNodeID: question.sourceNodeID
            )
        }

        mergeQuizMistakes(mistakes)
    }

    func recordQuizAttempt(questions: [QuizQuestion], selectedAnswers: [UUID: QuizAnswer]) {
        let answerIDs = selectedAnswers.mapValues(\.id)
        recordQuizAttempt(questions: questions, selectedAnswerIDs: answerIDs)
    }

    @discardableResult
    func applyLearningNodeAward(_ node: LearningNode) -> GamificationUpdate {
        let update = container.gamificationService.awardLearningNode(node, progress: progress)
        progress = update.updatedProgress
        latestUpdate = update
        presentAchievementToasts(from: update)
        return update
    }

    private func presentAchievementToasts(from update: GamificationUpdate) {
        guard !update.unlockedAchievements.isEmpty else { return }

        for achievement in update.unlockedAchievements {
            AchievementToastCenter.shared.present(achievement: achievement)
        }
    }

    private func mergeQuizMistakes(_ mistakes: [QuizMistakeRecord]) {
        guard !mistakes.isEmpty else { return }

        for mistake in mistakes {
            if let index = progress.quizMistakes.firstIndex(where: { existing in
                existing.gesture == mistake.gesture &&
                existing.knowledgeArea == mistake.knowledgeArea &&
                existing.correctAnswerTitle == mistake.correctAnswerTitle
            }) {
                progress.quizMistakes[index].attempts += 1
                progress.quizMistakes[index].lastMistakeDate = .now
                progress.quizMistakes[index].selectedAnswerTitle = mistake.selectedAnswerTitle
                progress.quizMistakes[index].questionPrompt = mistake.questionPrompt
            } else {
                progress.quizMistakes.append(mistake)
            }
        }

        progress.quizMistakes = Array(
            progress.quizMistakes
                .sorted { $0.priorityScore > $1.priorityScore }
                .prefix(24)
        )
        persistQuizMistakes()
    }

    private func persistQuizMistakes() {
        guard let data = try? JSONEncoder().encode(progress.quizMistakes) else { return }
        defaults.set(data, forKey: Texts.UserDefaults.quizMistakes)
    }

    private static func loadPersistedQuizMistakes(from defaults: UserDefaults) -> [QuizMistakeRecord] {
        guard let data = defaults.data(forKey: Texts.UserDefaults.quizMistakes),
              let mistakes = try? JSONDecoder().decode([QuizMistakeRecord].self, from: data) else {
            return []
        }

        return mistakes
    }
}
