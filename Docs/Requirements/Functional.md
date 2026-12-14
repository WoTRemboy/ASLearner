# Functional requirements

[Scope, decision status and source key](README.md) · [Audit evidence](../Audits/01-Prototype.md) · [Quality requirements](NonFunctional.md)

The actor is an individual learner. Each row defines a behaviour and a way to accept or reject it. The examples apply [confirmed decisions D5–D9](README.md#product-decisions).

## Start and study

| ID | Priority | Required behaviour | Acceptance example | Basis |
| --- | --- | --- | --- | --- |
| FR-01 | Must | Explain camera use and let a learner finish onboarding with or without granting access. | On a fresh install, defer permission. Open theory and the dictionary, then relaunch. Onboarding stays complete and no capture starts. | R2 §1.3, A06 |
| FR-02 | Must | Show the current module, ordered steps, types, progress and next eligible item. Prevent access to locked steps. | A new learner can start step 1. A direct request for locked step 3 fails. Completing step 1 opens only step 2. Replaying step 1 does not unlock step 3. | R2 §§1.2, 5.2 |
| FR-03 | Must | Restore the learning path, skips, accepted attempts, XP, level, streak, badges, scores and mistake history from local state. | Finish a lesson, skip an exercise, submit a quiz with an error and relaunch offline. The next eligible item, visible counts, error and zero-XP skip agree with the prior session. | R2 §2, A05 |
| FR-04 | Must | Search the local dictionary by sign name or category and open a detail page. | A case-insensitive partial query narrows results. A nonempty query with zero matches shows an empty state. Clearing the query restores all entries. Details show meaning, category, difficulty, instructions and available reference media. | R2 §§1.2, 6.5, A11 |
| FR-05 | Must | Distinguish reviewed RSL learning material, unassessed examples and exercises eligible for automatic assessment. | Each published entry links to a reviewed reference. An entry with no supported assessment offers independent rehearsal without claiming a verified result. Unreviewed entries stay outside the published lesson set. | D1, A03 |
| FR-06 | Must | Present the target, a movement reference and instructions before capture. Show the learner's preview only after explicit start and successful camera setup. | Start with permission granted, denied, restricted and unavailable hardware. Only the ready case enters active capture. Other cases explain recovery and allow exit or skip without recognition credit. | R2 §6.3, A06 |
| FR-07 | Must | Stop the current session on Stop, exit or loss of active use. Ignore late permissions, frames and completions belonging to old attempts. | Stop while waiting for permission. Grant it later. No capture begins until a new start. After retry, a late result from the earlier attempt changes neither state nor rewards. | A06, P §4.4 |

## Feedback and attempts

| ID | Priority | Required behaviour | Acceptance example | Basis |
| --- | --- | --- | --- | --- |
| FR-08 | Must | Distinguish no detection, uncertain evidence, a different sign, an unknown class, unavailable assessment and a confirmed match. Keep the target separate from the observation. | With target `no`, feed `Victory` at 0.98. Never display it as 98% evidence for `no`. If hand position is unknown, suggest retrying without asserting that the hand left the frame. | R2 §3, P §7.2, A03, A07 |
| FR-09 | Must | Apply one exercise acceptance decision to the success message, advancement by success and recognition award. Require motion evidence where the reference requires movement. | With a 0.90 exercise cutoff, a matching 0.80 result cannot show final success. A qualifying result at the boundary can succeed once only if all other criteria hold. A still fist cannot pass a motion-dependent exercise. | D1, A03, A07 |
| FR-10 | Must | Allow explicit skip. Confirming it ends the practice, records a skip, grants zero XP and unlocks the next eligible item under D5. Cancelling the confirmation returns to practice. | Skip the first practice from a fresh profile. The next step opens. XP, completed count, recognised signs, recognition badges and streak do not increase. A late matching frame has no effect. | D2, D5, A01 |
| FR-11 | Must | Allow a skipped activity to be retried. Keep previous successes intact. | The first accepted retry replaces the outstanding skip in the path, records success and pays the configured first-completion XP once. A repeated callback, replay or subsequent skip creates no extra reward and erases no earlier result. | D2, D5, A01 |
| FR-12 | Must | Assemble at least three distinct questions from eligible, reviewed lesson material. Use local templates if generation is unavailable or unsuitable. | With weights available and then missing, verify three or more different prompts on a prepared fixture. If there is too little valid content, offer retry or return without starting or grading an empty quiz. | R2 §§4.2, 6.4, A04, A08 |
| FR-13 | Must | Preserve the approved answer and keep the prompt, choices and hint consistent after generation or fallback. | Supply a contradictory key, one repeated distractor and malformed JSON in separate runs. Each produces a safe fallback or a recoverable error. Every displayed single-choice question has distinct choices and exactly one supported answer. | R2 §4.2, A04 |
| FR-14 | Must | Retain incorrect answers with their sign or topic and use relevant mistakes when selecting review questions. | Miss a movement question, then start another eligible quiz with room for review. Include that concept. An unrelated lesson must not present that error as its own. Verify selection with local generation disabled too. | R2 §4.2, A08 |
| FR-15 | Must | Show quiz preparation progress, allow cancellation and prevent unanswered questions from being advanced as submitted. Provide correctness feedback and an explanation after the first selection. | Cancel during generation. A late result cannot open a quiz or grant a reward. In a valid quiz, a second tap cannot change a submitted choice. No answer or hint is revealed before selection. | R2 §6.4, A02, A08 |

## Scores, progress and independent practice

| ID | Priority | Required behaviour | Acceptance example | Basis |
| --- | --- | --- | --- | --- |
| FR-16 | Must | Follow the question set with a distinct practice check. Show actual correct count, total, percentage, elapsed attempt time and camera outcome. Save each graded submission once and calculate the arithmetic mean of all attempt percentages. | Score 0/3 and skip the camera. Keep 0/3 and award 0 XP. A successful camera-only retry pays the pending node reward once and adds no score. Retaking the questions for 3/3 adds a second score. Duplicate submission adds none. Exclude preparation time. | D2, D6, D7, R2 §6.4, A02 |
| FR-17 | Must | Label self-assessment separately from a graded checkpoint. Show outstanding skipped work in the module summary. | Tick every checklist item. No quiz score or quiz-mastery badge is created. If any required practice is still skipped, the summary offers retry and does not claim full completion. | D5, D8, R2 §5.2, A02 |
| FR-18 | Must | Update XP and level from the award actually granted. Show the same gain on the result screen and profile. | For a node worth 25 XP, skip, succeed and replay. The displayed changes are 0, 25 and 0. Crossing a level boundary updates both the level and remaining XP consistently. | D2, D5, A01, A10 |
| FR-19 | Must | Count a completed lesson or a verified success once per local day, including a genuine repeat or dictionary success. A skip or duplicate event never extends the streak. | Starting from three days, another completion on the same day leaves three. A next-day completion gives four. Missing a full day resets the next qualifying completion to one. Repeat across relaunch. | D9, R2 §5.1, A05 |
| FR-20 | Must | Unlock lesson, sign, streak, quiz and module achievements from qualifying events. Notify once and show the latest earned entries first. Keep the full list available. | The first completed lesson earns its badge. Skips and self-checks alone cannot unlock recognition or quiz mastery. A single graded attempt of 4/5 qualifies for the quiz badge even after 3/5. Outstanding required skips block the module badge. Repeat delivery shows no second notification. | D7, D8, R2 §§5.1, 6.4, A02, A10 |
| FR-21 | Must | Expose progress and attempt history from the active profile. Distinguish completed, skipped and assessed items. | Check an empty profile and one with 11 completed steps across two fixture modules. Show 11, the correct catalogue coverage, real quiz results and separate pending skips. Return to a skipped step from the course. | R2 §§1.2, 6.4, A10 |
| FR-22 | Should | Show the effective status of camera access, local generation and other advertised settings. | Deny permission and remove optional weights. Settings identifies unavailable or template-only features accurately. No inactive reminder is shown as enabled. | A10 |
| FR-23 | Must | Provide short theory, illustrated references, camera preparation and contextual help during practice. The host controls actions and navigation. | Read theory, open a reference, dismiss it and resume. Cancelling a dismissal does not advance a step. Help never starts capture, marks success or changes XP on its own. | R2 §6.2, P §§4, 7, A11 |
| FR-24 | Must | Allow practice from dictionary details using the same support and evidence rules as the course, with a distinct attempt origin. | Rehearse a supported sign twice from the dictionary. Two verified attempts on consecutive days add one sign to coverage and count on both days. XP, course nodes and skips remain unchanged. An unsupported attempt remains unassessed. | R2 §6.5, D1, D9, A03 |

## Worked example · A skipped activity is recoverable

Start after completing the first theory step in the current ten-step fixture. The initial level and XP in this example come from the prototype. Production rewards remain configurable.

| Event | Completed steps | Outstanding skips | XP total | Recognition history | Next action |
| --- | --- | --- | --- | --- | --- |
| Theory finished | 1 | 0 | 10 | Empty | Open practice |
| Practice skipped | 1 | 1 | 10 | Empty | Continue to the quiz or retry practice |
| Stale result from skipped attempt | 1 | 1 | 10 | Empty | Unchanged |
| First accepted retry | 2 | 0 | 35 | One accepted sign | Continue to the quiz |
| Duplicate acceptance or repeat visit | 2 | 0 | 35 | One accepted sign | Unchanged |

The successful rows assume a validated RSL exercise or a controlled acceptance fixture. The [current model inventory](../Audits/01-Prototype.md#e3-classifier-coverage-and-thresholds) does not establish RSL correctness.

## Quiz history and rewards

Run this sequence on a fresh combined node worth 25 XP. Each new submission has a distinct attempt ID. No submissions means no average yet. Round only for display.

| Event | Saved scores | Mean | XP change | Other effects |
| --- | --- | --- | --- | --- |
| Submit 0/3 and skip the camera | 0/3 | 0% | 0 | The next step opens. The node stays pending. |
| Retry the camera successfully | 0/3 | 0% | +25 | Clear the skip. The node is complete even with a zero quiz score. |
| Replay the same success after relaunch | 0/3 | 0% | 0 | No new result, streak credit or reward. |
| Submit 3/5 on a full retake | 0/3, 3/5 | 30% | 0 | No quiz badge. The original reward has already been paid. |
| Submit 4/5 | 0/3, 3/5, 4/5 | 46.67% | 0 | Award the quiz badge once for this 80% submission. |
| Submit 3/3 | 0/3, 3/5, 4/5, 3/3 | 60% | 0 | Keep all four results. Do not repeat the badge notification. |

The final mean is (0% + 60% + 80% + 100%) / 4. A second delivery of the same submission and a camera-only retry both leave that denominator unchanged.

With one required sign still skipped, ticking the checkpoint checklist adds no score and leaves the module incomplete. Verifying the same sign in the dictionary on the next day can extend the streak and update coverage, but cannot clear the course skip. A verified retry on the course clears it. If every other required step is complete, the module now qualifies for its badge. Both successes on the same local day count as one streak day.
