import CryptoKit
import Foundation
@testable import ASLearner

/// Synthetic editorial cases. No profile or production course access.
@MainActor
enum MistakeCheck {
    private static let bad = PracticeContent.Invalid.content
    private static let start = Date(timeIntervalSince1970: 1_800_000_000)
    private static let day = MistakeBook.delay

    private static func expect(_ ok: Bool, line: Int = #line) throws {
        if !ok {
            print("Mistake check failed at line \(line)")
            throw bad
        }
    }

    private static func reject(_ body: () throws -> Void) throws {
        do { try body() } catch { return }
        throw bad
    }

    static func run(_ content: PracticeContent) throws {
        try catalogue(content)
        try capture(content)
        try practice()
        let folder = URL.temporaryDirectory.appending(path: UUID().uuidString, directoryHint: .isDirectory)
        defer { try? FileManager.default.removeItem(at: folder) }
        let file = folder.appending(path: "Schedule.json")
        try storage(content, file: file)
        try corruption(file)
    }

    private static func catalogue(_ content: PracticeContent) throws {
        try expect(Set(SignPair.all).count == 100)
        var compared = 0
        for pair in SignPair.all {
            let lesson = content.lessons[pair.lesson]
            let cue = lesson.practice.contrasts.first { $0.members == pair.members }?.cue
            if cue != nil { compared += 1 }
            for key in pair.keys {
                let partner = key.sign == pair.first ? pair.second : pair.first
                try expect(SignPair(key, partner) == pair && pair.comparison(in: content) == cue)
                guard let q = MemoryQuestion(content: content, generation: UUID(), key: key,
                                             partner: partner, at: start) else { throw bad }
                try expect(q.valid(for: partner) && !q.options.contains(5))
                let plan = PracticePlan(content: content, lesson: key.lesson)
                let wanted = MissedSign(key: key, other: partner, source: .meaning)
                let triple = plan.steps(.check, review: wanted)
                try expect(triple.contains { $0.target == key.sign && $0.options.contains(partner) })
                try expect(!triple.contains { $0.target == partner })
                try expect(content.rows.contains { row in
                    zip(row, triple).allSatisfy { $0.answer == $1.target && $0.order == $1.options }
                })
            }
        }
        try expect(compared == 27)
    }

