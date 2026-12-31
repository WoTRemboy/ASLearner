import CryptoKit
import Foundation
import Observation

/// Shared by the course, profile and dictionary within the app. The schedule and its opt-in flag share one atomic snapshot.
@Observable @MainActor final class PracticeMemory {
    private nonisolated struct Snapshot: Codable {
        var enabled = false
        var schedule = ReviewSchedule()
        var history: PracticeHistory?
        var habits: HabitState?
        var experience: ExperienceState?
        var league: LeagueState?
        var shop: ShopState?
        var quests: QuestState?
        var seasons: SeasonState?
        var mistakes: MistakeBook?

        var valid: Bool {
            guard schedule.valid else { return false }
            guard let history else { return habits == nil && experience == nil && league == nil && shop == nil && quests == nil && seasons == nil && mistakes == nil }
            guard let habits, let experience, let league, let shop, let quests, let seasons,
                  enabled || !shop.armed else { return false }
            return history.valid && habits.valid(for: history) && experience.valid(for: history)
                && league.valid(for: experience, book: history.book)
                && shop.valid(book: history.book, habits: habits, xp: experience)
                && quests.valid(history: history, shop: shop, xp: experience, league: league)
                && seasons.valid(book: history.book, quests: quests)
                && (mistakes?.valid(history: history) ?? true)
        }
    }

    /// The checksum detects damaged bytes. It does not authenticate the device owner.
    private nonisolated struct Envelope: Codable {
        let version: Int
        let pin: String
        let payload: Data
        let checksum: Data
    }

    private enum Failure: Error { case invalid, changed }
    private static let legacyLimit = 64 * 1024
    private static let limit = legacyLimit + 16 * 1024
    // A just-shown example is assisted in this foreground session. Never written.
    private var shown: [CardKey: Date] = [:]
    private let file: URL?
    @ObservationIgnored private var lastBytes: Data?
    private var snapshot = Snapshot()
    private(set) var generation = UUID()
    private(set) var broken = false

    var mistakes: MistakeBook? { enabled ? snapshot.mistakes : nil }
    var history: PracticeHistory? { enabled ? snapshot.history : nil }
    var habits: HabitState? { enabled ? snapshot.habits : nil }
    var shop: ShopState? { enabled ? snapshot.shop : nil }
    var experience: ExperienceState? { enabled ? snapshot.experience : nil }

    func questBoard(at time: Date, zone: TimeZone = .current) -> QuestBoard? {
        guard let history, let shop, let experience, let quests = snapshot.quests,
              let day = ReviewSchedule.day(time, zone: zone), shop.canAct(on: day, book: history.book),
              let week = experience.display(on: day) else { return nil }
        return quests.board(day: day, at: time, week: week)
    }

    var equippedFrame: Int? { enabled ? snapshot.seasons?.equipped : nil }

    func seasonBoard(at time: Date, zone: TimeZone = .current) -> SeasonBoard? {
        guard let tasks = questBoard(at: time, zone: zone) else { return nil }
        return snapshot.seasons?.board(tasks.progress)
    }

    func equipFrame(_ index: Int?, displayedDay: Int, generation: UUID,
                    now: Date = .now, zone: TimeZone = .current) throws {
        guard enabled, generation == self.generation,
              seasonBoard(at: now, zone: zone)?.day == displayedDay,
              var seasons = snapshot.seasons else { throw Failure.changed }
        guard index != seasons.equipped else { return }
        try seasons.wear(index)
        var next = snapshot
        next.seasons = seasons
        try save(next)
    }

    func leagueBoard(day: Int) -> LeagueBoard? {
        guard let history, let experience, let league = snapshot.league,
              (history.book.days.last?.id ?? day) <= day else { return nil }
        return try? league.board(xp: experience, day: day)
    }
    var scheduleOnly: Bool { lastBytes != nil && snapshot.history == nil }
    var persistent: Bool { file != nil }
    var paused: Bool { !enabled && lastBytes != nil }
    var enabled: Bool { !broken && snapshot.enabled }
    var schedule: ReviewSchedule { enabled ? snapshot.schedule : ReviewSchedule() }

