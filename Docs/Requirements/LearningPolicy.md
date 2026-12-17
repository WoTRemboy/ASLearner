# How the next three signs are chosen

[On-device learning agents](../Backlog/LearningAgents.md) · [KAN-115](https://tverpokhdeb.atlassian.net/browse/KAN-115) · [KAN-116](https://tverpokhdeb.atlassian.net/browse/KAN-116) · [Replay cases](../Testing/LearningPolicy.csv)

**Design proposal, revision 2 · 17 December 2026.** The owner confirmed the first pilot goal. Help learners understand a sign and revisit what they missed. Evaluate independent signing separately once a valid RSL assessment is available. The session length, timing, content pool and choice of model remain proposals. This document changes no release rule or app behavior.

## One learner, one decision

Suppose five signs A through E have reviewed examples in one completed lesson. Two learners saw A, B and C yesterday. Each chose two correct meanings. The first missed B and the second missed C. Their next practice starts 12 hours later.

| Learner | First choices | Next three clips | Reason |
| --- | --- | --- | --- |
| First | A correct, B wrong, C correct | **B**, D, E | Revisit B and try the two untested signs. A and C are not due yet. |
| Second | A correct, B correct, C wrong | **C**, D, E | Revisit C and try the same untested signs. |
| Legacy profile | Only the total 2/3 is known | A, B, C | Start in catalogue order. The total cannot identify a missed sign. |

If the first learner answers B correctly without help in the new session, schedule B for 24 hours later. An immediate replay of the explanation adds no evidence. Neither learner has demonstrated independent production. The examples are synthetic.

## What counts as evidence

| Skill or activity | Observable event | Allowed conclusion |
| --- | --- | --- |
| Visual comprehension, pilot | Watch an unlabelled, reviewed RSL example and pick its meaning from four reviewed options. | The first independent choice was correct or incorrect for this item. |
| Movement description, existing question format | Choose a written description associated with a named example. | Evidence about that cue only. Keep it separate from visual comprehension. |
| Assisted practice | Study the labelled card, see a hint or answer, then try again. | Exposure only. Allow another attempt later. |
| Independent production, deferred | Produce a sign from a meaning prompt without a demonstration, assessed against a validated RSL rubric. | Requires separate evidence and a qualified review. No pilot event can update this skill. |
| Course events | Complete a lesson, skip practice, earn XP, view a GIF or get a camera confidence value. | Preserve each event's original meaning. None establishes comprehension or mastery. |

**Current constraint.** The [host](../../ASLearner/Services/QuizGeneration/AdaptiveQuizGenerationService.swift) supplies an empty reviewed quiz pool by default. [Current questions](../../Packages/ASLearnerKit/Sources/QuizGeneration/QuestionTemplate.swift) use movement descriptions for Slovo. A five-item batch can include all five signs regardless of history. [Stored mistakes](../../ASLearner/Core/AppViewModel.swift) are a bounded list of up to 24 entries. They do not constitute a revision-aware history of every first response. Use synthetic items for engineering until the new format is reviewed. The 50 existing Maya demonstrations remain study material under the [current review policy](KAN-43.md).

## A short optional session

1. From one completed lesson offer a three-sign review. Explain that earlier errors may recur. The pilot requires no camera permission. Show preparation progress and an available Close action while the plan is pending. Preserve a way back to the lesson at every step.
2. Show one clip at a time. Use a neutral ordinal, an unlabelled clip and a question asking what it means. Hide the sign name, file name, title, study description and key from the screen and accessibility tree. Never present the labelled study card as the question.
3. Allow pause, replay and speed changes. These controls alone do not count as help. With Reduce Motion, start paused and offer Play. If the clip cannot be perceived or decoded, offer retry, accessible study or exit without penalty. Keep text-based study separate from this measure.
4. Lock the first choice. Only then reveal the selected meaning, the reviewed answer and a brief reviewed explanation. Move accessibility focus to this group, allow replay and offer Next. Maya may explain why a sign returned. She cannot infer how the learner moved their hands.
5. After three valid choices, save once and offer an item review. Show the independent practice count out of three when every item qualifies. Keep it outside graded quiz history, XP, daily streaks, badges, course unlocks and camera retries. An incomplete session has no result.

## Minimal local evidence

Key a learner's local record by lesson ID, sign ID, skill, reference revision and reviewed item revision. Treat approved equivalent clip variants as one item family. Changes to meaning, acceptable variants, distractors or reference require a fresh reviewed revision. Keep previous grades intact. Reserve unseen transfer clips exclusively for evaluation.

For each key store the current state, interval, next due instant, last independent first-choice time and committed sequence number for rotation. Keep one last-used sequence number per approved teaching variant, bounded by the current pool. Update it once when an independent choice commits, even for early review. Clear it when its revision changes or the profile resets. Keep each active submission ID for deduplication. The host uses the existing durable attempt ledger or an equivalent monotonic committed sequence to reject replayed commits after relaunch. Never reconstruct a success from an aggregate or send raw mistake text to a model.

- Commit the derived outcomes of the three first responses and the updated state atomically after submission. Discard the response payload after commit. Require the active attempt, current item revisions and a complete set of distinct responses. A retry after a failed save reuses the frozen submission ID, response times and choices. It produces one update on success.
- Closing or backgrounding cancels preparation or an unfinished attempt. Ignore superseded results and late calls. Preserve a completed, failed save only for explicit retry while its session is retained. No write follows cancellation.
- Keep raw choices and clip buffers transient in this pilot. Do not add frames, audio, prompts, completions, personal identifiers or free text to the profile, analytics or logs. Invalidate obsolete scheduling rows on revision change. Clear pilot records on profile reset. Existing graded history follows its own policy.
- Preserve [D1–D9](README.md#product-decisions). A real course quiz of 2/3 followed by a skip stays 2/3 with zero XP. A validated camera-only retry may settle the pending reward once without another grade. A validated dictionary success can update coverage and streak without clearing the course skip. Neither supplies a receptive answer.

## Proposed scheduling rule

Use the first answer time preserved on a successful save. A day means 24 elapsed hours. Compare the batch start time with the stored due time. Capture this comparison once for the whole session. Use separate states for each skill.

| Starting state | First independent response | State after a successful commit |
| --- | --- | --- |
| No evidence or revisit | Correct | Waiting, first review due in 1 day. |
| Due after 1 day | Correct | Waiting, next review due in 3 days. |
| Due after 3 or 7 days | Correct | Waiting, next review due in 7 days. Repeat this interval provisionally. |
| Waiting, before the deadline | Correct | Preserve the existing deadline and interval. An early repeat cannot advance the schedule. |
| Any current state | Incorrect | Revisit at the next eligible session. A later independent success restarts at 1 day. |
| Any state | Assisted answer, missing evidence, uncertain detection or skip | No change to independent evidence, interval or grade. |

In a completed batch, evaluate independence for each item separately. A pre-answer hint or exposed key makes that item study-only, with no change to its evidence, variant history or queue position. Exclude it from the independent count and show the actual denominator, or study only if none qualify. Post-answer explanations cannot change the locked first choice. One success cannot become a permanent mastery label. Elapsed time alone makes an item due, never wrong.

### Choose three distinct items

1. Take the current reviewed, playable pool from the selected completed lesson. Require an approved unlabelled clip, one supported meaning, three distinct alternatives excluding accepted variants and an approved explanation. Reject stale or ambiguous content and any held-out probe. Quarantine conflicting records before planning.
2. Reserve up to two unresolved misses from this lesson and skill. Sort by oldest committed independent presentation first, then catalogue order. Break a clock tie between sessions using the committed sequence number. A repeated miss goes to the back of this queue on commit.
3. Fill remaining slots with overdue items by earliest due time, then untested items in catalogue order, then waiting items by earliest due time. Use catalogue order to break ties. If only additional unresolved misses remain, use them in queue order. A valid three-item set takes precedence over the two-miss preference.
4. Require distinct sign, clip, meaning, prompt and answer-set identities across the batch. An ordinal alone cannot make a repeated sign distinct. Use reviewed neutral prompt variants. For the five-item pilot, enumerate valid triples and choose the first valid combination in the priority order above. Never reject a whole lesson because one combination conflicts.
5. If no valid triple exists, offer study, retry or return. Do not run the model, start a timer, save a score or borrow material from another lesson. If a clip fails during play, allow retry of the same stimulus or exit. Never silently replace a locked answer.

The planner returns the ordered item IDs and a reason per slot. An eligible miss, due item, untested item or early repeat gets the respective code `revisit`, `due`, `first` or `early`. These codes explain selection without attributing a cause to the learner. The [fixture table](../Testing/LearningPolicy.csv) specifies expected plans and transitions.

### Read the replay cases

Each row is independent. Times are hours relative to the start of that row. The letters are fictional sign IDs in catalogue order. Each pool is already filtered for eligibility. By default each ID has one eligible clip and one distinct meaning. This single-variant control bypasses the model. Unless specified, any triple is valid. A pair under `conflict` shares an option set and cannot appear together. The five positions in `state` always refer to A, B, C, D and E. A dash means excluded. `U` means untested. `M-12` is a miss last presented 12 hours ago. `D-2` is due two hours ago and `D0` is due now. `W12` is due in 12 hours. The expected plan is computed before the optional event. Event examples assume zero elapsed time for the new response. A missing interval in a due-state example is the first one-day review. A blocked plan yields `none`. Rows with no event assert plan selection only. Events concerning one item assume the other slots complete independently unless the event interrupts the batch.

For `missing_weights`, `invalid_proposal` and the four `variant_` cases, B has two approved teaching clips B1 and B2. D and E each have one. B1 was seen most recently and B2 is unseen unless the row specifies otherwise. The letters A, B and C before “mode” refer to the [comparison conditions](../Backlog/LearningAgents.md#a-falsifiable-comparison). Candidate names here are synthetic fixture aliases. The video, key and persistent ID never enter the model. BDD repeats D in place of E. In `assisted`, an independent attempt was unavailable for C, so it retains its earlier miss. The row tests the study-only safeguard.

## Why test this policy

Repeated testing supported delayed vocabulary recall in a [retrieval study](https://pubmed.ncbi.nlm.nih.gov/18276894/). [Spacing research](https://www.psychologicalscience.org/journals/psychological-science/j.1467-9280.2008.02209.x/) found that the useful interval varied with the retention horizon. These results motivate a delayed check. The proposed 1, 3 and 7 day intervals still need evaluation for receptive RSL practice. A [study of ASL learning](https://www.cambridge.org/core/journals/studies-in-second-language-acquisition/article/feeling-signs-motor-encoding-enhances-sign-language-learning-in-hearing-adults/007AF08B353F15DD7E8298B92001D05D) studied production and recall in hearing adults. Its results do not validate an RSL assessor or a multi-agent system.

**Open decisions before a learner pilot** include the approved lesson and variants, optional session entry, the timing schedule, what constitutes meaningful improvement, device limits and a consented protocol. [E12](../Backlog/LearningAgents.md) separates implementation, device evidence and learner evaluation.
