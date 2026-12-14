# KAN-18 · LearningProgress

[MOD-03A](../Backlog/Items.md#mod-03a) · [FR-02, FR-03, FR-18 and FR-19](../Requirements/Functional.md) · [NFR-04 and NFR-06](../Requirements/NonFunctional.md) · [Baseline findings](KAN-12.md)

## Scope

[ProgressService](../../Packages/ASLearnerKit/Sources/LearningProgress/ProgressService.swift) takes a reward event and the host's current state. It returns a new state, the actual gain, replay and level flags, a possible streak update and newly earned badge IDs. It samples the injected clock once per event and uses the device calendar by default. [Course progression](../../Packages/ASLearnerKit/Sources/LearningProgress/CourseProgress.swift) operates on one module's steps in storage order.

[GamificationService](../../ASLearner/Services/Gamification/GamificationService.swift) maps changes to localised messages and ordered achievements. [LocalLearningFlowService](../../ASLearner/Services/LearningFlow/LocalLearningFlowService.swift) owns each path. [AppViewModel](../../ASLearner/Core/AppViewModel.swift) keeps the learner state and the existing defaults keys. A caller can supply isolated defaults for tests. LearningProgress depends on LearningDomain and Foundation. It has no storage, UI or model runtime.

## AC1 · Independent builds and controlled replay

Run the [CI commands](../ContinuousIntegration.md#run-locally). The [package suite](../../Packages/ASLearnerKit/Tests/LearningProgressTests/LearningProgressTests.swift) uses a fixed clock and an explicit calendar for day changes. The [host suite](../../ASLearnerTests/LearningProgressIntegrationTests.swift) uses the actual ten-step course and a private defaults suite with legacy JSON.

| Scenario | Observed result |
| --- | --- |
| Locked, missing or repeated step | No change for locked or missing IDs. Repeating a completed step can open its immediate locked successor. It cannot skip over another step. |
| Restored profile | Existing scores retain their IDs and dates. Unknown IDs and quiz mistakes survive. A lesson ID alone cannot consume course credit. |
| Same day, following local midnight and missed day | A completed step replay pays zero. A streak of three stays at three, advances to four across the spring clock change, then resets to one after a missed day. |
| New host and path (A05) | Onboarding and recorded mistakes survive. XP, streak and roadmap restart from the demo state. This checks reconstruction in process. A device relaunch was not tested. |

**Passed locally.** Xcode 27.2 built both non-UI libraries in a clean package copy. On an iPhone 17 simulator with iOS 26.5, the aggregate scheme passed 7 domain, 5 progress and 3 presentation tests. The app built in unsigned Release and Debug. All 26 hosted tests passed without a skip.

## AC2 · Baseline comparison

The same sequence ran against [the previous implementation](https://github.com/WoTRemboy/ASLearner/commit/0eef5dc371cc957c869d4a71e08856ad7d53cf80) and this extraction. Complete the ten steps twice, then use a fresh profile for two rounds of a direct gesture, a 0/3 quiz and a 4/5 quiz. Path statuses, ratios, XP, level changes, streak counts, badge order, score counts, gestures and messages matched. The comparison excluded generated UUIDs and wall-clock timestamps. Using one instant per event now keeps a quiz score and its streak on the same local day even if the clock crosses midnight during processing.

- The first pass earns 210 XP, reaches level 3 and records four gestures and four synthetic 1/1 scores. Replaying the course adds no XP or scores.
- Each standalone gesture still earns 25 XP. Each standalone quiz stores the supplied score and earns at least 10 XP or 12 per correct answer, whichever is higher.
- The [prototype regressions](../../ASLearnerTests/BaselineRegressionTests.swift) remain visible. Course completion does not yet identify a skip (A01) or carry a measured score (A02). A replay can still extend a streak. Standalone callbacks have no deduplication key. The extraction does not establish exactly-once delivery or durable progress.

The legacy events cannot supply the evidence required by [ProgressProviding](../../Packages/ASLearnerKit/Sources/LearningDomain/Providers.swift). Keep skip, retry, reward and persistence corrections in their respective stories. Revert this change together with the package manifest, project links and CI check to restore the previous implementation. No stored data migration is needed.
