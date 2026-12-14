# KAN-21 · LearningFeature integration

[MOD-04](../Backlog/Items.md#mod-04) · [D4](../Requirements/README.md) · [NFR-06, NFR-07 and NFR-13](../Requirements/NonFunctional.md) · [Baseline A09 and A10](../Audits/01-Prototype.md)

## AC1 · Build graph

**Passed locally.** The host links five ASLearnerKit products. LearningFeature consumes three libraries, PracticeFeature consumes two, and LearningProgress and QuizGeneration each depend on LearningDomain. These are the twelve direct edges in the [production graph](../Architecture.md#production-build-graph). LearningDomain and InformationScreens have no first-party dependencies.

Run `python3 -B Tools/Architecture/check.py` at the repository root with Xcode selected. The [checker](../../Tools/Architecture/check.py) compares the diagram with the SwiftPM manifest, Xcode product declarations and framework links, and production Swift imports. It checks cycles and rejects dependencies outside the allowed sets. In a disposable copy, six separate changes each failed the check.

| Change | Detected error |
| --- | --- |
| Remove the documented app link to PracticeFeature | Missing diagram edge |
| Import AVFoundation in LearningFeature | Forbidden framework |
| Import LearningFeature in LearningDomain | Cycle |
| Import InformationScreens in the app | Forbidden direct dependency |
| Drop LearningFeature from the app's framework phase | Declared and linked products differ |
| Remove PracticeFeature from the LearningFeature manifest target | Missing SwiftPM dependency |

The [CI commands](../ContinuousIntegration.md#run-locally) ran with Xcode 27.2 and an iPhone 17 simulator on iOS 26.5. A copy containing only ASLearnerKit built the three non-UI targets independently and passed 29 tests across all six libraries. The host built for unsigned generic iOS in Release and ran 34 tests in Debug without failures or skips. The lockfile still pins MediaPipe 1.4.0 and SwiftUIPager 2.5.0. LlamaRuntime pins llama.cpp b6000 separately.

## AC2 · Course, dictionary and profile

**Passed with injected providers.** The [host fixture](../../ASLearnerTests/LearningFeatureIntegrationTests.swift) uses an isolated defaults suite, a fixed clock, local question drafts and simulated capture. The app's factory handles four course practices, three quiz practices and one dictionary practice. The replacement start callback never asks for camera permission. The test supplies typed pose observations directly to PracticeSession.

- The ten introductory steps retain their IDs. The fixture advances through two theory lessons, four simulated practices, three quizzes and four checkpoint items. The profile records ten steps and the existing 210 XP.
- Dictionary practice adds 25 XP once and leaves course completion unchanged. The test loads the tab hierarchy and lays out the dictionary and profile.
- A test-only second module adds step 11 and its own material. Returning to the first module preserves its order and progress. An unknown stored ID cannot inflate the count. A preview with a colliding key cannot replace the real section.
- [Course tests](../../Packages/ASLearnerKit/Tests/LearningFeatureTests/LearningFeatureTests.swift) exercise locked and empty modules, delayed presentation after switching sections and empty or repeated checklist entries. [Quiz tests](../../Packages/ASLearnerKit/Tests/LearningFeatureTests/QuizSessionTests.swift) cover invalid selections, repeated answers and cancellation.

The production course still has ten steps. Placeholder rows stay outside the active catalogue. [AppContainer](../../ASLearner/Core/AppContainer.swift) supplies content, course state, recognition, questions and rewards. [LearningFeature](../../Packages/ASLearnerKit/Sources/LearningFeature) controls roadmap selection, lesson routing, Help, quizzes and checkpoints. The app presents the screens and handles storage and navigation.

## Limits and recovery

No live inference with GGUF weights, physical camera session, RSL validation, accessibility study or screenshot comparison was performed. The existing skip credit and synthetic quiz results remain tracked by [the baseline tests](../../ASLearnerTests/BaselineRegressionTests.swift). A successful fixture run establishes integration only.

Revert the integration together with its manifest, Xcode links, graph check and host adapters to return to [the five-library build](https://github.com/WoTRemboy/ASLearner/commit/039a6c89eb8f5254e46405f49c97c363cf1d5f46). The change requires no stored data migration.
