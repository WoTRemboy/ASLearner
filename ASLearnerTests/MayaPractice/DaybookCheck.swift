import Foundation
@testable import ASLearner

@MainActor
enum DaybookCheck {
    static func run() throws {
        let invalid = PracticeContent.Invalid.content
        let leap = 20240229
        guard let noon = Daybook.date(leap), Daybook.id(noon) == leap,
              noon.timeIntervalSince1970.truncatingRemainder(dividingBy: 86_400) == 43_200,
              Daybook.id(noon + 86_400) == 20240301,
              Daybook.date(20230229) == nil, Daybook.date(20241301) == nil,
              Daybook.date(Int.min) == nil, Daybook.date(Int.max) == nil,
              try Daybook(legacyDaily: nil) == Daybook(),
              (try? Daybook(legacyDaily: 20240431)) == nil else { throw invalid }

        var book = try Daybook(legacyDaily: leap)
        try book.add(day: leap, daily: false, extra: true)
        try book.add(day: leap, daily: false, extra: false)
        try book.add(day: 20240301, daily: false, extra: true)
        try book.add(day: 20240228, daily: true, extra: false)
        let expected = [
            Daybook.Day(id: 20240228, daily: true),
            Daybook.Day(id: leap, daily: true, lessons: 1, extras: 1, partial: true),
            Daybook.Day(id: 20240301, extras: 1)
        ]
        let saved = book
        guard book.days == expected, book.valid,
              (try? book.add(day: leap, daily: true, extra: false)) == nil,
              (try? book.add(day: 20240302, daily: true, extra: true)) == nil,
              (try? book.add(day: 20240332, daily: false, extra: false)) == nil,
              book == saved else { throw invalid }

        let encoder = JSONEncoder()
        let decoder = JSONDecoder()
        func reject(_ days: [Daybook.Day]) throws {
            let bytes = try encoder.encode(["days": days])
            if (try? decoder.decode(Daybook.self, from: bytes)) != nil { throw invalid }
        }
        try reject([expected[1], expected[1]])
        try reject([expected[1], expected[0]])
        try reject([Daybook.Day(id: leap)])
        try reject([Daybook.Day(id: leap, lessons: 1, partial: true)])
        try reject([Daybook.Day(id: leap, daily: true, extras: -1)])
        try reject([Daybook.Day(id: leap, lessons: Int.max)])
        try reject([Daybook.Day(id: 20230229, daily: true)])

        // A full leap year's active dates, saturated counts and one rollover.
        let rows = (0..<366).map {
            Daybook.Day(id: Daybook.id(noon + 86_400 * Double($0)), daily: true, lessons: 9999, extras: 9999)
        }
        let next = Daybook.id(noon + 86_400 * 366)
        try reject(rows + [Daybook.Day(id: next, daily: true)])
        let data = try encoder.encode(["days": rows])
        var full = try decoder.decode(Daybook.self, from: data)
        try full.add(day: leap, daily: false, extra: false)
        try full.add(day: leap, daily: false, extra: true)
        let bytes = try encoder.encode(full)
        guard full.days == rows, bytes.count < 32_000,
              try decoder.decode(Daybook.self, from: bytes) == full else { throw invalid }
        try full.add(day: next, daily: false, extra: false)
        guard full.valid, full.days.count == 366, full.days.first == rows[1],
              full.days.last == Daybook.Day(id: next, lessons: 1) else { throw invalid }
    }
}
