# KAN-44 · Standalone quiz interaction checks

[US12](../Backlog/Items.md#us12) · [FR-15](../Requirements/Functional.md) · KAN-55 and KAN-56

[QuizView](../../ASLearner/Features/Quiz/QuizView.swift) now uses [QuizAttemptHost](../../ASLearner/Features/Quiz/QuizAttemptHost.swift) and [QuizAttempt](../../Packages/ASLearnerKit/Sources/LearningFeature/QuizAttempt.swift). The active ten-lesson course has no standalone quiz entry. This change adds no navigation route and leaves the course quiz independent. [KAN-43](../Requirements/KAN-43.md) still governs reviewed content. All current Slovo signs are pending.

## AC1 · Preparation and cancellation

| Frame | Event | Observable outcome |
| --- | --- | --- |
| 15.02 | First appearance while active or explicit retry | Show preparation and Close. Start a new request for the most recent completed lesson in catalogue order. |
| 15.01 | No eligible lesson, short or invalid batch, pending gesture or performance item | Offer Retry and Return. No timer, grade, award or camera starts. |
| 15.03 | The active request delivers a playable batch | Record a monotonic start instant. Show only choice titles and prompt text. |
| 15.06 | Background during preparation or answering | Cancel the producer and invalidate the attempt. Show Retry or Return without automatic resume. |
| 15.10 | Close or disappear | Revoke the ID, discard unsaved local state and clear timing. A late reply cannot replace a newer attempt. |

A retry creates a fresh ID even when the generator reuses all questions. Answer duration stops on the first complete submission, excluding preparation and save retries. The duration is transient. It does not change the stored score format.

## AC2 · First choice and submission

- **15.04 and 15.05** · Lock only the selected question. Group the learner's selection, correctness, correct alternative when wrong and explanation for accessibility focus. Leave all other keys and hints concealed. A neutral circle indicates selection independently of correctness.
- **15.09** · Enable the bottom submit button only after every question has an answer. The first complete submission freezes the payload. [AppViewModel](../../ASLearner/Core/AppViewModel.swift) remains the only persistence and reward writer.
- **15.08** · Retain the failed payload in memory across backgrounding. An explicit save retry uses the same answers and attempt ID. Exiting discards this pending payload.
- **15.07** · Show the actual correct count and total only after a successful save. A new quiz starts a distinct attempt.

## Verification and limits

Run [QuizAttemptTests](../../Packages/ASLearnerKit/Tests/LearningFeatureTests/QuizAttemptTests.swift) with the [package suite](../ContinuousIntegration.md#run-locally). For the host, use the same simulator setup with the following command.

```sh
xcodebuild -project ASLearner.xcodeproj -scheme ASLearner \
  -destination 'platform=iOS Simulator,name=iPhone 17,OS=latest' \
  -parallel-testing-enabled NO -only-testing:ASLearnerTests/QuizAttemptHostTests \
  -only-testing:ASLearnerTests/QuizGenerationIntegrationTests test
```

[QuizAttemptHostTests](../../ASLearnerTests/QuizAttemptHostTests.swift) inject delayed completion across close and background, reject pending material, exercise an unanswered prompt and repeated taps, and block a write in an isolated temporary store. A save retry must restore one 2/3 score and one committed attempt after recreating the app model. These tests exercise the adapter and storage with synthetic answers.

Before closing US12, verify the actual learner entry, scene transitions, large text, VoiceOver focus and spoken feedback on device. Check both quiz routes with eligible reviewed material, including the shared storage alert and intentional exit after a write failure. No participant data or recordings are required.
