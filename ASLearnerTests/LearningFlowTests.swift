import LearningDomain
import Testing
@testable import ASLearner

@MainActor
struct LearningFlowTests {
    private let service = LocalLearningFlowService(modules: [
        LearningModule(id: "intro", title: "Intro", description: "", nodes: [
            LearningNode(id: "theory", title: "Theory", subtitle: "", type: .theoreticalLesson,
                         status: .available, order: 1, xpReward: 10, gestureId: nil, quizId: nil),
            LearningNode(id: "practice", title: "Practice", subtitle: "", type: .gesturePractice,
                         status: .locked, order: 2, xpReward: 25, gestureId: .yes, quizId: nil),
            LearningNode(id: "quiz", title: "Quiz", subtitle: "", type: .quiz,
                         status: .locked, order: 3, xpReward: 15, gestureId: .yes, quizId: "quiz")
        ])
    ])

    @Test func lockedAndUnknownStepsLeaveProgressUnchanged() {
        #expect(service.markNodeCompleted("practice", in: "intro") == nil)
        #expect(service.markNodeCompleted("missing", in: "intro") == nil)
        #expect(service.markNodeCompleted("theory", in: "missing") == nil)
        #expect(service.currentAvailableNode(in: "intro")?.id == "theory")
        #expect(service.progress(for: "intro") == 0)
    }

    @Test func repeatingCompletionDoesNotAdvanceTwice() {
        service.markNodeCompleted("theory", in: "intro")
        service.markNodeCompleted("theory", in: "intro")
        #expect(service.nodes(in: "intro").map(\.status) == [.completed, .available, .locked])
        #expect(service.progress(for: "intro") == 1.0 / 3.0)
    }

    @Test func completingTheModuleLeavesNoAvailableStep() {
        for id in ["theory", "practice", "quiz"] {
            #expect(service.currentAvailableNode(in: "intro")?.id == id)
            #expect(service.markNodeCompleted(id, in: "intro")?.status == .completed)
        }
        #expect(service.currentAvailableNode(in: "intro") == nil)
        #expect(service.progress(for: "intro") == 1)
    }
}
