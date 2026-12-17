import Foundation
import Testing
@testable import ASLearner

struct MotionScorerTests {
    @Test func rejectsMissingOrSubstitutedManifest() throws {
        let manager = FileManager.default
        let directory = manager.temporaryDirectory.appendingPathComponent(UUID().uuidString, isDirectory: true)
        try manager.createDirectory(at: directory, withIntermediateDirectories: false)
        defer { try? manager.removeItem(at: directory) }
        #expect(throws: (any Error).self) { _ = try MotionScorer.load(from: directory) }
        for file in ["manifest.json", "adapter.json", "Scores.mlmodel", "Ending.mlmodel"] {
            try Data("{}".utf8).write(to: directory.appendingPathComponent(file))
        }
        #expect(throws: (any Error).self) { _ = try MotionScorer.load(from: directory) }
        let manifest = directory.appendingPathComponent("manifest.json")
        try manager.removeItem(at: manifest)
        try manager.createSymbolicLink(at: manifest, withDestinationURL: directory.appendingPathComponent("adapter.json"))
        #expect(throws: (any Error).self) { _ = try MotionScorer.load(from: directory) }
    }

    @Test func maskedCoordinatesClipBeforeBlockWeighting() {
        let output = MotionScoringPolicy.normalize(
            [.nan, 9, -7], means: [1, 0, 0], scales: [1, 2, 1], weight: 0.5)
        #expect(output == [0, 0.5, -0.5])
        let tiny = MotionScoringPolicy.normalize([0.01], means: [0], scales: [1], weight: 0.25)
        #expect(tiny == [0.05])
    }

    @Test func exactTreeCutoffsStayOnTheLeft() {
        let cuts = [-0.5, 0.25, 1.0]
        for (i, cut) in cuts.enumerated() {
            #expect(MotionScoringPolicy.rank(cut.nextDown, cuts: cuts) == i)
            #expect(MotionScoringPolicy.rank(cut, cuts: cuts) == i)
            #expect(MotionScoringPolicy.rank(cut.nextUp, cuts: cuts) == i + 1)
        }
        #expect(MotionScoringPolicy.rank(2, cuts: []) == 0)
    }

    @Test func admissionUsesSignerWeightingAndOnlyBackgroundStyles() {
        let counts = ["B": 4, "no_event": 3, "A": 2]
        // A costs 2.0, B costs 4.5. Background minimum is 3.0, exactly at the ratio cutoff.
        let costs: [Double] = [2, 2, 5, 6, 7, 4, 1, 9, 3]
        #expect(MotionScoringPolicy.admitted(costs, counts: counts))
        var low = costs
        low[8] = 3.0.nextDown
        #expect(!MotionScoringPolicy.admitted(low, counts: counts))
        var tie = costs
        tie.replaceSubrange(2..<6, with: [2, 2, 2, 2])
        #expect(!MotionScoringPolicy.admitted(tie, counts: counts))
        #expect(!MotionScoringPolicy.admitted(costs + [0], counts: counts))
        #expect(!MotionScoringPolicy.admitted([.nan, 2, 3], counts: counts))
        #expect(!MotionScoringPolicy.admitted(costs, counts: ["A": 2, "B": 7]))
    }

    @Test func resumedDecisionPreservesIdentityAndBothThresholds() {
        func vote(_ previous: Double, _ ending: Double, _ resumed: Bool = true) -> MotionVote {
            MotionScoringPolicy.vote([0.1, 0.8], labels: ["A", "B"],
                                     previous: previous, ending: ending, resumed: resumed)
        }
        let identity = MotionVote(identity: "B", accepted: nil)
        let admitted = MotionVote(identity: "B", accepted: "B")
        #expect(vote(0.43, 0.45) == admitted)
        #expect(vote(0.43.nextDown, 0.45) == identity)
        #expect(vote(0.43, 0.45.nextDown) == identity)
        #expect(vote(0.80, 0.55.nextDown, false) == identity)
        #expect(vote(0, 0.55, false) == admitted)
        #expect(vote(.nan, 0.95) == .empty)
        #expect(vote(0.99, .infinity) == .empty)
    }

    @Test func tiedOrMissingIdentityNeverSuppliesAVote() {
        for scores: [Double] in [[0, 0], [.nan, 1], [1], []] {
            let vote = MotionScoringPolicy.vote(scores, labels: ["A", "B"], previous: 1, ending: 1, resumed: true)
            #expect(vote == .empty)
        }
    }
}
