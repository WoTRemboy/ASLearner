import Foundation

/// A task measures exposure and return, never correctness or recognition.
nonisolated enum DailyQuest: String, CaseIterable {
    case first, twoRounds, threeRounds, twoSigns, threeSigns, lesson, twoLessons, revisit, setOrLessons

    var target: Int {
        switch self {
        case .first, .lesson, .revisit: 1
        case .twoRounds, .twoSigns, .twoLessons, .setOrLessons: 2
        case .threeRounds, .threeSigns: 3
        }
    }
}

nonisolated enum QuestChest: Int, CaseIterable, Codable, Identifiable {
    case bronze = 1, silver, gold
    var id: Int { rawValue }
    var coins: Int {
        switch self {
        case .bronze: 2
        case .silver: 0
        case .gold: 3
        }
    }
    var bit: Int { 1 << (rawValue - 1) }
}

nonisolated struct QuestDay: Codable, Equatable {
    let day: Int
    private var rounds = 0
    private var lessons = 0
    private var daily = false
    private var signs = 0
    private var repeated = false
    private var opened = 0

    init(day: Int) { self.day = day }

    var tasks: [DailyQuest] {
        guard let base = Daybook.date(20240101), let current = Daybook.date(day) else { return [] }
        // Noon GMT date labels give the same selection for a civil date in every zone.
        let pairs: [(DailyQuest, DailyQuest)] = [
            (.twoSigns, .twoLessons), (.twoRounds, .threeSigns),
            (.lesson, .revisit), (.setOrLessons, .twoLessons),
            (.twoSigns, .threeRounds), (.twoRounds, .revisit),
            (.lesson, .threeSigns), (.setOrLessons, .revisit)
        ]
        let n = Int(current.timeIntervalSince(base) / 86_400)
        let pair = pairs[(n % pairs.count + pairs.count) % pairs.count]
        return [.first, pair.0, pair.1]
    }

    func count(_ task: DailyQuest) -> Int {
        let value: Int
        switch task {
        case .first, .twoRounds, .threeRounds: value = rounds
        case .twoSigns, .threeSigns: value = signs.nonzeroBitCount
        case .lesson: value = lessons
        case .revisit: value = repeated ? 1 : 0
        case .setOrLessons: value = daily ? task.target : lessons
        case .twoLessons:
            value = (0..<10).filter { (signs & (31 << ($0 * 5))) != 0 }.count
        }
        return min(value, task.target)
    }

    var finished: Int { tasks.filter { count($0) == $0.target }.count }
    func claimed(_ tier: QuestChest) -> Bool { opened & tier.bit != 0 }
    func unlocked(_ tier: QuestChest) -> Bool { finished >= tier.rawValue }
    var available: [QuestChest] { QuestChest.allCases.filter { unlocked($0) && !claimed($0) } }

    mutating func record(_ batch: RecallBatch) {
        rounds = min(3, rounds + 1)
        if !batch.daily && !batch.extra { lessons = min(2, lessons + 1) }
        if batch.daily { daily = true }
        // A match must be across rounds, never two occurrences inside one round.
        let targets = batch.targets.reduce(0) { $0 | (1 << ($1.lesson * 5 + $1.sign)) }
        repeated = repeated || (targets & signs) != 0
        signs |= targets
    }

    mutating func open(_ tier: QuestChest) throws {
        guard unlocked(tier), !claimed(tier) else { throw PracticeContent.Invalid.content }
        opened |= tier.bit
    }

    func valid(history: PracticeHistory, week: PracticeWeek) -> Bool {
        guard Daybook.date(day) != nil, (1...3).contains(rounds), (0...2).contains(lessons),
              lessons + (daily ? 1 : 0) <= rounds, (1..<(1 << 50)).contains(signs),
              !repeated || rounds >= 2, rounds == 3 || signs.nonzeroBitCount <= 5 * rounds,
              repeated || signs.nonzeroBitCount >= rounds,
              (0...7).contains(opened), opened < (1 << finished) else { return false }
        guard week.supportsQuest(day: day, rounds: rounds, signs: signs, daily: daily) else { return false }
        if let row = history.book.days.first(where: { $0.id == day }) {
            guard row.rounds >= rounds, row.lessons >= lessons, !daily || row.daily else { return false }
        } else {
            // A future activation or purchase can suspend quests during a clock correction.
            // Saving practice must still work when the last quest date leaves a full calendar.
            guard history.book.isFull, let oldest = history.book.days.first, day < oldest.id else { return false }
        }
        for index in 0..<50 where signs & (1 << index) != 0 {
            if history.rounds(CardKey(lesson: index / 5, sign: index % 5)) == 0 { return false }
        }
        return true
    }
}

