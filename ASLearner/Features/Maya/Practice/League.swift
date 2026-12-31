import Foundation

/// Tiers and opponents are local to Maya practice. A place never changes XP.
nonisolated enum LeagueRules {
    static func destination(tier: Int, rank: Int) -> Int {
        if rank <= 3 { return min(3, tier + 1) }
        if rank >= 8 { return max(0, tier - 1) }
        return tier
    }

    enum Duel { case win, loss, draw }

    static func duel(score: Int, rival: Int) -> Duel {
        score == rival ? .draw : score > rival ? .win : .loss
    }

    static func sunday(_ monday: Int) throws -> Int {
        guard let start = Daybook.date(monday) else { throw PracticeContent.Invalid.content }
        // Daybook labels are represented by noon GMT, independent of the local UTC offset.
        return Daybook.id(start.addingTimeInterval(6 * 86_400))
    }
}

/// The previous active week needs no daily log or stored simulated results.
nonisolated struct LeagueResult: Codable, Equatable {
    let monday: Int
    let tier: Int
    let score: Int
    let opponent: Int?
    let boostedRounds: Int

    init(monday: Int, tier: Int, score: Int, opponent: Int?, boostedRounds: Int = 0) {
        self.monday = monday
        self.tier = tier
        self.score = score
        self.opponent = opponent
        self.boostedRounds = boostedRounds
    }

    private enum CodingKeys: CodingKey { case monday, tier, score, opponent, boostedRounds }

    init(from decoder: Decoder) throws {
        let values = try decoder.container(keyedBy: CodingKeys.self)
        monday = try values.decode(Int.self, forKey: .monday)
        tier = try values.decode(Int.self, forKey: .tier)
        score = try values.decode(Int.self, forKey: .score)
        opponent = try values.decodeIfPresent(Int.self, forKey: .opponent)
        boostedRounds = values.contains(.boostedRounds) ? try values.decode(Int.self, forKey: .boostedRounds) : 0
        guard unboostedScore != nil else { throw PracticeContent.Invalid.content }
    }

    // A bonus must have a paid base round. Old archives retain the original weekly ceiling.
    private var unboostedScore: Int? {
        guard (0...XPRules.maximumWeeklyRounds).contains(boostedRounds),
              (XPRules.round...XPRules.maximumWeeklyXP).contains(score), score.isMultiple(of: 5) else { return nil }
        let bonus = boostedRounds * XPRules.round
        let base = score - bonus
        return base >= bonus && base <= XPRules.maximumUnboostedXP ? base : nil
    }

    func finalBoard() throws -> LeagueTable {
        guard unboostedScore != nil, opponent.map({ (1...8).contains($0) }) ?? true else {
            throw PracticeContent.Invalid.content
        }
        return try LeagueTable(tier: tier, monday: monday, day: LeagueRules.sunday(monday), score: score)
    }

    /// Imported dates may predate league participation. Only reject impossible outcomes.
    func supported(by book: Daybook) -> Bool {
        guard let unboostedScore, let end = try? LeagueRules.sunday(monday), end >= monday else { return false }
        // Only dates that could have left the retained window may lack direct evidence.
        var evicted = 0
        if book.isFull, let first = book.days.first, first.id > monday,
           let start = Daybook.date(monday), let oldest = Daybook.date(first.id) {
            evicted = min(7, Int(oldest.timeIntervalSince(start) / 86_400))
        }
        let days = book.days.filter { (monday...end).contains($0.id) }
        let active = days.count + evicted
        let rounds = days.reduce(evicted * XPRules.dailyLimit) { sum, day in
            sum + min(XPRules.dailyLimit, day.rounds)
        }
        let goals = days.filter(\.reached).count + evicted
        let possible = rounds * XPRules.round + goals * XPRules.goal + min(3, active) * XPRules.task
        guard active > 0, boostedRounds <= rounds, unboostedScore <= possible else { return false }
        // A higher tier requires at least that many distinct earlier competitions.
        if tier > 0, !book.isFull {
            var weeks = Set<Int>()
            for row in book.days where row.id < monday {
                if let week = try? PracticeWeek(day: row.id) { weeks.insert(week.monday) }
                if weeks.count >= tier { return true }
            }
            return false
        }
        return true
    }

    func destination() throws -> Int {
        LeagueRules.destination(tier: tier, rank: try finalBoard().player.rank)
    }
}

