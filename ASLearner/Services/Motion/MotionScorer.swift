import CoreML
import CryptoKit
import Foundation

/// A vote compares Slovo source IDs. Neither field represents a graded learner result.
nonisolated struct MotionVote: Equatable, Sendable {
    let identity: String?
    let accepted: String?

    static let empty = MotionVote(identity: nil, accepted: nil)
}

nonisolated private enum MotionScoringError: Error {
    case invalidArtifact
    case invalidInput
    case unavailable
}

/// KAN-103 v1. All operations run on one serial inference worker, outside the UI actor.
nonisolated final class MotionScorer {
    // An independently pinned manifest binds files, policy, IDs, reference models and exporter.
    static let version = "645d1c89e7726319e9393a16f33ec33f45cd9adaa9b220466d9024412dfaced0"

    private let adapter: Adapter
    private let scores: MLModel
    private let ending: MLModel

    private init(adapter: Adapter, scores: MLModel, ending: MLModel) {
        self.adapter = adapter
        self.scores = scores
        self.ending = ending
    }

    private struct Manifest: Decodable {
        let files: [String: String]
    }

    private struct Adapter: Decodable {
        let labels: [String]
        let counts: [String: Int]
        let means, scales: [[Double]]
        let center, spread: [Double]
        let cuts: [[Double]]

        func validate() throws {
            let lengths = [352, 216, 144, 288]
            guard labels.count == 50, Set(labels).count == 50, labels == labels.sorted(),
                  labels.allSatisfy({ $0.utf8.count == 3 && $0.utf8.allSatisfy { (48...57).contains($0) } }),
                  Set(counts.keys) == Set(labels + ["no_event"]),
                  counts.values.allSatisfy({ (2...317).contains($0) }), counts.values.reduce(0, +) == 317,
                  means.map(\.count) == lengths, scales.map(\.count) == lengths,
                  means.joined().allSatisfy(\.isFinite), scales.joined().allSatisfy({ $0.isFinite && $0 > 0 }),
                  center.count == 19, spread.count == 19, center.allSatisfy(\.isFinite),
                  spread.allSatisfy({ $0.isFinite && $0 > 0 }), cuts.count == 65,
                  cuts.allSatisfy({ $0.allSatisfy(\.isFinite) && $0 == Set($0).sorted() }) else {
                throw MotionScoringError.invalidArtifact
            }
        }
    }

    static func load(from folder: URL) throws -> MotionScorer {
        do {
            guard folder.isFileURL, folder.host?.isEmpty != false else { throw MotionScoringError.invalidArtifact }
            let keys = try folder.resourceValues(forKeys: [.isDirectoryKey, .isSymbolicLinkKey])
            let paths = ["Scores.mlmodel", "Ending.mlmodel", "adapter.json"]
            guard keys.isDirectory == true, keys.isSymbolicLink == false,
                  Set(try FileManager.default.contentsOfDirectory(atPath: folder.path))
                    == Set(paths + ["manifest.json"]) else {
                throw MotionScoringError.invalidArtifact
            }

            func read(_ name: String, limit: Int, digest: String?) throws -> Data {
                let url = folder.appendingPathComponent(name)
                let info = try url.resourceValues(forKeys: [.isRegularFileKey, .isSymbolicLinkKey, .fileSizeKey])
                guard info.isRegularFile == true, info.isSymbolicLink == false,
                      let size = info.fileSize, (1...limit).contains(size), let digest else {
                    throw MotionScoringError.invalidArtifact
                }
                let file = try FileHandle(forReadingFrom: url)
                defer { try? file.close() }
                guard let bytes = try file.read(upToCount: limit + 1), bytes.count == size,
                      SHA256.hash(data: bytes).map({ String(format: "%02x", $0) }).joined() == digest else {
                    throw MotionScoringError.invalidArtifact
                }
                return bytes
            }

            let manifest = try read("manifest.json", limit: 32 << 10, digest: version)
            let hashes = try JSONDecoder().decode(Manifest.self, from: manifest).files
            guard Set(hashes.keys) == Set(paths) else { throw MotionScoringError.invalidArtifact }
            let metadata = try read("adapter.json", limit: 256 << 10, digest: hashes["adapter.json"])
            let adapter = try JSONDecoder().decode(Adapter.self, from: metadata)
            try adapter.validate()
            let network = try read("Scores.mlmodel", limit: 5 << 20, digest: hashes["Scores.mlmodel"])
            let trees = try read("Ending.mlmodel", limit: 128 << 10, digest: hashes["Ending.mlmodel"])
            let scores = try compile(network)
            let ending = try compile(trees)
            let dense = scores.modelDescription
            let forest = ending.modelDescription
            guard arrays(dense.inputDescriptionsByName, .float32,
                         ["positions": [1, 180], "visible": [1, 180], "embedding": [1, 1000], "movement": [1, 19]]),
                  arrays(dense.outputDescriptionsByName, .float32,
                         ["costs": [317, 1], "identities": [1, 50], "previous": [1, 1]]),
                  arrays(forest.inputDescriptionsByName, .double, ["ranks": [65]]),
                  forest.outputDescriptionsByName.count == 1, forest.outputDescriptionsByName["value"]?.type == .double
            else { throw MotionScoringError.invalidArtifact }
            return MotionScorer(adapter: adapter, scores: scores, ending: ending)
        } catch {
            // Core ML and file-system errors can contain private paths.
            throw MotionScoringError.invalidArtifact
        }
    }

    private static func arrays(_ specs: [String: MLFeatureDescription],
                               _ type: MLMultiArrayDataType, _ shapes: [String: [Int]]) -> Bool {
        specs.count == shapes.count && shapes.allSatisfy { name, shape in
            guard let field = specs[name], field.type == .multiArray,
                  let spec = field.multiArrayConstraint else { return false }
            return spec.dataType == type && spec.shape.map(\.intValue) == shape
        }
    }

    /// Compile only the bytes verified above, never an externally supplied compiled directory.
    private static func compile(_ bytes: Data) throws -> MLModel {
        let manager = FileManager.default
        let folder = manager.temporaryDirectory.appendingPathComponent(UUID().uuidString, isDirectory: true)
        try manager.createDirectory(at: folder, withIntermediateDirectories: false, attributes: [.posixPermissions: 0o700])
        defer { try? manager.removeItem(at: folder) }
        let url = folder.appendingPathComponent("Model.mlmodel")
        try bytes.write(to: url, options: .withoutOverwriting)
        let compiled = try MLModel.compileModel(at: url)
        defer { try? manager.removeItem(at: compiled) }
        let settings = MLModelConfiguration()
        settings.computeUnits = .cpuOnly
        return try MLModel(contentsOf: compiled, configuration: settings)
    }

    func score(_ features: MotionFeatures?) throws -> MotionVote {
        guard let features, features.ticks >= 21, features.extent > 1e-6,
              features.roughness > 0, features.roughness <= 0.08,
              let blocks = features.blocks, let row = features.ending else { return .empty }
        guard features.ticks <= 256, features.extent.isFinite, features.positions.count == 180,
              features.positions.allSatisfy({ $0?.isFinite ?? true }),
              row.count == 65, row.allSatisfy(\.isFinite),
              blocks.map(\.count) == adapter.means.map(\.count),
              !blocks.joined().contains(where: { $0.isInfinite }) else {
            throw MotionScoringError.invalidInput
        }
        do {
            let weights = [0.35, 0.18, 0.27, 0.20]
            var embedding = [Double]()
            for i in blocks.indices {
                embedding += MotionScoringPolicy.normalize(
                    blocks[i], means: adapter.means[i], scales: adapter.scales[i], weight: weights[i])
            }
            let movement = adapter.center.indices.map { i in
                max(-4.0, min(4.0, (row[i] - adapter.center[i]) / adapter.spread[i]))
            }
            let input = try MLDictionaryFeatureProvider(dictionary: [
                "positions": floats(features.positions.map { $0 ?? 0 }),
                "visible": floats(features.positions.map { $0 == nil ? 0 : 1 }),
                "embedding": floats(embedding), "movement": floats(movement)
            ])
            let out = try scores.prediction(from: input)
            let costs = try values(out, name: "costs", rows: 317, columns: 1)
            let scores = try values(out, name: "identities", rows: 1, columns: 50)
            let previous = try values(out, name: "previous", rows: 1, columns: 1)[0]
            guard MotionScoringPolicy.admitted(costs, counts: adapter.counts) else { return .empty }
            let ranks = try MLMultiArray(shape: [65], dataType: .double)
            for i in row.indices {
                ranks[i] = NSNumber(value: MotionScoringPolicy.rank(row[i], cuts: adapter.cuts[i]))
            }
            let treeInput = try MLDictionaryFeatureProvider(dictionary: ["ranks": ranks])
            guard let result = try ending.prediction(from: treeInput).featureValue(for: "value"),
                  result.type == .double, result.doubleValue.isFinite else { throw MotionScoringError.unavailable }
            let probability = 1.0 / (1.0 + exp(-max(-40.0, min(40.0, result.doubleValue))))
            return MotionScoringPolicy.vote(scores, labels: adapter.labels, previous: previous,
                                            ending: probability, resumed: features.resumed)
        } catch {
            throw MotionScoringError.unavailable
        }
    }

    private func floats(_ values: [Double]) throws -> MLMultiArray {
        let array = try MLMultiArray(shape: [1, NSNumber(value: values.count)], dataType: .float32)
        for (i, value) in values.enumerated() {
            guard Float(value).isFinite else { throw MotionScoringError.invalidInput }
            array[i] = NSNumber(value: Float(value))
        }
        return array
    }

    private func values(_ prediction: MLFeatureProvider, name: String, rows: Int, columns: Int) throws -> [Double] {
        guard let output = prediction.featureValue(for: name)?.multiArrayValue,
              output.dataType == .float32, output.shape.map(\.intValue) == [rows, columns] else {
            throw MotionScoringError.unavailable
        }
        let result = (0..<(rows * columns)).map { i in
            output[[NSNumber(value: i / columns), NSNumber(value: i % columns)]].doubleValue
        }
        guard result.allSatisfy(\.isFinite) else { throw MotionScoringError.unavailable }
        return result
    }
}

