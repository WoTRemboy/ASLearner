import Foundation
import Vision

@main
enum PhraseChecks {
    private static let visible = Signals(
        hands: [(.left, Array(repeating: Landmark(CGPoint(x: 0.25, y: 0.75)), count: 21))],
        body: [], face: []
    )
    private static let masked = Signals(hands: [], body: [], face: [])

    private static func expect(_ failure: PhraseAttempt.Failure, _ run: () throws -> Void) throws {
        do {
            try run()
            fatalError("Expected a rejected operation")
        } catch let error as PhraseAttempt.Failure {
            precondition(error == failure)
        }
    }

    private static func stream() throws {
        let attempt = PhraseAttempt()
        let times: [Int64] = [0, 22_000, 36_000, 44_000, 100_000, 2_520_000, 2_560_000]
            + (65...195).map { Int64($0) * 40_000 }
        let samples = times.map { Sample(timeUS: $0, signals: $0 == 100_000 ? masked : visible) }
        var isolated = Timeline()
        for sample in samples {
            try isolated.append(sample)
            try attempt.append(sample, for: attempt.id)
        }
        // One isolated slot selects a single source frame. The phrase keeps all three.
        precondition(isolated.windows[0][1] == 2 && isolated.windows[0][2] == nil)
        precondition(isolated.windows[0][63] == 5 && isolated.windows[1][0] == 6)
        let input = try attempt.finish(for: attempt.id, completed: true)
        precondition(input?.samples == samples && samples.count > 128)
        try expect(.closed) { _ = try attempt.finish(for: attempt.id, completed: true) }
        try expect(.closed) { try attempt.append(samples[0], for: attempt.id) }
    }

    private static func retry() throws {
        let old = PhraseAttempt()
        let first = Sample(timeUS: 0, signals: visible)
        let second = Sample(timeUS: 40_000, signals: visible)
        try old.append(first, for: old.id)
        try old.append(second, for: old.id)
        let cancelled = try old.finish(for: old.id, completed: false)
        precondition(cancelled == nil)
        try expect(.closed) { _ = try old.finish(for: old.id, completed: true) }

        let next = PhraseAttempt()
        try next.append(first, for: next.id)
        try expect(.stale) { try next.append(second, for: old.id) }
        try expect(.stale) { _ = try next.finish(for: old.id, completed: false) }
        try next.append(second, for: next.id)
        let result = try next.finish(for: next.id, completed: true)
        precondition(result?.samples == [first, second])
    }

    private static func insufficientInput() throws {
        for observations: [Signals] in [[], [visible], [masked, masked], [visible, masked]] {
            let attempt = PhraseAttempt()
            for (index, signals) in observations.enumerated() {
                try attempt.append(Sample(timeUS: Int64(index) * 40_000, signals: signals), for: attempt.id)
            }
            try expect(.insufficientEvidence) { _ = try attempt.finish(for: attempt.id, completed: true) }
            try expect(.closed) { _ = try attempt.finish(for: attempt.id, completed: true) }
        }
    }

    private static func corruptInput() throws {
        for times: [Int64] in [[-1], [1], [0, 40_000, 40_000], [0, 40_000, 20_000], [0, 59_999_999, 60_000_000]] {
            let attempt = PhraseAttempt()
            for time in times.dropLast() {
                try attempt.append(Sample(timeUS: time, signals: visible), for: attempt.id)
            }
            do {
                try attempt.append(Sample(timeUS: times.last!, signals: visible), for: attempt.id)
                fatalError("Invalid time accepted")
            } catch Timeline.Failure.invalidTimestamp {}
            try expect(.closed) { _ = try attempt.finish(for: attempt.id, completed: true) }
        }

        // Decoding can bypass Landmark's normal initializer.
        let point = try JSONDecoder().decode(Landmark.self, from: Data(#"{"x":2,"y":0}"#.utf8))
        let bad = Signals(hands: [], body: Array(repeating: point, count: 8), face: [])
        let attempt = PhraseAttempt()
        try expect(.invalidSignals) { try attempt.append(Sample(timeUS: 0, signals: bad), for: attempt.id) }
        try expect(.closed) { _ = try attempt.finish(for: attempt.id, completed: true) }
    }

    private static func capacity() throws {
        let attempt = PhraseAttempt()
        for index in 0..<PhraseAttempt.sampleLimit {
            try attempt.append(Sample(timeUS: Int64(index), signals: visible), for: attempt.id)
        }
        try expect(.tooManySamples) {
            try attempt.append(Sample(timeUS: Int64(PhraseAttempt.sampleLimit), signals: visible), for: attempt.id)
        }
        try expect(.closed) { _ = try attempt.finish(for: attempt.id, completed: true) }
    }

    static func main() throws {
        try stream()
        try retry()
        try insufficientInput()
        try corruptInput()
        try capacity()
        print("Phrase timing, evidence, cancellation, retry and bound checks passed")
    }
}
