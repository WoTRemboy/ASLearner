import Foundation

/// These milestones describe Maya practice only. There is no link to learner awards.
nonisolated enum Trophy: String, CaseIterable, Codable {
    case first, daily, extra, streak3, streak7, streak30
    case signs10, signs25, signs50, themes, goal, goals7

    var threshold: Int {
        switch self {
        case .first, .daily, .extra, .goal: 1
        case .streak3: 3
        case .streak7, .goals7: 7
        case .streak30: 30
        case .signs10, .themes: 10
        case .signs25: 25
        case .signs50: 50
        }
    }
}

nonisolated struct TrophyStatus: Identifiable {
    let id: Trophy
    let count: Int
    let earned: Bool
    let date: Int?
}

nonisolated struct HabitReceipt {
    let rounds: Int
    let target: Int?
    let reached: Bool
    let streak: Int
    let firstToday: Bool
    let newAwards: [Trophy]
    var xp: XPReceipt?
    var league: LeagueReceipt?
    var shop: ShopReceipt?
    var quests: QuestReceipt?
    var season: SeasonReceipt?
}

nonisolated struct HabitState: Codable, Equatable {
    private struct Unlock: Codable, Equatable {
        let id: Trophy
        let date: Int?
    }
    private(set) var target = 1
    private(set) var streak = PracticeStreak()
    private(set) var goalsReached = 0
    private var unlocked: [Unlock] = []
    var total: Int { unlocked.count }

    init(history: PracticeHistory) {
        streak.advance(from: Daybook(), to: history.book)
        // Seed verifiable milestones silently. Legacy days had no goal or unlock times.
        unlocked = available(history).map { Unlock(id: $0, date: nil) }
    }

    func valid(for history: PracticeHistory) -> Bool {
        let days = history.book.days
        guard (1...3).contains(target), streak.valid(for: history.book), (0...3_652_059).contains(goalsReached),
              days.isEmpty == (streak.best == 0),
              days.filter(\.reached).count <= goalsReached,
              Set(unlocked.map(\.id)).count == unlocked.count,
              unlocked.allSatisfy({ $0.date.map { Daybook.date($0) != nil } ?? true }),
              available(history).isEmpty else { return false }
        // An earned daily or extra badge can outlive its last visible day.
        let counts = progress(history)
        return unlocked.allSatisfy {
            $0.id == .daily || $0.id == .extra || counts[$0.id, default: 0] >= $0.id.threshold
        }
    }

    mutating func select(_ value: Int) throws {
        guard (1...3).contains(value) else { throw PracticeContent.Invalid.content }
        // Daybook snapshots this preference only when a new date first gains a round.
        target = value
    }

    private func progress(_ history: PracticeHistory) -> [Trophy: Int] {
        let days = history.book.days
        var themes = 0
        var signs = 0
        for lesson in 0..<10 {
            let covered = (0..<5).filter { history.rounds(CardKey(lesson: lesson, sign: $0)) > 0 }.count
            signs += covered
            if covered > 0 { themes += 1 }
        }
        return [.first: days.isEmpty ? 0 : 1, .daily: days.contains(where: \.daily) ? 1 : 0,
                .extra: days.contains { $0.extras > 0 } ? 1 : 0,
                .streak3: streak.best, .streak7: streak.best, .streak30: streak.best,
                .signs10: signs, .signs25: signs, .signs50: signs, .themes: themes,
                .goal: goalsReached, .goals7: goalsReached]
    }

    private func available(_ history: PracticeHistory) -> [Trophy] {
        let counts = progress(history)
        let earned = Set(unlocked.map(\.id))
        return Trophy.allCases.filter { !earned.contains($0) && counts[$0, default: 0] >= $0.threshold }
    }

    func gallery(_ history: PracticeHistory) -> [TrophyStatus] {
        let counts = progress(history)
        let earned = Set(unlocked.map(\.id))
        return unlocked.map { TrophyStatus(id: $0.id, count: $0.id.threshold, earned: true, date: $0.date) }
            + Trophy.allCases.filter { !earned.contains($0) }.map {
                TrophyStatus(id: $0, count: counts[$0, default: 0], earned: false, date: nil)
            }
    }

    mutating func advance(before: Daybook, history: PracticeHistory, day: Int, covering: [Int] = []) throws -> HabitReceipt {
        guard let row = history.book.days.first(where: { $0.id == day }) else {
            throw PracticeContent.Invalid.content
        }
        let earlier = before.days.first { $0.id == day }
        let reached = row.reached && earlier?.reached != true
        if reached { goalsReached += 1 }
        streak.advance(from: before, to: history.book, covering: covering)
        let additions = available(history)
        unlocked.insert(contentsOf: additions.map { Unlock(id: $0, date: day) }, at: 0)
        return HabitReceipt(rounds: row.rounds, target: row.goal, reached: reached,
                            streak: streak.current(book: history.book, today: day),
                            firstToday: earlier == nil, newAwards: additions)
    }
}
