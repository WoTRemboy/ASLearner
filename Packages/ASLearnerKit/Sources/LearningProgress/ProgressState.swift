import Foundation
import LearningDomain

/// A value owned by the host. Reading and saving it are separate from applying a reward.
public struct ProgressState: Codable, Equatable, Sendable {
    public var xp = 0
    public var level = 1
    public var streak = 0
    public var lastStreakDate: Date?
    public var completedLessonIDs: Set<String> = []
    public var completedLearningNodeIDs: Set<String> = []
    public var recognizedGestures: Set<GestureType> = []
    public var quizScores: [QuizScore] = []
    public var quizMistakes: [QuizMistakeRecord] = []
    public var unlockedAchievementIDs: Set<String> = []

    public init() {}

    static let xpPerLevel = 100

    public var levelProgress: Double {
        Double(xp % Self.xpPerLevel) / Double(Self.xpPerLevel)
    }

    public var nextLevelXP: Int { level * Self.xpPerLevel }
}

public struct QuizScore: Codable, Identifiable, Hashable, Sendable {
    public let id: UUID
    public let date: Date
    public let correctAnswers: Int
    public let totalQuestions: Int
    /// Absent on legacy and standalone scores. Neither implies a pending camera reward.
    public internal(set) var course: CourseQuiz?

    public init(id: UUID = UUID(), date: Date, correctAnswers: Int, totalQuestions: Int) {
        self.id = id
        self.date = date
        self.correctAnswers = correctAnswers
        self.totalQuestions = totalQuestions
    }

    public var percentage: Double {
        guard totalQuestions > 0 else { return 0 }
        return Double(correctAnswers) / Double(totalQuestions)
    }
}

public struct DayStreakUpdate: Equatable, Sendable {
    public let previousStreak: Int
    public let currentStreak: Int
    public let date: Date

    public var gainedDays: Int { max(0, currentStreak - previousStreak) }
}
