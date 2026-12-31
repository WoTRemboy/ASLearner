import Foundation

/// Lives only while the practice room for this exact lesson is open.
struct MayaPracticeSession {
    enum Route: Equatable { case menu, task, feedback, receipt, summary, inspect(Int) }
    enum Round: Equatable { case activity(PracticeKind), guided, review, card(Int) }
    enum Action {
        case start(Round), watched, failed, retry, tab(Int), pick(Int), undo, verify
        case reveal, remembered, request, doubt, next, menu, inspect(Int), back
        case close, resume, discard, visibleWord(Int)
    }
    struct Response {
        let target: Int
        let choice: Int?
    }

    private(set) var plan: PracticePlan
    private var dailyKeys: [CardKey] = []
    var daily: Bool { !dailyKeys.isEmpty }
    private(set) var extra = false
    private var generation: UUID?
    private var started = Date.now
    private var extraStartZone: TimeZone?
    private(set) var events: [RecallEvent] = []
    private(set) var misses: [MissedSign] = []
    private var submission: RecallBatch?
    private(set) var route = Route.menu
    private(set) var round = Round.guided
    private(set) var steps: [PracticeStep] = []
    private(set) var position = 0
    private(set) var tab = 0
    private(set) var seen: Set<Int> = []
    private(set) var sequence: [Int] = []
    private(set) var matches: [Int: Int] = [:]
    private(set) var responses: [Response] = []
    // Kept only until completion or discard. Never used to score the active round.
    private(set) var revealed = Set<CardKey>()
    private var namesBeforeStep = Set<CardKey>()
    private(set) var outcome: Bool?
    private(set) var queue = PracticeQueue()
    private var baseline = PracticeQueue()
    private(set) var token = UUID()
    private(set) var failed = false
    private(set) var confirming = false

    init(plan: PracticePlan) { self.plan = plan }

    init(content: PracticeContent, schedule: ReviewSchedule, generation: UUID?, now: Date) {
        self.init(content: content, schedule: schedule, generation: generation, now: now,
                  keys: schedule.plan(at: now).shuffled())
    }

    static func extraReview(content: PracticeContent, schedule: ReviewSchedule,
                            generation: UUID, now: Date) -> MayaPracticeSession? {
        let zone = TimeZone.current
        let keys = schedule.outstanding(at: now, zone: zone).prefix(5).shuffled()
        guard !keys.isEmpty else { return nil }
        var review = MayaPracticeSession(content: content, schedule: schedule,
                                     generation: generation, now: now, keys: keys)
        review.extra = true
        review.extraStartZone = zone
        return review
    }

    private init(content: PracticeContent, schedule: ReviewSchedule, generation: UUID?,
                 now: Date, keys: [CardKey]) {
        self.init(plan: PracticePlan(content: content, lesson: keys[0].lesson))
        self.generation = generation
        started = now
        dailyKeys = keys
        steps = keys.enumerated().map { index, key in
            PracticePlan(content: content, lesson: key.lesson)
                .dailyStep(target: key.sign, isNew: schedule.records[key] == nil, position: index)
        }
        beginStep()
    }

    /// Capture the first signal per target. A request or a difficulty can replace mere exposure.
    private mutating func record(_ target: Int, _ signal: ReviewSignal) {
        let key = CardKey(lesson: plan.lesson, sign: target)
        let event = RecallEvent(key: key, signal: signal, time: .now,
                                nameShownEarlier: namesBeforeStep.contains(key))
        if let i = events.firstIndex(where: { $0.key == key }) {
            if events[i].signal == .study { events[i] = event }
        } else {
            events.append(event)
        }
    }

    private mutating func note(_ target: Int, other: Int?, source: MissedSign.Source) {
        let key = CardKey(lesson: plan.lesson, sign: target)
        guard let other, target != other, !misses.contains(where: { $0.key == key }) else { return }
        misses.append(MissedSign(key: key, other: other, source: source))
    }

    mutating func takeSubmission() -> RecallBatch? {
        defer { submission = nil }
        return submission
    }

    var lesson: PracticeContent.Lesson { plan.content.lessons[plan.lesson] }
    var step: PracticeStep? { steps.indices.contains(position) ? steps[position] : nil }
    var complete: Bool { step.map { seen.count == $0.clips.count } ?? false }
    var movie: Int? {
        if case let .inspect(target) = route { return target }
        guard let step else { return nil }
        if route == .feedback {
            return [.pairs, .contrast].contains(step.kind) ? step.clips[tab] : step.target
        }
        guard route == .task, step.kind != .produce, step.kind != .description else { return nil }
        return step.clips[tab]
    }

