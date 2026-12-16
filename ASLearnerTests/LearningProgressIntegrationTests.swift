import Foundation
import LearningDomain
import LearningProgress
import Testing
@testable import ASLearner

@MainActor
struct LearningProgressIntegrationTests {
    private let instant = Date(timeIntervalSince1970: 1_800_000_000)
    private var rules: ProgressService { ProgressService { [instant] in instant } }

    @Test func fullModuleRewardsWithoutFabricatingQuizScores() throws {
        let moduleID = "basic-gestures"
        let path = LocalLearningFlowService(modules: PrototypeCourse.modules, progressService: rules)
        let awards = GamificationService(progressService: rules)
        let nodes = path.nodes(in: moduleID)
        var profile = UserProgressModel.demo
        var rewards: [Int] = []
        var badges: [String] = []
        for node in nodes {
            #expect(path.currentAvailableNode(in: moduleID)?.id == node.id)
            let completed = try #require(path.markNodeCompleted(node.id, in: moduleID))
            let update = awards.awardLearningNode(completed, progress: profile)
            rewards.append(update.gainedXP)
            badges += update.unlockedAchievements.map(\.id)
            profile = update.updatedProgress
        }
        #expect(rewards == [10, 25, 15, 10, 25, 15, 25, 25, 20, 40])
        #expect(badges == ["first-lesson", "first-recognition", "level-two"])
        #expect(profile.xp == 210 && profile.level == 3)
        #expect(profile.streak == 1)
        #expect(profile.completedLessonIDs == Set(nodes.map(\.id)))
        #expect(profile.completedLearningNodeIDs == profile.completedLessonIDs)
        #expect(profile.recognizedGestures == [.yes, .no, .hello, .thankYou])
        #expect(profile.quizScores.isEmpty)
        #expect(path.progress(for: moduleID) == 1)

        for node in nodes {
            let completed = try #require(path.markNodeCompleted(node.id, in: moduleID))
            let update = awards.awardLearningNode(completed, progress: profile)
            #expect(update.gainedXP == 0)
            #expect(update.updatedProgress == profile)
            #expect(update.unlockedAchievements.isEmpty)
            #expect(update.message == "Шаг уже завершён.")
        }
        #expect(path.currentAvailableNode(in: moduleID) == nil)
    }

    @Test("A05 · A new host restores onboarding and legacy mistakes together with rewards and path")
    func persistedMistakesSurviveAnAward() throws {
        let suite = "LearningProgressTests-\(UUID().uuidString)"
        let defaults = try #require(UserDefaults(suiteName: suite))
        defer { defaults.removePersistentDomain(forName: suite) }
        let data = Data("""
        [{"id":"00000000-0000-0000-0000-000000000010","gesture":"iLoveYou","knowledgeArea":"gestureMeaning",
          "questionPrompt":"Translation","selectedAnswerTitle":"A","correctAnswerTitle":"B",
          "attempts":1,"lastMistakeDate":42}]
        """.utf8)
        defaults.set(data, forKey: Texts.UserDefaults.quizMistakes)
        let container = AppContainer(
            gestureRecognitionService: MockGestureRecognitionService(),
            quizGenerationService: MockQuizGenerationService(),
            gamificationService: GamificationService(progressService: rules),
            localLLMService: MockLocalLLMService(),
            makeCourse: { LocalLearningFlowService(modules: PrototypeCourse.modules) },
            lessonContent: PrototypeCourse.content,
            gestures: PrototypeGestures.gestures
        )
        let folder = URL.temporaryDirectory.appending(path: suite)
        defer { try? FileManager.default.removeItem(at: folder) }
        let store = ProgressStore(url: folder.appending(path: "snapshot"))
        let host = AppViewModel(container: container, defaults: defaults, store: store)
        host.completeOnboarding()
        let original = try #require(host.progress.quizMistakes.first)
        #expect(original.gesture == .iLoveYou)
        let path = LocalLearningFlowService(modules: PrototypeCourse.modules, progressService: rules)
        let moduleID = "basic-gestures"
        let first = try #require(path.currentAvailableNode(in: moduleID))
        let node = try #require(path.markNodeCompleted(first.id, in: moduleID))
        let award = try #require(host.applyLearningNodeAward(node))
        #expect(award.gainedXP == 10)
        #expect(host.progress.xp == 10)
        #expect(host.progress.quizMistakes == [original])
        #expect(defaults.data(forKey: Texts.UserDefaults.quizMistakes) == data)

        let restored = AppViewModel(container: container, defaults: defaults, store: store)
        #expect(restored.hasCompletedOnboarding)
        #expect(restored.progress == host.progress)
        #expect(restored.learningFlow.currentAvailableNodeID == path.currentAvailableNode(in: moduleID)?.id)
    }
}
