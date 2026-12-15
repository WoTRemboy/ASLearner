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
    public let skippedCount: Int
    public let totalCount: Int
    public let isLocked: Bool
    public let isComingSoon: Bool

    public init(
        id: String, title: String, subtitle: String, completedCount: Int,
        skippedCount: Int = 0, totalCount: Int, isLocked: Bool, isComingSoon: Bool
    ) {
        self.id = id
        self.title = title
        self.subtitle = subtitle
        self.completedCount = completedCount
        self.skippedCount = skippedCount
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
    @Published private var detailNodeID: String?
    @Published public private(set) var activeNode: LearningNode?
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

    public var skippedCount: Int {
        nodes.filter { $0.status == .skipped }.count
    }

    public var sections: [LearningSection] {
        service.modules().enumerated().map { index, item in
            LearningSection(
                id: item.id, title: sectionTitle(index + 1), subtitle: item.title,
                completedCount: item.nodes.filter { $0.status == .completed }.count,
                skippedCount: item.nodes.filter { $0.status == .skipped }.count,
                totalCount: item.nodes.count,
                isLocked: !item.nodes.isEmpty && !item.nodes.contains { $0.status.canStart },
                isComingSoon: item.nodes.isEmpty
            )
        }
    }

    /// A locked marker can explain its prerequisite, but it cannot be selected for study.
    public var detailNode: LearningNode? {
        guard let detailNodeID else { return nil }
        return nodes.first { $0.id == detailNodeID }
    }

    public var selectedNode: LearningNode? {
        guard let node = detailNode, node.status.canStart else { return nil }
        return node
    }

    public func eligibleNode(id: String) -> LearningNode? {
        nodes.first { $0.id == id && $0.status.canStart }
    }

    public func select(_ node: LearningNode) {
        guard activeNode == nil, !isShowingSections else { return }
        pendingStart?.cancel()
        detailNodeID = node.id
    }

    public func dismissSelectedNode() {
        pendingStart?.cancel()
        detailNodeID = nil
    }

    /// Resolve both direct and delayed starts against the current module, never caller-supplied state.
    @discardableResult
    public func startNode(id: String) -> Bool {
        guard activeNode == nil, !isShowingSections, let node = eligibleNode(id: id) else { return false }
        dismissSelectedNode()
        activeNode = node
        return true
    }

    public func dismissActiveNode() {
        activeNode = nil
    }

    public func showSections() {
        guard activeNode == nil else { return }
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
        guard let node = selectedNode else { return }
        withAnimation(.spring(response: 0.34, dampingFraction: 0.9)) {
            dismissSelectedNode()
        }
        pendingStart = Task { @MainActor [weak self] in
            try? await Task.sleep(for: .milliseconds(180))
            guard !Task.isCancelled else { return }
            self?.startNode(id: node.id)
        }
    }

    @discardableResult
    public func complete(_ node: LearningNode) -> LearningNode? {
        guard let id = module?.id, eligibleNode(id: node.id) != nil,
              let completed = service.markNodeCompleted(node.id, in: id) else {
            return nil
        }
        withAnimation(.spring(response: 0.45, dampingFraction: 0.82)) {
            module = service.modules().first { $0.id == id }
        }
        dismissSelectedNode()
        return completed
    }
}