    private static func capture(_ content: PracticeContent) throws {
        let plan = PracticePlan(content: content, lesson: 2)
        for kind: PracticeKind in [.notice, .meaning, .description, .album, .reverse, .check, .pairs] {
            var room = MayaPracticeSession(plan: plan)
            room.send(.start(.activity(kind)), from: room.token, generation: UUID())
            var expected = Set<MissedSign>()
            for (n, item) in room.steps.enumerated() {
                guard let current = room.step else { throw bad }
                try expect(item.target == current.target)
                for i in item.clips.indices {
                    room.send(.tab(i), from: room.token)
                    room.send(.watched, from: room.token)
                }
                let key = CardKey(lesson: plan.lesson, sign: item.target)
                switch kind {
                case .pairs:
                    for i in item.clips.indices {
                        room.send(.tab(i), from: room.token)
                        let other = item.clips[(i + 1) % 3]
                        room.send(.pick(item.clips[i]), from: room.token)
                        room.send(.pick(other), from: room.token)
                    }
                    // Reassign in a complete cycle, ignoring earlier intermediate choices.
                    for i in item.clips.indices {
                        room.send(.tab(i), from: room.token)
                        let other = item.clips[(i + 1) % 3]
                        if room.matches[item.clips[i]] != other { room.send(.pick(other), from: room.token) }
                        expected.insert(MissedSign(key: CardKey(lesson: 2, sign: item.clips[i]),
                                                   other: other, source: .matching))
                    }
                    try expect(room.misses.isEmpty)
                    room.send(.verify, from: room.token)
                case .reverse:
                    guard let i = item.clips.firstIndex(where: { $0 != item.target }) else { throw bad }
                    room.send(.tab(i), from: room.token)
                    room.send(.verify, from: room.token)
                    expected.insert(MissedSign(key: key, other: item.clips[i], source: .reverse))
                case .notice:
                    room.send(.pick(2), from: room.token)
                default:
                    guard let other = item.options.first(where: { $0 != item.target }) else { throw bad }
                    let before = room.token
                    if kind == .check && n == 1 {
                        room.send(.doubt, from: before)
                    } else {
                        room.send(.pick(other), from: before)
                        expected.insert(MissedSign(key: key, other: other, source:
                            kind == .description ? .description : kind == .album ? .story : .meaning))
                    }
                    room.send(.pick(item.target), from: before)
                    if kind == .check {
                        try expect(room.misses.isEmpty && room.route == .receipt && room.revealed.isEmpty)
                    }
                }
                try expect(room.takeSubmission() == nil)
                room.send(.next, from: room.token)
            }
            guard let saved = room.takeSubmission() else { throw bad }
            try expect(Set(saved.misses) == expected && saved.misses.count == expected.count)
            try expect(room.takeSubmission() == nil)
            room.send(.start(.activity(.meaning)), from: room.token, generation: UUID())
            try expect(room.misses.isEmpty)
            guard let current = room.step, let other = current.options.first(where: { $0 != current.target })
            else { throw bad }
            room.send(.watched, from: room.token)
            room.send(.pick(other), from: room.token)
            try expect(room.misses.count == 1)
            try expect(room.revealed.contains(CardKey(lesson: 2, sign: current.target)))
            room.send(.close, from: room.token)
            room.send(.discard, from: room.token)
            try expect(room.misses.isEmpty && room.takeSubmission() == nil && room.revealed.isEmpty)
            room.send(.start(.card(1)), from: room.token, generation: UUID())
            try expect(room.revealed == [CardKey(lesson: 2, sign: 1)])
        }
        let memory = PracticeMemory(file: nil)
        try memory.setEnabled(true)
        try memory.setMistakes(true, generation: memory.generation)
        let t = Date.now.addingTimeInterval(-2 * day)
        for lesson in 0..<10 {
            let events = (0..<5).map { RecallEvent(key: CardKey(lesson: lesson, sign: $0), signal: .study, time: t) }
            try memory.commit(RecallBatch(generation: memory.generation, started: t, ended: t, daily: false, events: events))
        }
        var room = MayaPracticeSession(content: content, schedule: memory.schedule,
                                   generation: memory.generation, now: .now)
        var expected = Set<CardKey>()
        for _ in 0..<5 {
            guard let step = room.step, let other = step.options.first(where: { $0 != step.target }) else { throw bad }
            expected.insert(CardKey(lesson: room.plan.lesson, sign: step.target))
            room.send(.watched, from: room.token)
            room.send(.pick(other), from: room.token)
            room.send(.next, from: room.token)
        }
        guard let saved = room.takeSubmission() else { throw bad }
        try memory.commit(saved)
        try expect(Set(saved.misses.map(\.key)) == expected && Set(memory.mistakes!.pending) == expected)
        try expect(Set(expected.map(\.lesson)).count == 5)
    }

    private static func practice() throws {
        for pair in SignPair.all {
            var drill = MistakeDrill(.compare(pair))
            let stale = drill.token
            drill.send(.watched, from: stale)
            drill.send(.select(1), from: stale)
            drill.send(.watched, from: stale)
            drill.send(.start, from: drill.token)
            try expect(!drill.canContinue && drill.phase == .examples)
            drill.send(.failed, from: drill.token)
            drill.send(.watched, from: drill.token)
            try expect(drill.failed && drill.watched == [0])
            drill.send(.retry, from: drill.token)
            drill.send(.watched, from: drill.token)
            drill.send(.start, from: drill.token)
            var targets = Set<Int>()
            for _ in 0..<2 {
                targets.insert(drill.target)
                try expect(!drill.canContinue && Set(drill.options) == Set(pair.members))
                drill.send(.answer(drill.target), from: drill.token)
                try expect(drill.phase == .question)
                drill.send(.watched, from: drill.token)
                drill.send(.answer(5), from: drill.token)
                try expect(drill.phase == .question)
                let before = drill.token
                drill.send(.answer(drill.target), from: before)
                drill.send(.answer(nil), from: before)
                try expect(drill.phase == .feedback && drill.choice == drill.target && drill.attempt == nil)
                drill.send(.next, from: drill.token)
            }
            try expect(targets == Set(pair.members))
        }
    }

