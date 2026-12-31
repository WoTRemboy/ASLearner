import Foundation
@testable import ASLearner

/// Compare identical saved practice with and without the independently selected boost.
@MainActor
enum BoostScoreCheck {
    static func run() throws {
        let bad = PracticeContent.Invalid.content
        var history = try PracticeHistory()
        var boosted = ExperienceState()
        var plain = ExperienceState()
        var league = LeagueState()
        func batch(_ day: Int, _ lesson: Int) throws -> RecallBatch {
            guard let date = Daybook.date(day) else { throw bad }
            return RecallBatch(generation: UUID(), started: date, ended: date, daily: false,
                               events: [], targets: [CardKey(lesson: lesson, sign: 0)], zone: .gmt)
        }
        for i in 0..<7 {
            let day = 20240101 + i
            for round in 0..<4 {
                let entry = try batch(day, (4 * i + round) % 10)
                let previous = history.book.days.last?.id
                try history.record(entry, on: day, goal: 1)
                let before = boosted
                let base = try plain.record(entry, day: day, goalReached: round == 0, previousDay: previous)
                let receipt = try boosted.record(entry, day: day, goalReached: round == 0,
                                                 previousDay: previous, boosted: true)
                let result = try league.record(before: before, after: boosted, day: day)
                guard base.boost == 0, receipt.round == base.round, receipt.goal == base.goal,
                      receipt.completed == base.completed, receipt.boost == (round < 3 ? 10 : 0),
                      receipt.awarded == base.awarded + receipt.boost, result.score == receipt.total,
                      boosted.valid(for: history), league.valid(for: boosted, book: history.book)
                else { throw bad }
            }
        }
        guard let week = boosted.week, let regular = plain.week,
              week.boostedRounds == 21, regular.boostedRounds == 0,
              week.finished.count == 3, WeeklyTask.allCases.map(week.count) == WeeklyTask.allCases.map(regular.count),
              week.earnedXP == 500, boosted.total == 500, plain.total == 290,
              try league.board(xp: boosted, day: 20240107).score == 500 else { throw bad }

        let snapshot = boosted
        let late = try boosted.record(batch(20240106, 0), day: 20240106, goalReached: true,
                                      previousDay: 20240107, boosted: true)
        guard late.clockBehind, late.awarded == 0, late.boost == 0, boosted == snapshot,
              let preview = try league.board(xp: boosted, day: 20240108).last,
              preview.boostedRounds == 21, preview.score == 500, league.last == nil else { throw bad }
        let monday = try batch(20240108, 0)
        try history.record(monday, on: 20240108, goal: 1)
        let saved = try boosted.record(monday, day: 20240108, goalReached: true, previousDay: 20240107)
        let result = try league.record(before: snapshot, after: boosted, day: 20240108)
        guard saved.boost == 0, saved.total == 515, boosted.week?.boostedRounds == 0,
              result.tier == 1, result.score == 15, league.last == preview,
              league.valid(for: boosted, book: history.book), boosted.valid(for: history)
        else { throw bad }

        // Enabling a boost after the cap cannot make earlier rounds eligible.
        var capped = ExperienceState()
        for i in 0..<6 {
            let receipt = try capped.record(batch(20240101, i), day: 20240101, goalReached: false,
                                            previousDay: nil, boosted: i >= 3)
            guard receipt.boost == 0, i != 5 || (receipt.completed == [.themes] && receipt.awarded == 15)
            else { throw bad }
        }
        guard capped.week?.boostedRounds == 0, capped.total == 45 else { throw bad }
        try verifyCoding(week, preview)
    }

    private static func verifyCoding(_ week: PracticeWeek, _ result: LeagueResult) throws {
        let bad = PracticeContent.Invalid.content
        let encoder = JSONEncoder()
        let decoder = JSONDecoder()
        let data = try encoder.encode(week)
        guard try decoder.decode(PracticeWeek.self, from: data) == week,
              try decoder.decode(LeagueResult.self, from: encoder.encode(result)) == result,
              var json = try JSONSerialization.jsonObject(with: data) as? [String: Any] else { throw bad }
        json.removeValue(forKey: "boostCounts")
        let oldWeek = try decoder.decode(PracticeWeek.self, from: JSONSerialization.data(withJSONObject: json))
        guard oldWeek.boostedRounds == 0, oldWeek.earnedXP == 290 else { throw bad }
        json["roundCounts"] = [1, 3, 3, 3, 3, 3, 3]
        for value: Any in [NSNull(), [1], [-1, 0, 0, 0, 0, 0, 0], [2, 0, 0, 0, 0, 0, 0],
                           [0, Int.max, 0, 0, 0, 0, 0]] {
            json["boostCounts"] = value
            let bytes = try JSONSerialization.data(withJSONObject: json)
            guard (try? decoder.decode(PracticeWeek.self, from: bytes)) == nil else { throw bad }
        }
        var archive = ["monday": 20240101, "tier": 0, "score": 290]
        let legacy = try decoder.decode(LeagueResult.self, from: encoder.encode(archive))
        guard legacy.boostedRounds == 0, try legacy.finalBoard().player.score == 290 else { throw bad }
        for (score, count): (Int, Int?) in [(295, nil), (500, 20), (10, 1), (40, -1), (500, 22), (500, Int.max)] {
            archive["score"] = score
            archive["boostedRounds"] = count
            let bytes = try encoder.encode(archive)
            guard (try? decoder.decode(LeagueResult.self, from: bytes)) == nil else { throw bad }
        }
        var book = Daybook()
        try book.add(day: 20240101, daily: false, extra: false)
        let unsupported = LeagueResult(monday: 20240101, tier: 0, score: 40, opponent: nil, boostedRounds: 2)
        guard !unsupported.supported(by: book) else { throw bad }
    }
}
