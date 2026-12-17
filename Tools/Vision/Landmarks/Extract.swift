import AVFoundation
import CryptoKit
import Foundation

enum InputError: Error { case usage, source, video, output }

/// Only the pinned production references are eligible. All are train-locked by split_slovo.py.
struct Reference: Decodable {
    static let referencesSHA = "7687236498c0e7708c49e9c716dae77f338885d6ef402ee0b13c4a48ae41a935"
    static let reportSHA = "f376fcb17466266c7bbeaddecd13dbddbc8b180514ac7a777e7c14044f22be2b"
    static let splitSHA = "ada54b4efb95a9f3ce56418db92039a7ec0fa718138255e4c831bde6483abe3d"

    let clip: String
    let frames: Int
    let sha256: String

    static func verify(_ data: Data, expected: String) throws {
        let actual = SHA256.hash(data: data).map { String(format: "%02x", $0) }.joined()
        guard actual == expected else { throw InputError.source }
    }

    static func read(_ references: Data, split: Data) throws -> [Reference] {
        try verify(references, expected: referencesSHA)
        try verify(split, expected: reportSHA)
        guard let report = try JSONSerialization.jsonObject(with: split) as? [String: Any],
              report["version"] as? String == "slovo-split-v1",
              report["annotation_order_split_sha256"] as? String == splitSHA,
              report["signer_overlap"] as? Int == 0,
              report["reference_clips_locked"] as? Int == 104 else { throw InputError.source }
        return try JSONDecoder().decode([Reference].self, from: references)
    }

    func extract(from url: URL, observe: ((Int, CVPixelBuffer, Sample) throws -> Void)? = nil) async throws -> Timeline {
        try Self.verify(Data(contentsOf: url), expected: sha256)
        let asset = AVURLAsset(url: url)
        let tracks = try await asset.loadTracks(withMediaType: .video)
        // The frozen inputs are upright. A changed orientation requires a new review.
        guard tracks.count == 1, try await tracks[0].load(.preferredTransform) == .identity
        else { throw InputError.video }
        let reader = try AVAssetReader(asset: asset)
        let output = AVAssetReaderTrackOutput(track: tracks[0], outputSettings: [
            kCVPixelBufferPixelFormatTypeKey as String: kCVPixelFormatType_32BGRA
        ])
        guard reader.canAdd(output) else { throw InputError.video }
        reader.add(output)
        guard reader.startReading() else { throw InputError.video }
        var timeline = Timeline()
        var start: CMTime?
        let detector = Detector()
        while let sample = output.copyNextSampleBuffer() {
            try autoreleasepool {
                let pts = CMSampleBufferGetPresentationTimeStamp(sample)
                guard pts.isNumeric, let image = CMSampleBufferGetImageBuffer(sample)
                else { throw InputError.video }
                let origin = start ?? pts
                start = origin
                let delta = CMTimeConvertScale(pts - origin, timescale: 1_000_000, method: .default)
                guard delta.isNumeric else { throw InputError.video }
                let signals = try detector.read(image, mirrored: false)
                let sample = Sample(timeUS: delta.value, signals: signals)
                try timeline.append(sample)
                try observe?(timeline.samples.count - 1, image, sample)
            }
        }
        guard reader.status == .completed, timeline.samples.count == frames, frames > 0
        else { throw InputError.video }
        return timeline
    }
}

private struct SequenceFile: Encodable {
    let schema = "slovo-vision-2d-v1"
    let partition = "train"
    let provisional = true
    let splitSHA = Reference.splitSHA
    let sourceSHA: String
    let timeline: Timeline
}

#if !LANDMARK_TESTS && !PARITY_PACK && !DEVELOPMENT_PACK
@main
#endif
enum Extract {
    static func main() async {
        do { try await run() }
        catch {
            // Raw decoder errors can contain source paths and identifiers.
            let reason = (error as? InputError).map { String(describing: $0) } ?? "invalid input or extraction"
            FileHandle.standardError.write(Data("Extraction failed (\(reason)). Discard incomplete output.\n".utf8))
            exit(1)
        }
    }

    static func run() async throws {
        let args = CommandLine.arguments
        guard (4...5).contains(args.count), let count = Int(args[3]), (1...100).contains(count)
        else { throw InputError.usage }
        let root = URL(fileURLWithPath: args[1], isDirectory: true)
        let selection = try Reference.read(Data(contentsOf: root.appendingPathComponent("Records/Clips.json")),
                                           split: Data(contentsOf: URL(fileURLWithPath: args[2])))
        let directory = args.count == 5 ? try privateDirectory(args[4]) : nil
        let encoder = JSONEncoder()
        encoder.outputFormatting = [.sortedKeys]
        var frames = 0, hands = 0, faces = 0, bodies = 0
        for take in selection.prefix(count) {
            let timeline = try await take.extract(from: root.appendingPathComponent("Reference/\(take.clip).mp4"))
            for sample in timeline.samples {
                frames += 1
                let mask = sample.signals.mask
                if mask[0..<42].contains(true) { hands += 1 }
                if mask[42..<50].contains(true) { bodies += 1 }
                if mask[50..<59].contains(true) { faces += 1 }
            }
            if let directory {
                let payload = SequenceFile(sourceSHA: take.sha256, timeline: timeline)
                try encoder.encode(payload).write(to: directory.appendingPathComponent("\(take.clip).json"),
                                                  options: .withoutOverwriting)
            }
        }
        if let directory {
            try Data(Reference.splitSHA.utf8).write(to: directory.appendingPathComponent("COMPLETE"),
                                                  options: .withoutOverwriting)
        }
        print("Training references \(count), frames \(frames), any hand \(hands), body \(bodies), face \(faces)")
    }

    static func privateDirectory(_ path: String) throws -> URL {
        guard path.hasPrefix("/"), !path.utf8.contains(0) else { throw InputError.output }
        let supplied = URL(fileURLWithPath: path, isDirectory: true)
        var ancestor = supplied.deletingLastPathComponent().resolvingSymlinksInPath()
        let folder = ancestor.appendingPathComponent(supplied.lastPathComponent, isDirectory: true)
        while ancestor.path != "/" {
            guard !FileManager.default.fileExists(atPath: ancestor.appendingPathComponent(".git").path)
            else { throw InputError.output }
            ancestor.deleteLastPathComponent()
        }
        guard mkdir(folder.path, 0o700) == 0 else { throw InputError.output }
        return folder
    }
}
