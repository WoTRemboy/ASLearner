import LearningDomain
import LearningFeature
import Testing

@MainActor
struct LearningFeatureTests {
    @Test func moduleSelectionRejectsUnavailableContentAndCancelsDelayedStart() async throws {
        let fixture = Fixture()
        let flow = LearningFlowViewModel(service: fixture) { "Section \($0)" }
        #expect(flow.module?.id == "first")
        #expect(flow.sections.map(\.title) == ["Section 1", "Section 2", "Section 3", "Section 4"])
        #expect(flow.sections.map(\.totalCount) == [1, 0, 1, 1])
        #expect(flow.sections[1].isComingSoon)
        #expect(flow.sections[2].isLocked)
        #expect(!flow.selectModule("missing"))
        #expect(!flow.selectModule("empty"))
        #expect(!flow.selectModule("locked"))
        flow.select(try #require(flow.nodes.first))
        flow.startSelectedNodeAfterDetailDismissal()
        flow.showSections()
        #expect(flow.selectModule("last"))
        try await Task.sleep(for: .milliseconds(250))
        #expect(flow.activeNode == nil)
        #expect(flow.selectedNode == nil)
        #expect(!flow.isShowingSections)
        #expect(flow.currentAvailableNodeID == "new")
        let last = try #require(flow.nodes.first)
        #expect(flow.complete(last)?.status == .completed)
        #expect(flow.moduleProgress == 1)
        #expect(flow.sections.last?.completedCount == 1)
        #expect(flow.selectModule("first"))
        #expect(flow.complete(last) == nil)
        #expect(flow.moduleProgress == 0)
    }

    @Test func directStartsAndDelayedSelectionRecheckTheCurrentModule() async throws {
        let fixture = Fixture()
        let flow = LearningFlowViewModel(service: fixture) { "Section \($0)" }
        let first = try #require(flow.nodes.first)
        #expect(!flow.startNode(id: "unknown"))
        #expect(!flow.startNode(id: "new"))
        #expect(flow.startNode(id: first.id))
        #expect(flow.activeNode == first)
        #expect(!flow.selectModule("last"))
        #expect(!flow.startNode(id: first.id))
        flow.dismissActiveNode()

        flow.select(first)
        flow.startSelectedNodeAfterDetailDismissal()
        fixture.lockFirstStep()
        try await Task.sleep(for: .milliseconds(250))
        #expect(flow.activeNode == nil)
        #expect(!flow.startNode(id: first.id))
        flow.select(first)
        #expect(flow.detailNode?.status == .locked)
        #expect(flow.selectedNode == nil)
        #expect(flow.complete(first) == nil)
    }

    @Test func injectedLessonsUseStableKeysAndDistinctChecks() throws {
        let content = LessonContent(theory: [:], checkpoints: ["opaque": ["Start", " Start ", "", "Finish"]], materials: [:])
        let topic = LearningNode(id: "camera", title: "Title", subtitle: "Body", type: .theoreticalLesson,
                                 status: .available, order: 1, xpReward: 10)
        let route = content.destination(for: topic, moduleTitle: "Module")
        #expect(route == .theory([TheoryBlock(symbolName: "book.pages.fill", title: "Title", text: "Body", notes: [])]))
        let end = LearningNode(id: "opaque", title: "End", subtitle: "", type: .checkpoint,
                               status: .available, order: 2, xpReward: 10)
        guard case .checkpoint(var checkpoint) = content.destination(for: end, moduleTitle: "Module") else {
            Issue.record("Expected the injected checkpoint")
            return
        }
        #expect(checkpoint.moduleTitle == "Module")
        #expect(checkpoint.checks == ["Start", "Finish"])
        var missingChecks = content
        missingChecks.checkpoints[end.id] = []
        guard case .checkpoint(var fallback) = missingChecks.destination(for: end, moduleTitle: "Module") else {
            Issue.record("Empty checklist should still allow explicit confirmation")
            return
        }
        #expect(!fallback.isComplete)
        fallback.confirm(end.title)
        #expect(fallback.isComplete)
        checkpoint.confirm("Unknown")
        checkpoint.confirm("Start")
        checkpoint.confirm("Start")
        #expect(!checkpoint.isComplete)
        checkpoint.confirm("Finish")
        #expect(checkpoint.isComplete)
    }
}

@MainActor
private final class Fixture: LearningFlowServiceProtocol {
    private var content: [LearningModule] = [
        ("first", "old", StepStatus.available), ("empty", "", .locked),
        ("locked", "blocked", .locked), ("last", "new", .available)
    ].map { id, step, status in
        let node = LearningNode(id: step, title: step, subtitle: "", type: .theoreticalLesson,
                                status: status, order: 1, xpReward: 1)
        return LearningModule(id: id, title: id, description: "", nodes: step.isEmpty ? [] : [node])
    }

    func lockFirstStep() { content[0].nodes[0].status = .locked }
    func modules() -> [LearningModule] { content }
    func nodes(in id: String) -> [LearningNode] { content.first { $0.id == id }?.nodes ?? [] }
    func currentAvailableNode(in id: String) -> LearningNode? { nodes(in: id).first { $0.status == .available } }
    func progress(for id: String) -> Double { nodes(in: id).first?.status == .completed ? 1 : 0 }

    func markNodeCompleted(_ nodeID: String, in id: String) -> LearningNode? {
        guard let index = content.firstIndex(where: { $0.id == id }),
              let node = currentAvailableNode(in: id), node.id == nodeID else { return nil }
        content[index].nodes[0].status = .completed
        return content[index].nodes[0]
    }
}
