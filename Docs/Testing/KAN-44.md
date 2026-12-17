# KAN-44 · Standalone quiz interaction checks

[US12](../Backlog/Items.md#us12) · [FR-15](../Requirements/Functional.md) · KAN-55 and KAN-56

**Preparation only.** [QuizAttempt](../../Packages/ASLearnerKit/Sources/LearningFeature/QuizAttempt.swift) is isolated in LearningFeature. It reuses the [course batch check](../../Packages/ASLearnerKit/Sources/LearningFeature/QuizSession.swift) for at least three distinct playable questions. The [existing standalone screen](../../ASLearner/Features/Quiz/QuizView.swift) still owns its loading and selection state. This change leaves that screen, course navigation and [storage](../../ASLearner/Core/AppViewModel.swift) unchanged. [KAN-43](../Requirements/KAN-43.md) still governs eligible material.

## AC1 · Preparation and cancellation

For the future host adapter, call `begin()` on the main actor **before** launching work. Capture the returned ID in every callback. Show preparation with Close available (frame 15.02). On cancellation, exit or background, call `cancel(id)` synchronously, cancel the producer task and stop any active timer. Retry issues a new ID even when the same batch is reused.

Deliver the validated, shuffled batch with `receive(_:for:)`. Only a return value of `true` permits starting the answer timer. The first invalid or short batch moves to unavailable (frame 15.01) with Retry and Return. An obsolete delivery cannot start a timer, show the old quiz or produce a submission. The host remains responsible for task lifetime and for notifying its view of state changes.

## AC2 · First choice and submission

Render only `prompts`. Each prompt identity includes the attempt so callbacks from a prior run cannot answer a reused question. Present choice titles without correctness or hints. After a valid selection, use that prompt's feedback to announce the selected answer, correctness, correct alternative and approved explanation. Keep the remaining prompts concealed until individually answered.

Enable submission only when `canSubmit` is true. Only the first successful `submit(_:)` returns a payload for the host. If saving fails, retain and retry that payload with its original attempt ID. The interaction state has no persistence, camera or XP operations.

## Evidence and gaps

Run [QuizAttemptTests](../../Packages/ASLearnerKit/Tests/LearningFeatureTests/QuizAttemptTests.swift) with the [package suite](../ContinuousIntegration.md#run-locally). Synthetic fixtures cover delayed delivery after invalidation, overlapping retries, cancelled producers, short batches, stale choices, hidden feedback, partial submission and replay. Timer eligibility is the return value of `receive`. No wall clock or learner data is needed.

Before closing US12, integrate the host after the dependency clears. Check actual close, background, retry and interrupted save paths. Verify VoiceOver and focus order, absence of stale pages, timers and awards, and the presentation of reviewed explanations on both quiz routes.
