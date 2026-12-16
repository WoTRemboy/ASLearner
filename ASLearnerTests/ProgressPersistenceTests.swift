import Foundation
import LearningDomain
import LearningProgress
import Testing
@testable import ASLearner

/// Each launch gets new host services, one test-only directory and one defaults suite.
@MainActor
struct ProgressFixture {
    private let suite = "Progress-\(UUID().uuidString)"
    var defaults: UserDefaults { UserDefaults(suiteName: suite)! }
    var directory: URL { URL.temporaryDirectory.appending(path: suite) }
    var store: ProgressStore { ProgressStore(url: directory.appending(path: "snapshot")) }

    func launch() -> AppViewModel {
        let container = AppContainer(
            gestureRecognitionService: MockGestureRecognitionService(),
            quizGenerationService: MockQuizGenerationService(),
            gamificationService: GamificationService(progressService: .init()),
            localLLMService: MockLocalLLMService(),
            makeCourse: { LocalLearningFlowService(modules: PrototypeCourse.modules) },
            lessonContent: PrototypeCourse.content,
            gestures: PrototypeGestures.gestures
        )
        return AppViewModel(container: container, defaults: defaults, store: store)
    }

    func cleanUp() {
        defaults.removePersistentDomain(forName: suite)
        try? FileManager.default.removeItem(at: directory)
    }

    func accepted(_ node: LearningNode, id: UUID, submission: UUID? = nil) throws -> CourseOutcome {
        let step = StepID(rawValue: node.id)
        let origin: ExerciseAttempt.Origin = submission.map { .quiz(QuizSubmissionID(step: step, id: $0)) } ?? .course(step)
        let target = node.gestureId ?? .hello
        let attempt = ExerciseAttempt(id: id, origin: origin, target: target, requiredEvidence: .pose)
        let observation = CameraObservation(attemptID: id, evidence: .detected(target, method: .pose, confidence: 1))
        let result = try #require(PracticeResult(attempt: attempt, outcome: .assessed(.accepted, observation)))
        return .accepted(result)
    }
}

@MainActor
struct ProgressPersistenceTests {
    @Test("US06 · Relaunch after every commit, reverse the order of skip and acceptance", arguments: [true, false])
    func firstOutcomeWins(skipFirst: Bool) throws {
        let fixture = ProgressFixture()
        defer { fixture.cleanUp() }
        let app = fixture.launch()
        app.completeOnboarding()
        let lesson = fixture.launch()
        #expect(lesson.hasCompletedOnboarding)
        let theory = lesson.learningFlow.nodes[0]
        let theoryID = UUID()
        lesson.applyLearningNodeAward(theory, attemptID: theoryID)
        let practice = fixture.launch()
        #expect(practice.snapshot == lesson.snapshot)
        let node = practice.learningFlow.nodes[1]
        #expect(practice.learningFlow.currentAvailableNodeID == node.id)
        #expect(practice.applyLearningNodeAward(theory, attemptID: theoryID) == nil)
        let id = UUID()
        let accepted = try fixture.accepted(node, id: id)
        let skip = CourseOutcome.skipped(id)
        practice.finishPractice(node, outcome: skipFirst ? skip : accepted)
        let first = practice.snapshot
        #expect(first.progress.xp == (skipFirst ? 10 : 35))
        #expect(first.progress.recognizedGestures.contains(.yes) == !skipFirst)
        #expect(first.pendingSkips.contains(node.id) == skipFirst)
        #expect(first.attempts[id] == (skipFirst ? .skipped : .accepted))
        #expect(practice.finishPractice(node, outcome: skipFirst ? accepted : skip) == nil)

        let relaunched = fixture.launch()
        #expect(relaunched.snapshot == first)
        #expect(relaunched.learningFlow.currentAvailableNodeID == relaunched.learningFlow.nodes[2].id)
        #expect(relaunched.completedLearningStepCount == (skipFirst ? 1 : 2))
        #expect(relaunched.finishPractice(node, outcome: accepted) == nil)
        #expect(relaunched.finishPractice(node, outcome: skip) == nil)
        #expect(relaunched.snapshot == first)
        let retry = try fixture.accepted(node, id: UUID())
        relaunched.finishPractice(node, outcome: retry)
        let final = fixture.launch()
        #expect(final.snapshot == relaunched.snapshot)
        #expect(final.progress.xp == 35)
        #expect(final.snapshot.pendingSkips.isEmpty)
        #expect(final.progress.recognizedGestures == [.yes])
        #expect(final.completedLearningStepCount == 2)
    }

