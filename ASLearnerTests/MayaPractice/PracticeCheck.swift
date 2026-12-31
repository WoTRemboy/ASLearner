import Foundation
@testable import ASLearner

private extension MayaPracticeSession {
    mutating func act(_ action: Action) { send(action, from: token) }
}

/// Synthetic actions against the validated editor pack. No player, persistence or learner data.
@MainActor
enum PracticeCheck {
    private static func expect(_ passed: Bool, line: Int = #line) throws {
        guard passed else {
            print("Practice check failed at line \(line)")
            throw PracticeContent.Invalid.content
        }
    }

    static func run(_ content: PracticeContent) throws {
        try expect(content.lessons.count == 10 && PracticeKind.allCases.count == 12)
        for index in content.lessons.indices {
            let plan = PracticePlan(content: content, lesson: index)
            for kind in PracticeKind.allCases {
                var session = MayaPracticeSession(plan: plan)
                session.act(.start(.activity(kind)))
                let count: Int
                switch kind {
                case .study: count = 5
                case .contrast: count = session.lesson.practice.contrasts.count
                case .order, .pairs: count = 1
                default: count = 3
                }
                try expect(session.steps.count == count && session.steps.allSatisfy { $0.kind == kind })
                try finish(&session)
                if kind == .check {
                    let pending = session.queue.targets
                    try expect(pending.count == 2)
                    session.act(.start(.review))
                    try expect(session.steps.filter { $0.kind == .study }.map(\.target) == pending)
                    try expect(session.steps.filter { $0.kind == .recall }.map(\.target) == pending)
                    try finish(&session)
                }
                try expect(session.queue.targets.isEmpty)
            }
            var guided = MayaPracticeSession(plan: plan)
            guided.act(.start(.guided))
            try expect(guided.steps.map(\.kind) == [
                .study, .notice, .contrast, .study, .meaning, .order, .study, .reverse, .pairs, .produce
            ])
            try finish(&guided)
            try expect(guided.queue.targets.isEmpty)
            try recovery(plan)
            try repeatPlan(plan)
            try directedReturns(plan)
        }
    }

    private static func finish(_ session: inout MayaPracticeSession) throws {
        for (index, step) in session.steps.enumerated() {
            try expect(session.route == .task && session.position == index && session.seen.isEmpty)
            let active = session.token
            if step.kind != .produce && step.kind != .description {
                session.act(.pick(step.options.first ?? step.target))
                session.act(.verify)
                session.act(.next)
                session.act(.reveal)
                session.act(.doubt)
                try expect(session.token == active && session.sequence.isEmpty && session.matches.isEmpty)
                for tab in step.clips.indices {
                    session.act(.tab(tab))
                    try expect(session.movie == step.clips[tab])
                    session.act(.watched)
                    session.act(.watched)
                    try expect(session.complete == (tab == step.clips.count - 1))
                }
            } else {
                try expect(session.movie == nil)
            }

            switch step.kind {
            case .study:
                session.act(.next)
                continue
            case .notice:
                try expect(step.options.sorted() == [1, 2, 3])
                session.act(.pick(1))
            case .contrast:
                session.act(.reveal)
            case .order:
                try expect(step.options.sorted() == [0, 1, 2])
                session.act(.pick(0))
                session.act(.pick(0))
                if session.lesson.practice.observation {
                    try expect(session.sequence.isEmpty)
                    session.act(.next)
                    continue
                }
                try expect(session.sequence == [0])
                session.act(.undo)
                try expect(session.sequence.isEmpty)
                for item in 0...2 { session.act(.pick(item)) }
                session.act(.verify)
            case .meaning, .album, .description:
                session.act(.pick(step.target))
            case .reverse:
                guard let tab = step.clips.firstIndex(of: step.target) else { throw PracticeContent.Invalid.content }
                session.act(.tab(tab))
                session.act(.verify)
            case .pairs:
                try expect(step.clips.count == 3 && step.options.sorted() == step.clips.sorted())
                let first = step.clips[0]
                session.act(.tab(0))
                session.act(.pick(first))
                session.act(.tab(1))
                session.act(.pick(first))
                try expect(session.matches == [step.clips[1]: first])
                session.act(.pick(first))
                session.act(.verify)
                try expect(session.matches.isEmpty && session.route == .task)
                for (tab, id) in step.clips.enumerated() {
                    session.act(.tab(tab))
                    session.act(.pick(id))
                }
                session.act(.verify)
            case .recall, .produce:
                session.act(.reveal)
                try expect(session.route == .feedback && session.outcome == nil)
                if step.kind == .produce {
                    session.act(.remembered)
                    session.act(.request)
                    try expect(session.route == .feedback && session.movie == step.target && !session.complete)
                    session.act(.watched)
                }
                session.act(.remembered)
                continue
            case .check:
                guard let wrong = step.options.first(where: { $0 != step.target }) else {
                    throw PracticeContent.Invalid.content
                }
                let answer: Int? = index == 0 ? wrong : (index == 1 ? nil : step.target)
                session.act(answer.map(MayaPracticeSession.Action.pick) ?? .doubt)
                session.send(.next, from: active)
                session.act(.pick(step.target))
                session.act(.doubt)
                try expect(session.route == .receipt && session.responses.count == index + 1)
                try expect(session.responses.last?.choice == answer && session.outcome == nil)
                try expect(session.queue.targets.isEmpty && session.movie == nil)
                session.act(.next)
                if index == 2 {
                    try expect(session.responses.count == 3)
                    try expect(session.queue.targets == session.responses.prefix(2).map(\.target))
                    try expect(session.queue.reasons(session.responses[0].target) == [.mismatch])
                    try expect(session.queue.reasons(session.responses[1].target) == [.doubt])
                }
                continue
            }
            try expect(session.route == .feedback && session.outcome == (step.kind == .contrast ? nil : true))
            session.send(.next, from: active)
            try expect(session.route == .feedback)
            session.act(.next)
        }
        try expect(session.route == .summary)
    }