nonisolated struct QuestBoard {
    let progress: QuestDay
    let reserve: Int
    let until: Date?
    let remainingRounds: Int
    var canStart: Bool { reserve > 0 && until == nil && remainingRounds > 0 }
}

nonisolated struct QuestReceipt {
    let day: Int
    let finished: Int
    let newlyUnlocked: Int
}

nonisolated struct QuestState: Codable, Equatable {
    static let minutes = 15
    private(set) var latest: QuestDay?
    private var claims = [0, 0, 0]
    private var used = 0
    private var started: Date?
    private var updated: Date?
    private var lastDay: Int?
    init() {}

    var reserve: Int { claims[1] - used }
    var chestCoins: Int { claims[0] * QuestChest.bronze.coins + claims[2] * QuestChest.gold.coins }

    func valid(history: PracticeHistory, shop: ShopState, xp: ExperienceState, league: LeagueState) -> Bool {
        let bound = history.book.isFull ? 3_652_059 : history.book.days.count
        guard claims.count == 3, claims.allSatisfy({ (0...bound).contains($0) }),
              (0...claims[1]).contains(used), (started != nil) == (used > 0),
              chestCoins == shop.chestBonus else { return false }
        let boosted = (xp.week?.boostedRounds ?? 0) + (league.last?.boostedRounds ?? 0)
        guard used > 0 || boosted == 0 else { return false }
        guard let latest else {
            return claims == [0, 0, 0] && updated == nil && lastDay == nil
        }
        guard let updated, let lastDay, let label = Daybook.date(lastDay),
              latest.day <= lastDay, abs(label.timeIntervalSince(updated)) <= 26 * 3600,
              let week = xp.week, latest.valid(history: history, week: week) else { return false }
        if let started {
            guard started > .distantPast, started <= updated, started < .distantFuture else { return false }
        }
        for tier in QuestChest.allCases {
            let prior = claims[tier.rawValue - 1] - (latest.claimed(tier) ? 1 : 0)
            guard prior >= 0, history.book.isFull || prior < bound else { return false }
        }
        return true
    }

    private func current(on day: Int) -> QuestDay {
        if let latest, latest.day == day { return latest }
        return QuestDay(day: day)
    }

    func canAdvance(day: Int, at time: Date) -> Bool {
        time > .distantPast && time < .distantFuture &&
            day >= (lastDay ?? day) && time >= (updated ?? time)
    }

    // Check the frozen completion time, including on a retry. Expiry is exclusive.
    func activeUntil(at time: Date) -> Date? {
        guard let started, time >= started else { return nil }
        let end = started.addingTimeInterval(TimeInterval(Self.minutes * 60))
        return time < end ? end : nil
    }

    func board(day: Int, at time: Date, week: PracticeWeek) -> QuestBoard? {
        guard canAdvance(day: day, at: time) else { return nil }
        return QuestBoard(progress: current(on: day), reserve: reserve, until: activeUntil(at: time),
                          remainingRounds: XPRules.dailyLimit - week.rounds(on: day))
    }

    private mutating func checkpoint(_ day: Int, _ time: Date) {
        lastDay = day
        updated = time
    }

    mutating func record(_ batch: RecallBatch, day: Int) -> QuestReceipt {
        var next = current(on: day)
        let prior = next.finished
        next.record(batch)
        latest = next
        checkpoint(day, batch.ended)
        return QuestReceipt(day: day, finished: next.finished, newlyUnlocked: next.finished - prior)
    }

    mutating func claim(_ tier: QuestChest, day: Int, at time: Date) throws {
        guard canAdvance(day: day, at: time), var next = latest, next.day == day else {
            throw PracticeContent.Invalid.content
        }
        try next.open(tier)
        latest = next
        claims[tier.rawValue - 1] += 1
        checkpoint(day, time)
    }

    mutating func activate(day: Int, at time: Date, week: PracticeWeek) throws {
        guard board(day: day, at: time, week: week)?.canStart == true else { throw PracticeContent.Invalid.content }
        used += 1
        started = time
        checkpoint(day, time)
    }
}
