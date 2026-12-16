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
    nonisolated static let defaultModules = [IntroductoryCourse.module]
}
