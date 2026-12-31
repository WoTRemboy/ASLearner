import Foundation
@testable import ASLearner

@MainActor
enum StoreCheck {
    /// Use a separate temporary profile for this test.
    static func run() throws {
        let manager = FileManager.default
        let folder = URL.temporaryDirectory.appending(path: UUID().uuidString, directoryHint: .isDirectory)
        let file = folder.appending(path: "Schedule.json")
        defer { try? manager.removeItem(at: folder) }

        func rejected(_ change: () throws -> Void) -> Bool {
            do { try change() } catch { return true }
            return false
        }

        let invalid = PracticeContent.Invalid.content
        let memory = PracticeMemory(file: file)
        guard !memory.broken, !memory.enabled, !manager.fileExists(atPath: file.path) else { throw invalid }
        try memory.setEnabled(true)
        let key = CardKey(lesson: 1, sign: 0)
        let now = Date(timeIntervalSince1970: 1_800_000_000)
        func makeBatch() -> RecallBatch {
            RecallBatch(generation: memory.generation, started: now, ended: now, daily: false,
                        events: [RecallEvent(key: key, signal: .request, time: now)])
        }
        let batch = makeBatch()
        let first = try Data(contentsOf: file)
        let damage = Data("damaged".utf8)
        try damage.write(to: file)
        guard rejected({ try memory.commit(batch) }), memory.generation == batch.generation,
              memory.habits?.total == 0, memory.habits?.goalsReached == 0, memory.experience?.total == 0,
              rejected({ try memory.setGoal(3, generation: memory.generation) }), memory.habits?.target == 1,
              memory.schedule.records.isEmpty, try Data(contentsOf: file) == damage else { throw invalid }
        try first.write(to: file)
        guard let receipt = try memory.commit(batch), receipt.newAwards == [.first, .goal],
              receipt.xp?.awarded == 15, receipt.reached, receipt.streak == 1 else { throw invalid }
        let saved = memory.schedule
        guard saved.records[key]?.reason == .request, rejected({ try memory.commit(batch) }),
              PracticeMemory(file: file).schedule == saved, PracticeMemory(file: file).experience?.total == 15,
              try folder.resourceValues(forKeys: [.isExcludedFromBackupKey]).isExcludedFromBackup == true else {
            throw invalid
        }

        let pending = makeBatch()
        try memory.setEnabled(false)
        let paused = PracticeMemory(file: file)
        guard !paused.enabled, paused.schedule.records.isEmpty, rejected({ try memory.commit(makeBatch()) }) else {
            throw invalid
        }
        try memory.setEnabled(true)
        guard memory.schedule == saved, rejected({ try memory.commit(pending) }) else { throw invalid }
        let stale = makeBatch()
        try memory.erase()
        try memory.setEnabled(true)
        guard memory.schedule.records.isEmpty, rejected({ try memory.commit(stale) }) else { throw invalid }

        let bytes = try Data(contentsOf: file)
        guard let original = try JSONSerialization.jsonObject(with: bytes) as? [String: Any] else { throw invalid }
        var badFiles = [damage, Data(count: 65_537)]
        for (key, value) in ["version": 10, "pin": "obsolete", "checksum": "AAAA"] as [String: Any] {
            var changed = original
            changed[key] = value
            badFiles.append(try JSONSerialization.data(withJSONObject: changed))
        }
        for bad in badFiles {
            try bad.write(to: file)
            memory.reload()
            guard memory.broken, !memory.enabled, memory.schedule.records.isEmpty,
                  rejected({ try memory.setEnabled(true) }), try Data(contentsOf: file) == bad else { throw invalid }
        }
        try memory.erase()
        guard !manager.fileExists(atPath: file.path), !memory.broken, !memory.enabled,
              PracticeMemory(file: file).schedule.records.isEmpty else { throw invalid }
    }
}
