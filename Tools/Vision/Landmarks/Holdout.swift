import Foundation

/// Dedicated read-only selection. Never mark a test sequence as training or tuning.
@main
enum Holdout {
    static let manifestSHA = "d925a4c6decf5a3c9b46d812c986770071cd0ee912b69667b30bc10566683df6"

    static func main() async {
        umask(0o077)
        do {
            let args = CommandLine.arguments
            guard args.count == 5, let lane = Int(args[4]), (0..<4).contains(lane)
            else { throw InputError.usage }
            let data = try Data(contentsOf: URL(fileURLWithPath: args[1]))
            try Reference.verify(data, expected: manifestSHA)
            let rows = try JSONDecoder().decode([Development.Row].self, from: data)
            guard rows.count == 181, rows.allSatisfy({ $0.partition == "test" })
            else { throw InputError.source }
            let video = URL(fileURLWithPath: args[2], isDirectory: true)
            let out = try Extract.privateDirectory(args[3])
            try await Development.extract(rows, from: video, into: out, lane: lane, count: 4)
        } catch {
            FileHandle.standardError.write(Data("Holdout extraction failed. No evaluation.\n".utf8))
            exit(1)
        }
    }
}
