import Foundation

/// One observed discrepancy per target in a completed practice round. Never infer a
/// comparison partner from an option position, the current priority or a doubt.
nonisolated struct MissedSign: Hashable {
    enum Source: Int, Codable {
        case meaning, guided, reverse, matching, description, story
    }
    let key: CardKey
    let other: Int
    let source: Source

    var pair: SignPair { SignPair(key, other) }
}

/// The catalogue is pinned. Each lesson has five signs and ten undirected pairs.
/// Original sign order also preserves "first" and "second" in the authored cue.
nonisolated struct SignPair: Hashable {
    let lesson: Int
    let first: Int
    let second: Int

    init(_ key: CardKey, _ other: Int) {
        lesson = key.lesson
        first = min(key.sign, other)
        second = max(key.sign, other)
    }

    var valid: Bool { (0..<10).contains(lesson) && first >= 0 && first < second && second < 5 }
    var members: [Int] { [first, second] }
    var keys: [CardKey] { members.map { CardKey(lesson: lesson, sign: $0) } }

    private static let perLesson = (0..<4).flatMap { a in ((a + 1)..<5).map { (a, $0) } }
    static let all = (0..<10).flatMap { topic in
        perLesson.map { SignPair(CardKey(lesson: topic, sign: $0.0), $0.1) }
    }

    func comparison(in content: PracticeContent) -> String? {
        guard valid else { return nil }
        return content.lessons[lesson].practice.contrasts.first { $0.members == members }?.cue
    }
}

