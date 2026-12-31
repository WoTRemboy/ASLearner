import Foundation
@testable import ASLearner

/// Synthetic local dates and a unique temporary profile. No editor account is opened.
@MainActor
enum ExperienceCheck {
    static func run() throws {
        let invalid = PracticeContent.Invalid.content
        let folder = URL.temporaryDirectory.appending(path: UUID().uuidString, directoryHint: .isDirectory)
        defer { try? FileManager.default.removeItem(at: folder) }
        let file = folder.appending(path: "Schedule.json")
        let memory = PracticeMemory(file: file)
        guard memory.experience == nil, XPRules.level(0) == 1, XPRules.level(99) == 1,
              XPRules.level(100) == 2, XPRules.level(105) == 2 else { throw invalid }
        try memory.setEnabled(true)

        func lesson(_ day: Int, _ lesson: Int, from: Date? = nil) throws -> XPReceipt {
            guard let end = Daybook.date(day) else { throw invalid }
            let keys = (0..<5).map { CardKey(lesson: lesson, sign: $0) }
            let batch = RecallBatch(generation: memory.generation, started: from ?? end, ended: end, daily: false,
                                    events: [], targets: Set(keys), zone: .gmt)
            guard let receipt = try memory.commit(batch)?.xp,
                  (try? memory.commit(batch)) == nil else { throw invalid }
            return receipt
        }

        // A three-round target is fixed when the first round commits.
        try memory.setGoal(3, generation: memory.generation)
        guard try lesson(20240101, 0).awarded == 10 else { throw invalid }
        guard let history = memory.history, let initial = memory.experience else { throw invalid }
        try verifyEvidence(initial, history)
        try memory.setGoal(1, generation: memory.generation)
        guard try lesson(20240101, 1).awarded == 10, try lesson(20240101, 2).awarded == 15,
              try lesson(20240101, 3).awarded == 0, try lesson(20240101, 4).awarded == 0 else { throw invalid }
        // New themes remain eligible after the base limit, including non-scheduling activities.
        let variety = try lesson(20240101, 5)
        guard variety.completed == [.themes], variety.awarded == 15, variety.total == 50,
              try lesson(20240101, 5).awarded == 0, memory.schedule.records.isEmpty else { throw invalid }
        memory.reload()
        guard try lesson(20240102, 0).total == 65, try lesson(20240102, 0).completed == [.rounds],
              memory.experience?.total == 90 else { throw invalid }
        let level = try lesson(20240103, 0)
        guard level.advanced, level.level == 2, level.total == 120, level.completed == [.days] else { throw invalid }
        memory.reload()
        guard let current = memory.experience, current.total == 120,
              current.display(on: 20240107)?.finished.count == 3, current.display(on: 20240108)?.finished == [],
              current.display(on: 20240102) == nil, memory.experience == current else { throw invalid }
        let rotated = try lesson(20240108, 0, from: Daybook.date(20240107))
        let rollback = try lesson(20240107, 1)
        guard rotated.total == 135, !rotated.advanced, rollback.awarded == 0, rollback.clockBehind,
              memory.experience?.display(on: 20240108)?.count(.days) == 1,
              try lesson(20240108, 1).awarded == 10 else { throw invalid }
        let double = try lesson(20240109, 2)
        guard double.completed == [.goals, .signs], double.awarded == 45, double.total == 190,
              try lesson(20240109, 2).total == 200, memory.experience?.level == 3 else { throw invalid }

        for day in [20240115, 20240116] {
            guard let time = Daybook.date(day) else { throw invalid }
            let events = memory.schedule.plan(at: time).map { RecallEvent(key: $0, signal: .doubt, time: time) }
            let batch = RecallBatch(generation: memory.generation, started: time, ended: time,
                                    daily: true, events: events, zone: .gmt)
            guard let reward = try memory.commit(batch)?.xp,
                  reward.completed.contains(.daily) == (day == 20240116) else { throw invalid }
        }
        let paid = memory.experience
        try memory.setEnabled(false)
        memory.reload()
        guard memory.experience == nil, memory.paused else { throw invalid }
        try memory.setEnabled(true)
        guard memory.experience == paid else { throw invalid }
        try memory.erase()
        try memory.setEnabled(true)
        guard memory.experience == ExperienceState() else { throw invalid }
    }

    private static func verifyEvidence(_ state: ExperienceState, _ history: PracticeHistory) throws {
        let invalid = PracticeContent.Invalid.content
        let bytes = try JSONEncoder().encode(state)
        guard state.valid(for: history),
              var json = try JSONSerialization.jsonObject(with: bytes) as? [String: Any],
              let week = json["week"] as? [String: Any] else { throw invalid }
        let unsupported: [(String, Any)] = [
            ("roundCounts", [3, 0, 0, 0, 0, 0, 0]), ("dailyMask", 1), ("goalMask", 1), ("signMask", 1 << 5)
        ]
        // Each example is structurally valid. The existing calendar or counters disagree.
        for (key, value) in unsupported {
            var edited = week
            edited[key] = value
            json["week"] = edited
            json["total"] = 35
            let data = try JSONSerialization.data(withJSONObject: json)
            let decoded = try JSONDecoder().decode(ExperienceState.self, from: data)
            guard !decoded.valid(for: history) else { throw invalid }
        }
    }
}
