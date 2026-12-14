# PRACTICE-01 · Skipping a camera exercise

**Status** — The owner confirmed P1–P8 on 14 December 2026 through D5 and D6. See [POL-01 scoring examples](../Requirements/Functional.md#quiz-history-and-rewards) for retakes, streaks and module completion. These scenarios describe expected behaviour.

## Why this matters

A learner can skip the camera step and finish the lesson. Counting that choice as successful recognition would inflate learning statistics. Source inspection at `ca964cf` shows the following path.

1. The skip action and the recognition callback both set `didRecognizeGesture` in `LearningGesturePracticeView`.
2. `LearningFlowView` passes the completed node to `applyLearningNodeAward` without the attempt outcome.
3. `MockGamificationService.awardLearningNode` inserts the gesture into `recognizedGestures` on first completion of a practice node. The default container selects this service.

The [initial audit](../Audits/01-Prototype.md) reproduced the award behaviour at service level. Verify the complete interaction and achievements on device.

## Skip and retry policy

Skipping practice grants **0 XP**. Keep access to the next step separate from the count of completed exercises. A skip creates no recognition record, achievement or streak credit. The first verified course retry earns the unpaid completion reward once. See [decisions D2, D5 and D6](../Requirements/README.md#product-decisions).

| ID | Scenario | Expected result | Evidence |
| --- | --- | --- | --- |
| P1 | Confirm Skip on the first practice | Show Skipped and 0 XP. Unlock the next step. Keep completed count, streak and recognition history unchanged. | State transition test and screen observation |
| P2 | Receive an accepted event, then finish | Add the gesture once, evaluate achievements and show the camera result. | Injected event test plus an independent device check |
| P3 | Skip, relaunch, retry successfully and replay | Restore the skip. Then add the sign on first success. For a 25 XP node, the deltas are 0, 25 and 0. | Sequential attempt and persistence test |
| P4 | Deliver a late camera event after skipping | The skipped attempt remains skipped and no recognition award is issued. | Controlled event ordering |
| P5 | Skip a previously accepted gesture | Preserve earlier recognition. Grant no duplicate award. | Test with existing progress |
| P6 | Open the skip confirmation and cancel | Stay in the attempt without changing history, XP or step access. | Interaction test |
| P7 | Answer two of three questions correctly and skip the camera check | Keep one 2/3 entry, mark the camera check skipped and award 0 XP. The bundled reward stays pending. No recognition badge is earned. | Quiz and award integration test |
| P8 | Retry only the skipped camera check from P7, succeed, then deliver the result twice | Release the pending reward exactly once. Keep one 2/3 entry. Clear the outstanding skip and update recognition once. | Retry and replay test |

Exercise the theory, quiz and checkpoint paths if they share the same completion handler. Keep training data, motion classification and dictionary content outside this task. A simulated event verifies application logic only.

For each criterion, report passed, failed or unverified. Include test names, observations, blockers and any remaining risk. Separate claims about pose detection, recognition under the current policy and the learner's ability to reproduce a sign.
