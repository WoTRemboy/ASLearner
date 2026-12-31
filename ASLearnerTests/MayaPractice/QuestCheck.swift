import CryptoKit
import Foundation
@testable import ASLearner

/// Fixed UTC instants. No test reads the default practice profile.
@MainActor
enum QuestCheck {
    static func run() throws {
        let folder = URL.temporaryDirectory.appending(path: UUID().uuidString, directoryHint: .isDirectory)
        defer { try? FileManager.default.removeItem(at: folder) }
        let file = folder.appending(path: "Schedule.json")
        try rotation()
        try retention()
        try transactions(file)
        try activation()
        try freezeBudget()
        try migration(file)
    }

    private static func at(_ day: Int, _ seconds: Int = 0) throws -> Date {
        guard let noon = Daybook.date(day) else { throw PracticeContent.Invalid.content }
        return noon.addingTimeInterval(TimeInterval(seconds))
    }

    private static func batch(_ memory: PracticeMemory, _ date: Date, _ lesson: Int = 0,
                              start: Date? = nil) -> RecallBatch {
        RecallBatch(generation: memory.generation, started: start ?? date, ended: date, daily: false,
                    events: [], targets: [CardKey(lesson: lesson, sign: 0)], zone: .gmt)
    }

    private static func act(_ memory: PracticeMemory, _ action: PracticeMemory.QuestAction,
                            _ day: Int, _ seconds: Int = 0, token: UUID? = nil) throws {
        try memory.reward(action, displayedDay: day, generation: token ?? memory.generation,
                          now: at(day, seconds), zone: .gmt)
    }

    private static func board(_ memory: PracticeMemory, _ day: Int, _ seconds: Int = 0) throws -> QuestBoard {
        guard let result = memory.questBoard(at: try at(day, seconds), zone: .gmt) else {
            throw PracticeContent.Invalid.content
        }
        return result
    }

    private static func rejected(_ operation: () throws -> Void) -> Bool {
        do { try operation() } catch { return true }
        return false
    }

    private static func rotation() throws {
        let bad = PracticeContent.Invalid.content
        let memory = PracticeMemory(file: nil)
        var pairs = Set<[DailyQuest]>()
        for index in 0..<8 {
            let day = 20240101 + index
            let now = try at(day)
            var row = QuestDay(day: day)
            guard row.tasks.count == 3, Set(row.tasks).count == 3, row.finished == 0 else { throw bad }
            pairs.insert(row.tasks)
            row.record(batch(memory, now))
            guard row.unlocked(.bronze), row.count(.revisit) == 0 else { throw bad }
            row.record(batch(memory, now, 1))
            guard row.unlocked(.silver), row.count(.revisit) == 0 else { throw bad }
            row.record(batch(memory, now, row.tasks.contains(.revisit) ? 0 : 2))
            guard row.finished == 3, row.available.count == 3 else { throw bad }
        }
        guard pairs.count == 8, QuestDay(day: 20231231).tasks == QuestDay(day: 20240108).tasks,
              QuestDay(day: 20240229).tasks == QuestDay(day: 20240308).tasks else { throw bad }
        // A single set has five targets. It cannot prove a return to any of them.
        var daily = QuestDay(day: 20240108)
        let now = try at(daily.day)
        daily.record(RecallBatch(generation: UUID(), started: now, ended: now, daily: true,
                                 events: (0..<5).map {
                                    RecallEvent(key: CardKey(lesson: $0, sign: 0), signal: .study, time: now)
                                 }, zone: .gmt))
        guard daily.finished == 2, daily.count(.revisit) == 0 else { throw bad }
    }

    private static func retention() throws {
        let bad = PracticeContent.Invalid.content
        let memory = PracticeMemory(file: nil)
        let start = try at(20240103)
        let first = batch(memory, start)
        var row = QuestDay(day: 20240103)
        row.record(first)
        var history = try PracticeHistory()
        var week = try PracticeWeek(day: 20250103)
        try week.record(day: 20250103, targets: first.targets, daily: false, reached: true)
        guard !row.valid(history: history, week: week) else { throw bad }
        for offset in 0...366 {
            let instant = start.addingTimeInterval(Double(offset) * 86_400)
            try history.record(batch(memory, instant), on: Daybook.id(instant), goal: 1)
        }
        guard history.book.isFull, history.book.days.first?.id == 20240104,
              row.valid(history: history, week: week) else { throw bad }
        // A sign seen only in the previous week cannot open a chest this week.
        let monday = try at(20250106)
        let different = batch(memory, monday, 1)
        try history.record(different, on: 20250106, goal: 1)
        var mondayWeek = try PracticeWeek(day: 20250106)
        try mondayWeek.record(day: 20250106, targets: different.targets, daily: false, reached: true)
        var inconsistent = QuestDay(day: 20250106)
        inconsistent.record(batch(memory, monday))
        guard !inconsistent.valid(history: history, week: mondayWeek) else { throw bad }
    }

