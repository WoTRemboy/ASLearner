import Testing
@testable import ASLearner

struct MotionFeaturesTests {
    private typealias Frame = [MotionPoint?]

    /// Deterministic artificial trajectories in slovo-vision-2d-v1 order.
    private func curve(_ n: Int = 32) -> [Frame?] {
        (0..<n).map { i in
            var row = Frame(repeating: nil, count: 59)
            row[44] = MotionPoint(x: 0.25, y: 0.5)
            row[47] = MotionPoint(x: 0.75, y: 0.5)
            row[42] = MotionPoint(x: 0.5, y: 0.25)
            for j in 0..<42 {
                let x = 0.25 + 0.004 * Double(i) + 0.01 * Double(j % 5) + 0.2 * Double(j / 21)
                let y = 0.5 + 0.003 * Double((i + j) % 9) - 0.005 * Double(j % 21)
                row[j] = MotionPoint(x: x, y: y)
            }
            for j in [45, 46, 48, 49] {
                let x = 0.25 + 0.006 * Double(i) + 0.015 * Double(j - 45)
                row[j] = MotionPoint(x: x, y: 0.4 + 0.009 * Double(i % 6))
            }
            return row
        }
    }

    @Test func frozenPythonValues() throws {
        // Reference functions from KAN-103 at 1746079. These constants use no learned weights.
        let features = try #require(try MotionFeatures.extract(curve()))
        let blocks = try #require(features.blocks)
        let ending = try #require(features.ending)
        #expect(features.ticks == 32)
        #expect(features.positions.count == 180)
        #expect(blocks.map { $0.count } == [352, 216, 144, 288])
        #expect(ending.count == 65)
        #expect(ending.allSatisfy { $0.isFinite })
        #expect(!features.resumed)
        let position = try #require(features.positions[3])
        #expect(abs(position - 0.6420107946199177) < 1e-12)
        #expect(abs(blocks[0][221] - 0.015255634205106007) < 1e-12)
        #expect(abs(blocks[1][145] - 0.00124352331606219) < 1e-12)
        #expect(abs(blocks[2][135] + 0.7895720498646153) < 1e-12)
        #expect(abs(blocks[3][230] - 0.187711514717127) < 1e-12)
        #expect(abs(ending[5] - 0.9540901741760577) < 1e-12)
        #expect(abs(ending[19] - 0.40546510810816466) < 1e-12)
        #expect(abs(ending[64] - 0.07199999999999995) < 1e-12)
    }

    @Test func missingHandAndValidOrigin() throws {
        var frame = Frame(repeating: nil, count: 59)
        frame[0] = MotionPoint(x: 0, y: 0)
        let frames = [Frame?](repeating: frame, count: 9)
        #expect(try MotionFeatures.extract(Array(frames.dropLast())) == nil)
        let f = try #require(try MotionFeatures.extract(frames))
        #expect(f.positions[0] == 1)
        #expect(f.positions[1] == -1.25)
        #expect(f.positions[15] == 0)
        #expect(f.positions[16] == nil)
        #expect(f.blocks?[2].allSatisfy { $0.isNaN } == true)
        #expect(f.roughness == 0)
        #expect(f.ending == nil)
    }

    @Test func jumpAcrossGapIsNotAnObservedTransition() throws {
        let frames = curve()
        var clip = [Frame?](repeating: frames.first!, count: 12)
        clip.append(nil)
        clip += [Frame?](repeating: frames.last!, count: 12)
        let f = try #require(try MotionFeatures.extract(clip))
        #expect(f.extent > 0)
        #expect(f.roughness == 0)
        #expect(f.ending == nil)
        #expect(f.blocks?[1].allSatisfy { $0.isNaN || $0 == 0 } == true)
    }

    @Test func wristFallbackRequiresAdjacentBodyEvidence() throws {
        var frames = curve()
        for j in 0..<42 { frames[31]?[j] = nil }
        let fallback = try #require(try MotionFeatures.extract(frames)?.ending)
        #expect(Array(fallback[19..<26]) == Array(repeating: -1, count: 7))
        frames[30]?[46] = nil
        frames[30]?[49] = nil
        let unsupported = try #require(try MotionFeatures.extract(frames))
        #expect(unsupported.ending == nil)
    }

    @Test func restartNeedsSameHandAndEightObservedTransitions() throws {
        let frames = curve()
        let paused = Array(frames.prefix(14)) + Array(repeating: frames[13], count: 3)
        var clip = paused + Array(frames[14..<22])
        #expect(try MotionFeatures.extract(clip)?.resumed == true)
        #expect(try MotionFeatures.extract(Array(clip.dropLast()))?.resumed == false)
        clip[20] = nil
        #expect(try MotionFeatures.extract(clip)?.resumed == false)
    }

    @Test func malformedPrefixThrowsBeforeFeatureExtraction() throws {
        #expect(try MotionFeatures.extract([]) == nil)
        #expect(throws: MotionFeatures.Failure.self) { try MotionFeatures.extract([[]]) }
        #expect(throws: MotionFeatures.Failure.self) {
            try MotionFeatures.extract(Array(repeating: nil, count: 257))
        }
        var invalid = curve()
        for x in [Double.nan, .infinity, -0.001, 1.001] {
            invalid[0]?[0] = MotionPoint(x: x, y: 0)
            #expect(throws: MotionFeatures.Failure.self) { try MotionFeatures.extract(invalid) }
        }
    }
}
