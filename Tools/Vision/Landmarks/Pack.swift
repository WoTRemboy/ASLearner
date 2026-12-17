import CoreVideo
import Foundation

/// Run beside Signals.swift and Parity.swift. Reference.read pins both source and split.
@main
enum Pack {
    static func main() async {
        umask(0o077)
        do { try await run() }
        catch {
            // Never propagate media identifiers or source paths into terminal history.
            print("Parity preparation failed. Discard any incomplete private folder.")
            exit(1)
        }
    }

    static func run() async throws {
        let args = CommandLine.arguments
        guard args.count == 4 else { throw InputError.usage }
        let root = URL(fileURLWithPath: args[1])
        let records = try Reference.read(Data(contentsOf: root.appendingPathComponent("Records/Clips.json")),
                                         split: Data(contentsOf: URL(fileURLWithPath: args[2])))
        guard let take = records.first, take.frames >= 6 else { throw InputError.source }
        var frames = [Parity.Frame]()
        var occludedHand = false
        _ = try await take.extract(from: root.appendingPathComponent("Reference/\(take.clip).mp4")) { i, image, sample in
            guard i == frames.count * (take.frames - 1) / 5 else { return }
            if frames.count >= 4, sample.signals.mask.prefix(42).contains(true) { occludedHand = true }
            frames.append(try frame(image, sample, index: frames.count))
        }
        guard occludedHand else { throw Parity.Failure.coverage }
        let fixture = Parity(sourceSHA: take.sha256, splitSHA: Reference.splitSHA,
                             frames: frames, expected: try Parity.replay(frames))
        let encoder = PropertyListEncoder()
        encoder.outputFormat = .binary
        let data = try encoder.encode(fixture)
        let pin = Parity.digest(data)
        try Parity.verify(data, sha: pin)
        let destination = try Extract.privateDirectory(args[3])
        for file in ["Signals.swift", "Parity.swift", "PhoneTests.swift"] {
            let source = try Data(contentsOf: URL(fileURLWithPath: file))
            try source.write(to: destination.appendingPathComponent(file), options: .withoutOverwriting)
        }
        try data.write(to: destination.appendingPathComponent("Replay.fixture"), options: .withoutOverwriting)
        try Data("let fixtureSHA = \"\(pin)\"\n".utf8)
            .write(to: destination.appendingPathComponent("FixturePin.swift"), options: .withoutOverwriting)
        print("Mac replay passed. Private test inputs prepared.")
    }

    static func frame(_ image: CVPixelBuffer, _ sample: Sample, index: Int) throws -> Parity.Frame {
        let width = CVPixelBufferGetWidth(image), height = CVPixelBufferGetHeight(image)
        let stride = CVPixelBufferGetBytesPerRow(image)
        guard CVPixelBufferGetPixelFormatType(image) == kCVPixelFormatType_32BGRA,
              CVPixelBufferLockBaseAddress(image, .readOnly) == kCVReturnSuccess else { throw InputError.video }
        defer { CVPixelBufferUnlockBaseAddress(image, .readOnly) }
        guard let base = CVPixelBufferGetBaseAddress(image) else { throw InputError.video }
        let mirrored = (2...3).contains(index)
        var pixels = [UInt32]()
        pixels.reserveCapacity(width * height)
        for y in 0..<height {
            let source = base.advanced(by: y * stride).assumingMemoryBound(to: UInt32.self)
            let row = UnsafeBufferPointer(start: source, count: width)
            if mirrored { pixels.append(contentsOf: row.reversed()) }
            else { pixels.append(contentsOf: row) }
        }
        if index >= 4 {
            // Cover a known joint if present, otherwise the centre of the lower half.
            let joint = sample.signals.points.prefix(42).compactMap { $0 }.first
            let x = Int((joint?.x ?? 0.5) * Double(width)), y = Int((joint?.y ?? 0.75) * Double(height))
            let radius = max(1, min(width, height) / 8)
            for row in max(0, y - radius)..<min(height, y + radius) {
                for col in max(0, x - radius)..<min(width, x + radius) {
                    pixels[row * width + col] = 0xFF000000
                }
            }
        }
        return Parity.Frame(timeUS: sample.timeUS, width: width, height: height,
                            mirrored: mirrored, bgra: pixels.withUnsafeBytes { Data($0) })
    }
}
