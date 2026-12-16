# KAN-41 · Practice skips and retries

[US09 and KAN-50](../Backlog/Items.md#us09) cover [P1–P6](../Team/PRACTICE-01.md). The active [Maya course](../Content/Maya.md) has ten study lessons and optional, ungraded rehearsal. These checks use the retired course fixture with an assessed practice worth 25 XP. Injecting an accepted observation exercises progress rules only.

## Interaction

In frame 09.01 the assessed practice toolbar asks «Пропустить практику?» and explains the zero reward. Opening the popover pauses analysis and records the current capture ID. If no capture exists, the screen supplies a stable fallback ID. «Отмена» or dismissing the popover resumes the same attempt. Confirmation consumes the ID once, requests camera shutdown and saves the skip immediately. A failed write leaves the earlier snapshot intact and allows a save retry.

Frame 09.02 shows «Практика пропущена» and «0 XP». «Продолжить» returns to the map. The next step is available and the skipped step retains its retry action. A previously completed step stays completed. A quiz keeps its real answer score separately. [US13](../Backlog/Items.md#us13) owns the camera-only retry of a skipped quiz and its P8 checks.

## Reproduction

Run the [hosted test suite](../ContinuousIntegration.md#run-locally) and inspect [PracticeRetryTests](../../ASLearnerTests/PracticeRetryTests.swift). Each fixture uses fresh storage. The test camera session receives injected lifecycle events without recording or requesting permission.

| Scenario | Evidence | Expected result |
| --- | --- | --- |
| P1, P4 | `decisionOrder(skipFirst: true)` and the 375 pt `09.02-Skipped` attachment | First skip unlocks the next step and preserves XP, completions, badges, streak and recognition. Delayed frame and replay are ignored. |
| P2 | `decisionOrder(skipFirst: false)` | Earlier acceptance survives a conflicting skip. First-recognition badge and 25 XP persist. |
| P3, P5 | `retryReplayAndLaterSkip` | Relaunch restores the skip. XP deltas are 0, 25 and 0. A later skip preserves the award. |
| P6 | `cancelConfirmation` | Cancel leaves the same capture scanning. The saved snapshot and next step stay unchanged. A subsequent match is accepted. |
| D6 | `quizCaptureAndSubmissionAreDistinct` | A skipped camera check preserves one score of 2/3 and grants 0 XP even after a late result. |

Physical camera checks, VoiceOver interaction, the actual popover dismissal gesture and live RSL assessment require separate evidence. Keep automatic grading disabled for unreviewed Slovo gestures.