nonisolated enum MotionScoringPolicy {
    static func normalize(_ block: [Double], means: [Double], scales: [Double], weight: Double) -> [Double] {
        let z = block.indices.map { i in
            block[i].isNaN ? 0 : max(-3.0, min(3.0, (block[i] - means[i]) / scales[i]))
        }
        let norm = max(0.1, sqrt(z.reduce(0) { $0 + $1 * $1 }))
        return z.map { ((sqrt(weight) * ($0 / norm)) * 1e7).rounded(.toNearestOrEven) / 1e7 }
    }

    /// The exported tree tests rank <= index, so equal cutoffs stay on the left.
    static func rank(_ value: Double, cuts: [Double]) -> Int {
        cuts.prefix { $0 < value }.count
    }

    static func admitted(_ costs: [Double], counts: [String: Int]) -> Bool {
        var offset = 0
        var ranked = [Double]()
        var background: Double?
        guard costs.allSatisfy({ $0.isFinite && $0 >= 0 }) else { return false }
        for label in counts.keys.sorted() {
            guard let n = counts[label], n >= 2, n <= costs.count - offset else { return false }
            let mean = costs[offset]
            let nearest = costs[(offset + 1)..<(offset + n)].sorted().prefix(2)
            offset += n
            if label == "no_event" {
                background = nearest[0]
            } else {
                ranked.append(0.30 * mean + 0.50 * nearest[0] + 0.20 * nearest.reduce(0, +) / Double(nearest.count))
            }
        }
        guard offset == costs.count, let background, ranked.count >= 2 else { return false }
        ranked.sort()
        return ranked[1] > ranked[0] && background / max(ranked[0], 1e-9) >= 1.5
    }

    static func vote(_ scores: [Double], labels: [String], previous: Double, ending: Double, resumed: Bool) -> MotionVote {
        guard scores.count == labels.count, scores.count >= 2, scores.allSatisfy(\.isFinite),
              (0...1).contains(previous), (0...1).contains(ending),
              let best = scores.max(), let i = scores.firstIndex(of: best),
              scores.lastIndex(of: best) == i else { return .empty }
        let threshold = resumed && previous >= 0.43 ? 0.45 : 0.55
        return MotionVote(identity: labels[i], accepted: ending >= threshold ? labels[i] : nil)
    }
}
