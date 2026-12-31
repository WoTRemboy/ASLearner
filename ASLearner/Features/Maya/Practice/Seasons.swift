import Foundation

/// Calendar keys are the captured local Gregorian date. All arithmetic below is on civil labels.
nonisolated enum SeasonCalendar {
    static let target = 24
    static let frameTarget = 2

    static func end(_ day: Int) -> Int {
        var calendar = Calendar(identifier: .gregorian)
        calendar.timeZone = .gmt
        guard let date = Daybook.date(day), let range = calendar.range(of: .day, in: .month, for: date) else { return 0 }
        return day / 100 * 100 + range.upperBound - 1
    }

    static func goal(day: Int, joined: Int?) -> Int {
        let start = joined ?? day
        guard start / 100 == day / 100 else { return target }
        return min(target, 2 * (end(start) - start + 1))
    }

    // The three slots start at December, March, June or September. December belongs
    // to the following winter year. The season ID includes the year even for empty months.
    static func season(_ day: Int) -> Int { (day / 10_000 * 12 + day / 100 % 100) / 3 }

    static func months(_ season: Int) -> [Int] {
        (0..<3).map { offset in
            let position = season * 3 + offset - 1
            return position / 12 * 100 + position % 12 + 1
        }
    }
}

nonisolated struct MonthlyBadge: Codable, Equatable {
    let firstDay: Int
    let lastDay: Int
    let count: Int

    func supports(_ day: Int) -> Bool {
        if day == firstDay || day == lastDay { return true }
        return count > 2 && firstDay / 10_000 < day / 10_000 && day / 10_000 < lastDay / 10_000
    }
}

/// The first qualifying pair survives later annual replacements of the twelve badge slots.
nonisolated struct SeasonAward: Codable, Equatable {
    let first: Int
    let second: Int
}

nonisolated struct SeasonReceipt {
    let day: Int
    let gained: Int
    let credits: Int
    let goal: Int
    let badge: Bool
    let frame: Int?
}

/// Freeze the earned result even if a retry or an open recap spans a local month boundary.
nonisolated struct SeasonEntryState {
    let key: Int
    let credits: Int
    let goal: Int
    let gained: Int
    let badge: Bool
    let frame: Int?
    var month: Int { key % 100 }
    var unlocked: Bool { credits == goal }

    init?(board: SeasonBoard?, receipt: SeasonReceipt?) {
        if let receipt {
            key = receipt.day / 100
            goal = receipt.goal
            credits = min(goal, receipt.credits)
            gained = max(0, credits - (receipt.credits - receipt.gained))
            badge = receipt.badge
            frame = receipt.frame
        } else if let board {
            key = board.day / 100
            goal = board.goal
            credits = min(goal, board.credits)
            gained = 0
            badge = false
            frame = nil
        } else {
            return nil
        }
    }
}

nonisolated struct SeasonBoard {
    let day: Int
    let joined: Int?
    let goal: Int
    let credits: Int
    let finishedToday: Int
    let badges: [MonthlyBadge?]
    let awards: [SeasonAward?]
    let equipped: Int?

    var month: Int { day / 100 % 100 }
    var year: Int { day / 10_000 }
    var end: Int { SeasonCalendar.end(day) }
    var remaining: Int { max(0, goal - credits) }
    var unlocked: Bool { credits >= goal }
    var possible: Bool { remaining <= (end - day + 1) * 3 - (joined == nil ? 0 : finishedToday) }
    var season: Int { SeasonCalendar.season(day) }
    var index: Int { season % 4 }
    var months: [Int] { SeasonCalendar.months(season) }
    var frameReachable: Bool {
        let available = months.filter { $0 > day / 100 }.count + (!unlocked && possible ? 1 : 0)
        return stops.count + available >= SeasonCalendar.frameTarget
    }
    var stops: [Int] {
        months.compactMap { key in
            guard let date = badges[key % 100 - 1]?.lastDay, date / 100 == key else { return nil }
            return date
        }
    }
}

