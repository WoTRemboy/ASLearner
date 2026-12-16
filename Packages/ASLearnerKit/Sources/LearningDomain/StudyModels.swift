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

    // Keep the earlier raw values decodable. Slovo classes have independent identities.
    case rslHello = "slovo-476"
    case rslI = "slovo-718"
    case rslYou = "slovo-711"
    case rslName = "slovo-592"
    case rslBye = "slovo-474"
    case rslYes = "slovo-900"
    case rslGood = "slovo-540"
    case rslBad = "slovo-766"
    case rslUnderstand = "slovo-693"
    case rslHelp = "slovo-933"
    case rslFamily = "slovo-516"
    case rslMother = "slovo-901"
    case rslFather = "slovo-521"
    case rslChild = "slovo-604"
    case rslFriend = "slovo-630"
    case rslWho = "slovo-760"
    case rslWhat = "slovo-733"
    case rslWhen = "slovo-734"
    case rslHowMany = "slovo-840"
    case rslWhy = "slovo-566"
    case rslHouse = "slovo-528"
    case rslRoom = "slovo-553"
    case rslKey = "slovo-727"
    case rslOpen = "slovo-818"
    case rslClose = "slovo-856"
    case rslFood = "slovo-549"
    case rslBread = "slovo-651"
    case rslWater = "slovo-662"
    case rslDrink = "slovo-449"
    case rslCup = "slovo-776"
    case rslSchool = "slovo-722"
    case rslBook = "slovo-548"
    case rslRead = "slovo-695"
    case rslPaper = "slovo-682"
    case rslWrite = "slovo-509"
    case rslOne = "slovo-555"
    case rslTwo = "slovo-621"
    case rslThree = "slovo-707"
    case rslFour = "slovo-737"
    case rslFive = "slovo-602"
    case rslYesterday = "slovo-554"
    case rslToday = "slovo-653"
    case rslTomorrow = "slovo-582"
    case rslMorning = "slovo-597"
    case rslEvening = "slovo-715"
    case rslStore = "slovo-543"
    case rslBuy = "slovo-911"
    case rslPrice = "slovo-641"
    case rslMoney = "slovo-744"
    case rslPay = "slovo-503"

    public var isSlovo: Bool { rawValue.hasPrefix("slovo-") }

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
