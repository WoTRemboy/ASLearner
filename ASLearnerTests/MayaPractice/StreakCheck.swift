import Foundation
@testable import ASLearner

@MainActor
enum StreakCheck {
    static func run() throws {
        let invalid = PracticeContent.Invalid.content
        var book = Daybook()
        var streak = PracticeStreak()
        func add(_ id: Int, extra: Bool = false) throws {
            let before = book
            try book.add(day: id, daily: false, extra: extra)
            streak.advance(from: before, to: book)
        }
        func check(_ today: Int, _ expected: Int) throws {
            guard streak.current(book: book, today: today) == expected else { throw invalid }
        }

        try check(20231231, 0)
        book = try Daybook(legacyDaily: 20231231)
        streak.advance(from: Daybook(), to: book)
        try check(20231230, 0)
        try check(20240101, 1)
        try check(20240102, 0)
        try add(20240102)
        try check(20240102, 1)
        try add(20240101, extra: true)
        try add(20240101)
        try check(20240101, 2)
        try check(20240102, 3)
        try add(20240104)
        try check(20240104, 1)
        guard streak.best == 3 else { throw invalid }

        // Day identifiers remain civil dates across leap days and both DST boundaries.
        for start in [20240228, 20260307, 20261031] {
            guard let date = Daybook.date(start) else { throw invalid }
            for offset in 0...2 {
                let id = Daybook.id(date + Double(offset) * 86_400)
                try add(id)
                try check(id, offset + 1)
            }
        }

        let encoder = JSONEncoder()
        let decoder = JSONDecoder()
        for (best, carry) in [(0, -1), (3, 3), (Int.max, 0), (5, Int.max), (-1, 0)] {
            let bytes = try encoder.encode(["best": best, "carry": carry])
            guard (try? decoder.decode(PracticeStreak.self, from: bytes)) == nil else { throw invalid }
        }

        book = Daybook()
        streak = PracticeStreak()
        guard let origin = Daybook.date(20230101) else { throw invalid }
        func day(_ i: Int) -> Int { Daybook.id(origin + Double(i) * 86_400) }
        for i in 0..<370 { try add(day(i)) }
        guard book.days.count == 366, streak.best == 370 else { throw invalid }
        streak = try decoder.decode(PracticeStreak.self, from: encoder.encode(streak))
        try check(day(3), 4)
        try check(day(4), 5)
        try check(day(370), 370)
        try check(day(371), 0)
        // A later gap must clear the carry once it reaches the retention boundary.
        for i in 371..<737 { try add(day(i)) }
        try check(day(736), 366)
        guard streak.best == 370 else { throw invalid }
    }
}
