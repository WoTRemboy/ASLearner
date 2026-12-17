# KAN-80 · Offline use and camera privacy

[QA-03](../Backlog/Items.md#qa-03) covers NFR-01 through NFR-05. This audit covers the provisional Maya course at `a37228f`. It contains 50 study examples, ten theory lessons and optional camera rehearsal. KAN-27, KAN-58 and KAN-62 remain prerequisites for the complete release journey. Use the [device matrix](KAN-78.md) for release checks.

## Reproduce the automated checks

Use [the simulator setup](../ContinuousIntegration.md#run-locally). Run the following from the repository root. No participant or live feed is involved.

```sh
xcodebuild -project ASLearner.xcodeproj -scheme ASLearner \
  -disableAutomaticPackageResolution -configuration Debug \
  -destination 'platform=iOS Simulator,name=iPhone 17,OS=latest' \
  -parallel-testing-enabled NO -only-testing:ASLearnerTests/OfflinePrivacyTests test
```

| Criterion | Observation to verify | Limit |
| --- | --- | --- |
| AC1, AC3 | [localCourse](../../ASLearnerTests/OfflinePrivacyTests.swift) recreates the host after each lesson with a temporary profile. The same completion ID must not grant more XP. No eligible quiz or assessed gesture may appear. | The generator uses an unavailable runtime. Recreating the model does not terminate the process or disable networking. |
| AC2 | The same test checks the progress directory for a single snapshot and checks its backup exclusion flag. Replay and unavailable preparation leave its bytes unchanged. | This directory is isolated. Other app files, system logs, actual backup behaviour and network traffic require separate inspection. |
| AC3 | [stopBeforePermission](../../ASLearnerTests/OfflinePrivacyTests.swift) stops while a reply is pending, retries and delivers the previous grant or denial. Neither may attach inputs or outputs. Only the current denial reaches the UI. | Permission replies are injected. No hardware starts. See also [session interruption tests](../../ASLearnerTests/PracticeFeatureIntegrationTests.swift). |

## What the source review covers

- [Onboarding](../../ASLearner/Features/Onboarding/ViewModel/OnboardingViewModel.swift) can request permission independently of starting capture. [Rehearsal](../../ASLearner/Features/Maya/MayaRehearsal.swift) waits for Start and calls Stop on exit or background. The [provider](../../ASLearner/Services/Camera/CameraFrameProvider.swift) cancels a request before queueing shutdown and clears the sample buffer delegate. Its preview uses the session directly. It configures video data output, with no movie or still file output.
- [ProgressStore](../../ASLearner/Services/Gamification/ProgressStore.swift) writes two checksummed copies in one atomic file under Application Support/LearningProgress. File protection is requested and the directory is excluded from backup. The digest detects corruption. Progress persists across launches. [Mistake records](../../Packages/ASLearnerKit/Sources/LearningDomain/StudyModels.swift) can contain prompts and chosen and correct answer text. Legacy defaults may still contain such data after migration. Neither source should be pasted into logs or tickets.
- [Local generation](../../ASLearner/Services/LocalLLM/LlamaCppRuntime.swift) reads an optional bundled GGUF. The [Slovo credit link](../../ASLearner/Features/Maya/MayaStudyCard.swift) opens an external destination on deliberate activation. Record that separately from ordinary offline study.

Recheck the following first-party surfaces after changes. Inspect each result and new dependencies. This search cannot detect every API or native library behaviour.

```sh
git grep -nE 'URLSession|NWConnection|https?://|AVAssetWriter|AVCapture.*Output|NSLog|os_log|Logger|print\(|\.write\(|UserDefaults|FileManager' -- 'ASLearner/*.swift' 'Packages/ASLearnerKit/Sources/*.swift'
```

## Device protocol · unverified

Use an isolated test profile and a neutral subject. Record only the device model, OS, build, model availability, scenario, counts and pass/fail or unverified. Keep camera images, payloads, directories, logs and packet captures out of shared reports.

1. **AC1** · Disable network access before cold launch. Run the [two onboarding routes](KAN-27.md#device-checks-still-required) independently. Search and view a bundled example, complete a lesson, terminate and relaunch. Repeat with optional weights absent and present. Leave graded skips and a fully assessed summary unverified while unsupported.
2. **AC2** · Enable networking. With Xcode Instruments and a disposable app container, compare idle, rehearsal, Stop, generation, cancellation and termination. Check process network activity, console output and changed files in Documents, Library and tmp. Inspect third-party runtime output too. Investigate any unexplained connection, sensitive log entry or saved recording. An unexplained or opaque transfer is inconclusive. Retain only sanitised counts.
3. **AC3** · Set a breakpoint at the provider's `startRunning()` call. Expect zero hits before explicit Start. Background during permission, after Start and during generation. Stop, retry and relaunch. Check the camera indicator and the stopped session, outstanding tasks, timers, XP and attempt history. After an interrupted save compare only with the last committed state. Use [quiz checks](KAN-44.md) when eligible material exists.
