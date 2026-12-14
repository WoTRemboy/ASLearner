import CryptoKit
import Foundation
import LearningDomain
import LearningProgress

/// Outcomes and rewards are committed together. No observations, images or video enter the file.
struct ProgressSnapshot: Codable, Equatable {
    enum Outcome: String, Codable { case skipped, accepted, completed }

    let version: Int
    var revision: UUID?
    var onboarding = false
    var moduleID: String?
    var progress = ProgressState()
    var pendingSkips: Set<String> = []
    var attempts: [UUID: Outcome] = [:]

    init(version: Int = 1) {
        self.version = version
    }

    static func migrate(_ defaults: UserDefaults) -> Self {
        var snapshot = Self()
        snapshot.onboarding = defaults.bool(forKey: Texts.UserDefaults.skipOnboarding)
        if let data = defaults.data(forKey: Texts.UserDefaults.quizMistakes),
           let entries = try? JSONDecoder().decode([LegacyMistake].self, from: data) {
            snapshot.progress.quizMistakes = entries.compactMap(\.value).filter {
                $0.attempts > 0 && $0.attempts < Int.max
            }
        }
        return snapshot
    }

    private struct LegacyMistake: Decodable {
        let value: QuizMistakeRecord?
        init(from decoder: Decoder) {
            value = try? QuizMistakeRecord(from: decoder)
        }
    }
}

/// Main-actor access serializes read/compare/replace across app scenes.
/// Both copies belong to the same atomic replacement. A damaged record can be
/// recovered without replaying rewards or rolling back to an earlier attempt.
struct ProgressStore {
    enum Failure: Error { case damaged, unsupportedVersion, staleRevision }

    let url: URL
    static let local = Self(url: URL.applicationSupportDirectory
        .appending(path: "LearningProgress", directoryHint: .isDirectory)
        .appending(path: "snapshot"))

    func load() throws -> ProgressSnapshot? {
        let data: Data
        do {
            data = try Data(contentsOf: url)
        } catch CocoaError.fileReadNoSuchFile {
            return nil
        }

        for line in data.split(separator: 0x0A) {
            guard let copy = try? JSONDecoder().decode(Copy.self, from: Data(line)),
                  copy.digest == Data(SHA256.hash(data: copy.payload)) else { continue }
            let snapshot = try JSONDecoder().decode(ProgressSnapshot.self, from: copy.payload)
            guard snapshot.version == 1 else { throw Failure.unsupportedVersion }
            return snapshot
        }
        throw Failure.damaged
    }

    func commit(_ candidate: ProgressSnapshot) throws -> ProgressSnapshot {
        guard try load()?.revision == candidate.revision else { throw Failure.staleRevision }
        var snapshot = candidate
        snapshot.revision = UUID()
        let payload = try JSONEncoder().encode(snapshot)
        let copy = Copy(payload: payload, digest: Data(SHA256.hash(data: payload)))
        let record = try JSONEncoder().encode(copy)
        var directory = url.deletingLastPathComponent()
        try FileManager.default.createDirectory(at: directory, withIntermediateDirectories: true)
        var flags = URLResourceValues()
        flags.isExcludedFromBackup = true
        try directory.setResourceValues(flags)
        try (record + Data([0x0A]) + record).write(to: url, options: [.atomic, .completeFileProtection])
        return snapshot
    }

    private struct Copy: Codable {
        let payload: Data
        let digest: Data
    }
}
