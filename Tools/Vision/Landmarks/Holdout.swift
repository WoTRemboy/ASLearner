import AVFoundation
import Foundation

/// Dedicated read-only selection. Never mark a test sequence as training or tuning.
@main
enum Holdout {
    static let manifestSHA = "d925a4c6decf5a3c9b46d812c986770071cd0ee912b69667b30bc10566683df6"

    // One pre-score source-integrity failure in the hash-pinned manifest.
    // Do not send this clip or any derived control to the classifier.
    static func verifyShortTrack(_ row: Development.Row, video: URL) async throws {
        guard row.frames == 98 else { throw InputError.source }
        let url = video.appendingPathComponent(row.clip + ".mp4")
        let info = try url.resourceValues(forKeys: [.isRegularFileKey, .isSymbolicLinkKey])
        guard info.isRegularFile == true, info.isSymbolicLink == false else { throw InputError.source }
        try Reference.verify(Data(contentsOf: url), expected: row.sha256)
        let asset = AVURLAsset(url: url)
        let tracks = try await asset.loadTracks(withMediaType: .video)
        guard tracks.count == 1 else { throw InputError.video }
        let reader = try AVAssetReader(asset: asset)
        let output = AVAssetReaderTrackOutput(track: tracks[0], outputSettings: nil)
        guard reader.canAdd(output) else { throw InputError.video }
        reader.add(output)
        guard reader.startReading() else { throw InputError.video }
        var samples = 0
        while let sample = output.copyNextSampleBuffer() { samples += CMSampleBufferGetNumSamples(sample) }
        guard reader.status == .completed, samples == 53 else { throw InputError.video }
    }

    static func main() async {
        umask(0o077)
        do {
            let args = CommandLine.arguments
            guard args.count == 5, let lane = Int(args[4]), (0..<4).contains(lane)
            else { throw InputError.usage }
            let data = try Data(contentsOf: URL(fileURLWithPath: args[1]))
            try Reference.verify(data, expected: manifestSHA)
            var rows = try JSONDecoder().decode([Development.Row].self, from: data)
            guard rows.count == 181, rows.allSatisfy({ $0.partition == "test" })
            else { throw InputError.source }
            let video = URL(fileURLWithPath: args[2], isDirectory: true)
            let short = rows.remove(at: 11)
            if lane == 0 { try await verifyShortTrack(short, video: video) }
            let out = try Extract.privateDirectory(args[3])
            try await Development.extract(rows, from: video, into: out, lane: lane, count: 4)
        } catch {
            FileHandle.standardError.write(Data("Holdout extraction failed. No evaluation.\n".utf8))
            exit(1)
        }
    }
}
