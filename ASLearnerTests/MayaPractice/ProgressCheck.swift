import CryptoKit
import Foundation
@testable import ASLearner

@MainActor
enum ProgressCheck {
    static func run(_ content: PracticeContent) throws {
        let bad = PracticeContent.Invalid.content
        let folder = URL.temporaryDirectory.appending(path: UUID().uuidString, directoryHint: .isDirectory)
        try FileManager.default.createDirectory(at: folder, withIntermediateDirectories: true)
        defer { try? FileManager.default.removeItem(at: folder) }
        let file = folder.appending(path: "Schedule.json")
        let start = Date(timeIntervalSince1970: 1_800_000_000)
        let zone = TimeZone(secondsFromGMT: -8 * 3600)!
        var old = ReviewSchedule()
        let keys = old.plan(at: start)
        try old.apply(RecallBatch(generation: UUID(), started: start, ended: start, daily: true,
                                  events: keys.map { RecallEvent(key: $0, signal: .study, time: start) }), zone: zone)
        func legacy(_ enabled: Bool) throws {
            let schedule = try JSONSerialization.jsonObject(with: JSONEncoder().encode(old))
            let bytes = try JSONSerialization.data(withJSONObject: ["schedule": schedule, "enabled": enabled])
            let wrapper: [String: Any] = ["version": 1, "pin": PracticeContentPin.profile, "payload": bytes.base64EncodedString(),
                                          "checksum": Data(SHA256.hash(data: bytes)).base64EncodedString()]
            try JSONSerialization.data(withJSONObject: wrapper).write(to: file)
        }
        try legacy(false)
        var memory = PracticeMemory(file: file)
        guard memory.paused, memory.habits == nil, memory.shop == nil, memory.scheduleOnly,
              memory.schedule.records.isEmpty, memory.history == nil else { throw bad }
        try memory.setEnabled(true)
        guard memory.schedule == old, memory.history == nil else { throw bad }
        try legacy(true)
        let original = try Data(contentsOf: file)
        memory = PracticeMemory(file: file)
        guard memory.enabled, memory.history == nil, memory.experience == nil, memory.shop == nil, memory.schedule == old,
              try Data(contentsOf: file) == original else { throw bad }
        try memory.enableHistory()
        memory = PracticeMemory(file: file)
        guard memory.schedule == old, let imported = memory.history?.book.days,
              imported.count == 1, imported.first?.id == old.lastDay,
              memory.habits?.total == 2, memory.habits?.goalsReached == 0, memory.experience == ExperienceState(),
              imported.first?.partial == true, memory.shop == ShopState() else { throw bad }
        try memory.erase()
        try memory.setEnabled(true)

        let plan = PracticePlan(content: content, lesson: 2)
        var lesson = MayaPracticeSession(plan: plan)
        lesson.send(.start(.activity(.contrast)), from: lesson.token, generation: memory.generation)
        let involved = Set(lesson.steps.flatMap(\.clips))
        for _ in lesson.steps.indices {
            for tab in 0...1 {
                lesson.send(.tab(tab), from: lesson.token)
                lesson.send(.watched, from: lesson.token)
            }
            lesson.send(.reveal, from: lesson.token)
            guard lesson.takeSubmission() == nil else { throw bad }
            lesson.send(.next, from: lesson.token)
        }
        guard let complete = lesson.takeSubmission(), complete.events.isEmpty,
              complete.targets.count == involved.count else { throw bad }
        try memory.commit(complete)
        guard (try? memory.commit(complete)) == nil, memory.schedule.records.isEmpty,
              memory.history?.book.days.first?.lessons == 1 else { throw bad }
        var model = ProgressModel(schedule: memory.schedule, history: memory.history, now: .now)
        guard model.total == involved.count, model.coverage(2) == involved.count, model.coverage(1) == 0,
              model.recommendation(content).action == .daily else { throw bad }
        let host = MayaPracticeHost(gestures: GestureRepository.gestures, memory: memory)
        guard host?.summary == "В работе · \(involved.count) из 50 жестов" else { throw bad }
        try memory.setEnabled(false)
        guard memory.history == nil else { throw bad }
        try memory.setEnabled(true)
        guard memory.history?.book.days.first?.lessons == 1 else { throw bad }
        try memory.erase()
        try memory.setEnabled(true)
        for day in 0...10 {
            let time = start.addingTimeInterval(Double(day) * 86_400)
            let batch = RecallBatch(generation: memory.generation, started: time, ended: time, daily: true,
                                    events: memory.schedule.plan(at: time).map {
                                        RecallEvent(key: $0, signal: .doubt, time: time)
                                    }, zone: .gmt)
            try memory.commit(batch)
            model = ProgressModel(schedule: memory.schedule, history: memory.history, now: time, zone: .gmt)
            if day == 0 {
                guard case .lesson = model.recommendation(content).action else { throw bad }
            } else if day == 1 {
                guard model.recommendation(content).action == .extra else { throw bad }
            }
        }
        guard memory.history?.book.days.count == 11 else { throw bad }
        let key = CardKey(lesson: 0, sign: 1)
        let target = Set([key])
        let time = Date(timeIntervalSince1970: 1_700_010_000)
        guard ReviewSchedule.day(time, zone: zone) != ReviewSchedule.day(time, zone: .gmt) else { throw bad }
        try memory.commit(RecallBatch(generation: memory.generation, started: time, ended: time, daily: false,
                                      events: [], targets: target, zone: zone))
        guard memory.history?.book.days.first?.id == ReviewSchedule.day(time, zone: zone) else { throw bad }
        try memory.erase()
        guard PracticeMemory(file: file).history == nil else { throw bad }
        try capacity(content: content, file: file, start: start)

        // Final fallback must work even when old profiles have no counters.
        var every = ReviewSchedule()
        for lesson in 0..<10 {
            let events = (0..<5).map {
                RecallEvent(key: CardKey(lesson: lesson, sign: $0), signal: .match, time: start)
            }
            try every.apply(RecallBatch(generation: UUID(), started: start, ended: start,
                                        daily: false, events: events), zone: .gmt)
        }
        let set = every.plan(at: start).map { RecallEvent(key: $0, signal: .match, time: start) }
        try every.apply(RecallBatch(generation: UUID(), started: start, ended: start,
                                    daily: true, events: set), zone: .gmt)
        let prior = ProgressModel(schedule: every, history: nil, now: start, zone: .gmt)
        guard prior.total == 50, prior.recommendation(content).action == .lesson(0),
              !prior.recommendation(content).reason.contains("счётчик") else { throw bad }
    }

