public enum StepKind: String, CaseIterable, Sendable {
    case theoreticalLesson
    case gesturePractice
    case quiz
    case checkpoint
}

public enum StepStatus: String, Sendable {
    case locked
    case available
    case skipped
    case completed

    public var canStart: Bool { self != .locked }
}

/// A module supplies its steps in storage order, without any presentation requirements.
public protocol CourseStep: Identifiable where ID == String {
    var status: StepStatus { get set }
}

public struct LearningNode: CourseStep, Hashable, Sendable {
    public let id: String
    public let title: String
    public let subtitle: String
    public let type: StepKind
    public var status: StepStatus
    public let order: Int
    public let xpReward: Int
    public let gestureId: GestureType?
    public let quizId: String?

    public init(
        id: String, title: String, subtitle: String, type: StepKind, status: StepStatus,
        order: Int, xpReward: Int, gestureId: GestureType? = nil, quizId: String? = nil
    ) {
        self.id = id
        self.title = title
        self.subtitle = subtitle
        self.type = type
        self.status = status
        self.order = order
        self.xpReward = xpReward
        self.gestureId = gestureId
        self.quizId = quizId
    }
}

public struct LearningModule: Identifiable, Hashable, Sendable {
    public let id: String
    public let title: String
    public let description: String
    public var nodes: [LearningNode]

    public init(id: String, title: String, description: String, nodes: [LearningNode]) {
        self.id = id
        self.title = title
        self.description = description
        self.nodes = nodes
    }
}
