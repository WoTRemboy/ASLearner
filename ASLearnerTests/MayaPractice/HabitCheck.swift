import Foundation
@testable import ASLearner

/// All cases use synthetic dates and a unique temporary file, including relaunch.
@MainActor
enum HabitCheck {
    static func run() throws {
        let bad = PracticeContent.Invalid.content
        let folder = URL.temporaryDirectory.appending(path: UUID().uuidString, directoryHint: .isDirectory)
        defer { try? FileManager.default.removeItem(at: folder) }
        let memory = PracticeMemory(file: folder.appending(path: "Schedule.json"))
        let start = Date(timeIntervalSince1970: 1_800_000_000)
        func lesson(_ day: Int, _ lesson: Int = 0) -> RecallBatch {
            let time = start.addingTimeInterval(Double(day) * 86_400)
            let targets = (0..<5).map { CardKey(lesson: lesson, sign: $0) }
            let events = day == 0 ? targets.map { RecallEvent(key: $0, signal: .study, time: time) } : []
            return RecallBatch(generation: memory.generation, started: time, ended: time, daily: false, events: events,
                               targets: Set(targets), zone: .gmt)
        }
        func rejects(_ body: () throws -> Void) -> Bool {
            do { try body() } catch { return true }
            return false
        }
        func select(_ n: Int) throws { try memory.setGoal(n, generation: memory.generation) }
        guard rejects({ try select(2) }), memory.habits == nil else { throw bad }
        try memory.setEnabled(true)
        let token = memory.generation
        guard memory.habits?.target == 1, rejects({ try select(0) }), rejects({ try select(4) }),
              memory.generation == token else { throw bad }
        try select(2)
        guard rejects({ try memory.setGoal(3, generation: token) }) else { throw bad }
        let batch = lesson(0)
        guard let first = try memory.commit(batch), first.firstToday, first.streak == 1, !first.reached,
              first.newAwards == [.first], rejects({ try memory.commit(batch) }) else { throw bad }
        try select(1)
        memory.reload()
        guard let again = try memory.commit(lesson(0)), !again.firstToday, again.streak == 1, again.reached,
              again.target == 2, again.rounds == 2, again.newAwards == [.goal],
              let more = try memory.commit(lesson(0)), !more.reached, more.newAwards.isEmpty,
              memory.habits?.goalsReached == 1 else { throw bad }
        for day in 1..<30 {
            guard let receipt = try memory.commit(lesson(day, day % 10)), receipt.streak == day + 1,
                  receipt.target == 1, receipt.reached, receipt.firstToday,
                  receipt.newAwards.contains(.goals7) == (day == 6),
                  receipt.newAwards.contains(.themes) == (day == 9),
                  receipt.newAwards.contains(.streak30) == (day == 29) else { throw bad }
        }
        let time = start.addingTimeInterval(32 * 86_400)
        let events = memory.schedule.plan(at: time).map {
            RecallEvent(key: $0, signal: memory.schedule.records[$0] == nil ? .study : .doubt, time: time)
        }
        let daily = RecallBatch(generation: memory.generation, started: time, ended: time,
                                daily: true, events: events, zone: .gmt)
        guard let reset = try memory.commit(daily), reset.streak == 1, reset.newAwards == [.daily],
              reset.shop?.earned == 10, reset.shop?.balance == 310 else { throw bad }
        let duplicate = RecallBatch(generation: memory.generation, started: time, ended: time, daily: false,
                                    events: events, extra: true, zone: .gmt)
        let due = memory.schedule.outstanding(at: time, zone: .gmt)
        guard due.count == 1, rejects({ try memory.commit(duplicate) }), memory.habits?.total == 11 else { throw bad }
        let study = RecallBatch(generation: memory.generation, started: time, ended: time, daily: false,
                                events: due.map { RecallEvent(key: $0, signal: .study, time: time) },
                                extra: true, zone: .gmt)
        guard rejects({ try memory.commit(study) }), let date = ReviewSchedule.day(time, zone: .gmt),
              let noon = Daybook.date(date) else { throw bad }
        // The eligible card was selected before midnight in the original time zone.
        let late = noon.addingTimeInterval(12 * 3600 - 5)
        let end = late.addingTimeInterval(10)
        let extra = RecallBatch(generation: memory.generation, started: late, ended: end, daily: false,
                                events: due.map { RecallEvent(key: $0, signal: .doubt, time: end) },
                                extra: true, zone: TimeZone(secondsFromGMT: 3600)!, startZone: .gmt)
        guard let bonus = try memory.commit(extra), bonus.newAwards == [.extra], bonus.streak == 2,
              bonus.firstToday, bonus.reached, bonus.shop?.earned == 10, bonus.shop?.balance == 320 else { throw bad }
        memory.reload()
        guard let state = memory.habits, let history = memory.history,
              state.total == 12, state.streak.best == 30, state.goalsReached == 32,
              state.gallery(history).first?.id == .extra,
              state.gallery(history).allSatisfy({ $0.earned && $0.date != nil }) else { throw bad }
        try memory.setEnabled(false)
        memory.reload()
        guard memory.habits == nil, rejects({ try select(3) }), rejects({ try memory.commit(lesson(33)) }) else { throw bad }
        try memory.setEnabled(true)
        guard memory.habits == state else { throw bad }
        try memory.erase()
        try memory.setEnabled(true)
        guard memory.habits?.total == 0, memory.habits?.goalsReached == 0, memory.habits?.streak.best == 0 else { throw bad }
    }
}
