# Migrating ASLearner to Swift modules

**Status** — [MOD-00](Testing/KAN-12.md) established the baseline. [MOD-01](Testing/KAN-13.md) covers the first extraction and its verification. [MOD-02](Testing/KAN-17.md) adds the shared domain and verifies data compatibility. [MOD-03A](Testing/KAN-18.md) extracts progression rules. The linked verification notes below track the independent extractions. [MOD-04](Testing/KAN-21.md) completes the six-library [build graph](Architecture.md#production-build-graph).

The first deliverable is a working instruction screen shared by theory and practice, built in its own target. The first release should preserve existing lesson behaviour. Changes to scoring, recognition and layout each need independent evidence so that a regression can be traced to one change.

## Order of work

| ID | Depends on | Change | Evidence required to finish |
| --- | --- | --- | --- |
| MOD-00 | None | Reproduce the current build, record dependencies and capture baseline behaviour. | A second checkout can follow the build notes. Record any missing artifacts and mark blocked checks explicitly. |
| MOD-01 | MOD-00 baseline | Add `InformationScreens` and its tests. Move the shared instruction view behind an adapter. | The library builds independently. Theory and practice both use it. The app still builds with its existing dependencies. |
| MOD-02 | MOD-01 | Extract `LearningDomain` with minimal types and protocols for attempts, quizzes, progress and observations. | Test fixtures construct all outcomes without SwiftUI or an ML runtime. Existing identifiers and stored mistakes remain readable. |
| MOD-03A | MOD-02 | Extract `LearningProgress`. Move award, unlock and streak rules behind a service. | Replay tests cover repeated delivery, day boundaries and existing progress. Document any differences from the baseline. |
| MOD-03B | MOD-02 | Extract `QuizGeneration` with an injected draft provider. Retain the concrete llama.cpp adapter in the app. | Fixed inputs cover unavailable weights, malformed drafts, repetition and valid questions. Report live inference separately. |
| MOD-03C | MOD-01, MOD-02 | Extract `PracticeFeature`. Inject a preview and session events. Reuse it in lessons and the dictionary. | Simulated events cover denial, retry, stale callbacks and cancellation. Check camera start and stop on hardware before claiming device readiness. |
| MOD-04 | MOD-03A, MOD-03B, MOD-03C | Integrate `LearningFeature`, inject its content, remove temporary imports and keep app navigation in the host. | Exercise the first module from theory to checkpoint, dictionary practice and profile updates. Compare the final import graph to the design. |

After MOD-02, the three MOD-03 changes can proceed independently against the same agreed contract. Assign one integrator to `Package.swift`, `project.pbxproj` and app wiring. Review the combined result after each integration. If one track needs a revised contract, land that contract and its compatibility tests before updating dependants.

## Team responsibilities

The lead coordinates the entire migration. Choose specialists for the current decision and keep authorship separate from final review.

| Stage | Owner | Handoff |
| --- | --- | --- |
| Baseline and requirements | Requirements analyst with QA | Identify learner outcomes, current behaviour and unresolved product decisions. Give the architect testable criteria. |
| Module boundaries | Architect | Specify the public interface, allowed imports and ownership of shared files. Give each implementer the same contract. |
| Information screens, progress and integration | iOS engineer | Own Swift and SwiftUI together while the views share lesson state. Supply QA with a build and affected scenarios. |
| Model integration | Vision or local language model specialist | Check the evidence behind recognition feedback or generated questions. Give the iOS engineer a small adapter contract and reproducible fixtures. |
| Verification | QA engineer | Reproduce failures, run tests and record results by criterion. Identify which checks still require hardware or participants. |
| Independent review | Reviewer | Trace changes across callers, inspect privacy and concurrency risks, and challenge unsupported research claims. Return findings to the lead. |

For MOD-01, run requirements analysis, architecture review and test design in parallel. Agree on the contract before editing. After the iOS change, run QA and independent review against the same revision. A change to the contract reopens the affected tests.

## MOD-00 · Establish a baseline

1. Open [ASLearner.xcodeproj](../ASLearner.xcodeproj/project.pbxproj). Resolve the [pinned packages](../ASLearner.xcodeproj/project.xcworkspace/xcshareddata/swiftpm/Package.resolved). SwiftPM verifies the [llama.cpp binary](../Packages/LlamaRuntime/Package.swift) as part of dependency resolution. Record the toolchain, destination, schemes and commands used.
2. Inventory the app's `gesture_recognizer.task` and optional GGUF weights. Record their provenance and versions where available. Keep private paths, recordings and weights out of project documentation and Git.
3. Check the first theory page, a practice reference with an image, a reference without an image, quiz entry and the checkpoint. Record reachable states, light and dark appearance where supported, large text and cancellation. Mark unreachable code paths separately.
4. Capture two known risks in separate test cases. In the [practice view](../ASLearner/Features/LearningFlow/Destinations/LearningGesturePracticeView.swift), skip and camera acceptance set the same flag. In [the award service](../Packages/ASLearnerKit/Sources/LearningProgress/ProgressService.swift), first completion of a quiz or checkpoint appends a score of one out of one. Confirm each path before interpreting progress as a research result.

Package design and isolated checks can proceed while the host is blocked. Keep app integration pending until the baseline can be built.

## MOD-01 · First extraction

**Scope.** Add the local package under `Packages/ASLearnerKit` with `Sources/InformationScreens` and `Tests/InformationScreensTests`. Keep the app deployment baseline. Link the library to the app and preserve the existing resource bundle. Make one target responsible for each source file.

1. Split the rendering code out of [LearningTaskReferencePage](../ASLearner/Features/LearningFlow/Components/LearningTaskChrome.swift). Keep an app adapter to select the illustration, supply styling and translate action IDs to host callbacks.
2. Prove the interface using [theory](../ASLearner/Features/LearningFlow/Destinations/LearningTheoryView.swift) and [gesture practice](../ASLearner/Features/LearningFlow/Destinations/LearningGesturePracticeView.swift). Check [quiz](../ASLearner/Features/LearningFlow/Destinations/LearningQuizStepView.swift) and [checkpoint](../ASLearner/Features/LearningFlow/Destinations/LearningCheckpointView.swift) callers of the same view. Do not create duplicate scroll containers or navigation bars.
3. Keep the camera preview, recognition, XP policy and lesson navigation outside this target. Leave the existing camera hint placement intact until the separate layout experiment. Introduce modal transition handling only when a modal consumer needs it.

| Check | Acceptance criterion | Verification |
| --- | --- | --- |
| IS-1 | The target compiles without ASLearner, Pods, model files or a camera. | Build and test the package scheme on an iOS simulator. Inspect the declared dependencies and imports. |
| IS-2 | A lesson with an image and a page with a fallback symbol both show the intended text and actions. | Compare against baseline captures and exercise both callers. |
| IS-3 | A long explanation can scroll. Actions remain accessible at large text sizes and narrow widths. | Inspect both width variants and navigate with VoiceOver. Check the final line and the last action. |
| IS-4 | One user choice produces one result. A cancelled dismissal never advances the lesson. | Test action delivery and the host transition. If no modal consumer exists, record modal checks as deferred. |
| IS-5 | Rendering or dismissing a reference leaves rewards, recognition history and camera state unchanged. | Use a host test with observable callbacks and compare progress before and after. |

[MOD-03B verification](Testing/KAN-19.md) covers injected drafts and the host fallback comparison.

## Separate behaviour changes

| Task | Dependency | Decision or evidence |
| --- | --- | --- |
| [PRACTICE-01](Team/PRACTICE-01.md) | Attempt outcome contract | Allow skipping with zero XP and no recognition. Verify progression, a later successful retry and repeated delivery against FR-10 and FR-11. |
| QUIZ-01 | Quiz result contract | Preserve the actual numerator and denominator. Cover partial success, a repeated submission and an empty quiz. Define how repeat attempts affect the average. |
| LAYOUT-01 | Practice UI baseline | Compare the current camera overlay with a separate hint area. Use the protocol below. |
| VISION-01 | Reviewed Russian Sign Language examples | Evaluate motion separately from pose. Use examples from unseen signers and negative controls, including a stationary fist for an exercise that requires motion. |

[MOD-03C verification](Testing/KAN-20.md) covers the shared practice UI and simulated camera events.

## Practice layout evaluation

The placement report proposes this comparison in Section 7.3 and Table 4. No user study results are claimed here.

- **A** shows the hint over the camera image. **B** gives the same hint a dedicated area outside the preview. Hold the sign, instructions, wording, model version and task conditions constant. If the reference position or controls must also change, report the comparison as a whole-layout test.
- Alternate A-first and B-first across participants. Record available dimensions, text size, device, ordering and attempt ID. Use event times and observer notes without retaining video.

| Measure | Start | End or observation |
| --- | --- | --- |
| Preparation time | Instruction opens | First attempt begins |
| Help requests | Attempt begins | Count instruction reopens until the attempt ends |
| Stop control discovery | Observer asks the learner to stop | Learner activates Stop |
| Visibility | Container changes size | After layout settles, record any text overlap with the hand or reference |

Compare each participant's results across the two versions and separate cancelled or incomplete trials. These measures address usability. Assess learning with a separate independent reproduction task.

## On-device learning migration

**Planned extension under [E12](Backlog/LearningAgents.md#implementation-tasks).** Preserve the [six-library production graph](Architecture.md#production-build-graph) until target changes are implemented and verified. The following diagram includes the existing edges and the five proposed additions. Arrows point from a consumer to a direct dependency. Each box represents a compilation unit.

```mermaid
flowchart TD
    App[ASLearner app] --> LearningFeature
    App --> PracticeFeature
    App --> LearningDomain
    App --> LearningProgress
    App --> QuizGeneration
    LearningFeature --> InformationScreens
    LearningFeature --> PracticeFeature
    LearningFeature --> LearningDomain
    PracticeFeature --> InformationScreens
    PracticeFeature --> LearningDomain
    LearningProgress --> LearningDomain
    QuizGeneration --> LearningDomain
    App --> LearningIntelligence
    LearningIntelligence --> AgentCore
    LearningIntelligence --> KnowledgeBase
    LearningIntelligence --> LearningDomain
    KnowledgeBase --> LearningDomain
```

### Delivery order

| Track | Work and prerequisites | Exit evidence |
| --- | --- | --- |
| Learner record | KAN-118 follows KAN-115 and KAN-66. Extend LearningProgress and the host snapshot using [the evidence contract](Requirements/LearnerEvidence.md). | Replay 20 steps, migrate a v1 snapshot, exercise failures and competing scenes, inspect retention and preserve course history. |
| Coordination | LA-10 through LA-13 add AgentCore, messages, orchestration and budget. | No first-party dependencies. Race cancellation with a valid reply and keep admission closed until native work drains. |
| Teaching material | LA-14 through LA-16 add KnowledgeBase. Use synthetic descriptors while KAN-117 obtains real decisions. | Revision checks, separate probe sources, synonym and leakage checks. The failed fixed-column control stays excluded. |
| Learning decisions | LA-17 adds LearningIntelligence once LA-11 and LA-14 provide contracts. LA-18 through LA-23 implement six roles. | Use typed test doubles and the [28 policy cases](Testing/LearningPolicy.csv). No camera, native runtime, profile mutation or UI dependency in the library. |
| App composition | LA-24 connects the shared local runtime. LA-25 connects the roles. LA-26 and LA-27 combine and test the three modes. | Verify the final graph, app build and synthetic integration suite. KAN-119 accepts the combined pipeline. |
| Independent checks | KAN-120 challenges the integrated plan. KAN-121 compares resource use on devices. | Report unsafe acceptances, actual plan changes, latency, energy, memory, heat and fallback. Keep synthetic results separate. |
| Learner entry | KAN-122 needs KAN-44, KAN-117, KAN-118, KAN-120 and KAN-121. KAN-123 also needs KAN-80 and separate consent. | Approved examples, agreed frames, accessibility checks, an optional offline session and separate delayed evaluation. |

The first three tracks can progress independently within their prerequisites. The real profile and reviewed content meet the planner at KAN-122. Synthetic integration needs neither real learner records nor an approved distribution pool. The [task map](Backlog/LearningAgents.md#implementation-tasks) lists the direct Jira blockers for each technical task.

### Integrate one graph change at a time

One editor serialises changes to [Package.swift](../Packages/ASLearnerKit/Package.swift), the production diagram in [Architecture.md](Architecture.md), [the graph checker](../Tools/Architecture/check.py), the [non-UI CI build list](../.github/workflows/ios.yml) and [CI notes](ContinuousIntegration.md). Add a product, regular target and test target together. Update the expected edge set and reported counts at each step. Keep checks strict. Add the Xcode product, link phase and import only when the app consumes LearningIntelligence.

For one valid merge order, starting from six libraries and twelve direct edges, the checkpoints are as follows.

| Integration | Libraries | Direct edges including app | Added edges |
| --- | ---: | ---: | --- |
| LA-10 · AgentCore | 7 | 12 | None |
| LA-14 · KnowledgeBase | 8 | 13 | KnowledgeBase uses LearningDomain |
| LA-17 · LearningIntelligence | 9 | 16 | LearningIntelligence uses AgentCore, KnowledgeBase and LearningDomain |
| LA-24 · Host adapter | 9 | 17 | App uses LearningIntelligence |

Build each new non-UI target with `swift build --target <target>` from the package directory. Run `python3 -B Tools/Architecture/check.py` at the repository root, then run the package tests on the iOS simulator and the host Release build and Debug tests using [the CI procedure](ContinuousIntegration.md). Include negative checks for a missing or forbidden edge. Test offline operation without weights and cancellation during inference. Record unavailable hardware and live inference checks separately.

**Recovery.** Disable the optional entry and invalidate its active attempt before unwiring the host adapter. Retain support for snapshots already written. After the first v2 save, reverting to a v1-only reader would make current progress unreadable. Reverse the dependent graph changes first and keep the matching checker, diagram and tests together. Leave the existing quiz and rewards route usable.

## Integration and recovery

For each stage, save the accepted interface, touched targets, test results, unresolved findings and rollback point in the change description. Verify the package graph, run the affected tests and build the app from ASLearner.xcodeproj. A package test alone cannot establish that the app links its binary dependencies.

Keep each extraction small enough to reverse independently. If the new module breaks a caller, restore its previous adapter or revert the isolated integration change together with its manifest and target references. Preserve stored progress and unrelated work. Remove the old implementation only once the migrated callers pass their checks.
