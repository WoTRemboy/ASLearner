import Foundation
@testable import ASLearner

/// Exercise the actual practice reducer, including its save boundary.
@MainActor
enum DailyCheck {
    static func run(_ content: PracticeContent) throws {
        let memory = PracticeMemory(file: nil)
        let invalid = PracticeContent.Invalid.content
        try memory.setEnabled(true)
        var daily = MayaPracticeSession(content: content, schedule: memory.schedule,
                                    generation: memory.generation, now: .now)
        var interrupted = daily
        interrupted.send(.watched, from: interrupted.token)
        interrupted.send(.doubt, from: interrupted.token)
        interrupted.send(.next, from: interrupted.token)
        interrupted.send(.close, from: interrupted.token)
        interrupted.send(.discard, from: interrupted.token)
        guard interrupted.events.isEmpty, interrupted.takeSubmission() == nil else { throw invalid }

        var keys = Set<CardKey>()
        for i in 0..<5 {
            guard let step = daily.step, step.kind == .notice else { throw invalid }
            keys.insert(CardKey(lesson: daily.plan.lesson, sign: step.target))
            let token = daily.token
            daily.send(.doubt, from: token)
            guard daily.route == .task else { throw invalid }
            daily.send(.watched, from: token)
            daily.send(i == 0 ? .doubt : .pick(1), from: token)
            daily.send(.pick(2), from: token)
            guard daily.route == .feedback, daily.takeSubmission() == nil else { throw invalid }
            daily.send(.next, from: daily.token)
        }
        guard let batch = daily.takeSubmission(), daily.takeSubmission() == nil, batch.daily,
              keys.count == 5, Set(batch.events.map(\.key)) == keys,
              batch.events.first?.signal == .doubt else { throw invalid }
        try memory.commit(batch)
        guard memory.schedule.done(on: .now), memory.schedule.records.count == 5 else { throw invalid }
        let mixed = PracticeMemory(file: nil)
        try mixed.setEnabled(true)
        let yesterday = Date.now.addingTimeInterval(-90_000)
        let first = mixed.schedule.plan(at: yesterday).map {
            RecallEvent(key: $0, signal: .study, time: yesterday)
        }
        try mixed.commit(RecallBatch(generation: mixed.generation, started: yesterday, ended: yesterday,
                                     daily: true, events: first))
        var next = MayaPracticeSession(content: content, schedule: mixed.schedule,
                                   generation: mixed.generation, now: .now)
        for _ in 0..<5 {
            guard let step = next.step else { throw invalid }
            next.send(.watched, from: next.token)
            next.send(.pick(step.kind == .notice ? 1 : step.target), from: next.token)
            next.send(.next, from: next.token)
        }
        guard let second = next.takeSubmission(), second.events.filter({ $0.signal == .match }).count == 4,
              second.events.filter({ $0.signal == .study }).count == 1 else { throw invalid }
        try mixed.commit(second)
        guard mixed.schedule.done(on: .now), mixed.schedule.records.count == 6 else { throw invalid }
        // Of the five yesterday, one was displaced by the reserved introduction.
        guard var extra = MayaPracticeSession.extraReview(content: content, schedule: mixed.schedule,
                                                       generation: mixed.generation, now: .now),
              extra.steps.count == 1, extra.step?.kind == .meaning else { throw invalid }
        let credit = mixed.schedule.nextDay()
        extra.send(.watched, from: extra.token)
        extra.send(.doubt, from: extra.token)
        extra.send(.next, from: extra.token)
        guard let review = extra.takeSubmission(), !review.daily else { throw invalid }
        guard let extraReceipt = try mixed.commit(review), extraReceipt.newAwards.contains(.extra),
              !extraReceipt.firstToday else { throw invalid }
        guard mixed.schedule.outstanding(at: .now).isEmpty, mixed.schedule.nextDay() == credit,
              MayaPracticeSession.extraReview(content: content, schedule: mixed.schedule,
                                          generation: mixed.generation, now: .now) == nil else { throw invalid }

        for lesson in content.lessons.indices {
            let plan = PracticePlan(content: content, lesson: lesson)
            for i in 0..<5 {
                let step = plan.dailyStep(target: i, isNew: false, position: i)
                guard step.options.count == 4, step.options.contains(i),
                      step.prompt == content.prompt(lesson: lesson, position: i % 3) else { throw invalid }
            }

            var room = MayaPracticeSession(plan: plan)
            room.send(.start(.activity(.check)), from: room.token, generation: memory.generation)
            for index in 0..<3 {
                guard let step = room.step else { throw invalid }
                room.send(.watched, from: room.token)
                room.send(index == 1 ? .doubt : .pick(step.target), from: room.token)
                guard room.takeSubmission() == nil else { throw invalid }
                room.send(.next, from: room.token)
            }
            guard let check = room.takeSubmission(), !check.daily,
                  check.events.map(\.signal) == [.match, .doubt, .match] else { throw invalid }
            try memory.commit(check)
            room.send(.inspect(0), from: room.token)
            room.send(.back, from: room.token)
            guard room.takeSubmission() == nil else { throw invalid }
            room.send(.start(.activity(.study)), from: room.token, generation: memory.generation)
            for index in 0..<5 {
                room.send(.watched, from: room.token)
                room.send(index == 0 ? .request : .next, from: room.token)
            }
            guard let study = room.takeSubmission(),
                  study.events.map(\.signal) == [.request, .study, .study, .study, .study] else { throw invalid }
            try memory.commit(study)
        }
        guard memory.schedule.records.count == 50 else { throw invalid }
    }
}
