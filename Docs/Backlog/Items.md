# ASLearner · Backlog items

[Priorities, dependency order and release policy](README.md) · [Functional requirements](../Requirements/Functional.md) · [Quality requirements](../Requirements/NonFunctional.md)

Each entry describes planned work. The lead role suggests expertise and leaves assignment open. AC numbers are local to a card. The two subtasks below each story inherit its release scope and prerequisites.

## E01

**Build the trainer as independent Swift modules** · KAN-4 · P0

Reproduce the host build and share an instruction screen across theory and practice. Extract the six proposed targets in dependency order. Keep navigation, storage and binary adapters in the app.

### MOD-00

**Reproduce the workspace build and capture regression cases** · KAN-12 · Task · P0 · iOS and QA

Give the team a repeatable way to build the current iPhone app and distinguish prototype behaviour from intended outcomes.

**Blocked by** · No backlog prerequisites

**Trace** · NFR-13 A01 A02 A03 A04 A09

- **AC1** · Document the toolchain, workspace schemes, iOS 26 simulator and exact build and test commands. Record pinned Pods, the required llama.xcframework, gesture model provenance and optional GGUF separately.
- **AC2** · Build from two independent checkouts. Add a repeatable test entry point. Mark missing artifacts and hardware checks as blocked until verified.
- **AC3** · Save sanitised baseline observations for theory, image fallback, quiz and checkpoint. Capture skip credit, a fabricated 1/1 score, an unsupported motion and a false question key as separate regression fixtures.

### MOD-01

**Extract InformationScreens and connect theory and practice** · KAN-13 · Task · P0 · iOS

Build the first reusable presentation target in Packages/ASLearnerKit. Keep resource choice, navigation, camera and rewards in the host.