    private static func recovery(_ plan: PracticePlan) throws {
        var session = MayaPracticeSession(plan: plan)
        session.act(.start(.review))
        try expect(session.route == .menu)
        session.act(.start(.activity(.notice)))
        guard let target = session.step?.target else { throw PracticeContent.Invalid.content }
        let stale = session.token
        session.act(.watched)
        session.act(.failed)
        session.act(.watched)
        try expect(session.failed && !session.complete)
        session.act(.retry)
        session.send(.watched, from: stale)
        session.send(.failed, from: stale)
        try expect(!session.complete && !session.failed)
        session.act(.watched)
        session.act(.pick(2))
        session.act(.pick(1))
        try expect(session.outcome == false && session.queue.targets == [target])
        session.act(.close)
        session.act(.next)
        try expect(session.confirming && session.route == .feedback)
        session.act(.resume)
        session.act(.close)
        session.act(.discard)
        try expect(session.route == .menu && session.steps.isEmpty && session.queue.targets.isEmpty)

        session.act(.start(.activity(.produce)))
        guard let requested = session.step?.target else { throw PracticeContent.Invalid.content }
        session.act(.reveal)
        session.act(.watched)
        session.act(.request)
        try expect(session.queue.reasons(requested) == [.requested] && session.position == 1)
        session.act(.close)
        session.act(.discard)
        try expect(session.queue.targets.isEmpty)
    }

    private static func directedReturns(_ plan: PracticePlan) throws {
        let lesson = plan.content.lessons[plan.lesson]
        let pairs = lesson.practice.contrasts.map(\.members)
        for target in lesson.signs.indices {
            for other in lesson.signs.indices where other != target {
                var queue = PracticeQueue()
                queue.request(target, kind: .meaning, reason: .mismatch, other: other)
                let steps = plan.repeatSteps(queue)
                try expect(queue.targets == [target] && steps.count == 3)
                try expect(steps[0].kind == .study && steps[0].target == target)
                try expect(steps[2].kind == .recall && steps[2].target == target)
                let expected = [target, other].sorted()
                if pairs.contains(expected) {
                    try expect(steps[1].kind == .contrast && steps[1].clips == expected)
                } else {
                    try expect(steps[1].kind == .notice && steps[1].target != target)
                }
            }
        }
        var queue = PracticeQueue()
        queue.request(4, kind: .check, reason: .doubt)
        queue.request(1, kind: .notice, reason: .mismatch)
        try expect(queue.targets == [4, 1])
        queue.request(1, kind: .notice, reason: .mismatch)
        try expect(queue.targets == [1, 4])
        let steps = plan.repeatSteps(queue)
        try expect(steps.filter { $0.kind == .notice && $0.target == 1 }.count == 1)
    }

    private static func repeatPlan(_ plan: PracticePlan) throws {
        var queue = PracticeQueue()
        queue.request(1, kind: .meaning, reason: .mismatch, other: 2)
        queue.request(1, kind: .check, reason: .doubt)
        queue.request(1, kind: .reverse, reason: .mismatch, other: 2)
        queue.request(1, kind: .produce, reason: .requested)
        queue.request(2, kind: .notice, reason: .mismatch)
        try expect(queue.targets == [1, 2])
        let steps = plan.repeatSteps(queue)
        try expect(steps.filter { $0.kind == .study }.map(\.target) == [1, 2])
        try expect(steps.filter { $0.kind == .contrast }.map(\.clips) == [[1, 2]])
        try expect(steps.filter { $0.target == 1 && ![.study, .contrast].contains($0.kind) }
            .map(\.kind) == [.recall, .reverse, .produce])
        try expect(steps.filter { $0.target == 2 }.map(\.kind) == [.study, .notice])
        queue.resolve(1, kind: .recall)
        queue.resolve(1, kind: .reverse)
        try expect(queue.reasons(1) == [.requested])
        try expect(!plan.repeatSteps(queue).contains { $0.kind == .contrast })
        queue.resolve(1, kind: .produce)
        queue.resolve(2, kind: .notice)
        try expect(plan.repeatSteps(queue).isEmpty)
    }
}
