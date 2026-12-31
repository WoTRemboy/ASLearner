import Foundation
@testable import ASLearner

@MainActor
enum WeekCheck {
    static func run() throws {
        let invalid = PracticeContent.Invalid.content
        let days = [20231231, 20240101, 20240108, 20240115, 20240122, 20240129, 20240205, 20240212]
        let cycle: [WeeklyTask] = [.daily, .rounds, .goals, .daily, .rounds, .goals, .daily, .rounds]
        for (i, day) in days.enumerated() {
            let week = try PracticeWeek(day: day)
            guard week.valid, week.lastDay == nil,
                  week.tasks == [.days, cycle[i], i.isMultiple(of: 2) ? .signs : .themes],
                  WeeklyTask.allCases.allSatisfy({ week.count($0) == 0 }) else { throw invalid }
        }
        guard WeeklyTask.allCases.map(\.threshold) == [3, 5, 2, 2, 6, 12],
              try PracticeWeek(day: 20240229).monday == 20240226 else { throw invalid }

        var week = try PracticeWeek(day: 20250105)
        let first = CardKey(lesson: 0, sign: 0)
        guard week.monday == 20241230 else { throw invalid }
        for _ in 0..<3 {
            try week.record(day: 20241230, targets: [first], daily: true, reached: true)
        }
        guard week.count(.daily) == 1, week.count(.goals) == 1, week.count(.days) == 1,
              week.count(.rounds) == 3, week.count(.signs) == 1 else { throw invalid }
        for lesson in 0..<10 {
            let cards = Set((0..<5).map { CardKey(lesson: lesson, sign: $0) })
            try week.record(day: 20241230, targets: cards, daily: false, reached: false)
        }
        guard week.valid, week.count(.themes) == 10, week.count(.signs) == 50,
              week.rounds(on: 20241230) == 3, week.lastDay == 20241230 else { throw invalid }
        for day in [20241231, 20250101, 20250102, 20250103, 20250104, 20250105] {
            for i in 0..<3 {
                try week.record(day: day, targets: [first], daily: i == 0, reached: i == 2)
            }
        }
        guard week.valid, week.lastDay == 20250105,
              WeeklyTask.allCases.map(week.count) == [7, 21, 7, 7, 10, 50] else { throw invalid }
        let saved = week
        for day in [20241229, 20250106, 20241232, Int.min, Int.max] {
            guard week.rounds(on: day) == 0,
                  (try? week.record(day: day, targets: [first], daily: true, reached: true)) == nil
            else { throw invalid }
        }
        for day in [20250229, 20250001, Int.min, Int.max] {
            guard (try? PracticeWeek(day: day)) == nil else { throw invalid }
        }
        let badSets: [Set<CardKey>] = [[], [first, CardKey(lesson: Int.max, sign: 0)],
            [CardKey(lesson: -1, sign: 0)], [CardKey(lesson: 10, sign: 0)],
            [CardKey(lesson: 0, sign: -1)], [CardKey(lesson: 0, sign: 5)],
            Set((0..<6).map { CardKey(lesson: $0, sign: 0) })]
        for targets in badSets {
            guard (try? week.record(day: 20250105, targets: targets, daily: false, reached: false)) == nil
            else { throw invalid }
        }

        let decoder = JSONDecoder()
        let data = try JSONEncoder().encode(week)
        guard week == saved, try decoder.decode(PracticeWeek.self, from: data) == saved,
              let object = try JSONSerialization.jsonObject(with: data) as? [String: Any],
              object.count == 5 else { throw invalid }
        let malformed: [(String, Any)] = [
            ("monday", 20241231), ("monday", Int.max), ("roundCounts", [1]),
            ("roundCounts", [Int.max, 0, 0, 0, 0, 0, 0]), ("roundCounts", [1, 0, 0, 0, 0, 0, 0]),
            ("roundCounts", Array(repeating: 1, count: 7)),
            ("dailyMask", -1), ("goalMask", 128), ("signMask", 0), ("signMask", 1 << 50)
        ]
        for (key, value) in malformed {
            var bad = object
            bad[key] = value
            let bytes = try JSONSerialization.data(withJSONObject: bad)
            guard (try? decoder.decode(PracticeWeek.self, from: bytes)) == nil else { throw invalid }
        }
    }
}