    private static func storage(_ content: PracticeContent, file: URL) throws {
        let memory = PracticeMemory(file: file)
        try memory.setEnabled(true)
        let a = CardKey(lesson: 2, sign: 1)
        let b = CardKey(lesson: 2, sign: 2)
        let pair = SignPair(a, 2)
        func swap(_ time: Date) -> RecallBatch {
            RecallBatch(generation: memory.generation, started: time, ended: time, daily: false,
                        events: [a, b].map { RecallEvent(key: $0, signal: .difficulty, time: time) },
                        zone: .gmt, misses: [MissedSign(key: a, other: 2, source: .matching),
                                             MissedSign(key: b, other: 1, source: .matching)])
        }
        func practice(_ signal: ReviewSignal, _ time: Date, startOffset: TimeInterval = 0) -> RecallBatch {
            RecallBatch(generation: memory.generation, started: time.addingTimeInterval(startOffset),
                        ended: time, daily: false, events: [RecallEvent(key: a, signal: signal, time: time)],
                        zone: .gmt, misses: signal == .miss ? [MissedSign(key: a, other: 3, source: .meaning)] : [])
        }
        try memory.commit(swap(start))
        let legacy = try Data(contentsOf: file)
        memory.reload()
        try expect(memory.mistakes == nil && Data(contentsOf: file) == legacy)
        let stale = swap(start)
        try memory.setMistakes(true, generation: memory.generation)
        try reject { try memory.commit(stale) }
        try expect(memory.mistakes == MistakeBook())
        let next = swap(start)
        let before = try Data(contentsOf: file)
        try legacy.write(to: file)
        try reject { try memory.commit(next) }
        try expect(memory.mistakes == MistakeBook())
        try before.write(to: file)
        try memory.commit(next)
        try reject { try memory.commit(next) }
        let booked = memory.mistakes
        try expect(booked?.count(pair) == 1 && booked?.pending == [a, b])
        try expect(memory.history?.rounds(a) == 2 && memory.history?.rounds(b) == 2)
        let due = start.addingTimeInterval(day)
        memory.reload()
        try expect(memory.mistakes == booked)
        try expect(memory.memoryQuestion(content: content, at: due.addingTimeInterval(-0.001)) == nil)
        try expect(memory.reviewCandidate(in: 3, at: due) == nil)
        try expect(memory.reviewCandidate(in: 2, at: due)?.key == a)
        // A name seen just before the deadline excludes only that target.
        // A normal practice result keeps the existing scheduling rules.
        let unopened = try Data(contentsOf: file)
        memory.markAssisted([a], at: due.addingTimeInterval(-1))
        try expect(memory.memoryQuestion(content: content, at: due)?.key == b)
        try expect(memory.reviewCandidate(in: 2, at: due)?.key == b)
        try expect(try Data(contentsOf: file) == unopened)
        try memory.commit(practice(.match, due))
        try expect(memory.schedule.records[a]?.reason == .match && memory.mistakes == booked)
        try unopened.write(to: file)
        memory.reload()
        try memory.commit(practice(.match, due, startOffset: -1))
        try expect(memory.mistakes?.pending == [a, b])
        try expect(memory.memoryQuestion(content: content, at: due)?.key == b)
        memory.markAssisted([b], at: due)
        try expect(memory.memoryQuestion(content: content, at: due) == nil)
        memory.reload()
        func answer(_ choice: Int?, at time: Date) throws -> MemoryAttempt {
            guard let question = memory.memoryQuestion(content: content, at: time) else { throw bad }
            var session = MistakeDrill(.delayed(question))
            let old = session.token
            session.send(.close, from: old)
            session.send(.watched, from: old)
            session.send(.resume, from: session.token)
            try expect(!session.canContinue)
            session.send(.watched, from: session.token)
            session.send(.answer(choice), from: session.token, at: time)
            guard let pending = session.attempt else { throw bad }
            session.send(.answer(nil), from: session.token)
            try expect(session.phase == .saving && session.attempt?.choice == choice && !session.allowsBack)
            let frozen = session.token
            session.send(.close, from: frozen)
            try expect(session.token == frozen && !session.confirming && session.attempt?.choice == choice)
            return pending
        }
        let oldHistory = memory.history, oldShop = memory.shop, oldXP = memory.experience
        let oldSchedule = memory.schedule, oldHabits = memory.habits
        let first = try answer(1, at: due)
        let intact = try Data(contentsOf: file)
        try Data("unreadable".utf8).write(to: file)
        try reject { try memory.review(first) }
        try expect(memory.mistakes == booked)
        try intact.write(to: file)
        try memory.review(first)
        try reject { try memory.review(first) }
        try expect(memory.mistakes?.recovered == [a] && memory.mistakes?.pending == [b])
        let uncertainty = try answer(nil, at: due)
        try memory.review(uncertainty)
        try expect(memory.mistakes?.count(pair) == 1 && memory.mistakes?[b]?.count == 1)
        let later = due.addingTimeInterval(day)
        try expect(memory.memoryQuestion(content: content, at: later.addingTimeInterval(-1)) == nil)
        let second = try answer(1, at: later)
        try memory.review(second)
        try expect(memory.mistakes?.count(pair) == 2 && memory.mistakes?[b]?.count == 2)
        try expect(memory.history == oldHistory && memory.shop == oldShop && memory.experience == oldXP &&
                   memory.schedule == oldSchedule && memory.habits == oldHabits)
        try memory.commit(practice(.miss, later))
        try expect(memory.mistakes?[a]?.recoveries == 1 && memory.mistakes?[a]?.pending == true)
        let third = later.addingTimeInterval(day)
        try memory.commit(practice(.match, third))
        try expect(memory.mistakes?[a]?.recoveries == 2 && memory.mistakes?.recovered == [a])
        var schedule = memory.schedule
        try schedule.apply(practice(.difficulty, third.addingTimeInterval(1)), zone: .gmt)
        let guide = MistakeGuide(book: memory.mistakes!, schedule: schedule)
        try expect(guide.items(.attention).contains(a) && guide.items(.later).contains(a))
        let expired = try answer(2, at: third)
        let previous = memory.mistakes, saved = memory.history
        try memory.setEnabled(false)
        memory.reload()
        try expect(memory.mistakes == nil && memory.history == nil)
        try reject { try memory.review(expired) }
        try memory.setEnabled(true)
        try expect(memory.mistakes == previous)
        try reject { try memory.review(expired) }
        try memory.setMistakes(false, generation: memory.generation)
        memory.reload()
        try expect(memory.mistakes == nil && memory.history == saved)
        try memory.setMistakes(true, generation: memory.generation)
        try expect(memory.mistakes == MistakeBook())
        try memory.commit(swap(third))
    }

