import Combine
import LearningDomain
import SwiftUI

@MainActor
public protocol LearningFlowServiceProtocol: AnyObject {
    func modules() -> [LearningModule]
    func nodes(in moduleID: String) -> [LearningNode]
    func currentAvailableNode(in moduleID: String) -> LearningNode?
    @discardableResult func markNodeCompleted(_ nodeID: String, in moduleID: String) -> LearningNode?
    func progress(for moduleID: String) -> Double
}

public struct LearningSection: Identifiable {
    public let id: String
    public let title: String
    public let subtitle: String
    public let completedCount: Int
    public let totalCount: Int
    public let isLocked: Bool
    public let isComingSoon: Bool

    public init(
        id: String, title: String, subtitle: String, completedCount: Int,
        totalCount: Int, isLocked: Bool, isComingSoon: Bool
    ) {
        self.id = id
        self.title = title
        self.subtitle = subtitle
        self.completedCount = completedCount
        self.totalCount = totalCount
        self.isLocked = isLocked
        self.isComingSoon = isComingSoon
    }

    public var progress: Double {
        totalCount == 0 ? 0 : Double(completedCount) / Double(totalCount)
    }
}

@MainActor
public final class LearningFlowViewModel: ObservableObject {
    @Published public private(set) var module: LearningModule?
    @Published public private(set) var selectedNode: LearningNode?
    @Published public var activeNode: LearningNode?
    @Published public var isShowingSections = false

    private let service: any LearningFlowServiceProtocol
    private let sectionTitle: (Int) -> String
    private var pendingStart: Task<Void, Never>?

    public init(service: any LearningFlowServiceProtocol, sectionTitle: @escaping (Int) -> String) {
        self.service = service
        self.sectionTitle = sectionTitle
        let modules = service.modules()
        module = modules.first { $0.nodes.contains { $0.status.canStart } } ?? modules.first
    }

    public var nodes: [LearningNode] {
        module.map { service.nodes(in: $0.id) } ?? []
    }

    public var currentAvailableNodeID: String? {
        module.flatMap { service.currentAvailableNode(in: $0.id)?.id }
    }

    public var moduleProgress: Double {
        module.map { service.progress(for: $0.id) } ?? 0
    }

    public var sections: [LearningSection] {
        service.modules().enumerated().map { index, item in
            LearningSection(
                id: item.id, title: sectionTitle(index + 1), subtitle: item.title,
                completedCount: item.nodes.filter { $0.status == .completed }.count,
                totalCount: item.nodes.count,
                isLocked: !item.nodes.isEmpty && !item.nodes.contains { $0.status.canStart },
                isComingSoon: item.nodes.isEmpty
            )
        }
    }

    public func select(_ node: LearningNode) {
        pendingStart?.cancel()
        selectedNode = nodes.first { $0.id == node.id }
    }

    public func dismissSelectedNode() {
        pendingStart?.cancel()
        selectedNode = nil
    }

    public func showSections() {
        dismissSelectedNode()
        isShowingSections = true
    }

    @discardableResult
    public func selectModule(_ id: String) -> Bool {
        guard activeNode == nil, let next = service.modules().first(where: { $0.id == id }),
              next.nodes.contains(where: { $0.status.canStart }) else { return false }
        dismissSelectedNode()
        module = next
        isShowingSections = false
        return true
    }

    public func startSelectedNodeAfterDetailDismissal() {
        guard let node = selectedNode, node.status.canStart else { return }
        withAnimation(.spring(response: 0.34, dampingFraction: 0.9)) {
            dismissSelectedNode()
        }
        pendingStart = Task { @MainActor [weak self] in
            try? await Task.sleep(for: .milliseconds(180))
            guard !Task.isCancelled, let self, !self.isShowingSections else { return }
            self.activeNode = self.nodes.first { $0.id == node.id && $0.status.canStart }
        }
    }

    @discardableResult
    public func complete(_ node: LearningNode) -> LearningNode? {
        guard let id = module?.id, let completed = service.markNodeCompleted(node.id, in: id) else {
            return nil
        }
        withAnimation(.spring(response: 0.45, dampingFraction: 0.82)) {
            module = service.modules().first { $0.id == id }
        }
        dismissSelectedNode()
        return completed
    }
}