    private static func capacity(content: PracticeContent, file: URL, start: Date) throws {
        let memory = PracticeMemory(file: nil)
        try memory.setEnabled(true)
        // Fill all sign positions and 366 active dates in a volatile store first.
        for day in 0..<366 {
            let time = start.addingTimeInterval(86_400 * Double(day))
            let signals = memory.schedule.plan(at: time).map {
                RecallEvent(key: $0, signal: .doubt, time: time)
            }
            try memory.commit(RecallBatch(generation: memory.generation, started: time, ended: time,
                                          daily: true, events: signals, zone: .gmt))
        }
        guard let history = memory.history, history.book.days.count == 366,
              memory.schedule.records.count == 50 else { throw PracticeContent.Invalid.content }
        let tomorrow = start.addingTimeInterval(366 * 86_400)
        let model = ProgressModel(schedule: memory.schedule, history: history, now: tomorrow, zone: .gmt)
        guard model.recommendation(content).reason.contains("5 из 5") else { throw PracticeContent.Invalid.content }
        let encoder = JSONEncoder()
        var schedule = try JSONSerialization.jsonObject(with: encoder.encode(memory.schedule))
        var json = try JSONSerialization.jsonObject(with: encoder.encode(history)) as? [String: Any] ?? [:]
        json["counts"] = Array(repeating: 999_999, count: 50)
        let days = history.book.days.map {
            Daybook.Day(id: $0.id, daily: true, lessons: 9999, extras: 9999)
        }
        json["book"] = ["days": try JSONSerialization.jsonObject(with: encoder.encode(days))]
        let bytes = try JSONSerialization.data(withJSONObject: ["enabled": true, "schedule": schedule, "history": json])
        let envelope: [String: Any] = ["version": 2, "pin": PracticeContentPin.profile, "payload": bytes.base64EncodedString(),
                                       "checksum": Data(SHA256.hash(data: bytes)).base64EncodedString()]
        try JSONSerialization.data(withJSONObject: envelope).write(to: file)
        let original = try Data(contentsOf: file)
        let full = PracticeMemory(file: file)
        guard full.experience == ExperienceState(), full.shop == ShopState(), let past = full.history, past.book.days.count == 366, let state = full.habits,
              state.total == 10, state.streak.best == 366, state.goalsReached == 0,
              state.gallery(past).allSatisfy({ $0.date == nil }),
              try Data(contentsOf: file) == original else { throw PracticeContent.Invalid.content }
        try full.setEnabled(false)
        try full.setEnabled(true)
        guard PracticeMemory(file: file).history == full.history,
              full.habits == state else { throw PracticeContent.Invalid.content }

        // Also exercise the larger v3 shape with every goal and capped counters.
        let current = history.book.days.map {
            Daybook.Day(id: $0.id, daily: true, lessons: 9999, extras: 9999, goal: 1)
        }
        json["book"] = ["days": try JSONSerialization.jsonObject(with: encoder.encode(current))]
        let last = tomorrow.addingTimeInterval(-86_400)
        let due = memory.schedule.outstanding(at: last, zone: .gmt).prefix(5)
        let earlier = start.addingTimeInterval(-86_400)
        let rollback = RecallBatch(generation: memory.generation, started: earlier, ended: earlier, daily: false,
                                   events: [RecallEvent(key: CardKey(lesson: 0, sign: 0), signal: .study, time: earlier)])
        guard (try? memory.commit(rollback)) == nil, memory.history == history,
              !due.isEmpty else { throw PracticeContent.Invalid.content }
        try memory.commit(RecallBatch(generation: memory.generation, started: last, ended: last, daily: false,
                                      events: due.map { RecallEvent(key: $0, signal: .doubt, time: last) },
                                      extra: true, zone: .gmt))
        schedule = try JSONSerialization.jsonObject(with: encoder.encode(memory.schedule))
        guard let habits = memory.habits, habits.total == 12 else { throw PracticeContent.Invalid.content }
        let fields = try JSONSerialization.jsonObject(with: encoder.encode(habits))
        let data = try JSONSerialization.data(withJSONObject: ["enabled": false, "schedule": schedule,
                                                                "history": json, "habits": fields])
        let value: [String: Any] = ["version": 3, "pin": PracticeContentPin.profile, "payload": data.base64EncodedString(),
                                    "checksum": Data(SHA256.hash(data: data)).base64EncodedString()]
        try JSONSerialization.data(withJSONObject: value).write(to: file)
        let originalV3 = try Data(contentsOf: file)
        full.reload()
        guard full.paused, full.habits == nil, full.experience == nil,
              try Data(contentsOf: file) == originalV3 else { throw PracticeContent.Invalid.content }
        try full.setEnabled(true)
        guard full.experience == ExperienceState(), full.habits == habits else { throw PracticeContent.Invalid.content }
        let round = RecallBatch(generation: full.generation, started: last, ended: last, daily: false, events: [],
                                targets: [CardKey(lesson: 0, sign: 0)], zone: .gmt)
        guard let xp = try full.commit(round)?.xp, xp.awarded == 10,
              xp.completed.isEmpty, try Data(contentsOf: file).count <= 65_536 else { throw PracticeContent.Invalid.content }
        full.reload()
        guard full.experience?.total == 10, full.habits == habits, full.shop?.balance == 0 else {
            throw PracticeContent.Invalid.content
        }
        try fullShop(full, last: last, file: file)
    }

