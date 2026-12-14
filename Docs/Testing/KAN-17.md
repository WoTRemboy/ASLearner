# KAN-17 · Shared learning contracts

[MOD-02](../Backlog/Items.md#mod-02) · [D2, D4–D6](../Requirements/README.md#product-decisions) · [FR-03, FR-09, FR-10, FR-16](../Requirements/Functional.md) · [NFR-06, NFR-07](../Requirements/NonFunctional.md)

The app imports [LearningDomain](../../Packages/ASLearnerKit/Sources/LearningDomain) for gesture identifiers, questions, study materials, drafts and saved mistake records. Titles, camera frames, model runtimes, storage keys and ranking by date stay in the host. [InformationScreens](../../Packages/ASLearnerKit/Package.swift) and LearningDomain have no dependency on one another.

## AC1 · Attempt identity and outcomes

[Attempts.swift](../../Packages/ASLearnerKit/Sources/LearningDomain/Attempts.swift) distinguishes a course step, a dictionary attempt and a quiz check. A submission holds the actual fraction and elapsed seconds excluding preparation. A camera retry keeps the submission key and receives a new attempt ID. A retake has a new submission key. Preserve these keys when replaying events.

| Input | What the consumer can conclude |
| --- | --- |
| Unknown class at 0.98, wrong sign or still pose for a motion exercise | The adapter cannot use the target as an observation. None of these inputs supports acceptance. |
| Matching observation | The feature supplies a decision under its exercise policy. A different attempt ID, invalid confidence or insufficient evidence cannot yield an accepted result. |
| Cancel a confirmation | Continue the same attempt without emitting a result. Ending an attempt as cancelled, skipped or unassessed gives three distinct results. |
| Submit 0/3 or 2/3 and skip the check | In the D6 fixture, record the score once, pay zero XP and keep the nominal reward pending. A delayed callback for the skipped attempt has no effect. |
| Accept a new camera attempt and replay it | In the same fixture, pay the pending reward once. The score history changes only on a new question submission. |

**Passed at the contract boundary.** [Domain tests](../../Packages/ASLearnerKit/Tests/LearningDomainTests/LearningDomainTests.swift) cover these representations, replay and invalid score inputs. The feature owns confirmation behaviour. The injected progress fixture demonstrates a proposed D6 policy. KAN-22 still owns the open policy decisions. This extraction leaves live skip, scoring and classifier behaviour unchanged, including [known prototype defects](KAN-12.md).

## AC2 · Independent build and compatibility

[Providers.swift](../../Packages/ASLearnerKit/Sources/LearningDomain/Providers.swift) defines four replaceable interfaces. The tests stream deterministic observations, supply template questions, exercise absent and untrusted drafts and apply progress events to a local actor. No live camera, model, user defaults or recorded learner data are required.

- **Passed.** In a clean copy containing only Package.swift, Sources and Tests, `swift build --target LearningDomain` succeeded. The [CI package step](../../.github/workflows/ios.yml) ran seven LearningDomain tests and three InformationScreens tests under the aggregate scheme. The retry test covers both 0/3 and 2/3. CI checks both bundles. The SwiftPM macOS minimum of 10.15 applies to native builds of the domain and supports the asynchronous providers. The app still targets iOS 26.
- **Passed.** [Host tests](../../ASLearnerTests/LearningDomainIntegrationTests.swift) preserved the ten original step IDs with an eleventh step in a second fixture module. Literal legacy JSON arrays cover numeric dates, camel-case raw values and absent optionals. Both the package round trip and host update succeeded.
- **Passed.** Xcode 27.2 built unsigned Release and Debug. On an iPhone 17 simulator running iOS 26.5, all 24 hosted tests passed without skips. Reproduce using the [CI commands](../ContinuousIntegration.md#run-locally) and [workspace baseline](KAN-12.md).

## Handoff and rollback

KAN-18 owns progress transitions and replay in the real app. KAN-19 owns draft validation and fallback. KAN-20 owns capture and the practice lifecycle. These adapters can adopt the protocols independently. Physical recognition quality, RSL validity and durable progress are outside this verification.

Revert the KAN-17 change as one unit to restore [6d7f459](https://github.com/WoTRemboy/ASLearner/commit/6d7f459952a89a4de72ce79cd095e725164f0725) and the previous package scheme. No stored data migration is needed.
