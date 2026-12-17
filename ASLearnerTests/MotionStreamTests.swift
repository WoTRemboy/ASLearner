import Testing
@testable import ASLearner

struct MotionStreamTests {
    private typealias Slot = [MotionPoint?]?
    private let hit = MotionVote(identity: "476", accepted: "476")
    private let weak = MotionVote(identity: "476", accepted: nil)

    private func pose(_ x: Double?, other: Double? = nil, count: Int = 6) -> [MotionPoint?] {
        var frame = [MotionPoint?](repeating: nil, count: 59)
        frame[44] = MotionPoint(x: 0.3, y: 0.5)
        frame[47] = MotionPoint(x: 0.7, y: 0.5)
        for i in 0..<count {
            frame[i] = x.map { MotionPoint(x: $0, y: 0.3) }
            frame[21 + i] = other.map { MotionPoint(x: $0, y: 0.3) }
        }
        return frame
    }

    private func movement(_ count: Int = 24, other: Double? = nil) -> [Slot] {
        (0..<count).map { pose($0.isMultiple(of: 2) ? 0.40 : 0.42, other: other) }
    }

    private func rest(_ count: Int, other: Double? = nil) -> [Slot] {
        Array(repeating: pose(0.42, other: other), count: count)
    }

    private func replay(_ frames: [Slot], score: (([Slot]) -> MotionVote)? = nil) throws -> [Int] {
        var stream = MotionStream()
        var calls: [Int] = []
        for (i, frame) in frames.enumerated() {
            let label = try stream.push(frame, timeUS: 4_951_270 + Int64(i) * 40_000) { score?($0) ?? hit }
            if let label {
                #expect(label == "476")
                calls.append(i)
            }
        }
        return calls
    }

    @Test func requiresFinalizedRestAndNewOnsetForEachAttempt() throws {
        let source = movement()
        let attempt = source + rest(13)
        // Tick 37 is pending until another slot arrives. No end flush.
        #expect(try replay(attempt).isEmpty)
        #expect(try replay(attempt + rest(60)) == [37])
        #expect(try replay(attempt + attempt + rest(1)) == [37, 74])
        #expect(try replay(source + rest(12) + source + rest(14)) == [73])
    }

    @Test func sameSideOnsetAndTrackedHandRemainRequired() throws {
        let alternate: [Slot] = [
            pose(0.4, other: 0.4), pose(0.42, other: 0.4),
            pose(0.42, other: 0.42), pose(0.4, other: 0.42)
        ]
        let sparse = (0..<28).map { pose($0.isMultiple(of: 2) ? 0.40 : 0.42, count: 3) as Slot }
        var count = 0
        for source in [Array(repeating: alternate, count: 12).flatMap { $0 }, sparse] {
            _ = try replay(source) { _ in count += 1; return hit }
        }
        #expect(count == 0)
        let lost: [Slot] = Array(repeating: pose(nil, other: 0.7), count: 18)
        #expect(try replay(movement(other: 0.7) + lost).isEmpty)
        #expect(try replay(movement() + [nil] + rest(20)).isEmpty)
    }

    @Test func latestIdentityAndUncontestedAdmissionMustAgree() throws {
        let frames = movement() + rest(14)
        let second = MotionVote(identity: "718", accepted: "718")
        let reserved = MotionVote(identity: "insufficient", accepted: "insufficient")
        #expect(try replay(frames) { $0.count == 22 ? hit : weak } == [37])
        #expect(try replay(frames) { $0.count == 23 ? second : hit }.isEmpty)
        #expect(try replay(frames) { $0.count == 24 ? reserved : hit }.isEmpty)
        #expect(try replay(frames) { _ in weak }.isEmpty)
    }

    @Test func unresolvedPauseRetainsPrefixForSevenExtraTicksOnly() throws {
        for pause in [13, 16, 19, 20] {
            let frames = movement() + rest(pause) + movement() + rest(14)
            let calls = try replay(frames) { $0.count > 42 ? hit : weak }
            #expect(calls == (pause < 20 ? [61 + pause] : []))
        }
    }