    static func open() -> PracticeMemory {
        let directory = URL.applicationSupportDirectory.appending(path: "MayaPractice", directoryHint: .isDirectory)
        return PracticeMemory(file: directory.appending(path: "Schedule.json"))
    }

    init(file: URL?) {
        self.file = file
        reload()
    }

    func reload() {
        generation = UUID()
        shown = [:]
        guard let file else { return }
        snapshot = Snapshot()
        lastBytes = nil
        broken = false
        do {
            guard let bytes = try read(file) else { return }
            let envelope = try JSONDecoder().decode(Envelope.self, from: bytes)
            guard (1...9).contains(envelope.version), envelope.pin == PracticeContentPin.profile,
                  envelope.version == 9 || bytes.count <= Self.legacyLimit,
                  envelope.checksum == Data(SHA256.hash(data: envelope.payload)) else { throw Failure.invalid }
            var value = try JSONDecoder().decode(Snapshot.self, from: envelope.payload)
            guard (value.history == nil) == (envelope.version == 1),
                  (value.habits != nil) == (envelope.version >= 3),
                  (value.experience != nil) == (envelope.version >= 4),
                  (value.league != nil) == (envelope.version >= 5),
                  (value.shop != nil) == (envelope.version >= 6),
                  (value.quests != nil) == (envelope.version >= 7),
                  (value.seasons != nil) == (envelope.version >= 8),
                  (value.mistakes != nil) == (envelope.version == 9) else { throw Failure.invalid }
            if envelope.version == 2, let history = value.history {
                guard history.valid, history.book.days.allSatisfy({ $0.goal == nil }) else { throw Failure.invalid }
                value.habits = HabitState(history: history)
            }
            if (2...3).contains(envelope.version) {
                // Old counters cannot establish eligible rounds, paid bonuses or weekly targets.
                value.experience = ExperienceState()
            }
            if (2...4).contains(envelope.version) { value.league = LeagueState() }
            if (2...5).contains(envelope.version) {
                // Never turn historical practice or existing XP into coins.
                value.shop = ShopState()
                if !value.enabled { value.shop?.pause() }
            }
            // Historic summaries have no daily target sets or reward receipts.
            if (2...6).contains(envelope.version) { value.quests = QuestState() }
            if (2...7).contains(envelope.version) { value.seasons = SeasonState() }
            guard value.valid else { throw Failure.invalid }
            lastBytes = bytes
            snapshot = value
        } catch {
            broken = true
        }
    }

    func setEnabled(_ value: Bool) throws {
        guard !broken else { throw Failure.invalid }
        guard enabled != value else { return }
        var next = snapshot
        next.enabled = value
        if !value { next.shop?.pause() }
        if value && lastBytes == nil && next.history == nil {
            let history = try PracticeHistory()
            next.history = history
            next.habits = HabitState(history: history)
            next.experience = ExperienceState()
            next.league = LeagueState()
            next.shop = ShopState()
            next.quests = QuestState()
            next.seasons = SeasonState()
        }
        try save(next)
    }

    /// Existing v1 profiles keep their schedule-only consent until explicitly upgraded.
    func enableHistory() throws {
        guard enabled, history == nil else { throw Failure.changed }
        var next = snapshot
        let history = try PracticeHistory(legacyDaily: next.schedule.lastDay)
        next.history = history
        next.habits = HabitState(history: history)
        next.experience = ExperienceState()
        next.league = LeagueState()
        next.shop = ShopState()
        next.quests = QuestState()
        next.seasons = SeasonState()
        try save(next)
    }

    /// Disabling the extra consent also removes its data, leaving the schedule and rewards intact.
    func setMistakes(_ value: Bool, generation: UUID) throws {
        guard enabled, history != nil, generation == self.generation, (mistakes != nil) != value
        else { throw Failure.changed }
        var next = snapshot
        next.mistakes = value ? MistakeBook() : nil
        try save(next)
        shown = [:]
    }