**Blocked by** · [MOD-00](#mod-00)

**Trace** · D4 FR-23 NFR-06 NFR-14 NFR-15 A09 A11

- **AC1** · Build and test InformationScreens on its own without Pods or model files. Demonstrate the same screen in theory and practice and link the workspace.
- **AC2** · Run IS-1 through IS-5 in Docs/MigrationPlan.md, including image fallback, long text, one action per choice and cancellation without side effects.
- **AC3** · Check quiz and checkpoint callers for duplicate navigation or scrolling. Keep behaviour fixes separate and record a rollback point.

### MOD-02

**Define attempts, observations and results in LearningDomain** · KAN-17 · Task · P0 · Architecture

Define stable identities and provider contracts shared by the three feature tracks. Keep reward policy configurable.

**Blocked by** · [MOD-01](#mod-01)

**Trace** · D4 FR-03 FR-09 FR-10 FR-16 NFR-06 NFR-07 A01 A02

- **AC1** · Represent course, dictionary and quiz origins, attempt IDs, observed evidence, skip, cancellation, assessed outcome, actual score and pending reward independently.
- **AC2** · Construct all cases with deterministic camera, question, progress and draft providers. Compile without SwiftUI or ML. Read existing step IDs and stored mistake records.

### MOD-03A

**Extract LearningProgress and isolate state transitions** · KAN-18 · Task · P0 · iOS

Move award, eligibility and streak rules behind an injected service. Keep persistence adapters in the host.

**Blocked by** · [MOD-02](#mod-02)

**Trace** · FR-02 FR-03 FR-18 FR-19 NFR-04 NFR-06 A05

- **AC1** · Build the target with LearningDomain. Replay existing rewards, duplicate events, day boundaries and stored progress against a controlled clock.
- **AC2** · Compare with the baseline. Record known differences and handle reward corrections in separate stories.

### MOD-03B

**Extract QuizGeneration behind a draft provider** · KAN-19 · Task · P0 · Language model

Separate question assembly from llama.cpp, the app bundle and presentation.

**Blocked by** · [MOD-02](#mod-02)

**Trace** · FR-12 FR-13 NFR-06 NFR-07 A04 A08

- **AC1** · Build with LearningDomain only as a first-party dependency. Inject fixed valid, malformed, repetitive and unavailable results.
- **AC2** · Link the host adapter and compare observed fallback behaviour with the baseline. Record live inference checks separately.

### MOD-03C

**Extract PracticeFeature and inject capture events** · KAN-20 · Task · P0 · iOS and Vision

Share the practice view across course and dictionary callers with a host-supplied preview and typed events.

**Blocked by** · [MOD-01](#mod-01), [MOD-02](#mod-02)

**Trace** · FR-06 FR-07 FR-24 NFR-02 NFR-05 NFR-06 A06

- **AC1** · Build against LearningDomain and InformationScreens. The host camera adapter manages permissions and MediaPipe, processes frames transiently on device and passes only typed observations to the feature.
- **AC2** · Run simulated denial, retry, cancellation and stale results. Record actual iPhone start and stop checks separately from simulations.

### MOD-04

**Compose LearningFeature and verify the final module graph** · KAN-21 · Task · P1 · iOS

Inject content and services into LearningFeature. Retain navigation and concrete providers in the host.

**Blocked by** · [MOD-03A](#mod-03a), [MOD-03B](#mod-03b), [MOD-03C](#mod-03c)

**Trace** · D4 NFR-06 NFR-07 NFR-13 A09 A10

- **AC1** · Remove temporary imports. Compare the host and all six package targets with Docs/Architecture.md. Check all 12 proposed edges, missing dependencies, forbidden imports, cycles, isolated builds and host linking.
- **AC2** · Exercise the introductory fixture through checkpoint, dictionary and profile with injected providers. Add a second module and step 11 without editing view totals or changing existing IDs.

## E02

**Learn from reviewed Russian Sign Language examples** · KAN-5 · P0

Give each published sign a reviewed meaning, movement reference and capability. Learners can look up and rehearse signs offline. Only validated evidence can earn recognition.

### US01

**Know which RSL signs can be assessed** · KAN-23 · Story · P0 · RSL reviewer and Product

As a learner, I want reviewed examples and clear assessment limits so that I know what the trainer can verify.

**Blocked by** · No backlog prerequisites

**Trace** · D1 FR-05 NFR-10 A03

- **AC1** · Agree on the starter set with a qualified RSL reviewer. Each published entry has an ID, source, version, meaning, movement, accepted variants, review status and assessment limits.
- **AC2** · Exclude unreviewed entries. Reviewed examples without validated assessment are marked for optional rehearsal and cannot block completion or earn recognition.

| Technical subtask | Lead | Completion evidence |
| --- | --- | --- |
| US01.1 · KAN-29 · Review the starter vocabulary and its references | RSL reviewer | Inventory the ten candidate entries and four diagrams. Record missing media, required motion, variants and approval per item in a versioned register. Obtain review before publication. |
| US01.2 · KAN-30 · Filter lessons by review and assessment status | iOS | Model unreviewed, reviewed rehearsal and verified assessment separately. Test all three states with fixtures. Default unknown capabilities to ungraded. |

### CV-01

**Validate the evidence needed to grade each starter sign** · KAN-24 · Task · P0 · Vision and RSL reviewer

Establish the assessment capability of the starter vocabulary independently of the interface. Audit the bundled generic pose labels and evaluate a suitable local method where motion is required.

**Blocked by** · [US01](#us01)

**Trace** · D1 FR-05 FR-09 NFR-10 A03 A07

- **AC1** · For each graded sign, retain the method and version, required signals, decision window, thresholds, accepted variants, positive examples and negative controls approved for that exercise.
- **AC2** · Reject a stationary pose for movement tasks. Supply an on-device evidence provider for supported items. Keep unverified items optional and ungraded. If no graded exercise is supported, flag the assessed path as blocked and revise scope with the owner.

### US02

**Find and inspect a sign offline** · KAN-25 · Story · P1 · iOS

As a learner, I want to search by name or category so that I can check a sign before practice.

**Blocked by** · [US01](#us01)

**Trace** · FR-04 NFR-01 NFR-14 A11

- **AC1** · Case-insensitive partial queries narrow the local results. A nonempty query with no match shows an empty state. Clearing restores all published entries.
- **AC2** · Details show meaning, category, difficulty, instructions, available reference media and assessment availability without a network connection.

| Technical subtask | Lead | Completion evidence |
| --- | --- | --- |
| US02.1 · KAN-31 · Index approved names and categories locally | iOS | Normalise queries using the interface locale. Cover partial names, category matches, case changes, no matches and reset. |
| US02.2 · KAN-32 · Render reference details and capability labels | iOS | Test a complete entry and a reviewed example with limited media. Prevent unreviewed content from appearing in search or direct navigation. |

### US10

**Practise directly from the dictionary** · KAN-42 · Story · P1 · iOS

As a learner, I want to rehearse a sign independently so that I can repeat it without changing my course.

**Blocked by** · [US02](#us02), [US08](#us08), [US06](#us06), [POL-01](#pol-01)

**Trace** · FR-24 FR-05 NFR-04 A03

- **AC1** · Launch the shared practice flow with dictionary origin. The same evidence rules apply to supported signs. Unsupported rehearsal remains unassessed.
- **AC2** · Verify one sign twice. Coverage increases once, and course eligibility, awards, XP and skips are unchanged. A verified attempt qualifies for the daily streak under D9.

| Technical subtask | Lead | Completion evidence |
| --- | --- | --- |
| US10.1 · KAN-51 · Route dictionary details to the shared practice session | iOS | Pass the sign, capability and a fresh dictionary attempt ID. Keep independent results separate from the active course node. |
| US10.2 · KAN-52 · Verify repeated and unsupported dictionary attempts | QA | Compare course and profile snapshots around two accepted attempts, an unsupported rehearsal and a cancellation. Ensure that pending course work survives. |

## E03

**Follow a course and resume offline** · KAN-6 · P0

Let a beginner start without camera permission, learn from illustrated instructions, follow the next eligible step and recover a consistent profile after relaunch.

### POL-01

**Agree on progression, repeat scoring and reward rules** · KAN-22 · Task · P0 · Product owner

Apply the [owner decisions](../Requirements/README.md#product-decisions) of 14 December 2026. Use [P1–P8](../Team/PRACTICE-01.md) and the [worked cases](../Requirements/Functional.md#quiz-history-and-rewards) for acceptance.

**Blocked by** · No backlog prerequisites

**Trace** · D2 D5 D6 D7 D8 D9 FR-10 FR-11 FR-16 FR-17 FR-18 FR-19 FR-20 FR-24 A01 A02

- **AC1** · Record the owner decision on next-step eligibility, pending skips, first successful retry and the combined camera reward. Update D5, D6 and scenarios P1 to P8 if needed.
- **AC2** · Define retake history and averaging, checkpoint and module completion, the confirmed 80% badge threshold, streak eligibility and independent practice incentives. Record worked cases with zero, partial and full scores.

### US05

**Read a lesson and reopen practice instructions** · KAN-14 · Story · P1 · iOS

As a beginner, I want to reopen illustrated guidance so that I can check a movement without losing my place.

**Blocked by** · [MOD-01](#mod-01)

**Trace** · FR-23 NFR-06 NFR-14 NFR-15 A11

- **AC1** · Theory and practice show concise text and a reference or an explicit fallback. The host owns each action.
- **AC2** · Open and dismiss help, then cancel a dismissal. The active attempt, XP, recognition and capture state stay unchanged. A deliberate continue action advances exactly once.

| Technical subtask | Lead | Completion evidence |
| --- | --- | --- |
| US05.1 · KAN-15 · Wire contextual help to the host lesson state | iOS | Supply localised content and reference assets. Return a single action for Continue, Back or dismissal and preserve the current attempt. |
| US05.2 · KAN-16 · Exercise help, fallback images and cancellation | QA | Compare the attempt ID and counters before and after help. Check focus and the final action with long text, narrow width and VoiceOver. |

### US06

**Restore the last committed learning state** · KAN-26 · Story · P0 · iOS

As a returning learner, I want to resume offline so that closing the app never loses a committed result.

**Blocked by** · [MOD-03A](#mod-03a)

**Trace** · FR-03 NFR-01 NFR-03 NFR-04 A05

- **AC1** · Relaunch offline after a lesson, a skip and a quiz mistake. Restore onboarding, current path, eligibility, skips, accepted attempts, XP, level, streak, badges, scores and mistake history.
- **AC2** · Terminate after each commit and replay duplicate events in both orders. The first committed outcome wins. Upgrades preserve supported records. Damage to one record permits recovery without inventing success.

| Technical subtask | Lead | Completion evidence |
| --- | --- | --- |
| US06.1 · KAN-33 · Persist a versioned progress snapshot and event identities | iOS | Keep storage in the host. Commit the attempt outcome and derived awards atomically. Read prior IDs and legacy mistakes. Retain no camera frames. |
| US06.2 · KAN-34 · Test interrupted writes, migration and duplicate delivery | QA | Run mixed and damaged fixtures, kill and reopen around commit boundaries and compare each restored field. Check that unaffected entries survive. |

### US04

**See the next eligible course step** · KAN-28 · Story · P0 · iOS

As a learner, I want to see available steps and my current module so that I know where to continue.

**Blocked by** · [MOD-03A](#mod-03a), [POL-01](#pol-01)

**Trace** · FR-02 NFR-07 D5

- **AC1** · Show ordered steps, types, current module, progress, locks and the next eligible step. Reject a direct request for step 3 on a new profile.
- **AC2** · Completing step 1 opens only step 2. Replaying step 1 cannot open step 3. Use the approved skip policy and count skips separately.

| Technical subtask | Lead | Completion evidence |
| --- | --- | --- |
| US04.1 · KAN-37 · Compute eligibility from stable course and attempt IDs | iOS | Keep eligibility, completion and assessment distinct. Guard both direct navigation and roadmap selection. Apply the outcome of POL-01. |
| US04.2 · KAN-38 · Verify ordering, replay and additional modules | QA | Use a fresh fixture and then a second module with an eleventh node. Check lock states, counts and next-step selection without hard-coded totals. |

### US03

**Start studying without granting camera access** · KAN-27 · Story · P1 · iOS

As a new learner, I want to defer camera access so that I can start with theory and the dictionary.

**Blocked by** · [US06](#us06), [US02](#us02), [US05](#us05)

**Trace** · FR-01 NFR-01 NFR-02 A06

- **AC1** · Explain the camera purpose and offer a clear deferral. Finishing onboarding with either choice does not start capture.
- **AC2** · After deferral, open theory and dictionary offline. Relaunch without repeating onboarding or starting capture.

| Technical subtask | Lead | Completion evidence |
| --- | --- | --- |
| US03.1 · KAN-35 · Persist onboarding independently of camera permission | iOS | Store completion in the local profile and read permission separately. Route a deferred learner to study without opening a session. |
| US03.2 · KAN-36 · Verify fresh install and relaunch with both choices | QA | Check theory and search offline. Inspect permission requests and confirm zero capture sessions before an explicit practice start. |

## E04

**Practise with the camera or skip for zero XP** · KAN-7 · P0

Keep the learner in control of capture. Match feedback to real evidence. Distinguish skipping, cancellation, assessed success and a later retry across sessions.

### US07

**Start and stop the camera on my terms** · KAN-39 · Story · P0 · iOS

As a learner, I want to review the target and control the camera so that I can practise privately and stop immediately.

**Blocked by** · [MOD-03C](#mod-03c)

**Trace** · FR-06 FR-07 NFR-02 NFR-05 A06

- **AC1** · Show the movement reference and instructions before capture. Only explicit Start, permission and a ready camera activate preview. Denied, restricted or unavailable hardware states explain recovery and allow exit or skip.
- **AC2** · Stop, leave or background during setup and capture. No frames, permissions, timers or completions from the old attempt affect a retry. Exit stays available.

| Technical subtask | Lead | Completion evidence |
| --- | --- | --- |
| US07.1 · KAN-45 · Implement an attempt-scoped camera state machine | iOS | Gate preview on successful setup. Invalidate the session on Stop, dismissal and loss of activity. Treat denied and unavailable states separately and keep raw frames transient. |
| US07.2 · KAN-46 · Reproduce delayed permissions and stale frames | QA | Grant access after Stop, then retry and deliver old frames out of order. Assert no capture after Stop and no state or reward changes. Confirm on an iPhone. |

### US08

**Receive feedback that matches the observed sign** · KAN-40 · Story · P0 · Vision and iOS

As a learner, I want feedback to reflect what the camera actually observed so that I can correct my movement.

**Blocked by** · [US07](#us07), [CV-01](#cv-01)

**Trace** · FR-08 FR-09 NFR-10 A03 A07

- **AC1** · Show distinct states for no detection, uncertainty, a different sign, an unknown class, unavailable assessment and a verified match. Never attribute Victory at 0.98 to a target of no or invent a hand position.
- **AC2** · Use one decision for success, advancement by success and recognition. At a 0.90 cutoff reject 0.80. Accept the boundary once only with complete evidence. A static fist cannot pass a moving sign.

| Technical subtask | Lead | Completion evidence |
| --- | --- | --- |
| US08.1 · KAN-47 · Map observations to feedback and a single assessment decision | Vision | Keep target ID, observed class, confidence, motion evidence and capability separate. Feed the same decision to presentation, progress and rewards. |
| US08.2 · KAN-48 · Test the six feedback states and acceptance boundary | QA | Run synthetic classes and reviewed examples including wrong labels, missing motion and repeated acceptance. Distinguish policy tests from evidence of RSL validity. |

### US09

**Skip practice for zero XP and return later** · KAN-41 · Story · P0 · iOS

As a learner, I want to skip a camera exercise and retry later so that I can keep studying without receiving false credit.

**Blocked by** · [US04](#us04), [US06](#us06), [US07](#us07)

**Trace** · D2 D5 FR-10 FR-11 FR-18 NFR-04 A01 PRACTICE-01

- **AC1** · Cancelling confirmation resumes the attempt. Confirming stops it and records a skip with zero XP and no new completion, recognition, badge or streak credit. A late match has no effect.
- **AC2** · Under D5, open the next eligible step and keep the skip visible. After relaunch, the first accepted retry clears it. For a 25 XP fixture, skip, success and replay yield 0, 25 and 0. A later skip preserves previous success.
- **AC3** · Run P1 to P6 with injected acceptance. Verify real device recognition separately with US08 before release.

| Technical subtask | Lead | Completion evidence |
| --- | --- | --- |
| US09.1 · KAN-49 · Separate skip, cancellation and success in the award transaction | iOS | Use attempt IDs and the approved POL-01 decision. Store the outstanding skip and effective XP delta atomically. Never infer success from leaving the screen. |
| US09.2 · KAN-50 · Run PRACTICE-01 P1 to P6 across retries and relaunch | QA | Deliver a stale match after skip and reverse the order. Verify first committed outcome, earlier recognition, badges, step access, actual XP and cancellation. |

## E05

**Take reliable quizzes and revisit mistakes** · KAN-8 · P0

Use reviewed questions with an offline fallback. Report actual scores independently of camera checks. Return to missed concepts and distinguish self-assessment from grading.

### US11

**Take a valid quiz even without model weights** · KAN-43 · Story · P0 · Language model

As a learner, I want trustworthy questions based on my lesson so that I can practise offline without learning an incorrect answer.

**Blocked by** · [MOD-03B](#mod-03b), [US01](#us01)

**Trace** · FR-12 FR-13 NFR-01 NFR-12 A04 A08

- **AC1** · Prepare at least three distinct eligible prompts from reviewed facts with and without optional weights. Insufficient material offers retry or return without creating a grade.
- **AC2** · Each question has distinct choices, exactly one approved answer and a consistent hint. Accept zero contradictory, ambiguous, duplicate or fabricated items in the reviewed test set.

| Technical subtask | Lead | Completion evidence |
| --- | --- | --- |
| US11.1 · KAN-53 · Validate drafts against reviewed facts and refill from templates | Language model | Preserve the canonical answer, deduplicate prompts and choices, and use local templates on timeout, missing weights or invalid drafts. Bound retries. |
| US11.2 · KAN-54 · Review both question sources against adversarial fixtures | QA and RSL reviewer | Exercise malformed JSON, empty output, changed keys, misleading hints, repeated choices and multiple right answers. Record source, validation result and fallback reason with no learner data. Obtain semantic review. |

### US12

**Cancel quiz preparation and answer once** · KAN-44 · Story · P0 · iOS

As a learner, I want to cancel a slow quiz and get an explanation after answering so that I control my study session.

**Blocked by** · [US11](#us11)

**Trace** · FR-15 NFR-05 A08

- **AC1** · Show preparation status and an available exit. Cancel, leave or background and retry. A late result cannot open the old quiz, start a timer or pay a reward.
- **AC2** · An unanswered prompt cannot be submitted as answered. The first selection locks the answer and reveals correctness and explanation. No hint or key is exposed beforehand.

| Technical subtask | Lead | Completion evidence |
| --- | --- | --- |
| US12.1 · KAN-55 · Scope generation and submission to the active quiz | iOS | Track preparation, cancellation and the selected choice separately. Invalidate the prior request on retry and keep answer feedback accessible. |
| US12.2 · KAN-56 · Test late completions, repeated taps and unanswered prompts | QA | Delay generation across cancellation and backgrounding. Check for zero stale views, timers and awards. Verify first-selection feedback and blocked double submission. |

### US13

**See the real quiz score separately from camera practice** · KAN-57 · Story · P0 · iOS

As a learner, I want my answers graded independently of the camera check so that I can trust my score and revisit unfinished practice.

**Blocked by** · [US09](#us09), [US12](#us12)

**Trace** · D2 D6 FR-16 NFR-04 A02 QUIZ-01 PRACTICE-01

- **AC1** · Follow the questions with a distinct camera check. Show actual correct count, total, percentage, answer time excluding preparation and camera outcome. A 0/3 attempt with a camera skip stays 0/3 and awards zero XP.
- **AC2** · Under D6, a camera-only retry releases the pending award once without adding another score. Retaking the questions for 3/3 adds a second score. Duplicate events add none. Verify P7 and P8 using 2/3.

| Technical subtask | Lead | Completion evidence |
| --- | --- | --- |
| US13.1 · KAN-64 · Store answer submissions separately from camera outcomes | iOS | Link the quiz and practice attempt IDs. Reject empty submissions, capture elapsed answer time and apply the approved POL-01 repeat and reward policy. |
| US13.2 · KAN-65 · Test QUIZ-01 and PRACTICE-01 P7 and P8 | QA | Assert 0/3, 2/3 and 3/3 histories, one pending award, camera-only retry, full retake and duplicate delivery after relaunch. Verify the approved average and no fabricated 1/1. |

### US15

**Distinguish self-assessment from a completed module** · KAN-59 · Story · P0 · iOS

As a learner, I want the checkpoint to show unfinished practice so that I know what remains before completion.

**Blocked by** · [US13](#us13)

**Trace** · D5 FR-17 FR-20 A02

- **AC1** · Label the checklist as self-assessment. Checking every item creates no graded attempt, artificial score or quiz-mastery badge.
- **AC2** · Under D8, the summary offers retry for every outstanding required skip and withholds full completion until resolved. Optional unsupported rehearsal never blocks completion.

| Technical subtask | Lead | Completion evidence |
| --- | --- | --- |
| US15.1 · KAN-69 · Separate checklist state from graded attempts | iOS | Use distinct outcome types. Derive the module summary from the approved required set and link pending exercises to retry. |
| US15.2 · KAN-68 · Test outstanding, optional and completed paths | QA | Compare an all-ticked checklist, required skips, optional unassessed material and a successful retry. Verify saved scores and module eligibility. |

### US14

**Review relevant mistakes in a later quiz** · KAN-58 · Story · P1 · Language model and iOS

As a learner, I want later quizzes to revisit my mistakes so that I can improve on difficult concepts.

**Blocked by** · [US13](#us13)

**Trace** · FR-14 FR-03 A08

- **AC1** · Record an incorrect answer with its sign or topic, relaunch, and include it in the next relevant quiz with space for review.
- **AC2** · Exclude unrelated mistakes. Both the generated and template paths preserve eligibility, answer validity and prompt diversity.

| Technical subtask | Lead | Completion evidence |
| --- | --- | --- |
| US14.1 · KAN-66 · Persist missed concepts and prioritise eligible review prompts | iOS | Store topic and lesson references on submission. Feed relevant errors to both question sources without leaking unrelated lessons. |
| US14.2 · KAN-67 · Verify review selection with and without generation | QA | Miss a movement question and compare two lessons after relaunch. Test empty history and verify the three-question minimum. |

## E06

**Understand progress, rewards and remaining work** · KAN-10 · P1

Make awards, streaks, badges and profile history agree with saved attempts. Keep pending skips visible and make feature availability clear.

### US19

**See which settings are currently active** · KAN-63 · Story · P2 · iOS

As a learner, I want settings to reflect device capabilities so that I know which features are available.

**Blocked by** · [US07](#us07), [US11](#us11)

**Trace** · FR-22 A10

- **AC1** · Deny permission and remove optional weights. Settings report unavailable camera and template-only questions.
- **AC2** · Recheck after a change. Inactive reminders and unsupported features never appear enabled.

| Technical subtask | Lead | Completion evidence |
| --- | --- | --- |
| US19.1 · KAN-76 · Read effective permission, model and reminder states | iOS | Derive values from the active providers on entry and foregrounding. Preserve offline fallback. |
| US19.2 · KAN-77 · Check unavailable and restored settings | QA | Compare displayed states with denied and granted access, missing and available weights, and inactive reminders. |

### US16

**See the XP, level and streak I earned** · KAN-60 · Story · P1 · iOS

As a learner, I want my results and profile to agree so that I can tell which activity earned credit.

**Blocked by** · [US13](#us13)

**Trace** · FR-18 FR-19 NFR-04 A01 A05 A10

- **AC1** · Display the committed award on both screens. A skip, verified retry and replay of a 25 XP node show 0, 25 and 0. Check remaining XP and level across a threshold.
- **AC2** · With a three-day streak, qualifying activity today keeps three, tomorrow makes four and a missed full day resets the next success to one. Use local calendar days across relaunch. Skip alone never extends the streak.

| Technical subtask | Lead | Completion evidence |
| --- | --- | --- |
| US16.1 · KAN-70 · Derive level and streak from the committed award and local day | iOS | Inject the calendar and clock. Use one award result for the summary and profile. Persist the last qualifying calendar day. |
| US16.2 · KAN-71 · Verify level boundaries and local-day transitions | QA | Compare results on both screens at the level boundary, midnight, a missed day and a skip-only day. Repeat after relaunch. |

### US17

**Understand which achievements I earned** · KAN-61 · Story · P1 · iOS

As a learner, I want badges tied to real accomplishments so that each notification is meaningful.

**Blocked by** · [US15](#us15), [US16](#us16)

**Trace** · FR-20 NFR-04 A02 A10

- **AC1** · A first lesson earns its badge. Only qualifying events unlock lesson, sign, streak, quiz and module badges. Skips and self-checks alone grant no recognition or quiz mastery. Required skips block the module badge.
- **AC2** · Under the confirmed 80% quiz badge threshold, 3/5 fails and 4/5 qualifies. Notify once, show newest first and retain the complete history across relaunch.

| Technical subtask | Lead | Completion evidence |
| --- | --- | --- |
| US17.1 · KAN-72 · Evaluate badge rules once per qualifying event | iOS | Apply approved thresholds separately from progression. Save earned dates and notification identities and order recent awards by date. |
| US17.2 · KAN-73 · Test badge boundaries, duplicate events and history | QA | Cover each category, a skipped camera step, a checklist, a quiz below threshold and repeated delivery. Inspect more than four awards. |

### US18

**Inspect real progress and resume outstanding work** · KAN-62 · Story · P1 · iOS

As a learner, I want my actual attempt history and outstanding work so that I can choose what to practise next.

**Blocked by** · [US10](#us10), [US17](#us17)

**Trace** · FR-21 NFR-07 A10

- **AC1** · Show an empty state, then 11 completed steps across two modules. Calculate totals from catalogue and records with distinct completed, skipped and assessed counts.
- **AC2** · Show actual quiz attempts, coverage and pending skips. Navigate back to the skipped course item. A dictionary attempt never completes a course node.

| Technical subtask | Lead | Completion evidence |
| --- | --- | --- |
| US18.1 · KAN-74 · Build profile totals and history from active records | iOS | Remove sample totals and fixed limits. Link each pending step to its course context. Show score, origin and assessed evidence separately. |
| US18.2 · KAN-75 · Compare empty, extended and mixed profiles | QA | Verify the 11-step fixture, an outstanding skip, a repeat attempt and dictionary-only practice. Reopen after relaunch and follow the retry link. |

## E07

**Verify a private and accessible iPhone release** · KAN-9 · P1

Exercise the complete journey on supported devices, with and without network access, optional model weights and camera permission. Record evidence for every mandatory requirement before recommending release.

### QA-01

**Choose the release device matrix and test conditions** · KAN-78 · Task · P1 · Product owner and QA

Select the minimum and reference iPhones with the owner. Keep the current deployment baseline until a change is agreed.

**Blocked by** · No backlog prerequisites

**Trace** · NFR-13 NFR-14 NFR-15

- **AC1** · Record device models, OS builds, supported orientations, text sizes and appearances. Include an iOS 26 simulator, real iPhone capture and narrow and wide test hosts.
- **AC2** · Distinguish required runtime artifacts from optional weights. List the checks blocked by missing hardware or unavailable components.

### QA-02

**Verify accessible navigation and adaptive camera layout** · KAN-79 · Task · P1 · iOS and QA

Make the full journey usable with VoiceOver, Dynamic Type and an unobstructed view of practice.

**Blocked by** · [QA-01](#qa-01), [MOD-04](#mod-04), [US03](#us03), [US18](#us18), [US14](#us14)

**Trace** · NFR-14 NFR-15 FR-23 A11

- **AC1** · Fix clipping and overlaps with long content, largest supported type, supported appearances and rotation. Keep the hand, reference, hint and Stop reachable in narrow and wide hosts. Resizing preserves the attempt.
- **AC2** · Navigate onboarding, theory, dictionary, quiz, skipped practice, summary, retry and Stop using VoiceOver. Verify focus order, selected answer, correctness, skip announcement, contrast and non-colour feedback.

### QA-03

**Verify offline operation and camera privacy on device** · KAN-80 · Task · P1 · QA

Run the integrated training journey under controlled device conditions without a sign-in.

**Blocked by** · [QA-01](#qa-01), [MOD-04](#mod-04), [US03](#us03), [US18](#us18), [US14](#us14)

**Trace** · NFR-01 NFR-02 NFR-03 NFR-04 NFR-05 NFR-13 A05 A06 A08 A09

- **AC1** · Cold launch offline with permission deferred and then granted. Repeat with weights present and absent. Reach the summary with outstanding skips in the first case and complete all required supported work in the second.
- **AC2** · With networking enabled, inspect logs, storage and traffic during capture, generation, cancellation and termination. Require zero retained raw recordings and zero transfers of frames, prompts, answers or history.
- **AC3** · Confirm no abandoned timers, callbacks, capture or duplicate awards across interruption and relaunch. Retain sanitised observations only.

### QA-04

**Review release evidence for the RSL trainer** · KAN-81 · Task · P1 · Independent reviewer

Give the owner a release recommendation for the reviewed revision. This task grants no publication or merge authority.

**Blocked by** · [QA-02](#qa-02), [QA-03](#qa-03)

**Trace** · D1 D2 D3 D4 NFR-06 NFR-07 NFR-10 NFR-12 NFR-13

- **AC1** · Trace all 23 Must FRs and 12 Must NFRs to passed, failed or unverified evidence. Include reviewed RSL eligibility, question validity, actual device assessments, build records, recovery and integration tests.
- **AC2** · Any failed or unverified Must blocks a positive recommendation. Record the FR-22 decision and remaining risks. Report study outcomes independently. Do not publish or merge.

## E08

**Evaluate recognition, performance and learning** · KAN-11 · Study

Measure the trainer under declared conditions. Separate usability, recognition, resource use and learning outcomes. Report limitations and missing evidence. The proposed study targets do not gate release 1.

### LAYOUT-01

**Compare the camera overlay with a separate hint area** · KAN-86 · Task · Study · Research and QA

Run the practice layout protocol in Docs/MigrationPlan.md with consent. Separate usability findings from language proficiency.

**Blocked by** · [QA-01](#qa-01), [US07](#us07), [US05](#us05)

**Trace** · NFR-14 NFR-15 A11

- **AC1** · Alternate order, hold content constant and record device, width and text size. Document any additional changed controls. Collect event times and notes without retaining video.
- **AC2** · Compare preparation time, help reopens, Stop discovery and occlusion per participant. Report incomplete or cancelled trials separately.

### PERF-01

**Measure camera throughput and feedback latency** · KAN-82 · Task · Study · Vision and QA

Measure each stage of the on-device feedback loop on the agreed devices.

**Blocked by** · [QA-01](#qa-01), [US08](#us08)

**Trace** · NFR-08 A12

- **AC1** · Record preview and analysis rates separately. Compare analysis with 24 frames/s and selected-frame-to-result p95 with 120 ms. Treat these as provisional comparisons.
- **AC2** · Report movement observation window and final-required-evidence-to-visible-feedback latency. Record dropped frames, sampling interval, device, versions, run counts and interruptions.

### PERF-02

**Benchmark local generation and complete quiz preparation** · KAN-83 · Task · Study · Language model and QA

Distinguish the duration of a validated model request from the full time to a playable quiz.

**Blocked by** · [QA-01](#qa-01), [US12](#us12)

**Trace** · NFR-09 A08 A12

- **AC1** · Report cold and warm p50 and p95 per validated request. Compare with the provisional five-second reference. Measure complete quiz preparation separately.
- **AC2** · Report sample counts, timeouts, cancellations and fallback rates. Separate missing runtime or weights from actual inference.

### PERF-03

**Measure sustained device load across study activities** · KAN-84 · Task · Study · QA

Characterise camera, generation and repeated navigation workloads independently before setting budgets.

**Blocked by** · [QA-01](#qa-01), [US07](#us07), [US12](#us12)

**Trace** · NFR-16 A12

- **AC1** · Propose 15 minutes per workload on each selected phone. Record memory, energy, thermal state, dropped frames, timeouts, crashes and interrupted runs.
- **AC2** · Compare first and last minutes with versions, sample sizes and starting conditions. Give any proposed limits to the owner for review.

### VISION-01

**Estimate recognition accuracy on unseen signers** · KAN-85 · Task · Study · Vision and RSL reviewer

Evaluate reviewed signs under a frozen protocol. Obtain purpose-specific opt-in before any new data collection. Keep recordings outside Git and Jira.

**Blocked by** · [US08](#us08), [QA-01](#qa-01)

**Trace** · NFR-11 A03 A07

- **AC1** · Freeze dataset version, vocabulary, examples and thresholds. Use disjoint training, tuning and test signers. Include no-sign, similar-sign and static-motion controls.
- **AC2** · Count one result per independent labelled attempt and count valid-sign abstentions as misses. Report per-class support, confusion matrix, false accepts and rejects, unsupported coverage and separate negative controls. Compare with provisional 90% accuracy independently of classifier confidence.

### LEARN-01

**Compare active practice with passive study** · KAN-87 · Task · Study · Research and RSL reviewer

Plan a consented comparison using the measurement rules in Docs/Requirements/NonFunctional.md. Keep study data separate from normal app operation.

**Blocked by** · [QA-03](#qa-03)

**Trace** · D1 FR-09 FR-16 NFR-10

- **AC1** · Use equivalent material, duration and a shared RSL rubric. Evaluate comprehension and independent reproduction separately. Count skips and exclude them from successful demonstrations.
- **AC2** · Report denominators, conditions, limitations and engagement separately. Limit small-pilot conclusions to feasibility.
