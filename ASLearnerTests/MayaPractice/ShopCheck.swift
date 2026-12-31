import CryptoKit
import Foundation
@testable import ASLearner

/// Exercise the same transactions and checksum envelope used by the simulator UI.
@MainActor
enum ShopCheck {
    static func run() throws {
        let bad = PracticeContent.Invalid.content
        let folder = URL.temporaryDirectory.appending(path: UUID().uuidString, directoryHint: .isDirectory)
        defer { try? FileManager.default.removeItem(at: folder) }
        let file = folder.appending(path: "Schedule.json")
        let memory = PracticeMemory(file: file)
        func rejects(_ body: () throws -> Void) -> Bool {
            do { try body() } catch { return true }
            return false
        }
        func date(_ n: Int) throws -> Date {
            guard let date = Daybook.date(20240100 + n) else { throw bad }
            return date
        }
        func batch(_ n: Int) throws -> RecallBatch {
            let now = try date(n)
            return RecallBatch(generation: memory.generation, started: now, ended: now, daily: false, events: [],
                               targets: [CardKey(lesson: 0, sign: 1)], zone: .gmt)
        }
        @discardableResult func practice(_ n: Int) throws -> HabitReceipt {
            guard let result = try memory.commit(batch(n)) else { throw bad }
            return result
        }
        func pay(_ action: ShopAction, _ day: Int, token: UUID? = nil, actual: Int? = nil) throws {
            try memory.transact(action, displayedDay: 20240100 + day, generation: token ?? memory.generation,
                                now: date(actual ?? day), zone: .gmt)
        }
        func pending(_ n: Int) throws -> [Int] {
            guard let shop = memory.shop, let book = memory.history?.book else { throw bad }
            return shop.pending(book: book, day: 20240100 + n)
        }
        guard memory.shop == nil, rejects({ try pay(.buy(.freeze), 1) }) else { throw bad }
        try memory.setEnabled(true)
        try memory.setGoal(2, generation: memory.generation)
        let first = try batch(1)
        guard try memory.commit(first)?.shop?.earned == 5, rejects({ try memory.commit(first) }),
              rejects({ try pay(.buy(.freeze), 1) }), rejects({ try pay(.apply(.aurora), 1) }),
              try practice(1).shop?.earned == 5, try practice(1).shop?.earned == 0,
              memory.shop?.balance == 10, memory.shop?.spent == 0 else { throw bad }
        try memory.setGoal(1, generation: memory.generation)
        let initial = try Data(contentsOf: file)
        let token = memory.generation
        let xp = memory.experience
        let league = memory.leagueBoard(day: 20240101)
        try Data("changed".utf8).write(to: file)
        guard rejects({ try pay(.buy(.freeze), 1) }), memory.generation == token,
              memory.shop?.balance == 10, memory.shop?.stock == 0 else { throw bad }
        try initial.write(to: file)
        guard rejects({ try pay(.buy(.freeze), 1, actual: 2) }) else { throw bad }
        try pay(.buy(.freeze), 1)
        guard rejects({ try pay(.buy(.freeze), 1, token: token) }),
              memory.shop?.balance == 0, memory.shop?.stock == 1,
              memory.experience == xp, memory.leagueBoard(day: 20240101)?.score == league?.score else { throw bad }
        memory.reload()
        let unchanged = try Data(contentsOf: file)
        guard let history = memory.history, let habits = memory.habits, try pending(2).isEmpty,
              try pending(3) == [20240102], try pending(4).isEmpty,
              habits.streak.current(book: history.book, today: 20240103, pending: try pending(3)) == 1,
              try Data(contentsOf: file) == unchanged else { throw bad }
        let returning = try batch(3)
        try Data("changed".utf8).write(to: file)
        guard rejects({ try memory.commit(returning) }), memory.shop?.stock == 1,
              memory.history == history, memory.experience == xp else { throw bad }
        try unchanged.write(to: file)
        guard let joined = try memory.commit(returning), joined.streak == 2,
              joined.shop?.protected == [20240102], joined.shop?.stock == 0, joined.shop?.earned == 10,
              !joined.newAwards.contains(.streak3), memory.habits?.goalsReached == 2,
              memory.history?.book.days.map(\.id) == [20240101, 20240103],
              memory.experience?.week?.count(.goals) == 2, rejects({ try memory.commit(returning) }),
              try practice(3).shop?.earned == 0 else { throw bad }
        memory.reload()
        guard let book = memory.history?.book, memory.habits?.streak.coveredDays(in: book) == [20240102],
              try practice(4).newAwards.contains(.streak3), try practice(5).streak == 4 else { throw bad }
        let quote = memory.generation
        try pay(.buy(.freeze), 5)
        guard rejects({ try pay(.buy(.freeze), 5, token: quote) }) else { throw bad }
        try pay(.buy(.freeze), 5)
        guard memory.shop?.balance == 10, rejects({ try pay(.buy(.freeze), 5) }),
              try pending(9).isEmpty, try pending(8) == [20240106, 20240107],
              try practice(8).streak == 5, memory.shop?.stock == 0 else { throw bad }

        // Returning with too little protection keeps the entire stock. A later purchase
        // cannot cover yesterday. A pause disarms protection until a fresh saved round.
        try pay(.buy(.freeze), 8)
        guard try practice(11).streak == 1, memory.shop?.stock == 1 else { throw bad }
        try pay(.buy(.freeze), 14)
        guard try pending(14).isEmpty, rejects({ try pay(.buy(.whale), 13) }),
              try practice(14).streak == 1, memory.shop?.stock == 2 else { throw bad }
        try memory.setEnabled(false)
        guard memory.shop == nil, rejects({ try pay(.buy(.whale), 14) }),
              rejects({ try practice(15) }) else { throw bad }
        memory.reload()
        try memory.setEnabled(true)
        guard try practice(16).streak == 1, memory.shop?.stock == 2,
              try practice(18).streak == 2, memory.shop?.stock == 1 else { throw bad }
        let prior = memory.shop
        guard try practice(17).shop == nil, memory.shop == prior, let updated = memory.history?.book,
              memory.habits?.streak.coveredDays(in: updated).contains(20240117) == false else { throw bad }
        let before = memory.experience
        let schedule = memory.schedule
        try pay(.buy(.aurora), 18)
        try pay(.buy(.whale), 18)
        let cost = memory.shop?.spent
        guard memory.shop?.theme == .aurora, memory.shop?.avatar == .whale,
              rejects({ try pay(.buy(.aurora), 18) }), rejects({ try pay(.apply(.freeze), 18) }),
              rejects({ try pay(.apply(.night), 18) }) else { throw bad }
        try pay(.apply(.classic), 18)
        try pay(.apply(.standard), 18)
        memory.reload()
        guard memory.shop?.theme == .classic, memory.shop?.avatar == .standard else { throw bad }
        try pay(.apply(.aurora), 18)
        try pay(.apply(.whale), 18)
        memory.reload()
        guard memory.shop?.theme == .aurora, memory.shop?.avatar == .whale, memory.shop?.spent == cost,
              memory.experience == before, memory.history?.book == updated,
              schedule == memory.schedule
        else { throw bad }
        try memory.erase()
        guard memory.shop == nil, !memory.enabled, !FileManager.default.fileExists(atPath: file.path) else { throw bad }
        try importAndReject(file: file)
    }

