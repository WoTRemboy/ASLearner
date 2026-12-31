import Foundation

/// Only completed round counts, keyed by the local Gregorian date captured at submission.
nonisolated struct Daybook: Codable, Equatable {
    struct Day: Codable, Equatable {
        let id: Int
        var daily = false
        var lessons = 0
        var extras = 0
        var partial = false
        // Existing dates from earlier versions have no historical goal.
        var goal: Int?

        var rounds: Int { lessons + extras + (daily ? 1 : 0) }
        var reached: Bool { goal.map { rounds >= $0 } ?? false }
    }

    private static let capacity = 366
    private static let maximum = 9_999
    private(set) var days: [Day] = []
    var isFull: Bool { days.count == Self.capacity }

    // A civil day has no time zone once recorded. Noon GMT is a display convention
    // shared by the calendar grid and the date formatter, independent of travel.
    private static let calendar: Calendar = {
        var calendar = Calendar(identifier: .gregorian)
        calendar.timeZone = .gmt
        return calendar
    }()

    static func date(_ id: Int) -> Date? {
        guard (10_101...99_991_231).contains(id) else { return nil }
        let parts = DateComponents(year: id / 10_000, month: id / 100 % 100, day: id % 100, hour: 12)
        guard let date = calendar.date(from: parts), Self.id(date) == id else { return nil }
        return date
    }

    static func id(_ date: Date) -> Int {
        let parts = calendar.dateComponents([.year, .month, .day], from: date)
        guard let year = parts.year, let month = parts.month, let day = parts.day,
              (1...9999).contains(year) else { return 0 }
        return year * 10_000 + month * 100 + day
    }

    init() {}

    init(legacyDaily: Int?) throws {
        // The previous reader kept exactly one daily completion and no round totals.
        if let legacyDaily {
            guard Self.date(legacyDaily) != nil else { throw PracticeContent.Invalid.content }
            days = [Day(id: legacyDaily, daily: true, partial: true)]
        }
    }

    // Rewinding past a full calendar must not credit a day that cannot be retained.
    func canTrack(_ day: Int) -> Bool {
        days.count < Self.capacity || day >= (days.first?.id ?? day)
    }

    mutating func add(day: Int, daily: Bool, extra: Bool, goal: Int? = nil) throws {
        if let goal, !(1...3).contains(goal) { throw PracticeContent.Invalid.content }
        guard !(daily && extra), Self.date(day) != nil else { throw PracticeContent.Invalid.content }
        let index = days.firstIndex { $0.id >= day } ?? days.endIndex
        if index == days.endIndex || days[index].id != day {
            days.insert(Day(id: day, goal: goal), at: index)
        } else if daily && days[index].daily {
            throw PracticeContent.Invalid.content
        }
        if daily {
            days[index].daily = true
        } else if extra {
            days[index].extras = min(Self.maximum, days[index].extras + 1)
        } else {
            days[index].lessons = min(Self.maximum, days[index].lessons + 1)
        }
        if days.count > Self.capacity { days.removeFirst() }
    }

    var valid: Bool {
        guard days.count <= Self.capacity else { return false }
        var previous = 0
        var migrated = false
        for day in days {
            guard previous < day.id, Self.date(day.id) != nil,
                  (0...Self.maximum).contains(day.lessons), (0...Self.maximum).contains(day.extras),
                  day.daily || day.lessons > 0 || day.extras > 0 else { return false }
            if let goal = day.goal, !(1...3).contains(goal) || day.partial { return false }
            if day.partial {
                guard !migrated, day.daily else { return false }
                migrated = true
            }
            previous = day.id
        }
        return true
    }

    private enum CodingKeys: CodingKey { case days }

    init(from decoder: Decoder) throws {
        let container = try decoder.container(keyedBy: CodingKeys.self)
        days = try container.decode([Day].self, forKey: .days)
        guard valid else { throw PracticeContent.Invalid.content }
    }
}
