import Foundation

/// One camera session on the serial inference worker. Discard on cancellation.
/// A crossing finalizes the preceding 25 Hz slot. Stopping never flushes it.
nonisolated struct MotionStream {
    private enum Failure: Error { case invalidTimestamp, invalidFrame }
    private static let step: Int64 = 40_000
    private var origin: Int64?
    private var latest: Int64?
    private var pending: (tick: Int64, distance: Int64, frame: [MotionPoint?]?)?
    private var segment = MotionSegment()

    init() {}

    mutating func push(
        _ frame: [MotionPoint?]?,
        timeUS: Int64,
        score: ([[MotionPoint?]?]) throws -> MotionVote
    ) throws -> String? {
        do {
            if let frame {
                guard frame.count == 59,
                      frame.allSatisfy({ point in
                          guard let point else { return true }
                          return (0...1).contains(point.x) && (0...1).contains(point.y)
                      }) else { throw Failure.invalidFrame }
            }

            if let latest, timeUS <= latest { throw Failure.invalidTimestamp }
            let (elapsed, overflow) = timeUS.subtractingReportingOverflow(origin ?? timeUS)
            guard !overflow else { throw Failure.invalidTimestamp }
            if origin == nil { origin = timeUS }
            latest = timeUS
            let (whole, remainder) = elapsed.quotientAndRemainder(dividingBy: Self.step)
            let tick = whole + (remainder >= Self.step / 2 ? 1 : 0)
            let distance = min(remainder, Self.step - remainder)
            let previous = pending
            // Keep the earliest observation in a tie, including a missing observation.
            if let previous, tick == previous.tick, distance >= previous.distance { return nil }
            pending = (tick, distance, frame)
            guard let previous, tick > previous.tick else { return nil }

            let gaps = tick - previous.tick - 1
            guard gaps < 3 else {
                // A discontinuity invalidates even an answer still awaiting delivery.
                segment = MotionSegment()
                return nil
            }
            let hand = segment.side
            let candidate = try segment.advance(previous.frame, score: score)
            for _ in 0..<gaps {
                _ = try segment.advance(nil, score: score)
            }
            // A settled label belongs to the preceding slot. Withhold it if
            // delivery crosses a gap or the tracked hand has left the image.
            guard let candidate, gaps == 0, let hand, let last = previous.frame, let frame else { return nil }
            let joints = (hand * 21)..<(hand * 21 + 21)
            guard joints.filter({ last[$0] != nil && frame[$0] != nil }).count >= 4 else { return nil }
            return candidate
        } catch {
            self = MotionStream()
            throw error
        }
    }
}

/// KAN-144 retain policy. All inputs are finalized slots, including explicit gaps.
nonisolated private struct MotionSegment {
    typealias Slot = [MotionPoint?]?
    private var history: [Slot] = []
    private var widths: [Double] = []
    private var prefix: [Slot] = []
    private var votes: [MotionVote] = []
    private(set) var side: Int?
    private var moving: [Int] = []
    private var quiet = 0
    private var missing = 0
    private var recovering = false
    private var blocked = false

    private mutating func idle() {
        prefix.removeAll()
        votes.removeAll()
        side = nil
        moving.removeAll()
        quiet = 0
        missing = 0
        recovering = false
        blocked = false
    }

    private mutating func scale(_ frame: Slot) -> Double {
        if let frame, let a = frame[44], let b = frame[47] {
            let width = hypot(a.x - b.x, a.y - b.y)
            if width >= 0.05 {
                widths.append(width)
                if widths.count > 8 { widths.removeFirst() }
            }
        }
        guard !widths.isEmpty else { return 0.4 }
        let sorted = widths.sorted()
        return (sorted[(sorted.count - 1) / 2] + sorted[sorted.count / 2]) / 2
    }

    private func speed(_ hand: Int, _ frame: Slot, width: Double) -> Double? {
        guard let previous = history.last ?? nil, let frame else { return nil }
        var travel: [Double] = []
        for index in (hand * 21)..<(hand * 21 + 21) {
            if let a = previous[index], let b = frame[index] {
                travel.append(hypot(a.x - b.x, a.y - b.y) / width)
            }
        }
        guard travel.count >= 4 else { return nil }
        return travel.sorted()[(3 * travel.count - 1) / 4]
    }

    private var settled: String? {
        guard let label = votes.last?.identity,
              votes.contains(where: { $0.accepted == label }),
              votes.allSatisfy({ $0.accepted == nil || $0.accepted == label }),
              votes.filter({ $0.identity == label }).count >= 2 else { return nil }
        return label
    }

    mutating func advance(_ frame: Slot, score: ([Slot]) throws -> MotionVote) throws -> String? {
        let width = scale(frame)
        let speeds = [speed(0, frame, width: width), speed(1, frame, width: width)]
        let active = speeds.indices.filter { (speeds[$0] ?? 0) >= 0.020 }
        func fastest(_ hands: [Int]) -> Int? {
            // Input order breaks ties in favor of the left hand.
            hands.max { (speeds[$0] ?? 0) < (speeds[$1] ?? 0) }
        }
        history.append(frame)
        if history.count > 6 { history.removeFirst() }

        if side == nil {
            let started = fastest(active.filter { moving.contains($0) })
            moving = active
            guard let started else { return nil }
            side = started
            prefix = history
        } else if !blocked {
            if prefix.count == 96 {
                // A quiet suffix may still confirm the previous vote. Never slide
                // the scoring window through a long, uninterrupted movement.
                prefix.removeAll()
                blocked = true
            } else {
                prefix.append(frame)
            }
        }

        guard let tracked = side, speeds[tracked] != nil else {
            votes.removeAll()
            quiet = 0
            recovering = true
            moving.removeAll()
            missing += 1
            if missing > 2 {
                idle()
                history = [frame]
                widths.removeAll()
            }
            return nil
        }
        missing = 0
        if let leader = fastest(active) { side = leader }
        if speeds.allSatisfy({ ($0 ?? 0) <= 0.008 }) {
            quiet += 1
            guard quiet >= 13 else { return nil }
            let label = settled
            if label != nil || blocked || quiet >= 20 { idle() }
            return label
        }

        if quiet > 0 {
            votes.removeAll()
            recovering = true
            moving.removeAll()
            quiet = 0
        }
        if blocked {
            votes.removeAll()
            return nil
        }
        if recovering {
            let started = fastest(active.filter { moving.contains($0) })
            moving = active
            guard let started else { return nil }
            side = started
            recovering = false
        }
        // The frozen scorer cannot admit a prefix shorter than 21 slots.
        let absent = MotionVote(identity: nil, accepted: nil)
        let vote = prefix.count >= 21 ? try score(prefix) : absent
        if let id = vote.identity, !id.isEmpty, id.utf8.allSatisfy({ (48...57).contains($0) }),
           vote.accepted == nil || vote.accepted == id {
            votes.append(vote)
        } else {
            votes.append(absent)
        }
        if votes.count > 3 { votes.removeFirst() }
        return nil
    }
}
