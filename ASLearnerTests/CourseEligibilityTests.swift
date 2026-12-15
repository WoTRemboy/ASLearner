import Foundation
import LearningDomain
import LearningFeature
import Testing
@testable import ASLearner

@MainActor
struct CourseEligibilityTests {
    @Test("FR-02 · The actual course controls selection, direct routes and replay")
    func directAccessAndReplay() throws {
        let fixture = ProgressFixture()
        defer { fixture.cleanUp() }
        let app = fixture.launch()
        let flow = app.learningFlow
        let first = try #require(flow.nodes.first)
        let second = flow.nodes[1]
        var forged = flow.nodes[2]
        forged.status = .available

        #expect(flow.currentAvailableNodeID == first.id)
        #expect(flow.nodes.dropFirst().allSatisfy { $0.status == .locked })
        flow.select(forged)
        #expect(flow.detailNode?.status == .locked)
        #expect(flow.selectedNode == nil)
        flow.startSelectedNodeAfterDetailDismissal()
        #expect(!flow.startNode(id: forged.id))
        #expect(flow.activeNode == nil)
        #expect(app.destination(for: forged) == nil)
        #expect(flow.complete(forged) == nil)
        #expect(flow.moduleProgress == 0)

        #expect(flow.startNode(id: first.id))
        #expect(app.destination(for: first) != nil)
        app.applyLearningNodeAward(first)
        flow.dismissActiveNode()
        #expect(flow.currentAvailableNodeID == second.id)
        #expect(app.destination(for: second) != nil)
        #expect(flow.nodes.dropFirst(2).allSatisfy { $0.status == .locked })
        #expect(flow.startNode(id: first.id))
        app.applyLearningNodeAward(first)
        flow.dismissActiveNode()
        #expect(flow.currentAvailableNodeID == second.id)
        #expect(!flow.startNode(id: forged.id))
        #expect(app.destination(for: forged) == nil)
        #expect(app.progress.xp == first.xpReward)
        #expect(app.completedLearningStepCount == 1)
    }

    @Test("D5 · A skip opens the next step and remains retryable after relaunch")
    func pendingRetry() throws {
        let fixture = ProgressFixture()
        defer { fixture.cleanUp() }
        let app = fixture.launch()
        let first = app.learningFlow.nodes[0]
        app.applyLearningNodeAward(first)
        let practice = app.learningFlow.nodes[1]
        let attempt = UUID()
        app.finishPractice(practice, outcome: .skipped(attempt))
        let late = try fixture.accepted(practice, id: attempt)
        #expect(app.finishPractice(practice, outcome: late) == nil)

        let restored = fixture.launch()
        let flow = restored.learningFlow
        #expect(flow.nodes[1].status == .skipped)
        #expect(flow.currentAvailableNodeID == flow.nodes[2].id)
        #expect(flow.skippedCount == 1)
        #expect(flow.sections.first?.skippedCount == 1)
        #expect(flow.sections.first?.completedCount == 1)
        #expect(flow.moduleProgress == 1 / Double(flow.nodes.count))
        #expect(restored.progress.xp == first.xpReward)
        #expect(restored.progress.recognizedGestures.isEmpty)
        flow.select(practice)
        #expect(flow.selectedNode?.status == .skipped)
        #expect(flow.startNode(id: practice.id))
        let accepted = try fixture.accepted(practice, id: UUID())
        restored.finishPractice(practice, outcome: accepted)
        flow.dismissActiveNode()
        #expect(flow.nodes[1].status == .completed)
        #expect(flow.skippedCount == 0)
        #expect(flow.sections.first?.completedCount == 2)
        #expect(flow.currentAvailableNodeID == flow.nodes[2].id)
        #expect(restored.progress.xp == first.xpReward + practice.xpReward)
    }

    @Test("NFR-07 · Shuffled storage keeps stable step order across modules and snapshot changes")
    func shuffledCourse() throws {
        var original = try #require(LocalLearningFlowService.defaultModules.first)
        let ordered = original.nodes
        original.nodes.reverse()
        let extra = LearningNode(id: "extra", title: "New", subtitle: "", type: .theoreticalLesson,
                                 status: .available, order: 11, xpReward: 10)
        let second = LearningModule(id: "next", title: "Second", description: "", nodes: [extra])
        let service = LocalLearningFlowService(modules: [original, second])
        let flow = LearningFlowViewModel(service: service) { "Section \($0)" }
        #expect(flow.nodes == ordered)
        #expect(flow.sections.map(\.totalCount) == [10, 1])
        #expect(flow.complete(ordered[0])?.status == .completed)
        #expect(flow.currentAvailableNodeID == ordered[1].id)
        #expect(flow.nodes.dropFirst(2).allSatisfy { $0.status == .locked })
        #expect(!flow.startNode(id: extra.id))

        var saved = ProgressSnapshot()
        saved.progress.completedLearningNodeIDs = [ordered[0].id]
        saved.pendingSkips = [ordered[1].id, "retired"]
        service.restore(saved)
        #expect(flow.currentAvailableNodeID == ordered[2].id)
        #expect(flow.sections.map(\.skippedCount) == [1, 0])
        #expect(flow.nodes.dropFirst(3).allSatisfy { $0.status == .locked })
        saved.progress.completedLearningNodeIDs.formUnion(ordered.dropFirst(2).map(\.id))
        service.restore(saved)
        #expect(flow.currentAvailableNodeID == ordered[1].id)
        #expect(flow.sections.map(\.completedCount) == [9, 0])
        #expect(flow.selectModule(second.id))
        #expect(flow.currentAvailableNodeID == extra.id)
        #expect(flow.skippedCount == 0)
        #expect(!flow.startNode(id: ordered[1].id))
        #expect(flow.complete(extra)?.status == .completed)
        #expect(flow.sections.map(\.completedCount) == [9, 1])
        #expect(flow.selectModule(original.id))
        #expect(flow.nodes.map(\.id) == ordered.map(\.id))
        #expect(flow.complete(ordered[1])?.status == .completed)
        #expect(flow.skippedCount == 0)
        #expect(flow.currentAvailableNodeID == nil)
        #expect(flow.moduleProgress == 1)

        service.restore(ProgressSnapshot())
        #expect(flow.nodes == ordered)
        #expect(flow.sections.allSatisfy { $0.progress == 0 && $0.skippedCount == 0 })
    }
}
