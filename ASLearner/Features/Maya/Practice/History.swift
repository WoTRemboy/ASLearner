import Foundation

/// Totals have no link to individual dates, answers or recordings.
nonisolated struct PracticeHistory: Codable, Equatable {
    private(set) var book: Daybook
    private var counts = Array(repeating: 0, count: 50)

    init(legacyDaily: Int? = nil) throws {
        book = try Daybook(legacyDaily: legacyDaily)
    }

    var valid: Bool {
        counts.count == 50 && counts.allSatisfy { (0...999_999).contains($0) } && book.valid
    }

    func rounds(_ key: CardKey) -> Int {
        counts[key.lesson * 5 + key.sign]
    }

    mutating func record(_ batch: RecallBatch, on day: Int, goal: Int) throws {
        try book.add(day: day, daily: batch.daily, extra: batch.extra, goal: goal)
        for key in batch.targets {
            let i = key.lesson * 5 + key.sign
            counts[i] = min(counts[i] + 1, 999_999)
        }
    }
}

extension RecallBatch {
    /// Empty scheduling evidence is legitimate only for a completed lesson activity.
    var validCompletion: Bool {
        guard started <= ended, started > .distantPast, ended < .distantFuture,
              !targets.isEmpty, targets.allSatisfy({ (0..<10).contains($0.lesson) && (0..<5).contains($0.sign) }),
              events.allSatisfy({ targets.contains($0.key) }) else { return false }
        if daily || extra {
            return !(daily && extra) && events.count == targets.count && targets.count <= 5
        }
        return Set(targets.map(\.lesson)).count == 1
    }
}