    @Test func prefixCapStillAllowsQuietConfirmationWithoutSliding() throws {
        for count in [20, 21, 22, 96, 98, 390] {
            let frames = movement(count) + rest(14)
            var lengths: [Int] = []
            let calls = try replay(frames) { lengths.append($0.count); return hit }
            #expect(lengths.allSatisfy { (21...96).contains($0) })
            #expect(calls == ((22...96).contains(count) ? [count + 13] : []))
        }
    }

    @Test func collisionsKeepNearestThenEarliestAndSkipUnobservedTime() throws {
        var stream = MotionStream()
        var prefix: [Slot] = []
        func send(_ time: Int64, _ x: Double) throws {
            _ = try stream.push(pose(x), timeUS: -55_000 + time) { prefix = $0; return hit }
        }
        try send(0, 0.4)
        try send(20_000, 0.50)
        try send(36_000, 0.42)
        try send(44_000, 0.41)
        for i in 2...24 where i != 12 {
            try send(Int64(i) * 40_000, i.isMultiple(of: 2) ? 0.40 : 0.42)
        }
        try #require(prefix.count == 24)
        #expect(prefix[1] == pose(0.42))
        #expect(prefix[12] == nil)
    }

    @Test func missingTimeClearsVotesAndRequiresFreshMotion() throws {
        for missed in [1, 2, 3, 500] {
            var stream = MotionStream()
            var calls: [Int] = []
            for (index, frame) in (movement() + rest(16) + movement() + rest(14)).enumerated() {
                let tick = index < 24 ? index : index + missed
                let label = try stream.push(frame, timeUS: Int64(tick) * 40_000) { _ in hit }
                if label != nil { calls.append(index) }
            }
            #expect(calls == [77])
        }
    }

    @Test func replacingTheStreamDiscardsPendingResults() throws {
        var stream = MotionStream()
        for (index, frame) in (movement() + rest(13)).enumerated() {
            _ = try stream.push(frame, timeUS: Int64(index) * 40_000) { _ in hit }
        }
        stream = MotionStream()
        for i in 0..<20 {
            let result = try stream.push(pose(0.42), timeUS: Int64(i) * 40_000) { _ in hit }
            #expect(result == nil)
        }
    }

    @Test func crossingMustStillSeeTheSameHandWithoutAGap() throws {
        let prior = movement() + rest(13)
        for lost: Slot in [nil, pose(nil), pose(nil, other: 0.4), pose(0.42, count: 3)] {
            #expect(try replay(prior + [lost] + rest(4)).isEmpty)
        }
        for gap in 1...2 {
            var stream = MotionStream()
            for (i, frame) in prior.enumerated() {
                _ = try stream.push(frame, timeUS: Int64(i * 40_000)) { _ in hit }
            }
            let next = Int64((prior.count + gap) * 40_000)
            let result = try stream.push(pose(0.42), timeUS: next) { _ in hit }
            #expect(result == nil)
        }
    }

    @Test func discontinuityDiscardsUndeliveredEvidence() throws {
        var stream = MotionStream()
        for (index, frame) in (movement() + rest(13)).enumerated() {
            let label = try stream.push(frame, timeUS: Int64(index) * 40_000) { _ in hit }
            #expect(label == nil)
        }
        let label = try stream.push(pose(0.42), timeUS: .max) { _ in hit }
        #expect(label == nil)
    }

    @Test func invalidInputAndScoringErrorsInvalidateVotes() throws {
        enum Fault: Error { case inference }
        var stream = MotionStream()
        for bad in [[], pose(.nan), pose(-0.3)] {
            #expect(throws: (any Error).self) { try stream.push(bad, timeUS: 0) { _ in hit } }
        }
        _ = try stream.push(nil, timeUS: 10) { _ in hit }
        #expect(throws: (any Error).self) { try stream.push(nil, timeUS: 10) { _ in hit } }
        _ = try stream.push(nil, timeUS: .min) { _ in hit }
        #expect(throws: (any Error).self) { try stream.push(nil, timeUS: .max) { _ in hit } }
        for (i, frame) in movement().enumerated() {
            _ = try stream.push(frame, timeUS: Int64(i) * 40_000) { _ in hit }
        }
        #expect(throws: Fault.inference) {
            try stream.push(pose(0.42), timeUS: 960_000) { _ in throw Fault.inference }
        }
        for i in 1...25 {
            let result = try stream.push(pose(0.42), timeUS: Int64(i) * 40_000) { _ in hit }
            #expect(result == nil)
        }
    }
}