private extension Daybook.Day {
    // A lesson may cover several signs from one topic. Daily sets and extra
    // reviews can span topics. Earlier target sets are not retained.
    nonisolated var questCeiling: Int {
        if rounds >= 3 && lessons >= 2 { return 3 }
        return QuestDay(day: id).tasks.filter { task in
            switch task {
            case .first, .twoRounds, .threeRounds: rounds >= task.target
            case .twoSigns, .threeSigns: true
            case .twoLessons: daily || extras > 0 || lessons >= 2
            case .lesson: lessons > 0
            case .setOrLessons: daily || lessons >= task.target
            case .revisit: rounds >= 2
            }
        }.count
    }
}

nonisolated struct SeasonState: Codable, Equatable {
    private var joined: Int?
    private var through: Int?
    // Only this month's 31 daily counts, with no new round, answer or sign history.
    private var days = Array(repeating: 0, count: 31)
    private var badges = Array<MonthlyBadge?>(repeating: nil, count: 12)
    private var awards = Array<SeasonAward?>(repeating: nil, count: 4)
    private(set) var equipped: Int?
    init() {}

    func board(_ today: QuestDay) -> SeasonBoard {
        let day = today.day
        let credits = through.map { $0 / 100 == day / 100 } == true ? days.reduce(0, +) : 0
        return SeasonBoard(day: day, joined: joined, goal: SeasonCalendar.goal(day: day, joined: joined),
                           credits: credits, finishedToday: today.finished, badges: badges,
                           awards: awards, equipped: equipped)
    }

    mutating func wear(_ index: Int?) throws {
        if let index {
            guard awards.indices.contains(index), awards[index] != nil else { throw PracticeContent.Invalid.content }
        }
        equipped = index
    }

    mutating func record(_ receipt: QuestReceipt) throws -> SeasonReceipt {
        let day = receipt.day
        guard Daybook.date(day) != nil, day >= (through ?? day), (1...3).contains(receipt.finished),
              (0...receipt.finished).contains(receipt.newlyUnlocked) else { throw PracticeContent.Invalid.content }
        let first = joined == nil
        if first { joined = day }
        if let through, through / 100 != day / 100 { days = Array(repeating: 0, count: 31) }
        through = day
        let slot = day % 100 - 1
        let gain = receipt.finished - days[slot]
        // A v7 profile can join after today's quests. Import only today's verified total,
        // only on the first new saved round. Thereafter every delta must match the receipt.
        guard first || gain == receipt.newlyUnlocked else { throw PracticeContent.Invalid.content }
        days[slot] = receipt.finished
        let credits = days.reduce(0, +)
        let goal = SeasonCalendar.goal(day: day, joined: joined)
        let earned = credits >= goal && credits - gain < goal
        var frame: Int?
        if earned {
            let index = day / 100 % 100 - 1
            let prior = badges[index]
            guard prior.map({ $0.lastDay / 10_000 < day / 10_000 }) ?? true else { throw PracticeContent.Invalid.content }
            badges[index] = MonthlyBadge(firstDay: prior?.firstDay ?? day, lastDay: day, count: (prior?.count ?? 0) + 1)
            let season = SeasonCalendar.season(day)
            let dates = badges.compactMap { $0?.lastDay }.filter { SeasonCalendar.season($0) == season }.sorted()
            if awards[season % 4] == nil, dates.count >= SeasonCalendar.frameTarget {
                awards[season % 4] = SeasonAward(first: dates[0], second: dates[1])
                frame = season % 4
            }
        }
        return SeasonReceipt(day: day, gained: gain, credits: credits, goal: goal, badge: earned, frame: frame)
    }

    func valid(book: Daybook, quests: QuestState) -> Bool {
        guard badges.count == 12, awards.count == 4, days.count == 31, days.allSatisfy({ (0...3).contains($0) })
        else { return false }
        guard let joined, let through else { return self == SeasonState() }
        guard Daybook.date(joined) != nil, Daybook.date(through) != nil, joined <= through,
              let today = quests.latest, today.day == through, days[through % 100 - 1] == today.finished
        else { return false }
        if let equipped, !awards.indices.contains(equipped) || awards[equipped] == nil { return false }
        // A future activation or shop action can suspend rewards while practice continues.
        // A date predating a full retained window may legitimately have lost its calendar row.
        let oldest = book.days.first?.id ?? 0
        func recorded(_ day: Int) -> Bool {
            guard Daybook.date(day) != nil, (joined...through).contains(day) else { return false }
            return (book.isFull && day < oldest) || book.days.contains { $0.id == day }
        }
        guard recorded(joined) else { return false }
        var credits = 0
        let goal = SeasonCalendar.goal(day: through, joined: joined)
        var crossed: Int?
        for i in days.indices where days[i] > 0 {
            let date = through / 100 * 100 + i + 1
            guard recorded(date) else { return false }
            if let row = book.days.first(where: { $0.id == date }), days[i] > row.questCeiling { return false }
            credits += days[i]
            if crossed == nil && credits >= goal { crossed = date }
        }
        if joined / 100 == through / 100 && days[joined % 100 - 1] == 0 { return false }
        let latest = badges[through / 100 % 100 - 1]?.lastDay
        guard latest.flatMap({ $0 / 100 == through / 100 ? $0 : nil }) == crossed else { return false }
        let firstMonthGoal = SeasonCalendar.goal(day: joined, joined: joined)
        let active = Dictionary(grouping: book.days.filter { (joined...through).contains($0.id) }) { $0.id / 100 }
        // Count the available steps. Only days strictly before a full retained
        // window may be missing, including the prefix of a partly evicted month.
        func enoughDays(through date: Int) -> Bool {
            let key = date / 100
            let earliest = max(joined, key * 100 + 1)
            let expired = book.isFull ? max(0, min(oldest, date + 1) - earliest) : 0
            let needed = key == joined / 100 ? firstMonthGoal : SeasonCalendar.target
            var capacity = 3 * expired
            for row in active[key] ?? [] {
                if row.id > date || capacity >= needed { break }
                capacity += row.questCeiling
            }
            return capacity >= needed
        }
        func possibleYears(_ start: Int, _ end: Int) -> Int {
            let month = start / 100 % 100
            let firstYear = start / 10_000, lastYear = end / 10_000
            let oldestYear = oldest / 10_000
            let previous = oldestYear - (oldest / 100 % 100 <= month ? 1 : 0)
            var years = book.isFull ? max(0, min(previous, lastYear) - firstYear + 1) : 0
            for (key, dates) in active where key % 100 == month && (firstYear...lastYear).contains(key / 100) {
                if let last = dates.last, enoughDays(through: last.id) { years += 1 }
            }
            // The last award itself may precede the first retained activity in
            // that month during an extended correction of the device clock.
            if book.isFull, end < oldest, end / 100 == oldest / 100, active[end / 100] == nil {
                years += 1
            }
            return years
        }
        var firstPairs = [Int: [Int]]()
        for (slot, badge) in badges.enumerated() {
            guard let badge else { continue }
            let start = badge.firstDay, end = badge.lastDay
            guard recorded(start), recorded(end), start <= end,
                  start / 100 % 100 == slot + 1, end / 100 % 100 == slot + 1,
                  (1...(end / 10_000 - start / 10_000 + 1)).contains(badge.count),
                  (badge.count == 1) == (start == end),
                  badge.count <= 2 || badge.count <= possibleYears(start, end) else { return false }
            for date in Set([start, end]) {
                guard enoughDays(through: date) else { return false }
                firstPairs[SeasonCalendar.season(date), default: []].append(date)
            }
        }
        for (season, dates) in firstPairs where dates.count >= SeasonCalendar.frameTarget {
            guard let award = awards[season % 4], award.second <= dates.sorted()[1] else { return false }
        }
        for (index, award) in awards.enumerated() {
            guard let award else { continue }
            let a = award.first, b = award.second
            guard recorded(a), recorded(b), a / 100 < b / 100,
                  enoughDays(through: a), enoughDays(through: b),
                  SeasonCalendar.season(a) == SeasonCalendar.season(b), SeasonCalendar.season(a) % 4 == index,
                  badges[a / 100 % 100 - 1]?.supports(a) == true, badges[b / 100 % 100 - 1]?.supports(b) == true
            else { return false }
        }
        return true
    }
}
