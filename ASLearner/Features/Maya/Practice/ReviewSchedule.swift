import Foundation

/// One recognition interval per sign in the pinned practice catalogue.
/// Requests for extra practice can change priority without changing that interval.
nonisolated struct ReviewSchedule: Codable, Equatable {
    struct Entry: Codable, Equatable {
        var due: Date
        var days: Int
        var reason: ReviewSignal
        var prioritySince: Date?
        // Only the five current daily targets carry this marker. An early answer
        // preserves its deadline even if it becomes due before the recap.
        var dailyDay: Int?

        fileprivate var valid: Bool {
            guard ReviewSchedule.validDate(due), [0, 1, 3, 7].contains(days) else { return false }
            switch reason {
            case .match: return days > 0 && prioritySince == nil
            case .study: return days == 0 && prioritySince == nil
            case .miss: return days == 0 && prioritySince == due
            case .request, .doubt, .difficulty:
                return prioritySince.map(ReviewSchedule.validDate) == true
            }
        }

        func availableForExtra(at now: Date, zone: TimeZone = .current) -> Bool {
            guard due <= now, let today = ReviewSchedule.day(now, zone: zone),
                  dailyDay != today else { return false }
            // An elapsed day can end on the same local date when daylight saving ends.
            // Derive the interval's start from the deadline instead of storing another timestamp.
            let origin = prioritySince ?? due.addingTimeInterval(-86_400 * Double(max(1, days)))
            guard let start = ReviewSchedule.day(origin, zone: zone) else { return false }
            return start < today
        }

        mutating func accept(_ event: RecallEvent, started: Date) {
            switch event.signal {
            case .match:
                if days == 0 || due <= started {
                    days = days == 0 ? 1 : (days == 1 ? 3 : 7)
                    due = event.time.addingTimeInterval(Double(days) * 86_400)
                }
                prioritySince = nil
            case .miss:
                days = 0
                due = event.time
                prioritySince = event.time
            case .request, .doubt, .difficulty:
                prioritySince = event.time
            case .study:
                // The first exposure schedules a question. Later exposures give no credit.
                return
            }
            reason = event.signal
        }
    }

    private(set) var records: [CardKey: Entry] = [:]
    private(set) var lastDay: Int?

    // Interleave lessons and rotate sign indices. Reuse this order to break all ties.
    private static let catalogue = (0..<5).flatMap { offset in
        (0..<10).map { lesson in CardKey(lesson: lesson, sign: (lesson + offset) % 5) }
    }
    private static let keys = Set(catalogue)

    init() {}

    private static func validDate(_ date: Date) -> Bool {
        date > .distantPast && date < .distantFuture
    }

    static func day(_ date: Date, zone: TimeZone) -> Int? {
        guard validDate(date) else { return nil }
        var calendar = Calendar(identifier: .gregorian)
        calendar.timeZone = zone
        // Ordinality can advance at 23:00 on a 25-hour local day.
        let parts = calendar.dateComponents([.year, .month, .day], from: date)
        guard let year = parts.year, let month = parts.month, let day = parts.day else { return nil }
        return year * 10_000 + month * 100 + day
    }

    func done(on date: Date, zone: TimeZone = .current) -> Bool {
        guard let lastDay, let day = Self.day(date, zone: zone) else { return false }
        return day <= lastDay
    }

    func nextDay(zone: TimeZone = .current) -> Date? {
        guard let lastDay else { return nil }
        var calendar = Calendar(identifier: .gregorian)
        calendar.timeZone = zone
        let parts = DateComponents(year: lastDay / 10_000, month: lastDay / 100 % 100, day: lastDay % 100)
        guard let start = calendar.date(from: parts) else { return nil }
        return calendar.date(byAdding: .day, value: 1, to: start)
    }

    /// Optional batches contain only outstanding cards. A miss or doubt today waits
    /// for another day. A match moves the deadline forward, so cards cannot loop.
    func outstanding(at date: Date, zone: TimeZone = .current) -> [CardKey] {
        guard let today = Self.day(date, zone: zone), lastDay == today else { return [] }
        return Self.catalogue.compactMap { key -> (CardKey, Date)? in
            guard let entry = records[key], entry.availableForExtra(at: date, zone: zone) else { return nil }
            return (key, entry.due)
        }.sorted { $0.1 < $1.1 }.map(\.0)
    }

    func plan(at date: Date) -> [CardKey] {
        let known = Self.catalogue.compactMap { key in records[key].map { (key, $0) } }
        let pending = known.compactMap { key, entry in entry.prioritySince.map { (key, $0) } }
            .sorted { $0.1 < $1.1 }.map(\.0)
        let waiting = known.filter { $0.1.prioritySince == nil }.sorted { $0.1.due < $1.1.due }
        let unseen = Self.catalogue.filter { records[$0] == nil }
        var choices = Array(pending.prefix(2))
        choices.append(contentsOf: unseen.prefix(1))
        choices += waiting.filter { $0.1.due <= date }.map(\.0)
        choices.append(contentsOf: unseen.dropFirst())
        choices.append(contentsOf: pending.dropFirst(2))
        choices += waiting.filter { $0.1.due > date }.map(\.0)
        return Array(choices.prefix(5))
    }

    var valid: Bool {
        if let lastDay {
            guard records.count >= 5, (10_101...99_991_231).contains(lastDay) else { return false }
            let parts = DateComponents(year: lastDay / 10_000, month: lastDay / 100 % 100, day: lastDay % 100)
            guard parts.isValidDate(in: Calendar(identifier: .gregorian)) else { return false }
        }
        let marked = records.values.compactMap(\.dailyDay)
        if !marked.isEmpty {
            guard let lastDay, marked.count == 5, marked.allSatisfy({ $0 == lastDay }) else { return false }
        }
        return records.allSatisfy { Self.keys.contains($0.key) && $0.value.valid }
    }

    mutating func apply(_ batch: RecallBatch, zone: TimeZone = .current) throws {
        guard Self.validDate(batch.started), let day = Self.day(batch.ended, zone: zone),
              batch.started <= batch.ended, !batch.events.isEmpty,
              batch.events.count <= Self.keys.count,
              !batch.daily || (!done(on: batch.ended, zone: zone)
                  && Set(batch.events.map(\.key)) == Set(plan(at: batch.started))),
              Set(batch.events.map(\.key)).count == batch.events.count,
              batch.events.allSatisfy({
                  Self.keys.contains($0.key) && batch.started <= $0.time && $0.time <= batch.ended
              }) else { throw PracticeContent.Invalid.content }

        var updated = self
        for event in batch.events {
            // Uncertainty can move an introduction up the queue without marking it overdue.
            var entry = records[event.key] ?? Entry(due: event.time.addingTimeInterval(86_400),
                                                     days: 0, reason: .study)
            entry.accept(event, started: batch.started)
            updated.records[event.key] = entry
        }
        if batch.daily {
            updated.lastDay = day
            let targets = Set(batch.events.map(\.key))
            for key in updated.records.keys {
                updated.records[key]?.dailyDay = targets.contains(key) ? day : nil
            }
        }
        guard updated.valid else { throw PracticeContent.Invalid.content }
        self = updated
    }

    // A list keeps the encoding deterministic and lets us reject duplicate identities on load.
    private struct Row: Codable {
        let key: CardKey
        let entry: Entry
    }

    private enum CodingKeys: CodingKey { case rows, lastDay }

    func encode(to encoder: Encoder) throws {
        var container = encoder.container(keyedBy: CodingKeys.self)
        let rows = Self.catalogue.compactMap { key in records[key].map { Row(key: key, entry: $0) } }
        try container.encode(rows, forKey: .rows)
        try container.encodeIfPresent(lastDay, forKey: .lastDay)
    }

    init(from decoder: Decoder) throws {
        let container = try decoder.container(keyedBy: CodingKeys.self)
        lastDay = try container.decodeIfPresent(Int.self, forKey: .lastDay)
        let rows = try container.decode([Row].self, forKey: .rows)
        for row in rows {
            guard records[row.key] == nil else { throw PracticeContent.Invalid.content }
            records[row.key] = row.entry
        }
        guard valid else { throw PracticeContent.Invalid.content }
    }
}