    private static func transactions(_ file: URL) throws {
        let bad = PracticeContent.Invalid.content
        let memory = PracticeMemory(file: file)
        let day = 20240103
        let now = try at(day)
        guard memory.questBoard(at: now) == nil, rejected({ try act(memory, .activate, day) }) else { throw bad }
        try memory.setEnabled(true)
        try memory.setGoal(2, generation: memory.generation)
        guard rejected({ try act(memory, .open(.bronze), day) }), rejected({ try act(memory, .activate, day) }) else { throw bad }
        let first = batch(memory, now)
        guard try memory.commit(first)?.quests?.newlyUnlocked == 2,
              try board(memory, day).progress.available == [.bronze, .silver], rejected({ try memory.commit(first) }),
              rejected({ try act(memory, .open(.gold), day) }) else { throw bad }
        let history = memory.history
        let xp = memory.experience
        let snapshot = try Data(contentsOf: file)
        let generation = memory.generation
        try Data("external change".utf8).write(to: file)
        guard rejected({ try act(memory, .open(.bronze), day) }), memory.generation == generation,
              memory.shop?.balance == 5, try board(memory, day).progress.available.count == 2 else { throw bad }
        try snapshot.write(to: file)
        try act(memory, .open(.bronze), day)
        guard memory.shop?.balance == 7, rejected({ try act(memory, .open(.bronze), day) }),
              rejected({ try act(memory, .open(.silver), day, token: generation) }),
              rejected({ try act(memory, .open(.silver), day, 43_200) }) else { throw bad }
        try act(memory, .open(.silver), day)
        memory.reload()
        guard try board(memory, day).reserve == 1, memory.history == history, memory.experience == xp else { throw bad }
        let available = try Data(contentsOf: file)
        try Data("conflict".utf8).write(to: file)
        guard rejected({ try act(memory, .activate, day, 1) }), try board(memory, day, 1).reserve == 1 else { throw bad }
        try available.write(to: file)
        try act(memory, .activate, day, 1)
        memory.reload()
        guard try board(memory, day, 1).until == at(day, 901), try board(memory, day, 1).reserve == 0,
              rejected({ try act(memory, .activate, day, 1) }), memory.questBoard(at: now, zone: .gmt) == nil,
              memory.history == history, memory.experience == xp else { throw bad }
        let retry = batch(memory, try at(day, 900))
        let before = try Data(contentsOf: file)
        try Data("conflict".utf8).write(to: file)
        guard rejected({ try memory.commit(retry) }), memory.experience == xp, memory.history == history else { throw bad }
        try before.write(to: file)
        // The next calendar preview does not change eligibility of a failed submission.
        guard try board(memory, 20240104).progress.finished == 0, try board(memory, day, 901).until == nil,
              let receipt = try memory.commit(retry), receipt.xp?.boost == 10, receipt.xp?.awarded == 25,
              receipt.league?.score == 35, receipt.quests?.newlyUnlocked == 1, receipt.shop?.earned == 5,
              rejected({ try memory.commit(retry) }) else { throw bad }
        try act(memory, .open(.gold), day, 900)
        guard memory.shop?.balance == 15, memory.shop?.chestBonus == 5 else { throw bad }
        let endpoint = batch(memory, try at(day, 901), start: try at(day, 800))
        guard try memory.commit(endpoint)?.xp?.awarded == 10, try board(memory, day, 901).remainingRounds == 0,
              try board(memory, day, 901).progress.available.isEmpty else { throw bad }
        try memory.setEnabled(false)
        guard memory.questBoard(at: try at(day, 902), zone: .gmt) == nil, memory.shop == nil,
              rejected({ try act(memory, .open(.bronze), day, 902) }) else { throw bad }
        try memory.setEnabled(true)
        guard try board(memory, day, 902).progress.finished == 3, memory.shop?.balance == 15 else { throw bad }
        try memory.erase()
        try memory.setEnabled(true)
        guard try board(memory, day).progress.finished == 0, memory.shop?.balance == 0,
              memory.experience?.total == 0 else { throw bad }
        try memory.erase()
    }

