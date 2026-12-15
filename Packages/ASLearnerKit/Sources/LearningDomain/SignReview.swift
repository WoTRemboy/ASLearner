import Foundation

/// Publication is independent of the owner's provisional prototype catalogue.
public struct SignReview: Sendable {
    public struct Reference: Equatable, Sendable {
        public let sign: GestureType
        public let source: String
        public let revision: String
        public let meaning: String
        public let movement: String
        public let acceptedVariants: [String]
        public let approval: String
        public let requiredEvidence: EvidenceKind?

        /// Unknown evidence requirements allow rehearsal only.
        public init?(
            sign: GestureType, source: String, revision: String, meaning: String,
            movement: String, acceptedVariants: [String], approval: String,
            requiredEvidence: EvidenceKind?
        ) {
            let fields = [source, revision, meaning, movement, approval] + acceptedVariants
            guard !acceptedVariants.isEmpty, fields.allSatisfy(hasContent) else { return nil }
            self.sign = sign
            self.source = source
            self.revision = revision
            self.meaning = meaning
            self.movement = movement
            self.acceptedVariants = acceptedVariants
            self.approval = approval
            self.requiredEvidence = requiredEvidence
        }
    }

    public enum Decision: Sendable {
        case pending(GestureType)
        case rejected(GestureType)
        case approved(Reference)

        fileprivate var sign: GestureType {
            switch self {
            case .pending(let sign), .rejected(let sign): sign
            case .approved(let reference): reference.sign
            }
        }
    }

    /// The version identifies the deployed model and its configuration.
    public struct Assessor: Equatable, Sendable {
        public let version: String
        public let evidence: EvidenceKind

        public init?(version: String, evidence: EvidenceKind) {
            guard hasContent(version) else { return nil }
            self.version = version
            self.evidence = evidence
        }
    }

    public struct Validation: Equatable, Sendable {
        public let reference: Reference
        public let assessor: Assessor
        public let report: String

        public init?(reference: Reference, assessor: Assessor, report: String) {
            guard hasContent(report), assessor.evidence == reference.requiredEvidence else { return nil }
            self.reference = reference
            self.assessor = assessor
            self.report = report
        }
    }

    public enum Lesson: Equatable, Sendable {
        case rehearsal(Reference)
        case assessable(Validation)

        /// Only assessable material may supply a required practice target.
        public var assessment: Validation? {
            guard case let .assessable(validation) = self else { return nil }
            return validation
        }
    }

    private let decisions: [GestureType: [Decision]]
    private let validations: [Validation]

    public init(decisions: [Decision], validations: [Validation] = []) {
        self.decisions = Dictionary(grouping: decisions, by: \.sign)
        self.validations = validations
    }

    /// Match the complete reference so a change of form also invalidates an old report.
    public func lessons(for signs: [GestureType], using assessor: Assessor? = nil) -> [Lesson] {
        signs.compactMap { sign in
            guard let records = decisions[sign], records.count == 1,
                  case let .approved(reference) = records[0] else { return nil }
            guard let assessor, let match = validations.first(where: {
                $0.reference == reference && $0.assessor == assessor
            }) else { return .rehearsal(reference) }
            return .assessable(match)
        }
    }
}

private func hasContent(_ value: String) -> Bool {
    !value.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty
}
