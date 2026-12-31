import LearningFeature
import Foundation
import Combine
import LearningDomain
import LearningProgress

final class AppViewModel: ObservableObject {
    private(set) lazy var mayaPractice = MayaPracticeHost(gestures: gestures)

    let container: AppContainer
    let learningFlow: LearningFlowViewModel
    private let course: any RestorableCourse
    let offlineDictionary: OfflineDictionary
    let gestures: [GestureModel]
    let lessons: [LessonModel]
    private let store: ProgressStore
    @Published private(set) var snapshot: ProgressSnapshot
    @Published private(set) var storageFailure: Error?
    @Published private(set) var needsRecovery = false

    func clearSaveError() {
        guard !needsRecovery else { return }
        storageFailure = nil
    }

    func retryLoadingProgress() {
        guard needsRecovery else { return }
        do {
            guard let saved = try store.load() else { return }
            course.restore(saved)
            snapshot = saved
            if let id = saved.moduleID ?? learningFlow.module?.id { learningFlow.selectModule(id) }
            storageFailure = nil
            needsRecovery = false
        } catch {
            storageFailure = error
        }
    }
    @Published var latestUpdate: GamificationUpdate?

    var hasCompletedOnboarding: Bool { snapshot.onboarding }
    var progress: UserProgressModel {
        get {
            var visible = snapshot.progress
            if case .published = container.dictionarySource {
                // Historical prototype detections do not establish reviewed mastery.
                visible.recognizedGestures = []
            }
            return visible
        }
        set { snapshot.progress = newValue }
    }

    init(
        container: AppContainer = .demo,
        defaults: UserDefaults = .standard,
        store: ProgressStore = .local
    ) {
        self.container = container
        self.store = store
        let initial: ProgressSnapshot
        do {
            initial = try store.load() ?? .migrate(defaults)
        } catch {
            initial = ProgressSnapshot()
            needsRecovery = true
            storageFailure = error
        }
        self.snapshot = initial
        // The provisional course is independent of the reviewed dictionary fixture.
        let course: any RestorableCourse
        switch container.dictionarySource {
        case .prototype: course = container.makeCourse()
        case .published: course = LocalLearningFlowService(modules: [])
        }
        course.restore(initial)
        self.course = course
        self.learningFlow = LearningFlowViewModel(service: course) { "Раздел \($0)" }
        // No deployed assessor is validated yet. Never use the prototype camera
        // to validate published entries, even when a report exists for another method.
        let dictionary = OfflineDictionary(gestures: container.gestures, source: container.dictionarySource)
        self.offlineDictionary = dictionary
        self.gestures = dictionary.entries.map(\.gesture)
        switch container.dictionarySource {
        case .prototype: self.lessons = GestureRepository.lessons
        case .published: self.lessons = []
        }
        if let id = initial.moduleID { learningFlow.selectModule(id) }
    }

    var achievements: [AchievementModel] {
        let all = container.gamificationService.allAchievements(progress: progress)
        guard learningFlow.module?.id == IntroductoryCourse.module.id else { return all }
        return all.filter { $0.isUnlocked || $0.id == "first-lesson" || $0.id == "level-two" }
    }

    var completedLessonRatio: Double {
        guard !lessons.isEmpty else { return 0 }
        let current = Set(lessons.map(\.id))
        return Double(progress.completedLessonIDs.intersection(current).count) / Double(lessons.count)
    }

    var averageQuizScore: Double {
        guard !progress.quizScores.isEmpty else { return 0 }
        let total = progress.quizScores.map(\.percentage).reduce(0, +)
        return total / Double(progress.quizScores.count)
    }

    var learningSections: [LearningSection] {
        guard case .prototype = container.dictionarySource else { return [] }
        let sections = learningFlow.sections
        var seen = Set(sections.map(\.id))
        return sections + container.upcomingSections(sections.count).filter { seen.insert($0.id).inserted }
    }

    var completedLearningStepCount: Int {
        let knownIDs = course.modules().flatMap(\.nodes).map(\.id)
        return progress.completedLearningNodeIDs.intersection(knownIDs).count
    }

    func destination(for node: LearningNode) -> LessonDestination? {
        guard let module = learningFlow.module, let step = learningFlow.eligibleNode(id: node.id),
              step.type == node.type, step.gestureId == node.gestureId else { return nil }
        return container.lessonContent.destination(for: step, moduleTitle: module.title)
    }

    var quizGenerationContext: QuizGenerationContext {
        let completedNodes = course.modules()
            .flatMap(\.nodes)
            .filter { progress.completedLearningNodeIDs.contains($0.id) }
        let learnedGestureTypes = Set(
            completedNodes.compactMap(\.gestureId) + Array(progress.recognizedGestures)
        )
        let learnedGestures = gestures.filter { !$0.type.isSlovo && learnedGestureTypes.contains($0.type) }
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
        var next = snapshot
        next.onboarding = true
        commit(next)
    }

    func selectModule(_ id: String) {
        let previous = learningFlow.module?.id
        guard learningFlow.selectModule(id) else { return }
        var next = snapshot
        next.moduleID = id
        if !commit(next), let previous { learningFlow.selectModule(previous) }
    }

    func gesture(for type: GestureType) -> GestureModel {
        offlineDictionary.entry(for: type)?.gesture ?? GestureRepository.unavailable(type)
    }

