// Build with Overlap.swift and -D OVERLAP_CHECKS. Run overlap-checks ./overlap.
// Only generated data is used. Temporary H.264 fixtures are discarded after the checks.
import AVFoundation
import CryptoKit
import Foundation

@main
enum OverlapChecks {
    static func main() async throws {
        guard CommandLine.arguments.count == 2 else { throw OverlapError.input }
        try thresholds()
        let root = FileManager.default.temporaryDirectory.appendingPathComponent(UUID().uuidString)
        try FileManager.default.createDirectory(at: root, withIntermediateDirectories: false,
                                                attributes: [.posixPermissions: 0o700])
        defer { try? FileManager.default.removeItem(at: root) }

        func fixture(_ number: String, mirror: Bool = false, reverse: Bool = false) async throws -> String {
            let file = root.appendingPathComponent(number + ".mp4")
            try await writeVideo(file, mirror: mirror, reverse: reverse)
            return try SHA256.hash(data: Data(contentsOf: file)).map { String(format: "%02x", $0) }.joined()
        }
        let normal = try await fixture("87001")
        let flipped = try await fixture("87002", mirror: true)
        let reversed = try await fixture("87003", reverse: true)
        try FileManager.default.copyItem(at: root.appendingPathComponent("87001.mp4"),
                                         to: root.appendingPathComponent("87004.mp4"))
        try FileManager.default.copyItem(at: root.appendingPathComponent("87003.mp4"),
                                         to: root.appendingPathComponent("87006.mp4"))
        let train = ["clip": "87001", "sha256": normal, "partition": "train"]
        let tuning = ["clip": "87003", "sha256": reversed, "partition": "tuning"]
        let mirror = ["clip": "87002", "sha256": flipped, "partition": "test"]
        let identical = ["clip": "87004", "sha256": normal, "partition": "test"]
        let tuningCopy = ["clip": "87006", "sha256": reversed, "partition": "test"]

        func check(_ rows: [[String: Any]], exit: Int32, expected: [String: Int] = [:]) throws {
            let manifest = root.appendingPathComponent("input.json")
            try JSONSerialization.data(withJSONObject: rows).write(to: manifest)
            let command = Process()
            command.executableURL = URL(fileURLWithPath: CommandLine.arguments[1])
            command.arguments = [manifest.path, root.path]
            let output = Pipe(), errors = Pipe()
            command.standardOutput = output
            command.standardError = errors
            try command.run()
            command.waitUntilExit()
            let result = output.fileHandleForReading.readDataToEndOfFile()
            let error = errors.fileHandleForReading.readDataToEndOfFile()
            precondition(command.terminationStatus == exit)
            if exit == 1 {
                precondition(result.isEmpty && String(decoding: error, as: UTF8.self) ==
                    "Overlap screen failed. No complete result.\n")
            } else {
                let counts = try JSONDecoder().decode([String: Int].self, from: result)
                precondition(error.isEmpty && expected == counts)
            }
        }
        try check([tuning, mirror], exit: 0, expected: [
            "developmentClips": 1, "testClips": 1, "crossPairs": 1, "withinTestPairs": 0,
            "crossFlagged": 0, "withinTestFlagged": 0, "flagged": 0
        ])
        try check([train, mirror, tuning, identical, tuningCopy], exit: 2, expected: [
            "developmentClips": 2, "testClips": 3, "crossPairs": 6, "withinTestPairs": 3,
            "crossFlagged": 3, "withinTestFlagged": 1, "flagged": 4
        ])
        try check([train, mirror, mirror], exit: 1)
        try check([train, tuning], exit: 1)
        try check([mirror, identical], exit: 1)
        try check([train, ["clip": "87002", "sha256": reversed, "partition": "test"]], exit: 1)
        try check([train, ["clip": "87002", "sha256": flipped, "partition": "test", "frames": 17]], exit: 1)
        try check([train, ["clip": "87002", "sha256": flipped, "partition": "other"]], exit: 1)
        try check([train, ["clip": "../01", "sha256": flipped, "partition": "test"]], exit: 1)
        try FileManager.default.createSymbolicLink(at: root.appendingPathComponent("87005.mp4"),
                                                   withDestinationURL: root.appendingPathComponent("87002.mp4"))
        try check([train, ["clip": "87005", "sha256": flipped, "partition": "test"]], exit: 1)
        print("Overlap checks passed")
    }

    static func thresholds() throws {
        let size = LumaSequence.bins * LumaSequence.area
        let source = try LumaSequence([UInt8](repeating: 100, count: size))
        func match(_ value: UInt8, every interval: Int = 1) throws -> Bool {
            var pixels = [UInt8](repeating: 100, count: size)
            // Only change the last frame. A whole-clip average would miss this failure.
            for i in stride(from: size - LumaSequence.area, to: size, by: interval) { pixels[i] = value }
            return try source.matches(LumaSequence(pixels))
        }
        let atMAE = try match(102), aboveMAE = try match(103)
        let atRMSE = try match(106, every: 4), aboveRMSE = try match(107, every: 4)
        precondition(atMAE && !aboveMAE && atRMSE && !aboveRMSE)
    }

    static func writeVideo(_ file: URL, mirror: Bool, reverse: Bool) async throws {
        let w = 120, h = 96
        let writer = try AVAssetWriter(outputURL: file, fileType: .mp4)
        let input = AVAssetWriterInput(mediaType: .video, outputSettings: [
            AVVideoCodecKey: AVVideoCodecType.h264, AVVideoWidthKey: w, AVVideoHeightKey: h,
            AVVideoCompressionPropertiesKey: [AVVideoAverageBitRateKey: 4_000_000]
        ])
        let adaptor = AVAssetWriterInputPixelBufferAdaptor(assetWriterInput: input,
            sourcePixelBufferAttributes: [kCVPixelBufferPixelFormatTypeKey as String: kCVPixelFormatType_32BGRA])
        writer.add(input)
        guard writer.startWriting() else { throw writer.error ?? OverlapError.video }
        writer.startSession(atSourceTime: .zero)
        let deadline = Date().addingTimeInterval(10)
        for i in 0..<16 {
            while !input.isReadyForMoreMediaData {
                guard Date() < deadline && writer.status == .writing else { throw writer.error ?? OverlapError.video }
                try await Task.sleep(for: .milliseconds(2))
            }
            var image: CVPixelBuffer?
            guard CVPixelBufferCreate(nil, w, h, kCVPixelFormatType_32BGRA, nil, &image) == kCVReturnSuccess,
                  let image, CVPixelBufferLockBaseAddress(image, []) == kCVReturnSuccess,
                  let base = CVPixelBufferGetBaseAddress(image) else { throw OverlapError.video }
            let pixels = base.assumingMemoryBound(to: UInt8.self)
            for y in 0..<h {
                for x in 0..<w {
                    let index = y * CVPixelBufferGetBytesPerRow(image) + 4 * x
                    let value = UInt8(20 + (mirror ? w - 1 - x : x) + 5 * (reverse ? 15 - i : i) + y / 4)
                    pixels[index] = value
                    pixels[index + 1] = value
                    pixels[index + 2] = value
                    pixels[index + 3] = 255
                }
            }
            CVPixelBufferUnlockBaseAddress(image, [])
            guard adaptor.append(image, withPresentationTime: CMTime(value: Int64(i), timescale: 16))
            else { throw writer.error ?? OverlapError.video }
        }
        writer.endSession(atSourceTime: CMTime(value: 16, timescale: 16))
        input.markAsFinished()
        await writer.finishWriting()
        guard writer.status == .completed else { throw writer.error ?? OverlapError.video }
    }
}
