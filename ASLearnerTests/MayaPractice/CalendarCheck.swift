import Foundation
@testable import ASLearner

/// Synthetic dates and catalogue positions only. Exercise both clocks independently.
@MainActor
enum CalendarCheck {
    private static func require(_ result: Bool) throws {
        guard result else { throw PracticeContent.Invalid.content }
    }

    static func run() throws {
        guard let zone = TimeZone(identifier: "America/New_York") else { throw PracticeContent.Invalid.content }
        var calendar = Calendar(identifier: .gregorian)
        calendar.timeZone = zone
        guard let start = calendar.date(from: DateComponents(year: 2026, month: 3, day: 7, hour: 12))
            else { throw PracticeContent.Invalid.content }
        let day: TimeInterval = 86_400
        var schedule = ReviewSchedule()
        let first = schedule.plan(at: start)
        let key = first[0]
        try require(first.count == 5 && Set(first.map(\.lesson)).count == 5)

        func batch(_ keys: [CardKey], _ signal: ReviewSignal, _ time: Date,
                   started: Date? = nil, ended: Date? = nil, daily: Bool = false) -> RecallBatch {
            RecallBatch(generation: UUID(), started: started ?? time, ended: ended ?? time,
                        daily: daily, events: keys.map { RecallEvent(key: $0, signal: signal, time: time) })
        }
        func reject(_ input: RecallBatch) throws {
            let snapshot = schedule
            do {
                try schedule.apply(input, zone: zone)
            } catch {
                try require(schedule == snapshot)
                return
            }
            throw PracticeContent.Invalid.content
        }

        try reject(batch([], .study, start))
        try reject(batch([key, key], .match, start))
        try reject(batch([key, CardKey(lesson: 10, sign: 0)], .miss, start))
        try reject(batch([key], .miss, start, started: start + 1))
        try reject(batch([key], .miss, start, ended: start - 1))
        try reject(batch([key], .study, start, daily: true))
        let otherSet = Array(first.dropLast()) + [CardKey(lesson: 9, sign: 1)]
        try reject(batch(otherSet, .match, start, daily: true))

        for signal in [ReviewSignal.doubt, .difficulty, .request] {
            var introduction = ReviewSchedule()
            try introduction.apply(batch([key], signal, start), zone: zone)
            try require(introduction.records[key]?.due == start + day)
            try require(introduction.records[key]?.prioritySince == start)
            try require(introduction.records[key]?.days == 0)
        }

        // An early match keeps its original deadline, even if it expires during
        // the round. It must not appear again in the same day's extra practice.
        var early = ReviewSchedule()
        try early.apply(batch([key], .match, start - day + 2), zone: zone)
        try early.apply(batch([key], .request, start - 1), zone: zone)
        try early.apply(batch(early.plan(at: start), .match, start, ended: start + 5, daily: true), zone: zone)
        try require(early.records[key]?.due == start + 2)
        try require(early.outstanding(at: start + 6, zone: zone).isEmpty)

        // The session crosses midnight. The completion day receives the one daily credit.
        let intro = batch(first, .study, start, started: start - day, daily: true)
        try schedule.apply(intro, zone: zone)
        try reject(intro)
        try require(schedule.done(on: start, zone: zone) && schedule.done(on: start - day, zone: zone))
        try require(!schedule.done(on: start + day - 3600, zone: zone))
        try require(schedule.records[key]?.due == start + day && schedule.records[key]?.days == 0)

        guard let fall = calendar.date(from: DateComponents(year: 2026, month: 11, day: 1))
            else { throw PracticeContent.Invalid.content }
        var autumn = ReviewSchedule()
        try autumn.apply(batch(first, .study, fall, daily: true), zone: zone)
        try require(autumn.done(on: fall + day, zone: zone))
        try require(autumn.nextDay(zone: zone) == fall + day + 3600)
        try require(autumn.outstanding(at: fall + day, zone: zone).isEmpty)
        try autumn.apply(batch([key], .match, fall + 300), zone: zone)
        try require(autumn.records[key]?.due == fall + day + 300)
        try require(autumn.outstanding(at: fall + day + 301, zone: zone).isEmpty)
        try require(!autumn.done(on: fall + day + 3600, zone: zone))

        let peer = CardKey(lesson: 1, sign: key.sign)
        try schedule.apply(batch([key, peer], .match, start), zone: zone)
        let initial = schedule.records[key]
        try require(initial?.days == 1 && initial?.due == start + day)
        try schedule.apply(batch([key], .study, start + 1))
        try require(schedule.records[key] == initial)
        for signal in [ReviewSignal.request, .doubt, .difficulty] {
            try schedule.apply(batch([key], signal, start + 5))
            try require(schedule.plan(at: start + 10).first == key)
            try require(schedule.records[key]?.days == 1 && schedule.records[key]?.due == start + day)
        }
        // Noon after spring-forward is only 23 hours later. Crossing the deadline
        // while answering does not advance an interval frozen at batch start.
        try schedule.apply(batch([key], .match, start + day + 2, started: start + day - 3600))
        try require(schedule.records[key] == initial)
        var instant = start + day + 4
        for days in [3, 7, 7] {
            try schedule.apply(batch([key], .match, instant, ended: instant + 10))
            instant += Double(days) * day
            try require(schedule.records[key]?.days == days && schedule.records[key]?.due == instant)
        }
        try schedule.apply(batch([key], .miss, instant - 10))
        try require(schedule.records[key]?.days == 0 && schedule.plan(at: instant).first == key)
        try schedule.apply(batch([key], .match, instant))
        try require(schedule.records[key]?.days == 1 && schedule.records[key]?.due == instant + day)
        try require(schedule.records[peer]?.days == initial?.days && schedule.records[peer]?.due == initial?.due)

        // Two priorities, one new card, two due. Keep room for new cards in a backlog.
        var mixed = ReviewSchedule()
        try mixed.apply(batch(first, .match, start))
        try mixed.apply(batch([first[1]], .doubt, start + 5))
        try mixed.apply(batch([first[3]], .miss, start + 10))
        try mixed.apply(batch([first[2]], .request, start + 15))
        let planned = mixed.plan(at: start + day)
        try require(Array(planned.prefix(2)) == [first[1], first[3]] && mixed.records[planned[2]] == nil)
        try require(Set(planned.suffix(2)) == [first[0], first[4]])

        var full = ReviewSchedule()
        for _ in 0..<10 {
            let keys = full.plan(at: start)
            try require(Set(keys).count == 5 && keys.allSatisfy { full.records[$0] == nil })
            try full.apply(batch(keys, .study, start))
        }
        try require(full.records.count == 50 && full.plan(at: start) == first)
        let today = start + day
        try full.apply(batch(full.plan(at: today), .match, today, daily: true), zone: zone)
        let tomorrow = full.nextDay(zone: zone)
        for left in stride(from: 45, through: 5, by: -5) {
            let due = full.outstanding(at: today, zone: zone)
            try require(due.count == left)
            let round = Array(due.prefix(5))
            try full.apply(batch(round, left % 2 == 0 ? .miss : .doubt, today), zone: zone)
            try require(full.nextDay(zone: zone) == tomorrow)
        }
        try require(full.outstanding(at: today, zone: zone).isEmpty)
        try require(!full.done(on: today + day, zone: zone))
        let bytes = try JSONEncoder().encode(full)
        let decoded = try JSONDecoder().decode(ReviewSchedule.self, from: bytes)
        try require(full == decoded && full.plan(at: start + day) == decoded.plan(at: start + day))
        guard var duplicate = try JSONSerialization.jsonObject(with: bytes) as? [String: Any],
              let rows = duplicate["rows"] as? [[String: Any]], let row = rows.first
            else { throw PracticeContent.Invalid.content }
        duplicate["rows"] = [row, row]
        let malformed = try JSONSerialization.data(withJSONObject: duplicate)
        try require((try? JSONDecoder().decode(ReviewSchedule.self, from: malformed)) == nil)
    }
}
