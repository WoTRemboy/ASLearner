import Foundation

/// Reconstruct the virtual standings from civil dates alone. No rival history is stored.
nonisolated struct LeagueTable {
    struct Row: Identifiable, Equatable {
        let id: Int
        let score: Int
        let rank: Int
    }

    let rows: [Row]
    let player: Row

    private static let sundayTotals = [
        [125, 100,  80,  70,  55, 40, 30, 15],
        [155, 125, 105,  90,  70, 55, 40, 25],
        [180, 150, 130, 110,  90, 75, 55, 35],
        [215, 185, 160, 135, 115, 95, 70, 45]
    ]

    // Each rival has a rhythm (cumulative percentages), but their weekly totals rotate.
    private static let pace = [
        [ 5, 15, 30, 50, 65,  80, 100],
        [15, 35, 40, 55, 75,  95, 100],
        [25, 40, 60, 70, 75,  85, 100],
        [10, 25, 50, 55, 65,  75, 100],
        [20, 30, 35, 50, 70,  80, 100],
        [ 0, 20, 35, 60, 80,  90, 100],
        [15, 25, 45, 65, 80, 100, 100],
        [10, 35, 55, 65, 70,  85, 100]
    ]

    init(tier: Int, monday: Int, day: Int, score: Int) throws {
        var calendar = Calendar(identifier: .gregorian)
        calendar.timeZone = .gmt
        guard Self.sundayTotals.indices.contains(tier), (0...XPRules.maximumWeeklyXP).contains(score), score.isMultiple(of: 5),
              let start = Daybook.date(monday), calendar.component(.weekday, from: start) == 2,
              let date = Daybook.date(day),
              let offset = calendar.dateComponents([.day], from: start, to: date).day, (0...6).contains(offset),
              let anchor = Daybook.date(20240101),
              let distance = calendar.dateComponents([.day], from: anchor, to: start).day
        else { throw PracticeContent.Invalid.content }

        let rotation = (distance / 7 % 8 + 8) % 8
        var scores = [score]
        for (index, rhythm) in Self.pace.enumerated() {
            let total = Self.sundayTotals[tier][(index + rotation) % 8]
            // Round to whole 10 XP rounds. Attach any 5 XP remainder to the first active day.
            let rounds = (total / 10 * rhythm[offset] + 50) / 100
            scores.append(rounds == 0 ? 0 : 10 * rounds + total % 10)
        }

        let ranked = scores.enumerated().map { id, value in
            Row(id: id, score: value, rank: 1 + scores.filter { $0 > value }.count)
        }
        player = ranked[0]
        rows = ranked.sorted { $0.score == $1.score ? $0.id < $1.id : $0.score > $1.score }
    }
}
