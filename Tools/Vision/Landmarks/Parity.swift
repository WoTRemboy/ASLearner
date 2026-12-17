import CoreVideo
import CryptoKit
import Foundation

/// Disposable test data. Both hosts replay the same packed bytes, never separate video decodes.
struct Parity: Codable {
    enum Failure: Error { case digest, frame, sequence, coverage, visibility, tolerance }
    struct Frame: Codable {
        let timeUS: Int64
        let width, height: Int
        let mirrored: Bool
        let bgra: Data

        func replay(_ detector: Detector) throws -> Signals {
            var buffer: CVPixelBuffer?
            guard (1...2048).contains(width), (1...2048).contains(height),
                  bgra.count == width * height * 4,
                  CVPixelBufferCreate(nil, width, height, kCVPixelFormatType_32BGRA, nil, &buffer) == kCVReturnSuccess,
                  let buffer, CVPixelBufferLockBaseAddress(buffer, []) == kCVReturnSuccess else { throw Failure.frame }
            do {
                defer { CVPixelBufferUnlockBaseAddress(buffer, []) }
                guard let base = CVPixelBufferGetBaseAddress(buffer) else { throw Failure.frame }
                let stride = CVPixelBufferGetBytesPerRow(buffer)
                let bytes = width * 4
                for row in 0..<height {
                    let dst = base.advanced(by: row * stride).assumingMemoryBound(to: UInt8.self)
                    bgra.copyBytes(to: dst, from: (row * bytes)..<((row + 1) * bytes))
                }
            }
            return try detector.read(buffer, mirrored: mirrored)
        }
    }

    let sourceSHA, splitSHA: String
    let frames: [Frame]
    let expected: Timeline

    static func digest(_ data: Data) -> String {
        SHA256.hash(data: data).map { String(format: "%02x", $0) }.joined()
    }

    static func replay(_ frames: [Frame]) throws -> Timeline {
        let detector = Detector()
        var timeline = Timeline()
        for frame in frames {
            let signals = try autoreleasepool { try frame.replay(detector) }
            try timeline.append(Sample(timeUS: frame.timeUS, signals: signals))
        }
        return timeline
    }

    static func verify(_ data: Data, sha: String) throws {
        guard digest(data) == sha else { throw Failure.digest }
        let fixture = try PropertyListDecoder().decode(Self.self, from: data)
        let observed = try replay(fixture.frames)
        try compare(fixture.expected, observed)
    }

    static func compare(_ expected: Timeline, _ observed: Timeline) throws {
        guard expected.samples.count == 6, expected.samples.map(\.timeUS) == observed.samples.map(\.timeUS),
              expected.windows == observed.windows else { throw Failure.sequence }
        var worst = 0.0
        var points = 0, changed = 0, masks = 0
        for (a, b) in zip(expected.samples, observed.samples) {
            for signals in [a.signals, b.signals] {
                guard signals.points.count == 59, signals.points.map({ $0 != nil }) == signals.mask
                else { throw Failure.visibility }
            }
            for (p, q) in zip(a.signals.points, b.signals.points) {
                guard let x = p, let y = q else {
                    if p != q { masks += 1 }
                    continue
                }
                guard [x.x, x.y, y.x, y.y].allSatisfy({ (0...1).contains($0) })
                else { throw Failure.frame }
                points += 1
                let delta = max(abs(x.x - y.x), abs(x.y - y.y))
                worst = max(worst, delta)
                if delta > 0.01 { changed += 1 }
            }
        }
        // Only aggregate diagnostics leave the test, even in the event of a mismatch.
        let summary = "Frames 6, paired points \(points), mask disagreements \(masks), out of tolerance \(changed), max delta \(worst)"
        print(summary)
        guard masks == 0 else { throw Failure.visibility }
        guard changed == 0 else { throw Failure.tolerance }
        for group in [expected.samples[0..<2], expected.samples[2..<4]] {
            for slots in [0..<42, 42..<50, 50..<59] {
                guard group.contains(where: { $0.signals.mask[slots].contains(true) }) else { throw Failure.coverage }
            }
        }
    }
}
