import Foundation
@testable import ASLearner
import CryptoKit

/// Synthetic civil dates. No clock override, network or personal practice profile.
@MainActor
enum SeasonCheck {
    private static var bad: PracticeContent.Invalid { .content }

    static func run() throws {
        let root = URL.temporaryDirectory.appending(path: UUID().uuidString, directoryHint: .isDirectory)
        defer { try? FileManager.default.removeItem(at: root) }
        try calendar()
        try progress(root.appending(path: "progress.json"))
        try upgrade(root.appending(path: "upgrade.json"))
        try archive(root.appending(path: "archive.json"))
        try retention()
    }

    private static func at(_ day: Int) throws -> Date {
        guard let t = Daybook.date(day) else { throw bad }
        return t
    }

    private static func rejected(_ command: () throws -> Void) -> Bool {
        do { try command() } catch { return true }
        return false
    }

    private static func board(_ memory: PracticeMemory, _ day: Int) throws -> SeasonBoard {
        guard let board = memory.seasonBoard(at: try at(day), zone: .gmt) else { throw bad }
        return board
    }

    private static func batch(_ m: PracticeMemory, _ day: Int, _ lesson: Int, offset: Double = 0) throws -> RecallBatch {
        let t = try at(day).addingTimeInterval(offset)
        return RecallBatch(generation: m.generation, started: t, ended: t, daily: false, events: [],
                           targets: [CardKey(lesson: lesson, sign: 0)], zone: .gmt)
    }

    /// Complete all three conditions without claiming a daily chest or buying anything.
    @discardableResult private static func finish(_ m: PracticeMemory, _ key: Int) throws -> SeasonReceipt {
        var result: SeasonReceipt?
        for i in 1...8 {
            let day = key * 100 + i
            for lesson in [0, 1, QuestDay(day: day).tasks.contains(.revisit) ? 0 : 2] {
                guard let receipt = try m.commit(batch(m, day, lesson))?.season else { throw bad }
                if receipt.badge {
                    guard result == nil, receipt.credits == 24, i == 8 else { throw bad }
                    result = receipt
                }
            }
        }
        guard let result else { throw bad }
        return result
    }

    private static func calendar() throws {
        guard SeasonCalendar.end(20240201) == 20240229, SeasonCalendar.end(20250201) == 20250228,
              SeasonCalendar.end(20260414) == 20260430,
              SeasonCalendar.goal(day: 20240227, joined: nil) == 6,
              SeasonCalendar.goal(day: 20240229, joined: 20240227) == 6,
              SeasonCalendar.goal(day: 20240331, joined: 20240227) == 24 else { throw bad }
        let winter = SeasonCalendar.season(20261231)
        guard SeasonCalendar.months(winter) == [202612, 202701, 202702],
              SeasonCalendar.season(20270228) == winter,
              SeasonCalendar.season(20270301) == winter + 1 else { throw bad }
        let memory = PracticeMemory(file: nil)
        try memory.setEnabled(true)
        let sample = try at(20240103)
        let first = try memory.commit(batch(memory, 20240103, 0))
        guard first?.season?.gained == 2, first?.season?.badge == false else { throw bad }
        let unchanged = memory.generation
        try memory.reward(.open(.silver), displayedDay: 20240103, generation: unchanged, now: sample, zone: .gmt)
        try memory.reward(.activate, displayedDay: 20240103, generation: memory.generation, now: sample, zone: .gmt)
        guard try board(memory, 20240103).credits == 2,
              try memory.commit(batch(memory, 20240103, 1))?.season?.gained == 0,
              try memory.commit(batch(memory, 20240103, 2))?.season?.gained == 0 else { throw bad }
        let fourth = try memory.commit(batch(memory, 20240103, 0))
        guard fourth?.season?.gained == 1, fourth?.xp?.round == 0, fourth?.xp?.boost == 0,
              try board(memory, 20240131).credits == 3, try !board(memory, 20240131).possible,
              try !board(memory, 20240229).frameReachable else { throw bad }
        let march = try at(20240301)
        let crossing = RecallBatch(generation: memory.generation, started: march.addingTimeInterval(-1),
                                   ended: march, daily: false, events: [], targets: [CardKey(lesson: 1, sign: 1)],
                                   zone: TimeZone(secondsFromGMT: 12 * 3600)!, startZone: .gmt)
        guard try memory.commit(crossing)?.season?.day == 20240302,
              try memory.commit(batch(memory, 20240301, 1))?.season == nil else { throw bad }
    }