    // A purchase made during a break can be newer than any calendar entry.
    private static func travel() throws {
        let bad = PracticeContent.Invalid.content
        let memory = PracticeMemory(file: nil)
        try memory.setEnabled(true)
        func round(_ day: Int) throws -> HabitReceipt? {
            guard let date = Daybook.date(day) else { throw bad }
            return try memory.commit(RecallBatch(generation: memory.generation, started: date, ended: date, daily: false,
                                     events: [], targets: [CardKey(lesson: 0, sign: 0)], zone: .gmt))
        }
        guard try round(20240111)?.shop?.earned == 10, let day = Daybook.date(20240114) else { throw bad }
        try memory.transact(.buy(.freeze), displayedDay: 20240114, generation: memory.generation, now: day, zone: .gmt)
        let prior = memory.shop
        guard try round(20240113)?.shop == nil, prior == memory.shop, let saved = try round(20240115),
              saved.shop?.protected == [20240114], saved.shop?.stock == 0, saved.streak == 2,
              memory.shop?.balance == 10 else { throw bad }
    }

    private static func importAndReject(file: URL) throws {
        let bad = PracticeContent.Invalid.content
        let memory = PracticeMemory(file: file)
        try memory.setEnabled(true)
        guard let date = Daybook.date(20240601) else { throw bad }
        func save() throws -> HabitReceipt? {
            try memory.commit(RecallBatch(generation: memory.generation, started: date, ended: date, daily: false,
                              events: [], targets: [CardKey(lesson: 2, sign: 1)], zone: .gmt))
        }
        guard try save()?.shop?.balance == 10 else { throw bad }
        let original = try Data(contentsOf: file)
        guard var envelope = try JSONSerialization.jsonObject(with: original) as? [String: Any],
              envelope["version"] as? Int == 8, let raw = envelope["payload"] as? String,
              let data = Data(base64Encoded: raw),
              var payload = try JSONSerialization.jsonObject(with: data) as? [String: Any],
              let shop = payload["shop"] as? [String: Any] else { throw bad }
        func write(_ version: Int) throws {
            let bytes = try JSONSerialization.data(withJSONObject: payload)
            envelope["version"] = version
            envelope["payload"] = bytes.base64EncodedString()
            envelope["checksum"] = Data(SHA256.hash(data: bytes)).base64EncodedString()
            try JSONSerialization.data(withJSONObject: envelope).write(to: file)
        }
        payload.removeValue(forKey: "quests")
        payload.removeValue(forKey: "seasons")
        for patch: [String: Any] in [["firsts": Int.max], ["goals": -1], ["purchases": 2], ["acquired": [20240601]],
                                     ["purchases": 1, "lastAction": 20240601],
                                     ["theme": "night"], ["avatar": "whale"], ["owned": ["freeze"]],
                                     ["owned": ["whale", "whale"]], ["lastAction": 20240231]] {
            payload["shop"] = shop.merging(patch) { _, rhs in rhs }
            try write(6)
            guard PracticeMemory(file: file).broken else { throw bad }
        }
        payload["shop"] = shop.merging(["purchases": 1, "acquired": [20240601], "lastAction": 20240601]) { _, rhs in rhs }
        payload["enabled"] = false
        try write(6)
        guard PracticeMemory(file: file).broken else { throw bad }
        payload["enabled"] = true
        payload["shop"] = shop
        try write(5)
        guard PracticeMemory(file: file).broken else { throw bad }
        payload.removeValue(forKey: "shop")
        try write(6)
        guard PracticeMemory(file: file).broken else { throw bad }
        try write(5)
        let prior = try Data(contentsOf: file)
        let experience = memory.experience
        memory.reload()
        guard memory.shop == ShopState(), memory.experience == experience,
              memory.leagueBoard(day: 20240601)?.joined == true, try Data(contentsOf: file) == prior,
              try save()?.shop?.earned == 0, memory.shop?.balance == 0 else { throw bad }
        memory.reload()
        guard memory.shop?.balance == 0, memory.history?.book.days.first?.rounds == 2 else { throw bad }
        try memory.erase()
        try travel()
    }
}
