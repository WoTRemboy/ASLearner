import CryptoKit
import Foundation
@testable import ASLearner

@MainActor
enum LeagueCheck {
    static func run() throws {
        let bad = PracticeContent.Invalid.content
        let folder = URL.temporaryDirectory.appending(path: UUID().uuidString, directoryHint: .isDirectory)
        defer { try? FileManager.default.removeItem(at: folder) }
        let file = folder.appending(path: "Schedule.json")
        let memory = PracticeMemory(file: file)
        func board(_ day: Int) throws -> LeagueBoard {
            guard let board = memory.leagueBoard(day: day) else { throw bad }
            return board
        }
        func batch(_ day: Int, _ i: Int) throws -> RecallBatch {
            guard let now = Daybook.date(day) else { throw bad }
            return RecallBatch(generation: memory.generation, started: now, ended: now, daily: false,
                               events: [], targets: [CardKey(lesson: i, sign: 0)], zone: .gmt)
        }
        func rejects(_ f: () throws -> Void) -> Bool {
            do { try f() } catch { return true }
            return false
        }
        func select(_ id: Int?, day: Int, monday: Int = 20240101, token: UUID? = nil) throws {
            guard let date = Daybook.date(day) else { throw bad }
            try memory.selectOpponent(id, monday: monday, generation: token ?? memory.generation, now: date, zone: .gmt)
        }

        guard memory.leagueBoard(day: 20240101) == nil else { throw bad }
        try memory.setEnabled(true)
        guard try board(20240101).standings.count == 8,
              rejects({ try select(1, day: 20240101) }) else { throw bad }
        // Six saved activities across six themes. 60 base, 15 goal and 45 challenge XP.
        for i in 0..<6 {
            let day = 20240101 + i / 2
            let entry = try batch(day, i)
            guard let saved = try memory.commit(entry), saved.league?.score == saved.xp?.total,
                  rejects({ try memory.commit(entry) }) else { throw bad }
        }
        let week = try board(20240103)
        guard week.joined, week.score == 120, week.tier == 0, week.standings.count == 9,
              let rival = week.table.rows.first(where: { $0.id > 0 }),
              rejects({ try select(0, day: 20240103) }), rejects({ try select(9, day: 20240103) }),
              rejects({ try select(1, day: 20240102) }) else { throw bad }
        let old = memory.generation
        let paid = memory.experience
        let backup = try Data(contentsOf: file)
        try Data("conflict".utf8).write(to: file)
        guard rejects({ try select(rival.id, day: 20240103) }), try board(20240103).opponent == nil,
              memory.generation == old else { throw bad }
        try backup.write(to: file)
        try select(rival.id, day: 20240103)
        guard rejects({ try select(nil, day: 20240103, token: old) }),
              rejects({ try select(2, day: 20240108) }), memory.experience == paid else { throw bad }
        memory.reload()
        guard try board(20240103).rival == rival, memory.leagueBoard(day: 20240102) == nil else { throw bad }
        try select(nil, day: 20240103)
        guard try board(20240103).opponent == nil else { throw bad }
        try select(1, day: 20240103)

        let original = try Data(contentsOf: file)
        let next = try board(20240108)
        guard !next.joined, next.score == 0, next.tier == 1, next.opponent == nil,
              next.last?.score == 120, next.last?.opponent == 1,
              try board(20240129).last == next.last, try Data(contentsOf: file) == original else { throw bad }
        let late = try batch(20240129, 0)
        try Data("corrupt".utf8).write(to: file)
        guard rejects({ try memory.commit(late) }), memory.experience == paid,
              try board(20240103).opponent == 1 else { throw bad }
        try original.write(to: file)
        guard try memory.commit(late)?.league?.tier == 1, try board(20240129).last == next.last else { throw bad }
        memory.reload()
        let rolledBack = try memory.commit(batch(20240128, 1))
        guard rolledBack?.xp?.clockBehind == true, rolledBack?.league == nil,
              try board(20240129).score == 15, try board(20240205).tier == 0 else { throw bad }
        try memory.setEnabled(false)
        guard memory.leagueBoard(day: 20240129) == nil else { throw bad }
        try memory.setEnabled(true)
        guard try board(20240129).last == next.last else { throw bad }

        // A v4 import retains the exact current score, with no invented league history.
        let bytes = try Data(contentsOf: file)
        guard var envelope = try JSONSerialization.jsonObject(with: bytes) as? [String: Any],
              let encoded = envelope["payload"] as? String, let data = Data(base64Encoded: encoded),
              var snapshot = try JSONSerialization.jsonObject(with: data) as? [String: Any] else { throw bad }
        snapshot.removeValue(forKey: "shop")
        snapshot.removeValue(forKey: "quests")
        snapshot.removeValue(forKey: "seasons")
        func store(_ version: Int) throws {
            let payload = try JSONSerialization.data(withJSONObject: snapshot)
            envelope["version"] = version
            envelope["payload"] = payload.base64EncodedString()
            envelope["checksum"] = Data(SHA256.hash(data: payload)).base64EncodedString()
            try JSONSerialization.data(withJSONObject: envelope).write(to: file)
            memory.reload()
        }
        for (day, tier, score) in [(20240101, 0, 5), (20240115, 0, 15), (20240101, 3, 120)] {
            snapshot["league"] = ["joined": true, "last": ["monday": day, "tier": tier, "score": score]] as [String: Any]
            try store(5)
            guard memory.broken else { throw bad }
        }
        snapshot["league"] = ["joined": true, "opponent": 11] as [String: Any]
        try store(5)
        guard memory.broken, memory.leagueBoard(day: 20240129) == nil else { throw bad }
        snapshot.removeValue(forKey: "league")
        try store(5)
        guard memory.broken else { throw bad }
        try store(4)
        let migrated = try board(20240129)
        guard migrated.score == 15, !migrated.joined, migrated.last == nil,
              migrated.standings.map(\.rank) == (try LeagueTable(tier: 0, monday: 20240129, day: 20240129, score: 0))
                  .rows.filter({ $0.id != 0 }).map(\.rank),
              try board(20240205).last == nil, try memory.commit(batch(20240129, 2))?.league?.score == 25 else { throw bad }
        // Import a profile that has already exhausted its three base rounds.
        try store(4)
        try memory.commit(batch(20240129, 2))
        try memory.commit(batch(20240129, 2))
        let newer = try Data(contentsOf: file)
        guard let stored = try JSONSerialization.jsonObject(with: newer) as? [String: Any],
              let raw = stored["payload"] as? String, let full = Data(base64Encoded: raw),
              let value = try JSONSerialization.jsonObject(with: full) as? [String: Any] else { throw bad }
        snapshot = value
        snapshot.removeValue(forKey: "shop")
        snapshot.removeValue(forKey: "quests")
        snapshot.removeValue(forKey: "seasons")
        snapshot.removeValue(forKey: "league")
        try store(4)
        guard try !board(20240129).joined, let capped = try memory.commit(batch(20240129, 2)),
              capped.xp?.awarded == 0, capped.league?.score == 35, try board(20240129).joined else { throw bad }
        try memory.erase()
        try memory.setEnabled(true)
        guard try board(20240129).score == 0, try board(20240129).last == nil,
              LeagueRules.duel(score: 90, rival: 90) == .draw, LeagueRules.duel(score: 90, rival: 95) == .loss,
              LeagueRules.duel(score: 90, rival: 85) == .win,
              LeagueRules.destination(tier: 0, rank: 9) == 0, LeagueRules.destination(tier: 3, rank: 3) == 3,
              LeagueRules.destination(tier: 2, rank: 7) == 2, LeagueRules.destination(tier: 2, rank: 8) == 1 else { throw bad }
    }
}
