# ASLearner 1.0 · Requirements baseline

**Working draft · Updated 17 December 2026**

ASLearner helps a beginner understand and reproduce individual signs in **Russian Sign Language (RSL)** on an iPhone. A learner studies an example, tries it, receives feedback supported by the available evidence and revisits mistakes. The first release focuses on training. All project documentation is in English. The application's existing Russian interface is a separate localisation choice.

| Document | Use it to |
| --- | --- |
| [First audit](../Audits/01-Prototype.md) | Inspect observed behaviour, evidence and limitations at application commit `ca964cf`. |
| [Functional requirements](Functional.md) | Determine what learners can do and how each result changes progress. |
| [Non-functional requirements](NonFunctional.md) | Plan quality checks, measurements and research validation. |
| [Architecture](../Architecture.md) and [migration plan](../MigrationPlan.md) | Review the proposed module boundaries, dependencies and extraction sequence. |
| [Practice scenario](../Team/PRACTICE-01.md) | Exercise the skip, retry and delayed-result cases before implementation. |

## Product decisions

The owner confirmed D5–D9 on 14 December 2026 in [POL-01](../Backlog/Items.md#pol-01). The [practice scenarios](../Team/PRACTICE-01.md) and [scoring examples](Functional.md#quiz-history-and-rewards) describe expected behaviour. Implementation and verification are tracked separately.

| ID | Status | Decision and consequence |
| --- | --- | --- |
| D1 | Confirmed | Teach RSL first. Review each sign, example and expected movement for RSL. Russian labels and existing asset names do not establish linguistic validity. |
| D2 | Confirmed | Learners may skip practice. Skipping earns zero XP and provides no recognition evidence. It preserves earlier awards. |
| D3 | Confirmed | Focus release 1 on learning. Defer two-way translation to a later phase. A dictionary lookup or a practice label is outside the definition of translation. |
| D4 | Confirmed | Use multiple independently compiled modules. Keep instruction presentation independent of exercise selection, recognition and scoring. Specific Swift target names remain design proposals. |
| D5 | Confirmed | A confirmed skip opens the next eligible step, labels the skipped item and keeps it available for retry. The first verified retry clears the pending skip and grants any unpaid reward once. A skipped item remains outside completed and assessed counts. |
| D6 | Confirmed | When a learner skips the camera check, save the actual answer score, grant 0 XP and keep the entire node reward pending. The first successful camera-only retry completes that node and releases its reward once without adding another quiz score. |
| D7 | Confirmed | Retain every distinct graded submission, including retakes and zero scores. Average the percentages of those submissions with equal weight. A single score of at least 80% earns the quiz badge once. This threshold does not gate progress. |
| D8 | Confirmed | A checklist is ungraded self-assessment. Module completion and its badge require all mandatory steps, including successful retries of outstanding required practice. Optional rehearsal never blocks completion. |
| D9 | Confirmed | A completed lesson or verified success counts toward the streak once per local day, including genuine repeats and dictionary practice. A verified dictionary sign counts toward coverage once. Dictionary practice grants no XP and leaves course progress and skips unchanged. |

## First release boundary

Use the existing ten-node introductory path as a test fixture. It covers two theory nodes, four practice nodes, three quizzes and one checkpoint. The ten catalogue entries and four diagrams are an inventory to review. Include a sign in a graded RSL exercise only after its reference and evaluation method have been validated. Offer unsupported signs as optional ungraded practice with reviewed examples. Keep them outside the set required for full module completion.

The learner can use a local dictionary, follow the path, take quizzes, practise independently, review progress and retry. Core study remains usable after installation without a network connection or camera permission. Automatic assessment needs a working camera, consent and a supported exercise. The release includes no requirement for an account, cloud sync, raw-video collection, native iPad distribution or a particular model vendor.

On 17 December 2026 the owner added [guided phrase recognition](../Backlog/Phrases.md) to the second ML stage. It covers a known prompt signed in one continuous attempt. The [observation contract](KAN-106.md) is independent of release 1 assessment and rewards.

Future candidates include two-way translation, open-ended continuous signing, a larger vocabulary and support for additional devices. Evaluate translation separately in each direction before defining acceptance criteria. Model training and research on learning effectiveness are distinct from everyday product operation.

On 17 December 2026 the owner prioritised understanding signs and revisiting mistakes in the [on-device learning pilot](LearningPolicy.md). Evaluate independent signing separately once a valid RSL assessment is available. The proposed timing, exercises and local agent roles are tracked under [E12](../Backlog/LearningAgents.md) outside the release 1 baseline.

## Shared vocabulary

- **Eligible** means the learner may start the step. A skip can grant access without granting completion.
- **Completed** means the activity's completion rule was met. Count a step once. Report skipped steps separately. Reaching the last screen alone does not establish completion or mastery.
- **Assessed success** means the approved method verified the signals required for that sign. A pose match can be feedback without being an assessed success.
- **Attempt** means one learner try with a stable identity and origin, such as a course node, quiz check or dictionary practice. A retry has its own identity. Duplicate delivery of an existing event has no further effect.
- **XP** measures an awarded activity. Report demonstrated signs and graded performance separately.

## Reading the specification

**Must** is proposed release scope unless a confirmed decision already settles the rule. **Should** identifies a desirable capability with a documented deferral allowed. **Study** designates an experimental target. These labels describe priorities, not current implementation. The acceptance examples are future checks. Only the audit records executed observations.

Each requirement cites a decision, a source section or an audit finding. An A-number refers to the first audit. A requirement derived from a gap is a recommendation unless explicitly confirmed.

## Decisions still open

| Decision | Working proposal | What depends on it |
| --- | --- | --- |
| RSL review and vocabulary | A qualified RSL reviewer signs off references, accepted variants and assessment limits for the starter set before release. | Catalogue scope, graded exercises and validation clips |
| Hardware and performance | Start with the current iPhone deployment target. Choose a minimum and a reference phone before adopting release timing limits. | Device checks, accessibility, thermal testing and benchmark thresholds |

## Sources

| Key | Source and relevant sections |
| --- | --- |
| R1 | First research report, §§2.1–2.4. Learning and translation goals, local processing, model performance hypotheses and comparison with video-based learning. |
| R2 | Second research report, §§1.2–1.3 and 2–8. Learning flow, progress, camera, quiz generation, interface, validation and limitations. |
| P | Industrial placement report, §§4.1–4.5 and 7.1–7.3, Figures 6 and 15, Table 4. Shared presentation, adaptive practice and usability protocol. |

The reports are privately supplied research sources. No local paths, personal identifiers or source files are included. Current product decisions supersede conflicting proposals in earlier drafts.