/// Only the latest context and counters survive a save. No ordered response log.
/// The partner is personal data and must be covered by the separate opt-in.
nonisolated struct MistakeBook: Codable, Equatable {
    static let delay: TimeInterval = 86_400
    static let cap = 999_999

    struct Entry: Codable, Equatable {
        let other: Int
        let source: MissedSign.Source
        let count: Int
        let lastMiss: Date
        var retryFrom: Date
        var recovered: Date?
        var recoveries: Int

        var due: Date { retryFrom.addingTimeInterval(MistakeBook.delay) }
        var pending: Bool { recovered == nil }

        // A bounded per-sign row keeps the full 50-sign profile small.
        private enum CodingKeys: String, CodingKey {
            case other = "o", source = "s", count = "n", lastMiss = "m"
            case retryFrom = "t", recovered = "r", recoveries = "c"
        }
    }

    private var entries = Array<Entry?>(repeating: nil, count: 50)
    private var counts = Array(repeating: 0, count: SignPair.all.count)
    private static let indices = Dictionary(uniqueKeysWithValues: SignPair.all.enumerated().map { ($1, $0) })

    private static func index(_ key: CardKey) -> Int? {
        guard (0..<10).contains(key.lesson), (0..<5).contains(key.sign) else { return nil }
        return key.lesson * 5 + key.sign
    }

    subscript(_ key: CardKey) -> Entry? {
        guard let i = Self.index(key), entries.indices.contains(i) else { return nil }
        return entries[i]
    }

    func count(_ pair: SignPair) -> Int {
        guard let i = Self.indices[pair], counts.indices.contains(i) else { return 0 }
        return counts[i]
    }

    var tracked: [CardKey] {
        entries.indices.compactMap { i in
            entries[i] == nil ? nil : CardKey(lesson: i / 5, sign: i % 5)
        }
    }

    var pending: [CardKey] {
        tracked.filter { self[$0]?.pending == true }.sorted { self[$0]!.due < self[$1]!.due }
    }

    var recovered: [CardKey] {
        tracked.filter { self[$0]?.recovered != nil }.sorted { self[$0]!.recovered! > self[$1]!.recovered! }
    }

    var pairs: [SignPair] {
        SignPair.all.filter { count($0) > 0 }.sorted { count($0) > count($1) }
    }

    func due(at time: Date, excluding shown: Set<CardKey> = []) -> [CardKey] {
        pending.filter { !shown.contains($0) && self[$0]!.due <= time }
    }

    func valid(history: PracticeHistory) -> Bool {
        guard entries.count == 50, counts.count == 100,
              entries.compactMap({ $0 }).allSatisfy({ (1...Self.cap).contains($0.count) }),
              counts.allSatisfy({ (0...Self.cap).contains($0) })
        else { return false }
        var adjacent = Array(repeating: 0, count: 50)
        for (i, pair) in SignPair.all.enumerated() where counts[i] > 0 {
            let a = pair.lesson * 5 + pair.first, b = pair.lesson * 5 + pair.second
            guard counts[i] <= (entries[a]?.count ?? 0) + (entries[b]?.count ?? 0) else { return false }
            adjacent[a] += counts[i]
            adjacent[b] += counts[i]
        }
        for lesson in 0..<10 where !fitsKnownChoices(in: lesson) { return false }
        for key in tracked {
            guard let row = self[key], let index = Self.index(key),
                  history.rounds(key) > 0, count(SignPair(key, row.other)) > 0,
                  row.count <= adjacent[index],
                  (0...row.count).contains(row.recoveries),
                  row.lastMiss > .distantPast, row.due < .distantFuture,
                  row.retryFrom == row.lastMiss || row.retryFrom >= row.lastMiss.addingTimeInterval(Self.delay)
            else { return false }
            if let recovered = row.recovered {
                guard row.recoveries > 0, recovered >= row.due, recovered < .distantFuture else { return false }
            } else if row.recoveries == row.count && row.count < Self.cap { return false }
        }
        return true
    }

    /// Reserve each known latest choice first. A swap can share a single observation.
    /// The remaining observations inside any group of signs must fit the remaining
    /// error counts of those signs. Five signs have only 31 nonempty subsets.
    private func fitsKnownChoices(in lesson: Int) -> Bool {
        let rows = Array(entries[(lesson * 5)..<(lesson * 5 + 5)])
        var needs = [(members: Int, count: Int)]()
        for edge in (lesson * 10)..<(lesson * 10 + 10) where counts[edge] > 0 {
            let pair = SignPair.all[edge]
            let a = pair.first, b = pair.second
            let reserved = (rows[a]?.other == b ? 1 : 0) + (rows[b]?.other == a ? 1 : 0)
            // Two first errors with only one shared observation came
            // from one completed round, before any possible clock correction.
            if reserved == 2, counts[edge] == 1, rows[a]?.count == 1, rows[b]?.count == 1,
               rows[a]?.lastMiss != rows[b]?.lastMiss { return false }
            if counts[edge] > reserved {
                needs.append(((1 << a) | (1 << b), counts[edge] - reserved))
            }
        }
        if needs.isEmpty { return true }
        for mask in 1..<32 {
            var available = 0
            for i in 0..<5 where mask & (1 << i) != 0 {
                guard let row = rows[i] else { continue }
                if row.count == Self.cap { available = Int.max; break }
                available += row.count - 1
            }
            for need in needs where mask & need.members == need.members {
                available -= need.count
                if available < 0 { return false }
            }
        }
        return true
    }

    /// Swapping A and B in one assignment produces two targets, one pair.
    private mutating func add(_ misses: [MissedSign], at time: Date) throws {
        guard time > .distantPast, time.addingTimeInterval(Self.delay) < .distantFuture,
              Set(misses.map(\.key)).count == misses.count else { throw PracticeContent.Invalid.content }
        var seen = Set<SignPair>()
        for miss in misses {
            guard let index = Self.index(miss.key), let pair = Self.indices[miss.pair] else {
                throw PracticeContent.Invalid.content
            }
            let old = entries[index]
            // A device clock correction cannot shorten a pending interval.
            let from = max(time, old?.recovered ?? old?.retryFrom ?? time)
            entries[index] = Entry(other: miss.other, source: miss.source,
                                   count: min(Self.cap, (old?.count ?? 0) + 1),
                                   lastMiss: from, retryFrom: from, recoveries: old?.recoveries ?? 0)
            if seen.insert(miss.pair).inserted { counts[pair] = min(Self.cap, counts[pair] + 1) }
        }
    }

    private mutating func recover(_ key: CardKey, started: Date, at time: Date) throws {
        guard let index = Self.index(key), var row = entries[index], row.pending,
              row.due <= started, started <= time, time < .distantFuture else { throw PracticeContent.Invalid.content }
        row.recovered = time
        row.recoveries = min(Self.cap, row.recoveries + 1)
        entries[index] = row
    }

    /// The ordinary practice room emits .match only for an independent meaning choice.
    /// A later guided task in the round can never erase an earlier discrepancy.
    mutating func record(_ batch: RecallBatch, excluding shown: Set<CardKey>) throws {
        let keys = Set(batch.misses.map(\.key))
        for miss in batch.misses {
            guard batch.targets.contains(miss.key),
                  let event = batch.events.first(where: { $0.key == miss.key }),
                  event.signal == .miss || event.signal == .difficulty || event.signal == .request,
                  (!batch.extra && !batch.daily) || miss.source == .meaning && event.signal == .miss
            else { throw PracticeContent.Invalid.content }
        }
        try add(batch.misses, at: batch.ended)
        for event in batch.events where event.signal == .match {
            guard !event.nameShownEarlier, !keys.contains(event.key), !shown.contains(event.key) else { continue }
            if let entry = self[event.key], entry.pending, batch.started >= entry.due {
                try recover(event.key, started: batch.started, at: event.time)
            }
        }
    }

    /// Only the locked delayed choice can close an open item here. An uncertain
    /// answer defers that check without inventing a second mistake or a partner.
    mutating func record(_ attempt: MemoryAttempt, excluding shown: Set<CardKey>) throws {
        let question = attempt.question
        let key = question.key
        guard let index = Self.index(key), let row = entries[index], row.pending,
              !shown.contains(key), row.due <= question.started, question.started <= attempt.ended,
              question.valid(for: row.other), attempt.ended.addingTimeInterval(Self.delay) < .distantFuture
        else { throw PracticeContent.Invalid.content }
        if let choice = attempt.choice {
            guard question.options.contains(choice) else { throw PracticeContent.Invalid.content }
            if choice == key.sign {
                try recover(key, started: question.started, at: attempt.ended)
            } else {
                try add([MissedSign(key: key, other: choice, source: .meaning)], at: attempt.ended)
            }
        } else {
            entries[index]?.retryFrom = attempt.ended
        }
    }
}
