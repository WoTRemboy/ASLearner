import Foundation
import LearningDomain
import LearningProgress
import Testing

struct LearningProgressTests {
    private let instant = Date(timeIntervalSince1970: 1_800_000_000)
    private var service: ProgressService { ProgressService { [instant] in instant } }

    @Test func standaloneGestureAwardsRepeatIndependentlyOfCourseCredit() {
        var seed = ProgressState()
        seed.xp = 75
        seed.recognizedGestures = [.no, .yes, .hello, .help]
        seed.unlockedAchievementIDs = ["first-recognition", "legacy"]
        let event = RewardEvent.gesture(.thankYou, lessonID: "intro")
        let first = service.apply(event, to: seed)
        #expect(first.gainedXP == 25)
        #expect(first.didLevelUp)
        #expect(first.progress.level == 2)
        #expect(first.progress.levelProgress == 0)
        #expect(first.progress.nextLevelXP == 200)
        #expect(first.newAchievementIDs == ["first-lesson", "level-two", "five-gestures"])
        #expect(first.progress.unlockedAchievementIDs.contains("legacy"))
        #expect(first.progress.completedLearningNodeIDs.isEmpty)

        let repeated = service.apply(event, to: first.progress)
        #expect(repeated.gainedXP == 25)
        #expect(!repeated.didLevelUp)
        #expect(repeated.newAchievementIDs.isEmpty)
        #expect(repeated.progress.recognizedGestures.count == 5)
        #expect(repeated.progress.levelProgress == 0.25)
        let node = RewardEvent.node(StepID(rawValue: "intro"), kind: .theoreticalLesson, gesture: nil, xp: 10)
        let course = service.apply(node, to: repeated.progress)
        #expect(course.gainedXP == 10)
        #expect(course.progress.completedLearningNodeIDs == ["intro"])
        #expect(course.progress.completedLessonIDs == ["intro"])
    }

    @Test func dictionaryPracticeMaintainsStreakWithoutCourseCredit() {
        let event = RewardEvent.gesture(.yes, lessonID: nil)
        let first = service.apply(event, to: ProgressState())
        let tomorrow = ProgressService { [instant] in instant.addingTimeInterval(86_400) }
        let repeated = tomorrow.apply(event, to: first.progress)
        #expect(first.gainedXP == 0)
        #expect(repeated.progress.xp == 0)
        #expect(repeated.progress.recognizedGestures == [.yes])
        #expect(repeated.progress.completedLearningNodeIDs.isEmpty)
        #expect(repeated.progress.completedLessonIDs.isEmpty)
        #expect(repeated.progress.streak == 2)
    }

    @Test func standaloneQuizStoresEveryScoreAndUnlocksAtEightyPercent() {
        let zero = service.apply(.quiz(correct: 0, total: 3), to: ProgressState())
        #expect(zero.gainedXP == 10)
        #expect(zero.newAchievementIDs.isEmpty)
        let event = RewardEvent.quiz(correct: 4, total: 5)
        let pass = service.apply(event, to: zero.progress)
        #expect(pass.gainedXP == 48)
        #expect(pass.newAchievementIDs == ["quiz-master"])
        let repeatPass = service.apply(event, to: pass.progress)
        #expect(repeatPass.progress.xp == 106)
        #expect(repeatPass.newAchievementIDs == ["level-two"])
        let scores = repeatPass.progress.quizScores
        #expect(scores.map(\.correctAnswers) == [0, 4, 4])
        #expect(scores.map(\.totalQuestions) == [3, 5, 5])
        #expect(scores.allSatisfy { $0.date == instant })
        #expect(Set(scores.map(\.id)).count == 3)
    }

    @Test func ungradedNodeCannotCreateScoresOrQuizMastery() throws {
        var state = ProgressState()
        for kind in [StepKind.quiz, .checkpoint] {
            let event = RewardEvent.node(StepID(rawValue: kind.rawValue), kind: kind, gesture: nil, xp: 10)
            state = service.apply(event, to: state).progress
            #expect(state.quizScores.isEmpty)
            #expect(!state.unlockedAchievementIDs.contains("quiz-master"))
        }
        #expect(state.xp == 20)
        state.quizScores.append(QuizScore(date: instant, correctAnswers: 0, totalQuestions: 3))
        let data = try JSONEncoder().encode(state)
        #expect(try JSONDecoder().decode(ProgressState.self, from: data) == state)
    }