nonisolated struct LeagueBoard {
    let monday: Int
    let tier: Int
    let table: LeagueTable
    let joined: Bool
    let opponent: Int?
    let last: LeagueResult?

    var standings: [LeagueTable.Row] {
        if joined { return table.rows }
        // Imported current-week XP is shown as a preview, outside the eight rival places.
        return table.rows.filter { $0.id != 0 }.map {
            LeagueTable.Row(id: $0.id, score: $0.score, rank: $0.rank - (score > $0.score ? 1 : 0))
        }
    }
    var rival: LeagueTable.Row? { table.rows.first { $0.id == opponent } }
    var rank: Int { table.player.rank }
    var score: Int { table.player.score }
}

nonisolated struct LeagueReceipt {
    let tier: Int
    let rank: Int
    let score: Int
    let climbed: Int
    let opponent: Int?
    let margin: Int?
}

nonisolated struct LeagueState: Codable, Equatable {
    private(set) var joined = false
    private(set) var opponent: Int?
    private(set) var last: LeagueResult?

    init() {}

    func valid(for xp: ExperienceState, book: Daybook) -> Bool {
        guard joined else { return opponent == nil && last == nil }
        guard let current = xp.week, current.earnedXP > 0, xp.total >= current.earnedXP,
              opponent.map({ (1...8).contains($0) }) ?? true else { return false }
        guard let last else { return true }
        return last.monday < current.monday && (try? last.destination()) != nil
            && last.score <= xp.total - current.earnedXP && last.supported(by: book)
    }

    /// Also used by a read-only Monday preview. Never settle an empty or imported week.
    private func projected(from saved: PracticeWeek?, to monday: Int) throws -> Self {
        guard let saved, joined, saved.monday != monday else { return self }
        guard saved.monday < monday else { throw PracticeContent.Invalid.content }
        var next = Self()
        next.last = LeagueResult(monday: saved.monday, tier: try last?.destination() ?? 0,
                                 score: saved.earnedXP, opponent: opponent, boostedRounds: saved.boostedRounds)
        return next
    }

    func board(xp: ExperienceState, day: Int) throws -> LeagueBoard {
        guard let current = xp.display(on: day) else { throw PracticeContent.Invalid.content }
        let state = try projected(from: xp.week, to: current.monday)
        let tier = try state.last?.destination() ?? 0
        let table = try LeagueTable(tier: tier, monday: current.monday, day: day, score: current.earnedXP)
        return LeagueBoard(monday: current.monday, tier: tier, table: table, joined: state.joined,
                           opponent: state.opponent, last: state.last)
    }

    mutating func select(_ id: Int?, monday: Int, day: Int, xp: ExperienceState) throws {
        let current = try board(xp: xp, day: day)
        guard current.joined, current.monday == monday,
              id.map({ (1...8).contains($0) }) ?? true else { throw PracticeContent.Invalid.content }
        opponent = id
    }

    mutating func record(before: ExperienceState, after: ExperienceState, day: Int) throws -> LeagueReceipt {
        let prior = try board(xp: before, day: day)
        self = try projected(from: before.week, to: prior.monday)
        joined = true
        let updated = try board(xp: after, day: day)
        return LeagueReceipt(tier: updated.tier, rank: updated.rank, score: updated.score,
                             climbed: prior.joined ? max(0, prior.rank - updated.rank) : 0,
                             opponent: updated.opponent, margin: updated.rival.map { updated.score - $0.score })
    }
}