    private static func fullShop(_ memory: PracticeMemory, last: Date, file: URL) throws {
        let bad = PracticeContent.Invalid.content
        func practice(_ n: Int) throws -> HabitReceipt {
            let time = last.addingTimeInterval(Double(n) * 86_400)
            guard let saved = try memory.commit(RecallBatch(generation: memory.generation, started: time, ended: time,
                daily: false, events: [], targets: [CardKey(lesson: 0, sign: 0)], zone: .gmt)) else { throw bad }
            return saved
        }
        for offset in 1...11 {
            guard try practice(offset).shop?.earned == 10 else { throw bad }
        }
        let now = last.addingTimeInterval(11 * 86_400)
        let items = ShopItem.allCases.filter { $0.price > 0 } + [.freeze]
        for item in items {
            try memory.transact(.buy(item), displayedDay: Daybook.id(now), generation: memory.generation,
                                now: now, zone: .gmt)
        }
        guard memory.shop?.balance == 0, memory.shop?.stock == 2,
              try practice(13).streak == 378, memory.shop?.stock == 1 else { throw bad }
        let date = last.addingTimeInterval(13 * 86_400)
        try memory.transact(.buy(.freeze), displayedDay: Daybook.id(date), generation: memory.generation,
                            now: date, zone: .gmt)
        let snapshot = memory.shop
        let stored = try Data(contentsOf: file)
        memory.reload()
        guard stored.count <= 65_536, memory.shop == snapshot, memory.shop?.stock == 2, memory.shop?.theme == .night,
              memory.shop?.avatar == .owlSky, memory.schedule.records.count == 50, let book = memory.history?.book,
              book.isFull, memory.habits?.streak.coveredDays(in: book) == [Daybook.id(date.addingTimeInterval(-86_400))]
        else { throw bad }
    }
}
