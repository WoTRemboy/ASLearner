import Foundation

/// A separate, development-only executable. The reference and phone CLIs keep their original pins.
#if !HOLDOUT
@main
#endif
enum Development {
    // Canonical KAN-99 assignment including source hashes, signer groups and course labels.
    static let cohortSHA = "4ed2b9617cef90a4b1b04444f4da7f578bb64178715493fdbcca50a185c74590"

    struct Row: Decodable {
        let clip: String
        let sha256: String
        let partition: String
        let frames: Int
    }

    struct Sequence: Encodable {
        let schema = "slovo-vision-2d-v1"
        let partition: String
        let provisional = true
        let splitSHA = Reference.splitSHA
        let sourceSHA: String
        let timeline: Timeline
    }

    static func main() async {
        umask(0o077)
        do { try await run(CommandLine.arguments) }
        catch {
            FileHandle.standardError.write(Data("Development extraction failed. Discard incomplete output.\n".utf8))
            exit(1)
        }
    }

    static func run(_ args: [String]) async throws {
        guard args.count == 6 else { throw InputError.usage }
        let manifest = try Data(contentsOf: URL(fileURLWithPath: args[1]))
        try Reference.verify(manifest, expected: cohortSHA)
        let rows = try JSONDecoder().decode([Row].self, from: manifest)
        guard Set(rows.map(\.sha256)).count == rows.count, rows.count == 1214,
              rows.allSatisfy({ ["train", "tuning"].contains($0.partition) })
        else { throw InputError.source }

        let video = URL(fileURLWithPath: args[2], isDirectory: true)
        guard let lane = Int(args[4]), let count = Int(args[5]),
              (1...4).contains(count), (0..<count).contains(lane) else { throw InputError.usage }
        let out = try Extract.privateDirectory(args[3])
        try await extract(rows, from: video, into: out, lane: lane, count: count)
    }

    // Keep exactly one Vision stream per process. Concurrent in-process
    // requests changed the detected hands and body on identical videos.
    static func extract(_ rows: [Row], from video: URL, into out: URL, lane: Int, count: Int) async throws {
        let encoder = JSONEncoder()
        encoder.outputFormatting = [.sortedKeys]
        for i in stride(from: lane, to: rows.count, by: count) {
            let row = rows[i]
            let source = video.appendingPathComponent(row.clip + ".mp4")
            let details = try source.resourceValues(forKeys: [.isRegularFileKey, .isSymbolicLinkKey])
            guard details.isRegularFile == true, details.isSymbolicLink != true else { throw InputError.source }
            let ref = Reference(clip: row.clip, frames: row.frames, sha256: row.sha256)
            let timeline = try await ref.extract(from: source)
            let record = Sequence(partition: row.partition, sourceSHA: row.sha256, timeline: timeline)
            let bytes = try encoder.encode(record)
            try bytes.write(to: out.appendingPathComponent(row.sha256 + ".json"), options: .withoutOverwriting)
        }
    }
}
