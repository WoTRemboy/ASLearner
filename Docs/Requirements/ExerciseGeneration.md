# How the tutor assembles a batch on device

[Exercise formats](ExerciseDesign.md) · [Evidence model](LearnerEvidence.md) · [Mode comparison](../Backlog/LearningAgents.md#a-falsifiable-comparison) · [KAN-119](https://tverpokhdeb.atlassian.net/browse/KAN-119)

**Proposed contract · 17 December 2026.** Swift can assemble a reviewed exercise offline. The experiment asks whether a local model can improve the choice of example within a sign family. The planner, role interfaces and safeguards below still need implementation and tests.

## Acceptance for KAN-119

Use [KAN-141](https://tverpokhdeb.atlassian.net/browse/KAN-141) as the integrated synthetic test suite. Keep real teaching approval and durable profile integration on the separate learner path.

| Criterion | Evidence to attach |
| --- | --- |
| AC1 | Verify the six roles through the host interface, isolated library tests, the [target graph](../MigrationPlan.md#on-device-learning-migration), host build and absence of ML vendor imports in ASLearnerKit. |
| AC2 | Compare identical frozen inputs across A, B and C with a reason per slot. Report request counts, including the zero-call control when alternatives or weights are unavailable. |
| AC3 | Challenge the validator before review and release. Ensure roles cannot access probes, write grades or progress, replace answers, request the camera or contact a remote service. |
| AC4 | Exercise expiry, cancellation, disagreement, revocation and stale replies. Distinguish returning the complete control from discarding all results. Hand off reproducible evidence to KAN-120. |

## Freeze a valid control first

1. The host snapshots the [current session](LearnerEvidence.md#from-first-choice-to-durable-change), lesson, review decisions and scheduling projection. Filter out withdrawn, missing, disallowed, ambiguous and evaluation material. Use the [priority rule](LearningPolicy.md#choose-three-distinct-items). Require reviewed assignments that pass the [shortcut check](ExerciseDesign.md#a-shortcut-that-survived-the-structural-checks). Never use a fixed shared column from the draft.
2. In priority order enumerate triples of distinct signs, then valid assignments of clips, prompts and option sets within each triple. Check distinct target meanings across slots, four distinct meanings within each slot and distinct unordered sets across slots. Verify clip lineage, key, explanation, revision and playback. A different display order cannot repair a repeated set. Keep the first triple with a legal assignment. Never skip a sign just to produce more model choices.
3. Draw and freeze compatible prompts, option sets, order and correct keys once in Swift. Use the same draw for paired comparisons. Enumerate the remaining valid **whole clip tuples** for that triple. A tuple contains one approved variant per slot. Exclude combinations that violate joint approval even when each clip individually qualifies. If no triple is valid, offer study, retry or exit. Exactly one tuple gives the deterministic control with zero inference.
4. **Mode A** sorts candidates per slot by no prior independent presentation, then oldest independent batch sequence, then stable internal variant ID. Choose the lexicographically first valid tuple in slot order. Keep it ready even if no weights are installed. Revalidate at presentation and submission.

## A concrete proposal

Suppose the approved triple is B, D, E. This is a synthetic example. The host privately maps fresh batch aliases `a` and `b` to B1 and B2, `c` to D1 and `d` to E1. B1 was used last and B2 has no recorded independent presentation. Mode A therefore reserves `b,c,d`. Stable identities stay in the host. Aliases, reasons and per-family recency are the entire dynamic author input.

```json
{"slots":[
  {"slot":"x","reason":"revisit","variants":[["a","recent"],["b","unseen"]]},
  {"slot":"y","reason":"first","variants":[["c","unseen"]]},
  {"slot":"z","reason":"first","variants":[["d","unseen"]]}
]}
```

Use `unseen` for no recorded use, `recent` for the latest independent use within a family and `older` for other used variants. These describe the local record only. Reasons are `first`, `revisit`, `due` and `early`. Do not provide a name, raw history, chosen distractor, label, answer key, exact time, media, filename, hint, full record, stable ID or access to tools.

| Role | Fixed instruction in plain language | Example response |
| --- | --- | --- |
| Author, mode B or C | Pick one listed teaching alias in each slot in order. Prefer variety on repeat. Return only the required object. | `{"pick":["a","c","d"]}` |
| Reviewer, mode C only | Given the same slots and the validated pick in a fresh context, flag a recent repeat with an available alternative. Return exactly one decision. | `{"decision":"recent_repeat"}` or `{"decision":"accept"}` |

In this example B can select B1, D1, E1. In C the reviewer can veto the identical proposal, restoring B2, D1, E1. A veto is supported only when an approved less recent or unused alternative can replace a recent clip while the other slots stay fixed. Unsupported decisions fall back to A and count as invalid output. The same model in a new context cannot validate RSL or certify pedagogical benefit.

## Resolve once in Swift

Use the [planned LearningIntelligence interface](../Architecture.md#on-device-learning-architecture-for-e12) for the batch. It composes AgentCore and KnowledgeBase behind a typed host boundary. Keep the [existing per-question generator](../../Packages/ASLearnerKit/Sources/QuizGeneration/QuizGenerator.swift) in QuizGeneration for the graded course. The pilot needs a separate family adapter because the [current service](../../ASLearner/Services/QuizGeneration/AdaptiveQuizGenerationService.swift) uses a different question format and an empty default review pool. The app maps aliases privately, injects a separate provider with bounded raw responses and controls admission across callers. The [runtime](../../ASLearner/Services/LocalLLM/LlamaCppRuntime.swift) serialises calls. Avoid queuing behind an obsolete call. One provisional monotonic five-second budget covers both model requests, context preparation for those requests, parsing and validation. Report total preparation separately.

- Limit replies to one UTF-8 JSON object, provisionally at most 256 bytes and depth two. Detect duplicate properties before decoding. Require exactly the specified field, type, length, slot membership and enum. Reject extra text, duplicate or unknown aliases, nested instructions and invalid tuples. Resolve only through the frozen local map. Validate before invoking the reviewer.
- With missing weights or a busy runtime use A immediately. With no useful choice skip both roles. In C allow at most one serial review of one valid proposal. Never retry, splice partial output or allow a role to change difficulty, sign identity, answer, wording, permission, score or profile.
- On invalid output, veto, failure or expiry return the complete still-valid control. Cancellation, replacement, stale evidence, reset or eligibility loss invalidates the control too. Return no plan. Ignore late completions, including work still draining after cancellation. Make the final release decision once on a serial owner. Recheck the session at every asynchronous boundary.

| Synthetic test with B, D, E | Expected result |
| --- | --- |
| No complete teaching triple or a probe in the only possible triple | No plan, no calls, no submission |
| Only `b,c,d` is jointly approved, even though B1 exists | Serve A, zero calls |
| Both tuples allowed, author sends `{"pick":["a","c","d"]}` | B serves the proposal. C accepts only after a valid reviewer decision. |
| Same input, reviewer returns `recent_repeat` | Serve A with the original option order |
| Wrong slot, repeated alias, different spelling, extra key, duplicate JSON field, prose, oversized response or incompatible tuple | Serve A. No review after a rejected author. |
| Reviewer tries to substitute a clip, omits the decision, vetoes an unseen clip or misses the shared deadline | Serve A once. Ignore the late reply. |
| Revision changes during review, consent or permission withdrawn, attempt replaced or cancelled | Discard all results. Require fresh eligibility before another session. |
| Repeated generation from identical frozen inputs | Control order and resolved identities stable despite fresh aliases. No evidence write. |

Compare identical synthetic profiles and matched approved option assignments under A, B and C. Reuse B's proposal for paired C replay, report simulated and live calls separately and reject any accepted invalid output. If B and C never change the final examples, stop at A. If they do, evaluate costs on device and delayed transfer separately under [the evidence plan](../Backlog/LearningAgents.md#evidence-before-rollout). The proposed recency rule needs only local state. Additional inference has no demonstrated advantage.
