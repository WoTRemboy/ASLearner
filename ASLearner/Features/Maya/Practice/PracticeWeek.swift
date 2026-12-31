import Foundation

nonisolated enum WeeklyTask: String, CaseIterable {
    case days, rounds, goals, daily, themes, signs

    var threshold: Int {
        switch self {
        case .days: 3
        case .rounds: 5
        case .goals, .daily: 2
        case .themes: 6
        case .signs: 12
        }
    }
}

/// A single Monday–Sunday window. Only the union of target cards survives a round.
nonisolated struct PracticeWeek: Codable, Equatable {
    let monday: Int
    private var roundCounts = Array(repeating: 0, count: 7)
    private var boostCounts = Array(repeating: 0, count: 7)
    var boostedRounds: Int { boostCounts.reduce(0, +) }
    private var goalMask = 0
    private var dailyMask = 0
    private var signMask = 0

    private static let calendar: Calendar = {
        var value = Calendar(identifier: .gregorian)
        value.timeZone = .gmt
        return value
    }()

    init(day: Int) throws {
        guard let date = Daybook.date(day) else { throw PracticeContent.Invalid.content }
        let offset = (Self.calendar.component(.weekday, from: date) + 5) % 7
        guard let start = Self.calendar.date(byAdding: .day, value: -offset, to: date),
              Self.calendar.component(.era, from: start) == 1 else { throw PracticeContent.Invalid.content }
        monday = Daybook.id(start)
    }

    private func index(of day: Int) -> Int? {
        guard let start = Daybook.date(monday), let date = Daybook.date(day),
              let index = Self.calendar.dateComponents([.day], from: start, to: date).day,
              (0..<7).contains(index) else { return nil }
        return index
    }

    var lastDay: Int? {
        guard let start = Daybook.date(monday), let offset = roundCounts.lastIndex(where: { $0 > 0 }),
              let date = Self.calendar.date(byAdding: .day, value: offset, to: start) else { return nil }
        let id = Daybook.id(date)
        return id == 0 ? nil : id
    }

    var valid: Bool {
        guard let start = Daybook.date(monday), Self.calendar.component(.weekday, from: start) == 2,
              roundCounts.count == 7, roundCounts.allSatisfy({ (0...XPRules.dailyLimit).contains($0) }),
              boostCounts.count == 7, boostCounts.indices.allSatisfy({ (0...roundCounts[$0]).contains(boostCounts[$0]) }),
              (0..<(1 << 50)).contains(signMask) else { return false }
        var active = 0
        for index in roundCounts.indices where roundCounts[index] > 0 {
            active |= 1 << index
        }
        // Each uncapped round covers at most five targets. Extra rounds still add cards.
        return goalMask & ~active == 0 && dailyMask & ~active == 0 &&
            (active == 0 ? signMask == 0 : signMask != 0 && lastDay != nil) &&
            (roundCounts.contains(XPRules.dailyLimit) || signMask.nonzeroBitCount <= 5 * count(.rounds))
    }

    /// Legacy days and targets can predate XP. A credited value must still have evidence.
    func supported(by history: PracticeHistory) -> Bool {
        guard valid, lastDay == history.book.days.last?.id else { return false }
        var credited = 0
        for row in history.book.days.suffix(7) where row.id >= monday {
            guard let i = index(of: row.id), roundCounts[i] <= row.rounds,
                  dailyMask & (1 << i) == 0 || row.daily,
                  goalMask & (1 << i) == 0 || row.reached else { return false }
            credited += roundCounts[i]
        }
        guard credited == count(.rounds) else { return false }
        for i in 0..<50 where signMask & (1 << i) != 0 {
            if history.rounds(CardKey(lesson: i / 5, sign: i % 5)) == 0 { return false }
        }
        return true
    }

    var tasks: [WeeklyTask] {
        // Keep the six-week cycle continuous across years and before the anchor.
        guard let anchor = Daybook.date(20240101), let start = Daybook.date(monday),
              let distance = Self.calendar.dateComponents([.day], from: anchor, to: start).day
        else { return [] }
        let phase = (distance / 7 % 6 + 6) % 6
        let frequency: [WeeklyTask] = [.rounds, .goals, .daily]
        return [.days, frequency[phase % 3], phase.isMultiple(of: 2) ? .themes : .signs]
    }

    // The week includes all target cards, even those practised after the base XP cap.
    func supportsQuest(day: Int, rounds: Int, signs: Int, daily: Bool) -> Bool {
        if day < monday { return true }
        guard let i = index(of: day) else { return false }
        return rounds <= roundCounts[i] && signs & ~signMask == 0 && (!daily || dailyMask & (1 << i) != 0)
    }

    func rounds(on day: Int) -> Int {
        guard let index = index(of: day) else { return 0 }
        return roundCounts[index]
    }

    func count(_ task: WeeklyTask) -> Int {
        switch task {
        case .days: return roundCounts.filter { $0 > 0 }.count
        case .rounds: return roundCounts.reduce(0, +)
        case .goals: return goalMask.nonzeroBitCount
        case .daily: return dailyMask.nonzeroBitCount
        case .themes:
            return (0..<10).filter { signMask & (0b11111 << ($0 * 5)) != 0 }.count
        case .signs: return signMask.nonzeroBitCount
        }
    }

    mutating func record(day: Int, targets: Set<CardKey>, daily: Bool, reached: Bool, boosted: Bool = false) throws {
        guard let index = index(of: day), (1...5).contains(targets.count),
              targets.allSatisfy({ (0..<10).contains($0.lesson) && (0..<5).contains($0.sign) })
        else { throw PracticeContent.Invalid.content }
        if roundCounts[index] < XPRules.dailyLimit {
            roundCounts[index] += 1
            if boosted { boostCounts[index] += 1 }
        }
        if daily { dailyMask |= 1 << index }
        if reached { goalMask |= 1 << index }
        for key in targets {
            signMask |= 1 << (key.lesson * 5 + key.sign)
        }
    }

    private enum CodingKeys: CodingKey { case monday, roundCounts, boostCounts, goalMask, dailyMask, signMask }

    func encode(to encoder: Encoder) throws {
        var values = encoder.container(keyedBy: CodingKeys.self)
        try values.encode(monday, forKey: .monday)
        try values.encode(roundCounts, forKey: .roundCounts)
        if boostedRounds > 0 { try values.encode(boostCounts, forKey: .boostCounts) }
        try values.encode(goalMask, forKey: .goalMask)
        try values.encode(dailyMask, forKey: .dailyMask)
        try values.encode(signMask, forKey: .signMask)
    }

    init(from decoder: Decoder) throws {
        let values = try decoder.container(keyedBy: CodingKeys.self)
        monday = try values.decode(Int.self, forKey: .monday)
        roundCounts = try values.decode([Int].self, forKey: .roundCounts)
        if values.contains(.boostCounts) { boostCounts = try values.decode([Int].self, forKey: .boostCounts) }
        goalMask = try values.decode(Int.self, forKey: .goalMask)
        dailyMask = try values.decode(Int.self, forKey: .dailyMask)
        signMask = try values.decode(Int.self, forKey: .signMask)
        guard valid else { throw PracticeContent.Invalid.content }
    }
}
