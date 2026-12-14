import Foundation
import LearningDomain
import Testing
@testable import ASLearner

@MainActor
struct LearningDomainIntegrationTests {
    @Test func originalStepsSurviveAddingAnotherModule() throws {
        let ids = [
            "basic-01-theory-sign-language", "basic-02-practice-yes", "basic-03-quiz-yes",
            "basic-04-theory-camera", "basic-05-practice-no", "basic-06-quiz-no",
            "basic-07-practice-hello", "basic-08-practice-thank-you", "basic-09-mini-quiz",
            "basic-10-checkpoint"
        ]
        let extra = LearningNode(id: "extra-01", title: "Extra", subtitle: "", type: .theoreticalLesson,
                                 status: .available, order: 1, xpReward: 10, gestureId: nil, quizId: nil)
        let module = LearningModule(id: "extra", title: "Extra", description: "", nodes: [extra])
        let service = LocalLearningFlowService(modules: LocalLearningFlowService.defaultModules + [module])
        let original = service.nodes(in: "basic-gestures").map(\.id)
        #expect(original == ids)
        let all = service.modules().flatMap(\.nodes).map(\.id)
        #expect(all.count == ids.count + 1)
        let stored = try JSONEncoder().encode(all)
        let keys = try JSONDecoder().decode([StepID].self, from: stored)
        #expect(keys.map(\.rawValue) == ids + [extra.id])
        #expect(service.markNodeCompleted(extra.id, in: module.id)?.status == .completed)
        #expect(service.progress(for: module.id) == 1)
        #expect(service.progress(for: "basic-gestures") == 0)
    }

    @Test func hostCanUpdatePreviouslyStoredMistakes() throws {
        let data = Data("""
        [{"id":"00000000-0000-0000-0000-000000000010","gesture":"iLoveYou","knowledgeArea":"gestureMeaning",
          "questionPrompt":"Translation","selectedAnswerTitle":"A","correctAnswerTitle":"B",
          "attempts":1,"lastMistakeDate":42}]
        """.utf8)
        var history = try JSONDecoder().decode([QuizMistakeRecord].self, from: data)
        try #require(history.count == 1)
        #expect(history[0].gesture == .iLoveYou)
        history[0].attempts += 1
        history[0].selectedAnswerTitle = "C"
        let saved = try JSONEncoder().encode(history)
        let restored = try JSONDecoder().decode([QuizMistakeRecord].self, from: saved)
        #expect(restored == history)
    }
}
