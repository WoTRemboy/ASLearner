import Foundation

public enum GestureType: String, CaseIterable, Identifiable, Hashable, Codable, Sendable {
    case yes
    case no
    case hello
    case thankYou
    case please
    case help
    case good
    case bad
    case iLoveYou
    case learn

    public var id: String { rawValue }
}

public enum QuizType: String, CaseIterable, Identifiable, Sendable {
    case chooseTranslation
    case chooseGesture
    case performGesture
    case theory

    public var id: String { rawValue }
}

public enum QuizKnowledgeArea: String, Codable, Hashable, Sendable {
    case gestureMeaning
    case gestureExecution
    case cameraFraming
    case signLanguageBasics
}

public struct QuizAnswer: Identifiable, Hashable, Sendable {
    public let id: UUID
    public let title: String
    public let isCorrect: Bool

    public init(id: UUID = UUID(), title: String, isCorrect: Bool) {
        self.id = id
        self.title = title
        self.isCorrect = isCorrect
    }
}

public struct QuizQuestion: Identifiable, Hashable, Sendable {
    public let id: UUID
    public let type: QuizType
    public let prompt: String
    public let gesture: GestureType?
    public let answers: [QuizAnswer]
    public let hint: String
    public let knowledgeArea: QuizKnowledgeArea
    public let sourceNodeID: String?

    public init(
        id: UUID = UUID(),
        type: QuizType,
        prompt: String,
        gesture: GestureType?,
        answers: [QuizAnswer],
        hint: String,
        knowledgeArea: QuizKnowledgeArea? = nil,
        sourceNodeID: String? = nil
    ) {
        self.id = id
        self.type = type
        self.prompt = prompt
        self.gesture = gesture
        self.answers = answers
        self.hint = hint
        self.knowledgeArea = knowledgeArea ?? QuizQuestion.defaultKnowledgeArea(for: type)
        self.sourceNodeID = sourceNodeID
    }

    public var correctAnswer: QuizAnswer? {
        answers.first(where: \.isCorrect)
    }

    private static func defaultKnowledgeArea(for type: QuizType) -> QuizKnowledgeArea {
        switch type {
        case .chooseTranslation:
            .gestureMeaning
        case .chooseGesture, .performGesture:
            .gestureExecution
        case .theory:
            .signLanguageBasics
        }
    }
}

public struct QuizStudyMaterial: Identifiable, Hashable, Sendable {
    public let id: String
    public let title: String
    public let summary: String
    public let keyFacts: [String]
    public let area: QuizKnowledgeArea

    public init(id: String, title: String, summary: String, keyFacts: [String], area: QuizKnowledgeArea) {
        self.id = id
        self.title = title
        self.summary = summary
        self.keyFacts = keyFacts
        self.area = area
    }
}

public struct QuizMistakeRecord: Identifiable, Hashable, Codable, Sendable {
    public let id: UUID
    public let gesture: GestureType?
    public let knowledgeArea: QuizKnowledgeArea
    public var questionPrompt: String
    public var selectedAnswerTitle: String
    public let correctAnswerTitle: String
    public let sourceNodeID: String?
    public var attempts: Int
    public var lastMistakeDate: Date

    public init(
        id: UUID = UUID(),
        gesture: GestureType?,
        knowledgeArea: QuizKnowledgeArea,
        questionPrompt: String,
        selectedAnswerTitle: String,
        correctAnswerTitle: String,
        sourceNodeID: String?,
        attempts: Int = 1,
        lastMistakeDate: Date = Date()
    ) {
        self.id = id
        self.gesture = gesture
        self.knowledgeArea = knowledgeArea
        self.questionPrompt = questionPrompt
        self.selectedAnswerTitle = selectedAnswerTitle
        self.correctAnswerTitle = correctAnswerTitle
        self.sourceNodeID = sourceNodeID
        self.attempts = attempts
        self.lastMistakeDate = lastMistakeDate
    }
}

/// Model output awaiting validation by the question generator.
public struct QuestionDraft: Codable, Equatable, Sendable {
    public let prompt: String
    public let correctAnswer: String?
    public let wrongAnswers: [String]?
    public let hint: String

    public init(prompt: String, correctAnswer: String?, wrongAnswers: [String]?, hint: String) {
        self.prompt = prompt
        self.correctAnswer = correctAnswer
        self.wrongAnswers = wrongAnswers
        self.hint = hint
    }
}