    private mutating func move(_ destination: Route) {
        if let step, destination == .task || destination == .feedback {
            let named = [.study, .contrast, .order, .reverse, .description, .produce].contains(step.kind)
                || (step.kind == .notice && !daily)
            if destination == .feedback || named {
                let targets = [.contrast, .pairs].contains(step.kind) ? step.clips : [step.target]
                for sign in targets { revealed.insert(CardKey(lesson: plan.lesson, sign: sign)) }
            }
        }
        route = destination
        failed = false
        token = UUID()
    }

    private mutating func beginStep() {
        namesBeforeStep = revealed
        if daily && !steps.isEmpty {
            plan = PracticePlan(content: plan.content, lesson: dailyKeys[position].lesson)
        }
        tab = 0
        sequence = []
        matches = [:]
        seen = []
        outcome = nil
        move(.task)
    }

    private mutating func clearRound() {
        submission = nil
        events = []
        misses = []
        revealed.removeAll()
        steps = []
        responses = []
        position = 0
        beginStep()
        move(.menu)
    }

    /// Count each intended target once per completed round. Reverse distractors are not targets.
    private var covered: Set<CardKey> {
        if daily { return Set(dailyKeys) }
        return Set(steps.flatMap { step in
            let targets = [.contrast, .pairs].contains(step.kind) ? step.clips : [step.target]
            return targets.map { CardKey(lesson: plan.lesson, sign: $0) }
        })
    }

    private mutating func next() {
        if position + 1 < steps.count {
            position += 1
            beginStep()
        } else {
            // Compute check remediation only after the last neutral receipt.
            if round == .activity(.check) {
                for response in responses where response.choice != response.target {
                    note(response.target, other: response.choice, source: .meaning)
                    queue.request(response.target, kind: .check,
                                  reason: response.choice == nil ? .doubt : .mismatch, other: response.choice)
                }
            }
            if let generation {
                submission = RecallBatch(generation: generation, started: started, ended: .now,
                                         daily: daily && !extra, events: events,
                                         extra: extra, targets: covered, startZone: extraStartZone, misses: misses)
            }
            move(.summary)
        }
    }

    private mutating func finish(_ step: PracticeStep, correct: Bool, other: Int? = nil) {
        if step.kind == .meaning && (daily || round == .activity(.meaning)) {
            record(step.target, correct ? .match : .miss)
        } else if !correct {
            record(step.target, .difficulty)
        } else if step.kind == .notice {
            record(step.target, .study)
        }
        outcome = correct
        if correct {
            if round == .review { queue.resolve(step.target, kind: step.kind) }
        } else {
            switch step.kind {
            case .meaning:
                note(step.target, other: other, source: daily || round == .activity(.meaning) ? .meaning : .guided)
            case .reverse: note(step.target, other: other, source: .reverse)
            case .description: note(step.target, other: other, source: .description)
            case .album: note(step.target, other: other, source: .story)
            default: break
            }
            queue.request(step.target, kind: step.kind, reason: .mismatch, other: other)
        }
        move(.feedback)
    }

    private mutating func respond(_ step: PracticeStep, choice: Int?) {
        record(step.target, choice == nil ? .doubt : choice == step.target ? .match : .miss)
        responses.append(Response(target: step.target, choice: choice))
        move(.receipt)
    }