    func markAssisted(_ keys: [CardKey], at time: Date = .now) {
        // A paused learner can open cards, then resume within the same visit.
        // Remember exposure transiently without changing the paused profile.
        guard !broken, let mistakes = snapshot.mistakes else { return }
        for key in keys where mistakes[key]?.pending == true { shown[key] = time }
    }

    func assisted(at time: Date) -> Set<CardKey> {
        Set(shown.compactMap { key, date in time < date.addingTimeInterval(MistakeBook.delay) ? key : nil })
    }

    func reviewCandidate(in lesson: Int, at time: Date = .now) -> MissedSign? {
        guard let mistakes,
              let key = mistakes.due(at: time, excluding: assisted(at: time)).first(where: { $0.lesson == lesson }),
              let entry = mistakes[key] else { return nil }
        return MissedSign(key: key, other: entry.other, source: entry.source)
    }

    func memoryQuestion(content: PracticeContent, at time: Date = .now) -> MemoryQuestion? {
        guard let mistakes, let key = mistakes.due(at: time, excluding: assisted(at: time)).first,
              let entry = mistakes[key] else { return nil }
        return MemoryQuestion(content: content, generation: generation, key: key, partner: entry.other, at: time)
    }

    /// Keep the optional check outside XP, coverage, calendar, daily sets and scheduling.
    func review(_ attempt: MemoryAttempt) throws {
        let question = attempt.question
        guard generation == question.generation, var book = mistakes else { throw Failure.changed }
        let exposed = assisted(at: question.started)
        guard book.due(at: question.started, excluding: exposed).first == question.key
        else { throw Failure.changed }
        try book.record(attempt, excluding: exposed)
        var next = snapshot
        next.mistakes = book
        try save(next)
    }

    func setGoal(_ value: Int, generation: UUID) throws {
        guard enabled, self.generation == generation, var habits else { throw Failure.changed }
        guard value != habits.target else { return }
        try habits.select(value)
        var next = snapshot
        next.habits = habits
        try save(next)
    }

    func selectOpponent(_ id: Int?, monday: Int, generation: UUID,
                        now: Date = .now, zone: TimeZone = .current) throws {
        guard enabled, generation == self.generation, let experience, let history, var league = snapshot.league,
              let day = ReviewSchedule.day(now, zone: zone), (history.book.days.last?.id ?? day) <= day else {
            throw Failure.changed
        }
        try league.select(id, monday: monday, day: day, xp: experience)
        guard snapshot.league != league else { return }
        var next = snapshot
        next.league = league
        try save(next)
    }

    func transact(_ action: ShopAction, displayedDay: Int, generation: UUID,
                  now: Date = .now, zone: TimeZone = .current) throws {
        guard enabled, generation == self.generation, let history, var shop,
              ReviewSchedule.day(now, zone: zone) == displayedDay else { throw Failure.changed }
        try shop.perform(action, day: displayedDay, book: history.book)
        var next = snapshot
        next.shop = shop
        try save(next)
    }

    enum QuestAction { case open(QuestChest), activate }

    /// Revalidate what was shown, the current civil day and the live room balance.
    func reward(_ action: QuestAction, displayedDay: Int, generation: UUID,
                now: Date = .now, zone: TimeZone = .current) throws {
        guard enabled, self.generation == generation, let board = questBoard(at: now, zone: zone),
              board.progress.day == displayedDay, let week = experience?.display(on: displayedDay),
              var quests = snapshot.quests, var shop else { throw Failure.changed }
        var next = snapshot
        switch action {
        case .open(let tier):
            try quests.claim(tier, day: displayedDay, at: now)
            shop.collect(tier)
            next.shop = shop
        case .activate:
            try quests.activate(day: displayedDay, at: now, week: week)
        }
        next.quests = quests
        try save(next)
    }

