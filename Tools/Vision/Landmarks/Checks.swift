import Foundation
import Vision

@main
enum Checks {
    static func reject(_ operation: () throws -> Void) {
        do {
            try operation()
            fatalError("Accepted an invalid fixture")
        } catch {}
    }

    static func main() throws {
        let origin = Landmark(CGPoint(x: 0, y: 1))
        precondition(origin?.x == 0 && origin?.y == 0)
        precondition(Landmark(.zero, confidence: 0.19) == nil)
        precondition(Landmark(.zero, confidence: 0.2) != nil)
        precondition(Landmark(CGPoint(x: -0.1, y: 0.4)) == nil)
        precondition(Landmark(CGPoint(x: CGFloat.nan, y: 1)) == nil)
        let point = Landmark(CGPoint(x: 0.75, y: 0.25))
        let left = Array(repeating: point, count: 21)
        var right = Array(repeating: origin, count: 21)
        right[5] = nil
        let input = Signals(hands: [(.right, right), (.left, left)],
                            body: Array(repeating: point, count: 8), face: Array(repeating: origin, count: 9))
        precondition(input.points == left + right + Array(repeating: point, count: 8) + Array(repeating: origin, count: 9))
        precondition(input.mask.count == 59 && !input.mask[26] && input.mask[21] && input.mask[58])
        precondition(Detector.orientation(mirrored: true) == .upMirrored)
        precondition(Detector.orientation(mirrored: false) == .up)
        let absent = Signals(hands: [], body: [], face: [])
        let uncertain = Signals(hands: [(.left, right), (.left, left), (.unknown, right)], body: [], face: [])
        precondition(absent == uncertain && absent.mask.allSatisfy { !$0 })
        let partial = Signals(hands: [(.right, right)], body: [], face: [])
        precondition(partial.mask.prefix(21).allSatisfy { !$0 } && partial.mask[21])
        precondition(partial.mask.suffix(17).allSatisfy { !$0 })

        var timeline = Timeline()
        func record(_ time: Int64, _ features: Signals = input) throws {
            try timeline.append(Sample(timeUS: time, signals: features))
        }
        reject { try record(-1) }
        reject { try record(1) }
        try record(0)
        try record(22_000)
        try record(36_000)
        try record(44_000)
        try record(100_000, absent)
        try record(2_560_000)
        reject { try record(2_560_000) }
        reject { try record(1_000) }
        reject { try record(60_000_000) }
        precondition(timeline.samples.count == 6 && timeline.windows.count == 2)
        precondition(timeline.windows[0].count == 64 && timeline.windows[1].count == 64)
        precondition(timeline.windows[0].prefix(4).elementsEqual([0, 2, nil, 4]))
        precondition(timeline.windows[0].dropFirst(4).allSatisfy { $0 == nil })
        precondition(timeline.windows[1][0] == 5 && timeline.windows[1].dropFirst().allSatisfy { $0 == nil })
        precondition(timeline.samples[0].signals == timeline.samples[2].signals)
        precondition(timeline.samples[4].signals == absent)
        _ = try JSONEncoder().encode(timeline)

        reject { try Reference.verify(Data(), expected: Reference.referencesSHA) }
        reject { try Reference.verify(Data(), expected: Reference.reportSHA) }
        reject { _ = try Extract.privateDirectory("relative") }
        reject { _ = try Extract.privateDirectory(FileManager.default.currentDirectoryPath) }
        print("Signal layout, masks, timing, source pins and output guard checks passed")
    }
}