    private static func corruption(_ file: URL) throws {
        typealias Fields = [String: Any]
        let original = try Data(contentsOf: file)
        let envelope = try JSONSerialization.jsonObject(with: original) as! Fields
        try expect(envelope["version"] as? Int == 9 && original.count < 81_920)
        let raw = Data(base64Encoded: envelope["payload"] as! String)!
        let snapshot = try JSONSerialization.jsonObject(with: raw) as! Fields
        let body = snapshot["mistakes"] as! Fields
        func damaged(version: Int = 9, change: (inout Fields) -> Void) throws {
            var new = envelope, payload = snapshot
            change(&payload)
            let altered = try JSONSerialization.data(withJSONObject: payload)
            new["version"] = version
            new["payload"] = altered.base64EncodedString()
            new["checksum"] = Data(SHA256.hash(data: altered)).base64EncodedString()
            let bytes = try JSONSerialization.data(withJSONObject: new)
            try bytes.write(to: file)
            let reader = PracticeMemory(file: file)
            try expect(reader.broken && reader.mistakes == nil && Data(contentsOf: file) == bytes)
        }
        try damaged(version: 8) { _ in }
        try damaged { $0.removeValue(forKey: "mistakes") }
        try damaged { $0["mistakes"] = ["entries": [], "counts": []] }
        let firstDate = ((body["entries"] as! [Any])[11] as! Fields)["m"] as! Double
        for update: Fields in [["t": firstDate + 1], ["m": firstDate + 1, "t": firstDate + 1],
                               ["n": Int.max], ["n": 0], ["o": 1], ["o": 5], ["o": -1], ["c": 2],
                               ["r": 1], ["m": 1e20], ["t": -1e20], ["s": 999]] {
            try damaged {
                var copy = body, rows = body["entries"] as! [Any]
                var first = rows[11] as! Fields
                first.merge(update) { _, new in new }
                rows[11] = first
                copy["entries"] = rows
                $0["mistakes"] = copy
            }
        }
        // Both known mistakes in the swap belong to each other. A second edge
        // would require another mistake even though the totals look plausible.
        try damaged {
            var copy = body, counts = body["counts"] as! [Int]
            let phantom = SignPair(CardKey(lesson: 2, sign: 1), 3)
            counts[SignPair.all.firstIndex(of: phantom)!] = 1
            copy["counts"] = counts
            $0["mistakes"] = copy
        }
        for value in [0, -1, 3, Int.max] {
            try damaged {
                var copy = body, counts = body["counts"] as! [Int]
                counts[counts.firstIndex(of: 1)!] = value
                copy["counts"] = counts
                $0["mistakes"] = copy
            }
        }
        try original.write(to: file)
        let reader = PracticeMemory(file: file)
        try expect(reader.mistakes?.pending.count == 2)
        try reader.erase()
        try expect(reader.mistakes == nil && !FileManager.default.fileExists(atPath: file.path))
    }
}
