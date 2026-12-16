import Foundation
import LearningDomain

public struct TheoryBlock: Equatable, Sendable {
    public let symbolName: String
    public let title: String
    public let text: String
    public let notes: [String]
    public let example: GestureType?

    public init(symbolName: String, title: String, text: String, notes: [String], example: GestureType? = nil) {
        self.symbolName = symbolName
        self.title = title
        self.text = text
        self.notes = notes
        self.example = example
    }
}

public struct Checkpoint: Equatable, Sendable {
    public let moduleTitle: String
    public let checks: [String]
    public private(set) var completed: Set<String> = []

    init(moduleTitle: String, checks: [String], fallback: String) {
        self.moduleTitle = moduleTitle
        var seen = Set<String>()
        let unique = checks.map { $0.trimmingCharacters(in: .whitespacesAndNewlines) }
            .filter { !$0.isEmpty && seen.insert($0).inserted }
        self.checks = unique.isEmpty ? [fallback] : unique
    }

    public mutating func confirm(_ item: String) {
        if checks.contains(item) { completed.insert(item) }
    }

    public var isComplete: Bool {
        !checks.isEmpty && completed.isSuperset(of: checks)
    }
}

public enum LessonDestination: Equatable, Sendable {
    case theory([TheoryBlock])
    case practice
    case quiz
    case checkpoint(Checkpoint)
}

public struct LessonContent: Sendable {
    public var theory: [String: [TheoryBlock]]
    public var checkpoints: [String: [String]]
    public var materials: [String: QuizStudyMaterial]

    public init(
        theory: [String: [TheoryBlock]], checkpoints: [String: [String]],
        materials: [String: QuizStudyMaterial]
    ) {
        self.theory = theory
        self.checkpoints = checkpoints
        self.materials = materials
    }

    public func destination(for node: LearningNode, moduleTitle: String) -> LessonDestination {
        switch node.type {
        case .theoreticalLesson:
            if let blocks = theory[node.id], !blocks.isEmpty { return .theory(blocks) }
            return .theory([TheoryBlock(
                symbolName: "book.pages.fill", title: node.title, text: node.subtitle, notes: []
            )])
        case .gesturePractice: return .practice
        case .quiz: return .quiz
        case .checkpoint:
            return .checkpoint(Checkpoint(
                moduleTitle: moduleTitle, checks: checkpoints[node.id] ?? [], fallback: node.title
            ))
        }
    }
}