    @discardableResult
    func commit(_ batch: RecallBatch) throws -> HabitReceipt? {
        guard enabled, batch.generation == generation else { throw Failure.changed }
        guard batch.validCompletion, let day = ReviewSchedule.day(batch.ended, zone: batch.zone) else {
            throw Failure.invalid
        }
        var next = snapshot
        if batch.extra {
            // Eligibility is frozen at launch, even if the round ends after midnight.
            let due = next.schedule.outstanding(at: batch.started, zone: batch.startZone)
            guard batch.targets == Set(due.prefix(5)),
                  batch.events.allSatisfy({ [.match, .miss, .doubt].contains($0.signal) }) else { throw Failure.invalid }
        }
        if !batch.events.isEmpty { try next.schedule.apply(batch, zone: batch.zone) }
        var receipt: HabitReceipt?
        if var history = next.history, var state = next.habits, var experience = next.experience,
           var league = next.league, var shop = next.shop, var quests = next.quests, var seasons = next.seasons {
            let prior = experience
            let before = history.book
            guard before.canTrack(day) else { throw Failure.invalid }
            try history.record(batch, on: day, goal: state.target)
            let covered = shop.pending(book: before, day: day)
            let eligible = shop.canAct(on: day, book: before) && quests.canAdvance(day: day, at: batch.ended)
            let doubled = eligible && quests.activeUntil(at: batch.ended) != nil
            var result = try state.advance(before: before, history: history, day: day, covering: covered)
            result.xp = try experience.record(batch, day: day, goalReached: result.reached,
                                              previousDay: before.days.last?.id, boosted: doubled)
            if result.xp?.clockBehind == false {
                result.league = try league.record(before: prior, after: experience, day: day)
                next.league = league
                if eligible {
                    let progress = quests.record(batch, day: day)
                    result.quests = progress
                    result.season = try seasons.record(progress)
                    next.quests = quests
                    next.seasons = seasons
                }
                if shop.canAct(on: day, book: before) {
                    result.shop = try shop.record(result, covered: covered)
                    next.shop = shop
                }
            } else if !covered.isEmpty {
                throw Failure.invalid
            }
            receipt = result
            next.experience = experience
            next.history = history
            next.habits = state
            try next.mistakes?.record(batch, excluding: assisted(at: batch.started))
        }
        try save(next)
        // A saved exposure or explanation cannot also be independent recall in this session.
        markAssisted(Array(batch.targets), at: batch.ended)
        return receipt
    }

    /// Called only after confirmation, including recovery from an unreadable file.
    func erase() throws {
        if let file, try size(file) != nil {
            try FileManager.default.removeItem(at: file)
        }
        lastBytes = nil
        shown = [:]
        snapshot = Snapshot()
        broken = false
        generation = UUID()
    }

    private func size(_ file: URL) throws -> Int? {
        do {
            let attributes = try FileManager.default.attributesOfItem(atPath: file.path)
            guard attributes[.type] as? FileAttributeType == .typeRegular,
                  let size = attributes[.size] as? NSNumber else { throw Failure.invalid }
            return size.intValue
        } catch let error as CocoaError where error.code == .fileNoSuchFile || error.code == .fileReadNoSuchFile {
            return nil
        }
    }

    private func read(_ file: URL) throws -> Data? {
        guard let length = try size(file) else { return nil }
        guard length <= Self.limit else { throw Failure.invalid }
        return try Data(contentsOf: file)
    }

    private func save(_ next: Snapshot) throws {
        guard next.valid else { throw Failure.invalid }
        if let file {
            let payload = try JSONEncoder().encode(next)
            let version = next.history == nil ? 1 : next.mistakes == nil ? 8 : 9
            let envelope = Envelope(version: version, pin: PracticeContentPin.profile, payload: payload,
                                    checksum: Data(SHA256.hash(data: payload)))
            let bytes = try JSONEncoder().encode(envelope)
            guard bytes.count <= (version == 9 ? Self.limit : Self.legacyLimit) else { throw Failure.invalid }

            var folder = file.deletingLastPathComponent()
            try FileManager.default.createDirectory(at: folder, withIntermediateDirectories: true,
                                                    attributes: [.protectionKey: FileProtectionType.complete])
            var values = URLResourceValues()
            values.isExcludedFromBackup = true
            try folder.setResourceValues(values)
            guard try read(file) == lastBytes else { throw Failure.changed }
            try bytes.write(to: file, options: [.atomic, .completeFileProtection])
            lastBytes = bytes
        }
        snapshot = next
        generation = UUID()
    }
}
