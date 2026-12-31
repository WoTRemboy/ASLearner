import Foundation

/// Private participation points. The host's LearningProgress policy remains independent.
nonisolated enum XPRules {
    static let round = 10
    static let dailyLimit = 3
    static let goal = 5
    static let task = 15
    static let levelStep = 100
    static let maximumWeeklyRounds = 7 * dailyLimit
    static let maximumUnboostedXP = maximumWeeklyRounds * round + 7 * goal + 3 * task
    static let maximumWeeklyXP = maximumUnboostedXP + maximumWeeklyRounds * round

    static func level(_ total: Int) -> Int { 1 + total / levelStep }
}

nonisolated struct XPReceipt {
    let previous: Int
    let round: Int
    let boost: Int
    let goal: Int
    let completed: [WeeklyTask]
    let clockBehind: Bool

    var awarded: Int { round + boost + goal + completed.count * XPRules.task }
    var total: Int { previous + awarded }
    var level: Int { XPRules.level(total) }
    var advanced: Bool { level > XPRules.level(previous) }
}

nonisolated extension PracticeWeek {
    var earnedXP: Int {
        (count(.rounds) + boostedRounds) * XPRules.round
            + count(.goals) * XPRules.goal + finished.count * XPRules.task
    }

    var finished: [WeeklyTask] { tasks.filter { count($0) >= $0.threshold } }
}

nonisolated struct ExperienceState: Codable, Equatable {
    private(set) var total = 0
    private(set) var week: PracticeWeek?
    var level: Int { XPRules.level(total) }

    init() {}

    func valid(for history: PracticeHistory) -> Bool {
        // Bound all persisted values before performing reward arithmetic.
        guard (0...300_000_000).contains(total), total.isMultiple(of: 5) else { return false }
        guard let week else { return total == 0 }
        guard week.lastDay != nil, week.supported(by: history) else { return false }
        return total >= week.earnedXP
    }

    /// Project a fresh week at midnight. Opening a screen never mutates the profile.
    func display(on day: Int) -> PracticeWeek? {
        guard let fresh = try? PracticeWeek(day: day) else { return nil }
        guard let week else { return fresh }
        if let last = week.lastDay, last > day { return nil }
        return week.monday == fresh.monday ? week : fresh
    }

    mutating func record(_ batch: RecallBatch, day: Int, goalReached: Bool, previousDay: Int?,
                         boosted: Bool = false) throws -> XPReceipt {
        guard let current = display(on: day), previousDay.map({ $0 <= day }) ?? true else {
            // An older local date cannot reopen a paid week, even after travel.
            return XPReceipt(previous: total, round: 0, boost: 0, goal: 0, completed: [], clockBehind: true)
        }
        var next = current
        try next.record(day: day, targets: batch.targets, daily: batch.daily, reached: goalReached, boosted: boosted)
        let newlyFinished = next.finished.filter { !current.finished.contains($0) }
        let receipt = XPReceipt(previous: total,
                                round: (next.count(.rounds) - current.count(.rounds)) * XPRules.round,
                                boost: (next.boostedRounds - current.boostedRounds) * XPRules.round,
                                goal: goalReached ? XPRules.goal : 0, completed: newlyFinished, clockBehind: false)
        total = receipt.total
        week = next
        return receipt
    }
}