    /// Token is captured by the originating screen, including the player callbacks.
    mutating func send(_ action: Action, from source: UUID, generation: UUID? = nil,
                       review: MissedSign? = nil) {
        guard token == source else { return }
        if confirming {
            switch action {
            case .resume, .close: confirming = false
            case .discard:
                confirming = false
                queue = baseline
                clearRound()
            default: return
            }
            token = UUID()
            return
        }
        switch (route, action) {
        case (.menu, .start(let requested)), (.summary, .start(let requested)):
            guard !daily else { return }
            let batch: [PracticeStep]
            switch requested {
            case .activity(let kind): batch = plan.steps(kind, review: review)
            case .card(let sign): batch = plan.steps(.study).filter { $0.target == sign }
            case .guided: batch = plan.guided()
            case .review: batch = plan.repeatSteps(queue)
            }
            guard !batch.isEmpty else { return }
            self.generation = generation
            started = .now
            events = []
            misses = []
            revealed.removeAll()
            submission = nil
            baseline = queue
            round = requested
            steps = batch
            position = 0
            responses = []
            beginStep()
            return
        case (.summary, .menu), (.summary, .close):
            clearRound()
            return
        case (.summary, .inspect(let id)):
            guard lesson.signs.indices.contains(id) else { return }
            move(.inspect(id))
            return
        case (.inspect, .back), (.inspect, .close):
            move(.summary)
            return
        case (.task, .close), (.receipt, .close), (.feedback, .close):
            confirming = true
            token = UUID()
            return
        case (_, .failed) where movie != nil:
            failed = true
            seen.remove(tab)
            token = UUID()
            return
        case (_, .retry) where failed:
            failed = false
            token = UUID()
            return
        default: break
        }
        guard let step, !failed else { return }
        switch (route, action) {
        case (.task, .watched), (.feedback, .watched):
            if movie != nil { seen.insert(tab) }
        case (.task, .tab(let i)), (.feedback, .tab(let i)):
            guard route == .task || [.pairs, .contrast].contains(step.kind),
                  step.clips.indices.contains(i), tab != i else { return }
            tab = i
            token = UUID()
        case (.task, .visibleWord(let sign)):
            // Options cannot help the current question. Later steps see them as hints.
            guard [.meaning, .pairs, .album, .check].contains(step.kind), step.options.contains(sign),
                  step.kind == .pairs ? seen.contains(tab) : complete else { return }
            revealed.insert(CardKey(lesson: plan.lesson, sign: sign))
        case (.task, .pick(let answer)):
            guard step.options.contains(answer) else { return }
            if step.kind == .pairs {
                guard seen.contains(tab) else { return }
                let id = step.clips[tab]
                let unset = matches[id] == answer
                matches = matches.filter { $0.value != answer }
                if !unset { matches[id] = answer }
                return
            }
            guard complete || step.kind == .description else { return }
            switch step.kind {
            case .notice: finish(step, correct: answer == 1)
            case .meaning, .album, .description: finish(step, correct: answer == step.target, other: answer)
            case .check: respond(step, choice: answer)
            case .order where !lesson.practice.observation:
                if !sequence.contains(answer) { sequence.append(answer) }
            default: return
            }
        case (.task, .doubt) where daily && complete:
            record(step.target, .doubt)
            move(.feedback)
        case (.task, .doubt) where step.kind == .check && complete:
            respond(step, choice: nil)
        case (.task, .undo) where step.kind == .order && complete && !sequence.isEmpty:
            sequence.removeLast()
        case (.task, .verify) where complete:
            switch step.kind {
            case .order where !lesson.practice.observation && sequence.count == 3:
                finish(step, correct: sequence == [0, 1, 2])
            case .reverse:
                finish(step, correct: step.clips[tab] == step.target, other: step.clips[tab])
            case .pairs where matches.count == 3:
                let missed = step.clips.filter { matches[$0] != $0 }
                for id in missed {
                    record(id, .difficulty)
                    note(id, other: matches[id], source: .matching)
                    queue.request(id, kind: .pairs, reason: .mismatch, other: matches[id])
                }
                outcome = missed.isEmpty
                move(.feedback)
            default: return
            }
        case (.task, .reveal):
            guard step.kind == .produce || (complete && [.contrast, .recall].contains(step.kind)) else { return }
            move(.feedback)
        case (.task, .request) where complete && step.kind == .study:
            record(step.target, .request)
            queue.request(step.target, kind: .recall, reason: .requested)
            next()
        case (.task, .next) where complete:
            if step.kind == .study && round != .review { record(step.target, .study) }
            if step.kind == .study || (step.kind == .order && lesson.practice.observation) { next() }
        case (.feedback, .remembered), (.feedback, .request):
            guard [.recall, .produce].contains(step.kind), complete else { return }
            if case .request = action {
                record(step.target, .request)
                queue.request(step.target, kind: step.kind, reason: .requested)
            } else if round == .review {
                queue.resolve(step.target, kind: step.kind)
            }
            next()
        case (.feedback, .next):
            guard ![.recall, .produce].contains(step.kind) else { return }
            next()
        case (.receipt, .next): next()
        default: break
        }
    }
}
