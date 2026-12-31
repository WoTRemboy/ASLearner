import Foundation

/// A projection of practice records. The course, XP and scheduled reviews are never mutated here.
struct LessonMapModel {
    enum Access: Equatable {
        case off, paused, unavailable, enabled
    }

    enum Next: Equatable {
        case check, daily, extra(Int), lesson(Int)
    }

    struct Topic: Identifiable, Equatable {
        let id: Int
        let title: String
        let count: Int?
        let review: Bool
        let suggested: Bool
    }

    let access: Access
    let next: Next?
    let topics: [Topic]
    let total: Int?

    init(content: PracticeContent, memory: PracticeMemory, at time: Date, zone: TimeZone = .current) {
        let state: Access = memory.broken ? .unavailable :
            memory.paused ? .paused : memory.enabled ? .enabled : .off
        let progress = ProgressModel(schedule: memory.schedule, history: memory.history, now: time, zone: zone)
        let pending = memory.mistakes?.due(at: time, excluding: memory.assisted(at: time)) ?? []
        let action: Next?
        switch state {
        case .paused, .unavailable:
            action = nil
        case .off:
            action = .daily
        case .enabled where !pending.isEmpty:
            action = .check
        case .enabled:
            switch progress.recommendation(content).action {
            case .daily: action = .daily
            case .extra: action = .extra(min(5, progress.schedule.outstanding(at: time, zone: zone).count))
            case .lesson(let index): action = .lesson(index)
            case .card(let key): action = .lesson(key.lesson)
            }
        }
        access = state
        next = action
        total = state == .enabled ? progress.total : nil
        let showReview = state == .enabled && pending.isEmpty
        let attention = Set(progress.schedule.records.compactMap { key, entry in
            entry.prioritySince == nil ? nil : key.lesson
        })
        let missed = Set(memory.mistakes?.pending.map(\.lesson) ?? [])
        topics = content.lessons.enumerated().map { index, lesson in
            Topic(id: index, title: lesson.title,
                  count: state == .enabled ? progress.coverage(index) : nil,
                  review: showReview && (attention.contains(index) || missed.contains(index)),
                  suggested: action == .lesson(index))
        }
    }
}

extension PracticeMemory {
    /// Called at the disclosure boundary. Never infer eligibility from a stale view or a badge.
    func revealMapLesson(_ lesson: Int, at time: Date = .now) {
        guard (0..<10).contains(lesson) else { return }
        markAssisted((0..<5).map { CardKey(lesson: lesson, sign: $0) }, at: time)
    }

    /// Tapping a topic must never allow the learner to pick the target of the global check.
    func mapLessonNeedsDecision(_ lesson: Int, at time: Date = .now) -> Bool {
        reviewCandidate(in: lesson, at: time) != nil
    }
}
