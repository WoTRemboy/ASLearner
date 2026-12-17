import Foundation
import LearningDomain

/// The prototype reports course completion separately from standalone exercises.
/// A completed node carries neither camera evidence nor a measured quiz submission.
public enum RewardEvent: Sendable {
    case node(StepID, kind: StepKind, gesture: GestureType?, xp: Int)
    case gesture(GestureType, lessonID: String?)
    case quiz(correct: Int, total: Int)
}

public struct RewardTransition: Sendable {
    public let progress: ProgressState
    public let gainedXP: Int
    public let didLevelUp: Bool
    public let isReplay: Bool
    public let streakUpdate: DayStreakUpdate?
    public let newAchievementIDs: Set<String>
}

public struct ProgressService: Sendable {
    private let calendar: Calendar
    private let now: @Sendable () -> Date

    public init(calendar: Calendar = .autoupdatingCurrent, now: @escaping @Sendable () -> Date = { Date() }) {
        self.calendar = calendar
        self.now = now
    }

    public func apply(_ event: RewardEvent, to original: ProgressState) -> RewardTransition {
        let instant = now()
        var progress = original
        var isReplay = false
        let gainedXP: Int

        switch event {
        case let .gesture(gesture, lessonID):
            // Dictionary attempts can improve coverage and maintain the streak (D9).
            gainedXP = lessonID == nil ? 0 : 25
            progress.recognizedGestures.insert(gesture)
            if let lessonID { progress.completedLessonIDs.insert(lessonID) }
        case let .quiz(correct, total):
            gainedXP = max(10, correct * 12)
            progress.quizScores.append(QuizScore(date: instant, correctAnswers: correct, totalQuestions: total))
        case let .node(step, kind, gesture, xp):
            isReplay = !progress.completedLearningNodeIDs.insert(step.rawValue).inserted
            gainedXP = isReplay ? 0 : xp
            if !isReplay {
                progress.completedLessonIDs.insert(step.rawValue)
                // A course step carries no score. Only the submitted answers do.
                if kind == .gesturePractice, let gesture {
                    progress.recognizedGestures.insert(gesture)
                }
            }
        }

        if !isReplay {
            progress.xp += gainedXP
            progress.level = progress.xp / ProgressState.xpPerLevel + 1
        }
        // Even a replay can start a new local day or unlock an outstanding badge.
        let streak = updateStreak(&progress, at: instant)
        let unlocked = earnedAchievements(progress).subtracting(original.unlockedAchievementIDs)
        progress.unlockedAchievementIDs.formUnion(unlocked)
        return RewardTransition(
            progress: progress, gainedXP: gainedXP, didLevelUp: progress.level > original.level,
            isReplay: isReplay, streakUpdate: streak, newAchievementIDs: unlocked
        )
    }

    private func updateStreak(_ progress: inout ProgressState, at instant: Date) -> DayStreakUpdate? {
        let today = calendar.startOfDay(for: instant)
        var previous = 0
        if let last = progress.lastStreakDate {
            guard !calendar.isDate(last, inSameDayAs: today) else { return nil }
            if let yesterday = calendar.date(byAdding: .day, value: -1, to: today),
               calendar.isDate(last, inSameDayAs: yesterday) {
                previous = progress.streak
            }
        }
        progress.streak = previous + 1
        progress.lastStreakDate = today
        return DayStreakUpdate(previousStreak: previous, currentStreak: progress.streak, date: today)
    }

    /// The quiz badge belongs to the submission, independently of the camera outcome.
    public static func quizBadge(for score: QuizScore) -> String? {
        score.percentage >= 0.8 ? "quiz-master" : nil
    }

    private func earnedAchievements(_ progress: ProgressState) -> Set<String> {
        var ids: Set<String> = []
        if !progress.completedLessonIDs.isEmpty { ids.insert("first-lesson") }
        if !progress.recognizedGestures.isEmpty { ids.insert("first-recognition") }
        if progress.recognizedGestures.count >= 5 { ids.insert("five-gestures") }
        if progress.level >= 2 { ids.insert("level-two") }
        ids.formUnion(progress.quizScores.compactMap(Self.quizBadge(for:)))
        return ids
    }
}

extension ProgressService {
    /// Store the validated answers before practice. A passing grade can earn its own badge.
    public func record(
        _ submission: QuizSubmission, target: GestureType, evidence: EvidenceKind,
        nominalXP: Int, in original: ProgressState
    ) -> RewardTransition? {
        guard nominalXP >= 0, !submission.id.step.rawValue.isEmpty,
              !original.containsQuizEvent(submission.id.id) else { return nil }
        var score = QuizScore(id: submission.id.id, date: now(), correctAnswers: submission.correct,
                              totalQuestions: submission.total)
        score.course = CourseQuiz(step: submission.id.step, answerTime: submission.elapsed,
                                  target: target, requiresMotion: evidence == .motion, nominalXP: nominalXP)
        var progress = original
        progress.quizScores.append(score)
        if let badge = Self.quizBadge(for: score) { progress.unlockedAchievementIDs.insert(badge) }
        return withoutXP(progress, from: original)
    }

    /// The host supplies its active submission and exercise independently of the incoming camera callback.
    public func record(
        _ result: PracticeResult, for active: QuizSubmissionID, activeAttempt: ExerciseAttempt,
        in original: ProgressState
    ) -> RewardTransition? {
        let attempt = result.attempt
        guard attempt == activeAttempt, attempt.origin == .quiz(active),
              !original.containsQuizEvent(attempt.id),
              let index = original.quizScores.firstIndex(where: { $0.id == active.id }),
              var quiz = original.quizScores[index].course, quiz.step == active.step,
              quiz.target == attempt.target, quiz.requiresMotion == (attempt.requiredEvidence == .motion),
              quiz.checks.last?.outcome != .accepted else { return nil }

        var progress = original
        switch result.outcome {
        case .skipped:
            quiz.append(.skipped, attemptID: attempt.id)
            progress.quizScores[index].course = quiz
            return withoutXP(progress, from: original)
        case .assessed(.accepted, _):
            guard quiz.nominalXP >= 0, !progress.xp.addingReportingOverflow(quiz.nominalXP).overflow else { return nil }
            quiz.append(.accepted, attemptID: attempt.id)
            progress.quizScores[index].course = quiz
            progress.recognizedGestures.insert(quiz.target)
            return apply(.node(quiz.step, kind: .quiz, gesture: nil, xp: quiz.nominalXP), to: progress)
        default:
            return nil
        }
    }

    private func withoutXP(_ progress: ProgressState, from original: ProgressState) -> RewardTransition {
        RewardTransition(
            progress: progress, gainedXP: 0, didLevelUp: false, isReplay: false, streakUpdate: nil,
            newAchievementIDs: progress.unlockedAchievementIDs.subtracting(original.unlockedAchievementIDs)
        )
    }
}
