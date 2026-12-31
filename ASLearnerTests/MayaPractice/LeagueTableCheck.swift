import Foundation
@testable import ASLearner

@MainActor
enum LeagueTableCheck {
    static func run() throws {
        let invalid = PracticeContent.Invalid.content
        var calendar = Calendar(identifier: .gregorian)
        calendar.timeZone = .gmt
        guard let origin = Daybook.date(20231225) else { throw invalid }
        func date(_ offset: Int) throws -> Int {
            guard let value = calendar.date(byAdding: .day, value: offset, to: origin) else { throw invalid }
            return Daybook.id(value)
        }
        for tier in 0...3 {
            let third = [80, 105, 130, 160][tier]
            let last = [15, 25, 35, 45][tier]
            var champions = Set<Int>()
            var changedLeader = false
            for week in 0..<8 {
                let monday = try date(7 * week)
                var previous = Array(repeating: 0, count: 9)
                var leaders = Set<Int>()
                for offset in 0..<7 {
                    let day = try date(7 * week + offset)
                    func table(_ score: Int) throws -> LeagueTable {
                        try LeagueTable(tier: tier, monday: monday, day: day, score: score)
                    }

                    let low = try table(0)
                    let high = try table(500)
                    let rivals = low.rows.filter { $0.id != 0 }
                    guard low.rows.count == 9, Set(low.rows.map(\.id)) == Set(0...8),
                          low.rows == (try table(0)).rows,
                          high.rows.first == high.player, high.player.id == 0, high.player.rank == 1,
                          high.rows.dropFirst().map(\.id) == rivals.map(\.id),
                          high.rows.dropFirst().map(\.score) == rivals.map(\.score)
                    else { throw invalid }
                    for row in low.rows {
                        let gain = row.score - previous[row.id]
                        guard row.score.isMultiple(of: 5), (0...290).contains(row.score),
                              gain == 0 || (10...80).contains(gain),
                              row.rank == 1 + low.rows.filter({ $0.score > row.score }).count
                        else { throw invalid }
                        previous[row.id] = row.score
                    }
                    for (a, b) in zip(low.rows, low.rows.dropFirst()) {
                        guard a.score > b.score || (a.score == b.score && a.id < b.id) else { throw invalid }
                    }
                    leaders.insert(rivals[0].id)
                    if offset == 6 {
                        champions.insert(rivals[0].id)
                        let tied = try table(third)
                        guard rivals[2].score == third, rivals[7].score == last,
                              low.player.rank == 9, tied.player.score == third, tied.player.rank == 3,
                              tied.rows[2] == tied.player, tied.rows[3].rank == 3, tied.rows[4].rank == 5,
                              try table(third - 5).player.rank == 4,
                              try table(last).player.rank == 8 else { throw invalid }
                    }
                }
                if leaders.count > 1 { changedLeader = true }
            }
            guard changedLeader, champions.count == 8 else { throw invalid }
        }

        _ = try LeagueTable(tier: 0, monday: 20240226, day: 20240229, score: 5)
        let badInputs: [(Int, Int, Int, Int)] = [
            (-1, 20241230, 20250101, 0), (4, 20241230, 20250101, 0),
            (0, 20241230, 20250101, -5), (0, 20241230, 20250101, 505),
            (0, 20241230, 20250101, 12), (0, 20241230, 20250101, Int.max),
            (0, 20241231, 20250101, 0), (0, 20241230, 20241229, 0),
            (0, 20241230, 20250106, 0), (0, 20241230, 20241232, 0),
            (0, Int.min, 20241230, 0), (0, 20241230, Int.max, 0)
        ]
        for (tier, monday, day, score) in badInputs {
            guard (try? LeagueTable(tier: tier, monday: monday, day: day, score: score)) == nil
            else { throw invalid }
        }
    }
}