    private static func progress(_ file: URL) throws {
        let m = PracticeMemory(file: file)
        let day = 20261231
        let date = try at(day)
        guard m.seasonBoard(at: date, zone: .gmt) == nil else { throw bad }
        try m.setEnabled(true)
        guard try board(m, day).goal == 2,
              rejected({ try m.equipFrame(0, displayedDay: day, generation: m.generation, now: date, zone: .gmt) }) else { throw bad }
        let first = try batch(m, day, 0)
        try m.commit(first)
        guard rejected({ try m.commit(first) }), try board(m, day).credits == 1 else { throw bad }
        let second = try batch(m, day, 1)
        let prior = try Data(contentsOf: file)
        try Data("conflict".utf8).write(to: file)
        guard rejected({ try m.commit(second) }), m.generation == second.generation,
              try board(m, day).badges[11] == nil, try board(m, 20270101).credits == 0 else { throw bad }
        try prior.write(to: file)
        guard let december = try m.commit(second)?.season, december.badge, december.frame == nil,
              december.day == day, try memoryCount(m, day) == 1,
              try m.commit(batch(m, day, 0))?.season?.badge == false else { throw bad }
        m.reload()
        let before = try Data(contentsOf: file)
        let next = try board(m, 20270101)
        guard next.goal == 24, next.credits == 0, next.stops == [day], try Data(contentsOf: file) == before,
              let recap = SeasonEntryState(board: next, receipt: december),
              recap.key == 202612, recap.credits == 2, recap.goal == 2, recap.unlocked,
              recap.badge, recap.gained == 1, SeasonEntryState(board: next, receipt: nil)?.key == 202701
        else { throw bad }
        let january = try finish(m, 202701)
        guard let award = SeasonEntryState(board: try board(m, 20270201), receipt: january),
              award.key == 202701, award.frame == 0, award.badge,
              SeasonEntryState(board: nil, receipt: january)?.frame == 0 else { throw bad }
        try m.transact(.buy(.whale), displayedDay: 20270108, generation: m.generation, now: at(20270108), zone: .gmt)
        let saved = try Data(contentsOf: file)
        let revision = m.generation
        let wallet = m.shop, score = m.experience
        func wear(_ id: Int?, _ generation: UUID, _ day: Int = 20270108) throws {
            try m.equipFrame(id, displayedDay: day, generation: generation, now: at(20270108), zone: .gmt)
        }
        try Data("conflict".utf8).write(to: file)
        guard rejected({ try wear(0, revision) }), m.equippedFrame == nil, revision == m.generation else { throw bad }
        try saved.write(to: file)
        guard rejected({ try wear(0, revision, 20270107) }), rejected({ try wear(Int.max, revision) }),
              rejected({ try wear(1, revision) }) else { throw bad }
        try wear(0, revision)
        guard m.equippedFrame == 0, m.shop == wallet, m.shop?.avatar == .whale, m.experience == score,
              rejected({ try wear(nil, revision) }) else { throw bad }
        let token = m.generation
        try wear(0, token)
        guard m.generation == token else { throw bad }
        try m.setEnabled(false)
        m.reload()
        guard m.equippedFrame == nil, m.seasonBoard(at: try at(20270108)) == nil,
              rejected({ try wear(nil, m.generation) }) else { throw bad }
        try m.setEnabled(true)
        guard try finish(m, 202702).frame == nil,
              try board(m, 20270301).stops.isEmpty, m.equippedFrame == 0,
              try board(m, 20271201).stops.isEmpty else { throw bad }
        try m.erase()
        try m.setEnabled(true)
        guard m.equippedFrame == nil, try memoryCount(m, 20270301) == 0,
              try board(m, 20270301).awards.allSatisfy({ $0 == nil }) else { throw bad }
    }

    private static func memoryCount(_ memory: PracticeMemory, _ date: Int) throws -> Int {
        try board(memory, date).badges.compactMap { $0 }.count
    }

    private typealias Fields = [String: Any]

    private static func rewrite(_ file: URL, _ original: Data, version: Int = 8,
                                change: (inout Fields) -> Void) throws {
        guard var envelope = try JSONSerialization.jsonObject(with: original) as? Fields,
              let raw = envelope["payload"] as? String, let data = Data(base64Encoded: raw),
              var payload = try JSONSerialization.jsonObject(with: data) as? Fields else { throw bad }
        change(&payload)
        let updated = try JSONSerialization.data(withJSONObject: payload)
        envelope["version"] = version
        envelope["payload"] = updated.base64EncodedString()
        envelope["checksum"] = Data(SHA256.hash(data: updated)).base64EncodedString()
        try JSONSerialization.data(withJSONObject: envelope).write(to: file)
    }

