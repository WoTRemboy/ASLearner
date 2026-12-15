import LearningDomain
import Testing

struct SignReviewTests {
    private func fixture(
        _ sign: GestureType = .yes, version: String = "v1",
        variants: [String] = ["fixture form"], evidence: EvidenceKind? = .motion
    ) throws -> SignReview.Reference {
        try #require(SignReview.Reference(
            sign: sign, source: "fixture", revision: version, meaning: "example",
            movement: "fixture movement", acceptedVariants: variants,
            approval: "fixture approval", requiredEvidence: evidence
        ))
    }

    @Test func onlyUnambiguousApprovalsAreVisibleInLessonOrder() throws {
        let first = try fixture()
        let second = try fixture(.hello)
        let disputed = try fixture(.help)
        let review = SignReview(decisions: [
            .pending(.no), .approved(first), .rejected(.please),
            .approved(disputed), .pending(.help), .approved(second)
        ])
        let lessons = review.lessons(for: [.learn, .hello, .please, .no, .yes, .help])
        #expect(lessons == [.rehearsal(second), .rehearsal(first)])
        #expect(lessons.compactMap(\.assessment).isEmpty)
    }

    @Test func unknownOrInsufficientEvidenceCannotEnableAssessment() throws {
        let motion = try fixture()
        let unknown = try fixture(.hello, evidence: nil)
        let pose = try #require(SignReview.Assessor(version: "pose-v1", evidence: .pose))
        #expect(SignReview.Validation(reference: motion, assessor: pose, report: "fixture") == nil)
        #expect(SignReview.Validation(reference: unknown, assessor: pose, report: "fixture") == nil)
        let review = SignReview(decisions: [.approved(motion), .approved(unknown)])
        #expect(review.lessons(for: [.yes, .hello], using: pose) == [.rehearsal(motion), .rehearsal(unknown)])
    }

    @Test func reportsRequireTheExactReferenceAndAvailableAssessor() throws {
        let sign = try fixture()
        let other = try fixture(.no)
        let assessor = try #require(SignReview.Assessor(version: "a", evidence: .motion))
        let replacement = try #require(SignReview.Assessor(version: "b", evidence: .motion))
        let report = try #require(SignReview.Validation(reference: sign, assessor: assessor, report: "fixture"))
        let review = SignReview(decisions: [.approved(sign), .approved(other)], validations: [report])
        let lessons = review.lessons(for: [.no, .yes], using: assessor)
        #expect(lessons == [.rehearsal(other), .assessable(report)])
        #expect(lessons.compactMap(\.assessment) == [report])
        #expect(review.lessons(for: [.yes]) == [.rehearsal(sign)])
        #expect(review.lessons(for: [.yes], using: replacement) == [.rehearsal(sign)])
        for changed in [try fixture(version: "v2"), try fixture(variants: ["another form"])] {
            let updated = SignReview(decisions: [.approved(changed)], validations: [report])
            #expect(updated.lessons(for: [.yes], using: assessor) == [.rehearsal(changed)])
        }
        let withdrawn = SignReview(decisions: [.rejected(.yes)], validations: [report])
        #expect(withdrawn.lessons(for: [.yes], using: assessor).isEmpty)
    }

    @Test func incompleteReferencesAndEmptyReportsAreRejected() throws {
        for variants in [[], [" "], ["one", "\n"]] {
            #expect(SignReview.Reference(
                sign: .yes, source: "fixture", revision: "1", meaning: "example", movement: "description",
                acceptedVariants: variants, approval: "fixture approval", requiredEvidence: .pose
            ) == nil)
        }
        #expect(SignReview.Assessor(version: "  ", evidence: .pose) == nil)
        let pose = try #require(SignReview.Assessor(version: "a", evidence: .pose))
        let reference = try fixture(evidence: .pose)
        #expect(SignReview.Validation(reference: reference, assessor: pose, report: "\n") == nil)
        #expect(SignReview.Validation(reference: reference, assessor: pose, report: "fixture") != nil)
    }
}