    @Test func replayPreservesStoredScoresAndEvaluatesMissingAchievements() {
        var seed = ProgressState()
        seed.completedLearningNodeIDs = ["quiz", "retired"]
        seed.xp = 99
        seed.quizScores = [QuizScore(date: instant, correctAnswers: 4, totalQuestions: 5)]
        seed.unlockedAchievementIDs = ["retired"]
        seed.quizMistakes = [QuizMistakeRecord(
            gesture: .hello, knowledgeArea: .gestureMeaning, questionPrompt: "Test",
            selectedAnswerTitle: "A", correctAnswerTitle: "B", sourceNodeID: nil, lastMistakeDate: instant
        )]
        let event = RewardEvent.node(StepID(rawValue: "quiz"), kind: .quiz, gesture: nil, xp: 25)
        let change = service.apply(event, to: seed)
        #expect(change.isReplay)
        #expect(change.gainedXP == 0)
        #expect(change.newAchievementIDs == ["quiz-master"])
        #expect(change.progress.unlockedAchievementIDs == ["retired", "quiz-master"])
        #expect(change.progress.completedLearningNodeIDs == seed.completedLearningNodeIDs)
        #expect(change.progress.completedLessonIDs.isEmpty)
        #expect(change.progress.quizScores == seed.quizScores)
        #expect(change.progress.quizMistakes == seed.quizMistakes)
        #expect(change.progress.xp == 99)
        #expect(service.apply(event, to: change.progress).progress == change.progress)
    }

    @Test func replayUsesLocalCalendarDaysAcrossSpringClockChange() throws {
        var calendar = Calendar(identifier: .gregorian)
        calendar.timeZone = try #require(TimeZone(identifier: "America/Los_Angeles"))
        func local(_ day: Int, _ hour: Int) throws -> Date {
            try #require(calendar.date(from: DateComponents(year: 2026, month: 3, day: day, hour: hour)))
        }
        let event = RewardEvent.node(StepID(rawValue: "done"), kind: .checkpoint, gesture: nil, xp: 40)
        func replay(_ state: ProgressState, at instant: Date) -> RewardTransition {
            ProgressService(calendar: calendar) { instant }.apply(event, to: state)
        }
        var seed = ProgressState()
        seed.streak = 3
        seed.lastStreakDate = try local(8, 10)
        seed.completedLearningNodeIDs = ["done"]
        let same = replay(seed, at: try local(8, 23))
        #expect(same.progress == seed)
        #expect(same.streakUpdate == nil)

        let midnight = try local(9, 0)
        let next = replay(same.progress, at: midnight)
        #expect(next.streakUpdate?.previousStreak == 3)
        #expect(next.streakUpdate?.currentStreak == 4)
        #expect(next.progress.lastStreakDate == midnight)
        #expect(next.gainedXP == 0)
        #expect(next.progress.quizScores.isEmpty)
        let gap = replay(next.progress, at: try local(11, 12))
        #expect(gap.streakUpdate?.previousStreak == 0)
        #expect(gap.streakUpdate?.gainedDays == 1)
        #expect(gap.progress.streak == 1)
        let reset = try local(11, 0)
        #expect(gap.progress.lastStreakDate == reset)
    }

    @Test func stepsUnlockOnlyTheirImmediateStoredSuccessor() {
        struct Step: CourseStep {
            let id: String
            var status: StepStatus
        }
        var path = [Step(id: "a", status: .available), Step(id: "b", status: .locked),
                    Step(id: "c", status: .locked)]
        #expect(service.complete(StepID(rawValue: "missing"), in: &path) == nil)
        #expect(service.complete(StepID(rawValue: "b"), in: &path) == nil)
        #expect(service.complete(StepID(rawValue: "a"), in: &path)?.status == .completed)
        #expect(service.complete(StepID(rawValue: "a"), in: &path)?.status == .completed)
        #expect(path.map(\.status) == [.completed, .available, .locked])
        #expect(service.completionRatio(for: path) == 1.0 / 3)
        #expect(service.completionRatio(for: [Step]()) == 0)

        // A replay cannot unlock new content added after the first completion.
        path[1].status = .locked
        #expect(service.complete(StepID(rawValue: "a"), in: &path)?.status == .completed)
        #expect(path.map(\.status) == [.completed, .locked, .locked])

        path[1].status = .skipped
        #expect(service.completionRatio(for: path) == 1.0 / 3)
        #expect(service.complete(StepID(rawValue: "b"), in: &path)?.status == .completed)
        #expect(path.map(\.status) == [.completed, .completed, .available])
    }
}