    private static func activation() throws {
        let bad = PracticeContent.Invalid.content
        let memory = PracticeMemory(file: nil)
        try memory.setEnabled(true)
        let day = 20240106
        for _ in 0..<3 { try memory.commit(batch(memory, at(day))) }
        try act(memory, .open(.silver), day)
        guard rejected({ try act(memory, .activate, day) }), try board(memory, day).reserve == 1,
              try board(memory, 20240107).progress.finished == 0,
              rejected({ try act(memory, .open(.bronze), 20240107) }) else { throw bad }
        // A stored boost is available on a later day. No stacking or reopening yesterday.
        let sunday = 20240107
        try memory.commit(batch(memory, at(sunday)))
        try act(memory, .open(.silver), sunday)
        try act(memory, .activate, sunday, 43_140)
        guard try board(memory, sunday, 43_140).reserve == 1, rejected({ try act(memory, .activate, sunday, 43_150) }),
              rejected({ try act(memory, .open(.bronze), day) }) else { throw bad }
        let monday = 20240108
        let before = try at(monday, -43_190)
        guard let paid = try memory.commit(batch(memory, before)),
              paid.xp?.awarded == 25, paid.league?.score == 25, paid.quests?.finished == 1 else { throw bad }
        try memory.setEnabled(false)
        try memory.setEnabled(true)
        for lesson in [1, 2] {
            let saved = try memory.commit(batch(memory, before, lesson))
            guard saved?.xp?.boost == 10 else { throw bad }
        }
        let capped = try memory.commit(batch(memory, before, 2))
        guard capped?.xp?.boost == 0, capped?.quests?.finished == 3,
              try board(memory, monday, -43_180).remainingRounds == 0,
              try board(memory, monday).until == nil, try board(memory, monday).reserve == 1,
              rejected({ try act(memory, .activate, monday) }) else { throw bad }
    }

    private static func freezeBudget() throws {
        let memory = PracticeMemory(file: nil)
        try memory.setEnabled(true)
        // The extra five coins per day allow four purchases on three active dates.
        for day in [20240101, 20240103, 20240105] {
            let now = try at(day)
            for key in [0, 1, 0] { try memory.commit(batch(memory, now, key)) }
            for chest in QuestChest.allCases { try act(memory, .open(chest), day) }
            for _ in 0..<(day == 20240103 ? 2 : 1) {
                try memory.transact(.buy(.freeze), displayedDay: day, generation: memory.generation,
                                    now: now, zone: .gmt)
            }
        }
        guard memory.shop?.spent == 40, memory.shop?.balance == 5, memory.shop?.stock == 2,
              memory.habits?.streak.best == 3 else { throw PracticeContent.Invalid.content }
    }

    private static func migration(_ file: URL) throws {
        let bad = PracticeContent.Invalid.content
        let memory = PracticeMemory(file: file)
        try memory.setEnabled(true)
        let day = 20240101
        let now = try at(day)
        try memory.commit(batch(memory, now))
        try memory.transact(.buy(.whale), displayedDay: day, generation: memory.generation, now: now, zone: .gmt)
        let xp = memory.experience
        let wallet = memory.shop
        guard var envelope = try JSONSerialization.jsonObject(with: Data(contentsOf: file)) as? [String: Any],
              envelope["version"] as? Int == 8, let encoded = envelope["payload"] as? String,
              let bytes = Data(base64Encoded: encoded),
              var payload = try JSONSerialization.jsonObject(with: bytes) as? [String: Any],
              let quests = payload["quests"] as? [String: Any],
              let current = quests["latest"] as? [String: Any] else { throw bad }
        func store(_ version: Int) throws {
            let body = try JSONSerialization.data(withJSONObject: payload)
            envelope["version"] = version
            envelope["payload"] = body.base64EncodedString()
            envelope["checksum"] = Data(SHA256.hash(data: body)).base64EncodedString()
            try JSONSerialization.data(withJSONObject: envelope).write(to: file)
            memory.reload()
        }
        for patch: [String: Any] in [["claims": [0]], ["claims": [Int.max, 0, 0]], ["used": 1], ["lastDay": 20240132],
             ["latest": current.merging(["opened": 4]) { _, r in r }],
             ["latest": current.merging(["signs": -1]) { _, r in r }]] {
            payload["quests"] = quests.merging(patch) { _, value in value }
            try store(8)
            guard memory.broken else { throw bad }
        }
        payload["quests"] = quests
        payload.removeValue(forKey: "seasons")
        try store(6)
        guard memory.broken else { throw bad }
        payload.removeValue(forKey: "quests")
        try store(7)
        guard memory.broken else { throw bad }
        try store(6)
        let original = try Data(contentsOf: file)
        guard memory.shop == wallet, memory.experience == xp, try board(memory, day).progress.finished == 0,
              try Data(contentsOf: file) == original else { throw bad }
        let saved = try memory.commit(batch(memory, now))
        guard saved?.shop?.earned == 0, saved?.quests?.finished == 1, memory.shop?.avatar == .whale else { throw bad }
        memory.reload()
        guard try board(memory, day).progress.finished == 1 else { throw bad }
        try memory.erase()
    }
}