    @discardableResult
    func applyGestureAward(for gesture: GestureType, lessonID: String?, attemptID: UUID = UUID()) -> GamificationUpdate? {
        guard case .prototype = container.dictionarySource, !gesture.isSlovo,
              snapshot.attempts[attemptID] == nil else { return nil }
        var next = snapshot
        next.attempts[attemptID] = .accepted
        let award = container.gamificationService.awardCorrectGesture(gesture, progress: progress, lessonID: lessonID)
        return commitAward(award, to: next)
    }

    @discardableResult
    func submitQuiz(questions: [QuizQuestion], selectedAnswerIDs: [UUID: UUID], attemptID: UUID) -> GamificationUpdate? {
        guard case .prototype = container.dictionarySource, !questions.isEmpty,
              snapshot.attempts[attemptID] == nil else { return nil }
        var next = snapshot
        next.attempts[attemptID] = .completed
        let correct = next.recordAnswers(questions, selectedAnswerIDs: selectedAnswerIDs)
        let award = container.gamificationService.awardQuiz(
            correctAnswers: correct, totalQuestions: questions.count, progress: next.progress
        )
        return commitAward(award, to: next)
    }

    @discardableResult
    func applyLearningNodeAward(_ node: LearningNode, attemptID: UUID = UUID()) -> GamificationUpdate? {
        guard node.type == .theoreticalLesson || node.type == .checkpoint,
              snapshot.attempts[attemptID] == nil else { return nil }
        var next = snapshot
        next.attempts[attemptID] = .completed
        return finish(node, next: next, skipped: false)
    }

    @discardableResult
    func finishPractice(_ node: LearningNode, outcome: CourseOutcome) -> GamificationUpdate? {
        guard node.type == .gesturePractice,
              outcome.matches(.course(StepID(rawValue: node.id)), target: node.gestureId),
              snapshot.attempts[outcome.id] == nil else { return nil }
        var next = snapshot
        next.attempts[outcome.id] = outcome.skipped ? .skipped : .accepted
        return finish(node, next: next, skipped: outcome.skipped)
    }

    @discardableResult
    func finishQuiz(
        _ node: LearningNode, submissionID: UUID, questions: [QuizQuestion],
        selectedAnswers: [UUID: QuizAnswer], outcome: CourseOutcome
    ) -> GamificationUpdate? {
        let origin = ExerciseAttempt.Origin.quiz(QuizSubmissionID(step: StepID(rawValue: node.id), id: submissionID))
        guard node.type == .quiz, !questions.isEmpty, outcome.matches(origin, target: node.gestureId ?? .hello),
              snapshot.attempts[outcome.id] == nil,
              !progress.quizScores.contains(where: { $0.id == submissionID }) else { return nil }
        var next = snapshot
        next.attempts[outcome.id] = outcome.skipped ? .skipped : .accepted
        let correct = next.recordAnswers(questions, selectedAnswerIDs: selectedAnswers.mapValues(\.id))
        next.progress.quizScores.append(QuizScore(
            id: submissionID, date: .now, correctAnswers: correct, totalQuestions: questions.count
        ))
        return finish(node, next: next, skipped: outcome.skipped)
    }

    private func finish(_ node: LearningNode, next: ProgressSnapshot, skipped: Bool) -> GamificationUpdate? {
        guard let step = learningFlow.nodes.first(where: { $0.id == node.id }),
              step.status.canStart, step.type == node.type, step.gestureId == node.gestureId else { return nil }
        var next = next
        next.moduleID = learningFlow.module?.id
        if skipped {
            if !progress.completedLearningNodeIDs.contains(step.id) { next.pendingSkips.insert(step.id) }
            var badge: String?
            if step.type == .quiz, let score = next.progress.quizScores.last,
               let id = ProgressService.quizBadge(for: score),
               next.progress.unlockedAchievementIDs.insert(id).inserted {
                badge = id
            }
            if commit(next), let badge, let earned = achievements.first(where: { $0.id == badge }) {
                AchievementToastCenter.shared.present(achievement: earned)
            }
            return nil
        }
        next.pendingSkips.remove(step.id)
        let award = container.gamificationService.awardLearningNode(step, progress: next.progress)
        return commitAward(award, to: next)
    }

    @discardableResult
    private func commit(_ next: ProgressSnapshot) -> Bool {
        guard !needsRecovery else { return false }
        do {
            let saved = try store.commit(next)
            course.restore(saved)
            snapshot = saved
            storageFailure = nil
            return true
        } catch {
            storageFailure = error
            return false
        }
    }

    private func commitAward(_ update: GamificationUpdate, to next: ProgressSnapshot) -> GamificationUpdate? {
        var next = next
        next.progress = update.updatedProgress
        guard commit(next) else { return nil }
        latestUpdate = update
        for achievement in update.unlockedAchievements {
            AchievementToastCenter.shared.present(achievement: achievement)
        }
        return update
    }
}

enum CourseOutcome {
    case skipped(UUID)
    case accepted(PracticeResult)

    var id: UUID {
        switch self {
        case let .skipped(id): id
        case let .accepted(result): result.attempt.id
        }
    }

    var skipped: Bool {
        if case .skipped = self { return true }
        return false
    }

    func matches(_ origin: ExerciseAttempt.Origin, target: GestureType?) -> Bool {
        guard case let .accepted(result) = self else { return true }
        guard case .assessed(.accepted, _) = result.outcome else { return false }
        return result.attempt.origin == origin && result.attempt.target == target
    }
}

private extension ProgressSnapshot {
    mutating func recordAnswers(_ questions: [QuizQuestion], selectedAnswerIDs: [UUID: UUID]) -> Int {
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
        return questions.count - mistakes.count
    }
}
