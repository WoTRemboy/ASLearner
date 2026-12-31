import Foundation
@testable import ASLearner

@MainActor
enum FreezeCheck {
    static func run() throws {
        let bad = PracticeContent.Invalid.content
        let decoder = JSONDecoder()
        let encoder = JSONEncoder()
        var book = Daybook()
        var streak = PracticeStreak()

        func add(_ id: Int, _ covering: [Int] = []) throws {
            let before = book
            try book.add(day: id, daily: false, extra: false)
            streak.advance(from: before, to: book, covering: covering)
        }
        func reload() throws {
            let data = try encoder.encode(streak)
            guard data.count < 600, streak.valid(for: book) else { throw bad }
            let restored = try decoder.decode(PracticeStreak.self, from: data)
            guard restored == streak, restored.valid(for: book) else { throw bad }
            streak = restored
        }

        try add(20231230)
        let legacy = try encoder.encode(["best": 1, "carry": 0])
        guard try decoder.decode(PracticeStreak.self, from: legacy) == streak else { throw bad }
        let gap = [20231231, 20240101]
        guard streak.current(book: book, today: 20240102, pending: gap) == 1,
              streak.current(book: book, today: 20240102, pending: [20231231]) == 0,
              streak.current(book: book, today: 20240103, pending: gap) == 0,
              streak.current(book: book, today: 20240102) == 0,
              streak.coveredDays(in: book).isEmpty else { throw bad }

        for partial in [[20231231], [20240101, 20240101], [20231231, 20240102], gap + [20240102]] {
            var trial = streak
            var next = book
            try next.add(day: 20240102, daily: false, extra: false)
            trial.advance(from: book, to: next, covering: partial)
            guard trial.valid(for: next), trial.best == 1, trial.coveredDays(in: next).isEmpty else { throw bad }
        }

        try add(20240102, gap)
        try reload()
        guard book.days.count == 2, streak.best == 2, streak.coveredDays(in: book) == Set(gap),
              streak.current(book: book, today: 20240101) == 1,
              streak.current(book: book, today: 20240102) == 2,
              streak.current(book: book, today: 20240104, pending: [20240103]) == 2 else { throw bad }

        func rejects(_ links: Data, best: Int = 2, carry: Int = 0) throws -> Bool {
            let object: [String: Any] = ["best": best, "carry": carry, "links": links.base64EncodedString()]
            let data = try JSONSerialization.data(withJSONObject: object)
            let restored = try? decoder.decode(PracticeStreak.self, from: data)
            return restored?.valid(for: book) != true
        }
        for bytes: [UInt8] in [[0, 0], [0, 1], [1, 2], [2, 2], [0, 3], [0, 2, 0]] {
            guard try rejects(Data(bytes)) else { throw bad }
        }
        guard try rejects(Data(repeating: 1, count: 367)), try rejects(Data([0, 2]), best: 3),
              try rejects(Data([1, 2]), best: 3, carry: 1) else { throw bad }

        try add(20240104, [20240103])
        try add(20240104)
        try add(20240101)
        try reload()
        guard streak.coveredDays(in: book) == [20231231, 20240103], streak.best == 4,
              streak.current(book: book, today: 20240104) == 4 else { throw bad }
        try add(20231231)
        try add(20240103)
        guard streak.coveredDays(in: book).isEmpty, streak.best == 6, book.days.count == 6 else { throw bad }
        try add(99991231)
        guard streak.current(book: book, today: 99991231) == 1 else { throw bad }

        book = Daybook()
        streak = PracticeStreak()
        guard let start = Daybook.date(20240228) else { throw bad }
        func day(_ i: Int) -> Int { Daybook.id(start.addingTimeInterval(Double(i) * 86_400)) }
        try add(day(0))
        try add(day(3), [day(1), day(2)])
        for i in 4...367 { try add(day(i)) }
        // A late completion splits the protected gap at the exact eviction boundary.
        try add(day(1))
        try reload()
        guard book.isFull, streak.best == 367, streak.coveredDays(in: book) == [day(2)],
              streak.current(book: book, today: day(0)) == 1 else { throw bad }
        try add(day(368))
        try reload()
        guard streak.coveredDays(in: book).isEmpty, streak.best == 368,
              streak.current(book: book, today: day(2)) == 0,
              streak.current(book: book, today: day(3)) == 3,
              streak.current(book: book, today: day(368)) == 368 else { throw bad }
        for i in 370...735 { try add(day(i)) }
        try reload()
        guard streak.best == 368, streak.current(book: book, today: day(735)) == 366 else { throw bad }
    }
}