    private static func upgrade(_ file: URL) throws {
        let m = PracticeMemory(file: file)
        try m.setEnabled(true)
        for i in [0, 1, 0] { try m.commit(batch(m, 20261231, i)) }
        let original = try Data(contentsOf: file)
        try rewrite(file, original, version: 7) { _ in }
        m.reload()
        guard m.broken else { throw bad }
        try rewrite(file, original) { $0.removeValue(forKey: "seasons") }
        m.reload()
        guard m.broken else { throw bad }
        try rewrite(file, original, version: 7) { $0.removeValue(forKey: "seasons") }
        let old = try Data(contentsOf: file)
        m.reload()
        guard try board(m, 20261231).credits == 0, try Data(contentsOf: file) == old else { throw bad }
        let oldScore = m.experience, wallet = m.shop
        let saved = try m.commit(batch(m, 20261231, 0))
        guard saved?.season?.gained == 3, saved?.season?.badge == true, saved?.xp?.awarded == 0,
              m.shop == wallet, m.experience == oldScore,
              try m.commit(batch(m, 20261231, 0))?.season?.gained == 0 else { throw bad }
        try old.write(to: file)
        m.reload()
        let fresh = try m.commit(batch(m, 20270101, 0))
        guard fresh?.season?.goal == 24, fresh?.season?.credits == 1, try memoryCount(m, 20270101) == 0
        else { throw bad }
    }

    private static func archive(_ file: URL) throws {
        let m = PracticeMemory(file: file)
        try m.setEnabled(true)
        try finish(m, 202401)
        try finish(m, 202601)
        let pair = try Data(contentsOf: file)
        func damage(_ data: Data, _ mutation: (inout Fields) -> Void) throws {
            try rewrite(file, data) { body in
                var seasons = body["seasons"] as! Fields
                mutation(&seasons)
                body["seasons"] = seasons
            }
            m.reload()
            guard m.broken else { throw bad }
        }
        for change: Fields in [["equipped": 0], ["equipped": Int.max], ["days": [1]], ["joined": -1],
                               ["through": Int.max], ["awards": []], ["badges": []]] {
            try damage(pair) { $0.merge(change) { _, new in new } }
        }
        try damage(pair) { state in
            var all = state["badges"] as! [Any]
            var january = all[0] as! Fields
            january["count"] = 3
            all[0] = january
            state["badges"] = all
        }
        try m.erase()
        try m.setEnabled(true)
        for key in [202401, 202501, 202502, 202601] { try finish(m, key) }
        m.reload()
        let b = try board(m, 20260108)
        guard b.badges[0]?.count == 3, b.awards[0]?.first == 20250108, b.stops == [20260108] else { throw bad }
        try damage(Data(contentsOf: file)) { state in
            var all = state["awards"] as! [Any]
            all[0] = ["first": 20250101, "second": 20250208]
            state["awards"] = all
        }
        // One ordinary lesson on Jan 1 cannot cover two topics. On Jan 6 it
        // cannot satisfy two rounds or a return. Recheck after month rollover.
        for limited in [20240101, 20240106] {
            try m.erase()
            try m.setEnabled(true)
            for day in 20240101...20240108 {
                let last = QuestDay(day: day).tasks.contains(.revisit) ? 0 : 2
                for lesson in (day == limited ? [0] : [0, 1, last]) { try m.commit(batch(m, day, lesson)) }
            }
            guard try board(m, 20240108).credits == 22 else { throw bad }
            let incomplete = try Data(contentsOf: file)
            try m.commit(batch(m, 20240201, 0))
            let past = try Data(contentsOf: file)
            func fakeJanuary(_ state: inout Fields) {
                var all = state["badges"] as! [Any]
                all[0] = ["firstDay": 20240108, "lastDay": 20240108, "count": 1]
                state["badges"] = all
            }
            try damage(incomplete) { state in
                var counts = state["days"] as! [Int]
                counts[limited % 100 - 1] = 3
                state["days"] = counts
                fakeJanuary(&state)
            }
            try damage(past, fakeJanuary)
        }
    }

    private static func retention() throws {
        let m = PracticeMemory(file: nil)
        try m.setEnabled(true)
        try finish(m, 202401)
        // Advance only the shop date. Rewards pause during correction while practice retains 366 rows.
        try m.transact(.buy(.freeze), displayedDay: 20290101, generation: m.generation,
                       now: at(20290101), zone: .gmt)
        let t = try at(20240108)
        for delta in 1...370 {
            let day = Daybook.id(t.addingTimeInterval(Double(delta) * 86_400))
            guard try m.commit(batch(m, day, 1))?.season == nil else { throw bad }
        }
        guard m.history?.book.days.count == 366, try board(m, 20290101).badges[0]?.firstDay == 20240108 else { throw bad }
    }
}
