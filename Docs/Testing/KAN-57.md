# KAN-57 · Quiz history and camera retries

[US13](../Backlog/Items.md#us13) · [FR-16](../Requirements/Functional.md#quiz-history-and-rewards) · [P7 and P8](../Team/PRACTICE-01.md)

## Package contract

[ProgressService](../../Packages/ASLearnerKit/Sources/LearningProgress/ProgressService.swift) returns a proposed transition. Only the host may commit it. A nil result means there is no change to save or announce.

1. After a complete, eligible question set has been answered, construct a [QuizSubmission](../../Packages/ASLearnerKit/Sources/LearningDomain/Attempts.swift) from the real counts. Measure elapsed seconds from presentation of the playable batch through final submission. Exclude preparation, saving and camera time. Reuse the ID on save retry.
2. Call `record(_:target:evidence:nominalXP:in:)` with the step's reviewed target, evidence kind and reward. Persist the returned state before practice. The score has its own date, count, denominator, fraction and [course metadata](../../Packages/ASLearnerKit/Sources/LearningProgress/CourseQuiz.swift). Prior standalone and legacy scores decode with absent metadata. The quiz badge depends on the individual grade. No XP, streak day or recognition is earned by this call.
3. Start an exercise with a fresh attempt ID and the stored quiz origin. Pass a confirmed skip or validated acceptance to `record(_:for:activeAttempt:in:)` with the current submission ID and active exercise from host state. Revoke the exercise on cancellation. Never derive the active exercise from the callback. A skip preserves the grade. The first validated success grants the unpaid node reward and adds the sign. A camera-only retry keeps the submission ID. Retaking the questions creates a new one. Duplicate deliveries and mismatched origins have no effect.
4. Use `pendingQuizReward(for:)` to find one unpaid skip per step. Preserve the historical skip after a separate retake completes the step. Calculate the mean from `meanQuizScore` and round only for display. Nil means no grades.

The host must check active attempt identity, eligibility, current evidence policy and cancellation before delivery. Merge the returned state with the corresponding course navigation, attempt IDs, pending skips and mistake records in the same atomic snapshot. Publish a result only after saving. Do not reapply the standalone quiz or node award to the same event.

## Evidence and remaining integration

[CourseQuizTests](../../Packages/ASLearnerKit/Tests/LearningProgressTests/CourseQuizTests.swift) runs in the [package suite](../ContinuousIntegration.md#run-locally).

| Case | Expected result |
| --- | --- |
| `retry` | Keep 0/3 or 2/3 through skip, serialize and restore, reject late success for the skipped ID, award 25 XP once on a fresh verified retry. |
| `cancelledAttemptCannotPayDuringSameSubmissionRetry` | A late success for a cancelled attempt with no saved outcome cannot pay during a new attempt on the same submission. Only the active attempt pays once. |
| `retakesKeepIndependentScoresAndOneStepReward` | Preserve 0/3, 3/5, 4/5 and 3/3. Mean 60%. The first 80% result unlocks the badge once. Skipping a retake cannot reopen a paid reward. |
| `rejectMismatchedAttemptsAndPreserveLegacyHistory` | Reject invalid submissions, non-quiz and stale origins, reused IDs, wrong targets and evidence kinds. Preserve prior scores. |

These fixtures inject decisions. They establish no RSL accuracy. The provisional Maya course remains ungraded. Host integration, answer timing on the live course, camera presentation, crash recovery and device acceptance remain open pending [KAN-44](KAN-44.md) and eligible assessments.