    @Test("US06 · Mixed legacy records, unknown IDs and duplicate quiz delivery")
    func legacyAndQuizMigration() throws {
        let fixture = ProgressFixture()
        defer { fixture.cleanUp() }
        let data = Data("""
        [{"id":"00000000-0000-0000-0000-000000000010","gesture":"iLoveYou","knowledgeArea":"gestureMeaning",
          "questionPrompt":"Translation","selectedAnswerTitle":"A","correctAnswerTitle":"B",
          "attempts":1,"lastMistakeDate":42,"sourceNodeID":"legacy-17"},
         {"id":false},null]
        """.utf8)
        fixture.defaults.set(data, forKey: Texts.UserDefaults.quizMistakes)
        fixture.defaults.set(true, forKey: Texts.UserDefaults.skipOnboarding)
        let app = fixture.launch()
        #expect(app.progress.quizMistakes.map(\.sourceNodeID) == ["legacy-17"])
        #expect(app.hasCompletedOnboarding)
        app.progress.completedLearningNodeIDs.insert("retired")
        let id = UUID()
        let answer = QuizAnswer(title: "Yes", isCorrect: true)
        let q = QuizQuestion(type: .chooseGesture, prompt: "Test", gesture: .yes, answers: [answer], hint: "")
        app.submitQuiz(questions: [q], selectedAnswerIDs: [:], attemptID: id)
        let restored = fixture.launch()
        #expect(restored.snapshot == app.snapshot)
        #expect(restored.progress.completedLearningNodeIDs == ["retired"])
        #expect(restored.completedLearningStepCount == 0)
        #expect(restored.progress.quizScores.map(\.correctAnswers) == [0])
        #expect(restored.progress.quizMistakes.count == 2)
        #expect(restored.submitQuiz(questions: [q], selectedAnswerIDs: [q.id: answer.id], attemptID: id) == nil)
        #expect(fixture.launch().snapshot == app.snapshot)
    }

    @Test("US06 · Incomplete staged write or stale app must never replace a committed reward")
    func abortedWriteAndStaleHost() throws {
        let fixture = ProgressFixture()
        defer { fixture.cleanUp() }
        let initial = fixture.launch()
        initial.completeOnboarding()
        let stale = fixture.launch()
        let node = initial.learningFlow.nodes[0]
        let attemptID = UUID()
        initial.applyLearningNodeAward(node, attemptID: attemptID)
        try Data("partial".utf8).write(to: fixture.directory.appending(path: "interrupted.tmp"))
        #expect(fixture.launch().snapshot == initial.snapshot)
        #expect(stale.applyLearningNodeAward(node, attemptID: attemptID) == nil)
        #expect(stale.storageFailure != nil)
        #expect(stale.progress.xp == 0)
        #expect(stale.learningFlow.currentAvailableNodeID == node.id)
        #expect(fixture.launch().snapshot == initial.snapshot)
    }

    @Test("A graded submission can earn its badge independently of a camera skip")
    func skippedCheckKeepsQuizBadge() throws {
        let fixture = ProgressFixture()
        defer { fixture.cleanUp() }
        let app = fixture.launch()
        app.applyLearningNodeAward(app.learningFlow.nodes[0])
        app.finishPractice(app.learningFlow.nodes[1], outcome: .skipped(UUID()))
        let quiz = app.learningFlow.nodes[2]
        let questions = (1...5).map { index in
            QuizQuestion(type: .chooseGesture, prompt: "Q\(index)", gesture: .yes,
                         answers: [QuizAnswer(title: "Yes", isCorrect: true)], hint: "")
        }
        let four = Dictionary(uniqueKeysWithValues: questions.prefix(4).map { ($0.id, $0.answers[0]) })
        let id = UUID()
        let initial = app.progress
        app.finishQuiz(quiz, submissionID: id, questions: questions, selectedAnswers: four, outcome: .skipped(id))
        let restored = fixture.launch()
        #expect(restored.progress.quizScores.last?.percentage == 0.8)
        #expect(restored.progress.unlockedAchievementIDs == initial.unlockedAchievementIDs.union(["quiz-master"]))
        #expect(restored.progress.xp == initial.xp)
        #expect(restored.progress.streak == initial.streak)
        #expect(restored.progress.recognizedGestures == initial.recognizedGestures)
        #expect(restored.snapshot.pendingSkips.contains(quiz.id))
        #expect(!restored.progress.completedLearningNodeIDs.contains(quiz.id))
    }

    @Test("US06 · A newer snapshot cannot be overwritten by a downgrade")
    func unsupportedVersion() throws {
        let fixture = ProgressFixture()
        defer { fixture.cleanUp() }
        _ = try fixture.store.commit(ProgressSnapshot(version: 2))
        let previous = try Data(contentsOf: fixture.store.url)
        let app = fixture.launch()
        #expect(app.storageFailure as? ProgressStore.Failure == .unsupportedVersion)
        app.completeOnboarding()
        #expect(try Data(contentsOf: fixture.store.url) == previous)
    }

    @Test("US06 · Restore a damaged copy and refuse to replace unreadable state")
    func damagedRecordRecovery() throws {
        let fixture = ProgressFixture()
        defer { fixture.cleanUp() }
        let app = fixture.launch()
        app.applyLearningNodeAward(app.learningFlow.nodes[0])
        let url = fixture.store.url
        var data = try Data(contentsOf: url)
        data[0] = 0
        try data.write(to: url)
        #expect(fixture.launch().snapshot == app.snapshot)
        let corrupt = Data("unreadable".utf8)
        try corrupt.write(to: url)
        let damaged = fixture.launch()
        damaged.completeOnboarding()
        #expect(damaged.storageFailure != nil)
        #expect(damaged.progress.xp == 0)
        #expect(try Data(contentsOf: url) == corrupt)
        #expect(damaged.needsRecovery)
        try data.write(to: url, options: .atomic)
        damaged.retryLoadingProgress()
        #expect(!damaged.needsRecovery)
        #expect(damaged.storageFailure == nil)
        #expect(damaged.snapshot == app.snapshot)
        #expect(damaged.learningFlow.currentAvailableNodeID == damaged.learningFlow.nodes[1].id)
    }
}
