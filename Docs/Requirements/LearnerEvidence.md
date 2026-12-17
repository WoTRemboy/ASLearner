# What the learner knows about a sign

[Teaching policy](LearningPolicy.md) · [Exercise catalogue](ExerciseDesign.md) · [Worked sessions](../Testing/LearnerSessions.csv) · [KAN-118](https://tverpokhdeb.atlassian.net/browse/KAN-118)

**Design proposal · 17 December 2026.** The agreed first goal is to understand signs and revisit errors. The following is a proposed local record, update rule and test contract. The app does not yet collect this evidence. The timing and choice of lesson remain open for evaluation.

## Read one learner's record

Suppose the learner saw a clip for B, chose C and then read the answer. Later they chose B unaided on another approved teaching example. What should the tutor do?

| Question | What the tutor can say or do |
| --- | --- |
| Which sign should return? | Revisit B after the miss. Leave C unchanged. The learner has not been tested on C by choosing it. |
| Did the explanation fix the error? | Wait for the next independent choice. Replaying a labelled clip demonstrates exposure only. |
| What does the later success mean? | Start the first 24-hour wait for B. Record which teaching example was used so another can be preferred next time. |
| Did the learner mix up two handshapes? | The choice does not establish a cause. Offer the reviewed explanation. Never diagnose motion or claim a persistent confusion pair from this record. |
| Can they sign B or understand a different signer? | Both remain unknown. They require separate tasks and evidence. |

The tutor stores the **next decision** supported by a response. It has no calibrated probability of mastery. Two successful choices on familiar material can still reflect recognition of a particular animation. A wrong choice can reflect guessing, reading or an ambiguous item. Retire suspect items for review and keep transfer measurement separate. Any future estimate of certainty or confusion frequencies needs an explicit purpose, new evidence, retention limits and validation.

## Unit of evidence

Within one local profile, use the tuple below. All components match exactly. IDs are opaque local catalogue identifiers. Never use translated titles or option positions as identities.

| Part | Why it matters | Example from a synthetic run |
| --- | --- | --- |
| Lesson ID and revision | Prevent evidence from silently crossing lessons or a replaced lesson | `L03@1` |
| Sign ID and reference revision | Bind the meaning and source decision | `B@1` |
| Skill ID and rubric revision | Keep comprehension, selecting a clip, describing movement and signing independent | `clipToMeaning@1` |
| Reviewed item family ID and revision | Bind all permitted equivalent teaching clips, prompts, option forms, key and explanations | `FB@1` |

One teaching family per sign in this pilot. If two records disagree under one identity, exclude the family. Changing a meaning, accepted variant, source, clip, rubric, prompt, explanation or set of alternatives requires review and a new affected revision. An approved order permutation within that revision is allowed. A global pool change invalidates outstanding attempts. Compare saved rows against the full authoritative catalogue and prune obsolete keys on the next successful snapshot write. Preserve unaffected keys. A temporarily missing asset, a filtered lesson or a failed download cannot prove retirement.

| Activity | Evidence destination |
| --- | --- |
| Independent unlabelled clip → one meaning | `clipToMeaning` for the prompted sign only |
| Named sign → movement description | Existing graded path, separately evaluated under [KAN-43](KAN-43.md) |
| Meaning → clip, matching, prompted signing, phrase tasks | Separate future rubrics. None can write the pilot skill. |
| Study, help, post-answer correction, incomplete attempt, camera or dictionary event | No independent update from that activity |
| Unseen evaluation probe | Separate consented evaluation. No teaching update or exposure record in the tutor. |

## Local state and its limits

Use one optional pilot section in the host [progress snapshot](../../ASLearner/Services/Gamification/ProgressStore.swift). This is a proposed version 2 migration, pending [KAN-66](https://tverpokhdeb.atlassian.net/browse/KAN-66). Keep the storage revision used for atomic replacement distinct from the sequence used to rotate mistakes.

| Scope | Persist | Invariant |
| --- | --- | --- |
| Profile | Random reset epoch, nonnegative committed batch sequence, latest submission UUID or absent | One latest receipt suffices because the sequence advances on every accepted batch. Reset replaces the epoch. |
| Key | Absent, `revisit`, or `waiting(intervalHours, dueUTC)` | Absence means no eligible evidence. Only waiting carries a deadline. At session start, waiting with deadline at or before start is due. |
| Present row | Last independent answer time in UTC and last independent batch sequence | Sequence orders repeated misses even when clock values tie. Catalogue order breaks ties in one batch. |
| Teaching variant within row | Last independent presentation sequence for each used approved teaching clip | Bounds are the current families and their teaching variants. No probe IDs. Omitted variants have no recorded independent use. |

For example, after an independent success on B2 following an error on B1, the teaching row could contain the following synthetic values.

```json
{
  "key": ["L03@1", "B@1", "clipToMeaning@1", "FB@1"],
  "state": {"waiting": {"intervalHours": 24, "dueUTC": "2026-12-18T20:03:00Z"}},
  "lastIndependentUTC": "2026-12-17T20:03:00Z",
  "lastBatchSeq": 8,
  "variantLastSeq": {"B1": 7, "B2": 8}
}
```

**Keep only what changes a decision.** Within this new section retain no answer text, selected distractor, item-level event log, ratings, video, audio, transcripts, model input or completion. Never project legacy free text into a model. Keep response details in memory only until save, cancellation or exit. No learner data in telemetry, crash breadcrumbs, diagnostics or network requests. Inspect both encoded copies, temporary storage and logs during implementation. The existing graded history can contain mistake text and follows its own retention rules.

**Upgrade and recovery.** Read a real version 1 snapshot as an empty pilot with unchanged onboarding, module, grades, attempts, rewards, pending skips and legacy mistakes. An aggregate of 2/3 or a capped mistake list supplies no pilot row. The first version 2 save must be atomic and preserve the existing protection and backup exclusion. Test a new unsupported version in [the persistence suite](../../ASLearnerTests/ProgressPersistenceTests.swift) once 2 is supported. An older build must reject version 2 without rewriting it. On damage, unsupported version or invalid relationships between stored IDs, interval and sequence values, prevent new evidence writes until safe recovery. Never silently initialise over damaged progress.

## From first choice to durable change

1. **Freeze.** Bind one active attempt to epoch, base sequence, random submission UUID, completed lesson, pool revision, start UTC and three ordered slot bindings. Fix each full key, eligible teaching alternatives, prompt, option order, reviewed key, eligibility and due comparison at start. Once the host releases one validated plan, bind its actual teaching variant per slot before playback. Track that variant on commit, even if it differs from the control. The inference deadline uses a separate monotonic clock.
2. **Lock.** Each slot accepts one valid option once. Capture the answer instant and whether any help or leakage preceded it. Derive correctness in Swift from the reviewed key. Ignore subsequent taps. An exposed answer makes that slot study only. A missing or invalid response prevents submission. A skip cannot be turned into a wrong answer.
3. **Reduce.** Require all three distinct valid responses. Apply the table below independently. Every independent response, including an early success, updates the last independent instant and both sequence markers. An assisted response leaves the entire row untouched. A completed all-assisted batch advances only the receipt and sequence, with no independent result.
4. **Commit once.** Serialise on the main actor. For the same epoch, sequence `base + 1` and matching latest UUID, return already saved with zero writes. Reject every other stale epoch, base or superseded token. For a fresh submission require the active attempt and revalidate the current catalogue. Reduce into the latest whole snapshot and atomically commit rows, sequence and receipt using the store's revision check. If another scene saved unrelated progress, reload and recheck every condition before retrying. Never overwrite it with an older copy.
5. **Recover or exit.** On an I/O failure preserve the identical frozen submission only for explicit retry while the completed session remains open. A retry uses the original answer times. Close, reset or replacement discards pending work. Backgrounding cancels preparation and unfinished attempts. An atomic write already completed stays committed. After relaunch restore committed state only. A pilot reset clears rows and receipt and rotates the epoch in one write, preserving unrelated grades. A full profile reset follows the app's existing reset scope.

| At batch start | Independent correct | Independent wrong |
| --- | --- | --- |
| Unseen or revisit | Due 24 h after this answer | Revisit |
| Waiting before deadline | Keep the exact prior deadline and interval | Revisit |
| Due at 24 h | Due 72 h after this answer | Revisit |
| Due at 72 or 168 h | Due 168 h after this answer | Revisit |

Use elapsed hours, even across midnight or a time-zone change. If the clock moves backwards within an attempt, discard inconsistent times and allow a fresh attempt. An early repeat cannot advance an interval by crossing a deadline during playback. Time alone never turns a correct choice into a miss. An overdue item advances by at most one step. Use the [ordered selection rule](LearningPolicy.md#choose-three-distinct-items) to project the next three signs. No cross-lesson borrowing.

### Replay the example

The [session trace](../Testing/LearnerSessions.csv) follows five synthetic families A–E in one completed lesson with mutually compatible items. Each scenario starts empty and runs top to bottom. Times are integer hours from its own origin. All three responses share the indicated time to simplify arithmetic. `+` means independent correct, `x` independent miss, `h` assisted. Responses follow the planned order. `U` is unseen, `M` a miss, `24@36` a 24-hour interval due at hour 36. States are always in A–E order. Receipt values count committed batches in the current epoch. `retry` and `duplicate` refer to the same frozen submission, `fail` changes nothing, and `retireB` replaces B's family before planning. `cancel` abandons the partial choices without updating any row. `reset` rotates the epoch. `stale` replays an old payload and never starts a new batch.

With finer times, a B2 answer at 20:03 saved on retry at 21:05 still becomes due at 20:03 the next day. Starting at 20:02 and answering correctly at 20:04 preserves that deadline. A later batch starting at or after 20:03 can advance B to 72 hours. The review order can therefore change while a session is open, but its reserved questions remain fixed.

## Integration and proof still required

The [current package](../../Packages/ASLearnerKit/Package.swift) has six libraries. In the [planned extension](../Architecture.md#on-device-learning-architecture-for-e12), LearningDomain defines immutable projections, LearningProgress owns LearnerProfile, SkillEvidence, ReviewSchedule and the pure reducer, and LearningFeature owns interaction state. The host supplies the projection to LearningIntelligence and owns storage, reviewed catalogue inputs and alias resolution. KnowledgeBase checks descriptors. AgentCore coordinates the batch. QuizGeneration retains its graded role. The [current host](../../ASLearner/Features/Quiz/QuizAttemptHost.swift) saves through [graded quiz logic](../../ASLearner/Core/AppViewModel.swift). Give optional practice a separate submission path. Never call the course grading or rewards functions from it.

| KAN-118 | Required implementation evidence |
| --- | --- |
| AC1 | Test exact revisions, independent first choices, assisted rows, repeated taps, interval boundaries, variant actually shown, key collisions and replacement of one family. |
| AC2 | Replay the 20 trace steps. Test both sides of an interrupted atomic write, retry with frozen times, duplicates, competing scenes, cancellation, reset with an old callback, relaunch and a stale approval before save. |
| AC3 | Migrate a real v1 fixture without inferring pilot evidence from totals. Check grades, mistakes, skips and rewards by decoded value. Reject damaged and unsupported snapshots without overwriting them. Replay course skip, valid camera-only retry and dictionary success against [D1–D9](README.md#product-decisions). |
| AC4 | Inspect both stored copies, logs and model inputs with sentinel data. Verify the host receives only the revision-scoped projection for planning. Check reset, retention, file protection, backup exclusion and offline operation on device. |

This design does not establish that storage, device behaviour or learning outcomes have passed those checks.
