# On-device multi-agent learning system

[E12 · KAN-114](https://tverpokhdeb.atlassian.net/browse/KAN-114) · [Teaching policy](../Requirements/LearningPolicy.md) · [Synthetic cases](../Testing/LearningPolicy.csv) · [Current quiz boundary](../Requirements/KAN-43.md)

The product owner prioritised sign comprehension and revisiting mistakes on 17 December 2026. The first question is whether a learner can choose a sign's meaning later, including on a different reviewed example. The second is whether extra model calls improve that outcome enough to justify their cost. Start with a deterministic control that works without weights. Independent production belongs to a separate assessment.

## Design for the pilot

- [Exercise catalogue and review gates](../Requirements/ExerciseDesign.md) and [five provisional candidates](../Content/ReceptiveCandidates.csv) for KAN-117.
- [Per-skill evidence and storage](../Requirements/LearnerEvidence.md) and [worked session traces](../Testing/LearnerSessions.csv) for KAN-118.
- [Local batch and veto examples](../Requirements/ExerciseGeneration.md) for KAN-119.

These proposals cover content preparation and implementation design. Human review, runtime tests and learner evaluation remain open.

## Delivery plan

These are additional discovery and implementation items. The first release Must counts and current sprint remain unchanged. Jira tracks live status and priorities under `learning-agents` and `rsl-ml`. Dependencies apply to delivery. Synthetic preparation can begin earlier.

| Item | Deliverable | Lead | Depends on |
| --- | --- | --- | --- |
| [LA-01 · KAN-115](https://tverpokhdeb.atlassian.net/browse/KAN-115) | Evidence for each sign and skill | Product and Research | None |
| [LA-02 · KAN-116](https://tverpokhdeb.atlassian.net/browse/KAN-116) | Selection and scheduling cases | Product and QA | LA-01 |
| [LA-03 · KAN-117](https://tverpokhdeb.atlassian.net/browse/KAN-117) | Reviewed clips, alternatives and held-out examples | Product, Art and RSL reviewer | LA-01 |
| [LA-04 · KAN-118](https://tverpokhdeb.atlassian.net/browse/KAN-118) | Per-skill projection, snapshot migration and restoration | iOS and Architecture | LA-01, [KAN-66](https://tverpokhdeb.atlassian.net/browse/KAN-66) |
| [LA-05 · KAN-119](https://tverpokhdeb.atlassian.net/browse/KAN-119) | Integrated acceptance of six roles and three planning modes | Models and iOS | LA-02, LA-27 |
| [LA-06 · KAN-120](https://tverpokhdeb.atlassian.net/browse/KAN-120) | Adversarial replay and safety checks | Independent QA | LA-05 |
| [LA-07 · KAN-121](https://tverpokhdeb.atlassian.net/browse/KAN-121) | Cost and quality comparison on iPhone | Models and QA | LA-06 |
| [LA-08 · KAN-122](https://tverpokhdeb.atlassian.net/browse/KAN-122) | Optional review with Maya | UX, iOS and QA | LA-03, LA-04, LA-06, LA-07, [KAN-44](https://tverpokhdeb.atlassian.net/browse/KAN-44) |
| [LA-09 · KAN-123](https://tverpokhdeb.atlassian.net/browse/KAN-123) | Consented pilot and decision | Product and Research | LA-08, [KAN-80](https://tverpokhdeb.atlassian.net/browse/KAN-80) |

The first two deliverables are design work. [KAN-58](https://tverpokhdeb.atlassian.net/browse/KAN-58) owns general mistake review. LA-04 extends it with comparable skill evidence. Language approval and ambiguity review stay with [KAN-23](https://tverpokhdeb.atlassian.net/browse/KAN-23), [KAN-54](https://tverpokhdeb.atlassian.net/browse/KAN-54) and a qualified reviewer. LA-03 adds the receptive format and transfer bank. Keep [isolated signing](https://tverpokhdeb.atlassian.net/browse/KAN-98) and [phrases](Phrases.md) independent. Neither is a prerequisite for visual comprehension.

## Implementation tasks

All 18 technical tasks sit directly under [KAN-114](https://tverpokhdeb.atlassian.net/browse/KAN-114). The table records planned priorities and **direct** prerequisites. Each dependency is a Jira Blocks link from the prerequisite to its consumer. Follow the [module boundaries](../Architecture.md#on-device-learning-architecture-for-e12) and [migration checkpoints](../MigrationPlan.md#on-device-learning-migration) when preparing changes.

| Task | Deliverable | Priority | Depends on |
| --- | --- | --- | --- |
| [LA-10 · KAN-124](https://tverpokhdeb.atlassian.net/browse/KAN-124) | Add the AgentCore SwiftPM library and isolated tests | High | None |
| [LA-11 · KAN-125](https://tverpokhdeb.atlassian.net/browse/KAN-125) | Define Agent, AgentContext and typed AgentMessage contracts | High | LA-10 |
| [LA-12 · KAN-126](https://tverpokhdeb.atlassian.net/browse/KAN-126) | Coordinate one active batch with AgentOrchestrator | High | LA-11 |
| [LA-13 · KAN-127](https://tverpokhdeb.atlassian.net/browse/KAN-127) | Bound inference admission, time and memory with InferenceBudget | High | LA-11 |
| [LA-14 · KAN-128](https://tverpokhdeb.atlassian.net/browse/KAN-128) | Add the KnowledgeBase SwiftPM library and catalogue boundary | High | None |
| [LA-15 · KAN-129](https://tverpokhdeb.atlassian.net/browse/KAN-129) | Index reviewed RSLKnowledge and LessonKnowledge by revision | High | LA-14 |
| [LA-16 · KAN-130](https://tverpokhdeb.atlassian.net/browse/KAN-130) | Validate ExerciseTemplates, ApprovedVariants and DistractorRules | High | LA-15 |
| [LA-17 · KAN-131](https://tverpokhdeb.atlassian.net/browse/KAN-131) | Add LearningIntelligence and its host-facing interface | High | LA-11, LA-14 |
| [LA-18 · KAN-132](https://tverpokhdeb.atlassian.net/browse/KAN-132) | Project sign and skill evidence with LearningAnalyst | High | LA-17, LA-01 |
| [LA-19 · KAN-133](https://tverpokhdeb.atlassian.net/browse/KAN-133) | Reserve the next three eligible signs with CurriculumPlanner | High | LA-18, LA-16, LA-02 |
| [LA-20 · KAN-134](https://tverpokhdeb.atlassian.net/browse/KAN-134) | Constrain ExerciseGenerator to one teaching clip proposal | Medium | LA-17 |
| [LA-21 · KAN-135](https://tverpokhdeb.atlassian.net/browse/KAN-135) | Restrict ExerciseReviewer to a supported veto | Medium | LA-20 |
| [LA-22 · KAN-136](https://tverpokhdeb.atlassian.net/browse/KAN-136) | Enforce complete plan validity in ExerciseValidator | High | LA-19, LA-20 |
| [LA-23 · KAN-137](https://tverpokhdeb.atlassian.net/browse/KAN-137) | Produce reviewed feedback references with MayaTutor | Medium | LA-17, LA-15 |
| [LA-24 · KAN-138](https://tverpokhdeb.atlassian.net/browse/KAN-138) | Connect a bounded local llama.cpp provider in the app | Medium | LA-13, LA-17 |
| [LA-25 · KAN-139](https://tverpokhdeb.atlassian.net/browse/KAN-139) | Route typed messages across the six learning roles | High | LA-12, LA-19, LA-21, LA-22, LA-23 |
| [LA-26 · KAN-140](https://tverpokhdeb.atlassian.net/browse/KAN-140) | Implement comparable local planning modes A, B and C | Medium | LA-24, LA-25 |
| [LA-27 · KAN-141](https://tverpokhdeb.atlassian.net/browse/KAN-141) | Exercise the integrated learning pipeline with synthetic sessions | High | LA-26 |

**Parallel work.** Begin AgentCore and KnowledgeBase independently. KAN-66 can prepare the separate storage track for KAN-118. Only one change at a time should update the shared manifest and graph checks. Use test doubles to keep the planner independent of both learner data and unapproved content. LA-27 supplies integration evidence to LA-05. LA-06 owns the subsequent independent challenge. LA-08 brings together approved material, durable storage and the optional learner interface.

## Who decides what

The planned AgentCore library coordinates six LearningIntelligence roles. KnowledgeBase limits the eligible material. The host keeps the [current generator](../../Packages/ASLearnerKit/Sources/QuizGeneration/QuizGenerator.swift) for graded questions. The separate pilot can assemble a batch without installing weights.

| Role | Decision and permitted output |
| --- | --- |
| Host app | Freeze lesson, pool revision and evidence at start. Map fresh batch aliases to stable IDs privately. Bind the released plan and commit eligible evidence once. |
| AgentOrchestrator, Swift | Correlate typed messages with the active token. Enforce the cutoff, release one validated plan or a recoverable exit and invalidate cancelled work. |
| LearningAnalyst, Swift | Project reason codes and coarse exposure ranks from revision-specific evidence. Keep stable IDs, times, raw answers, video and learner history outside prompts. |
| CurriculumPlanner, Swift | Reserve the three signs and their priority order. Supply one canonical plan and only approved alternatives for each slot. |
| ExerciseGenerator, optional local author | Propose a reviewed variant per slot. For example choose a different reviewed teaching clip for the same meaning on a delayed review. Held-out evaluation clips are never available. |
| ExerciseReviewer, optional second call | Accept the proposal or veto a recent repeat with a feasible replacement. A second pass by the same model provides no independent language approval. |
| ExerciseValidator, Swift | Check the host-resolved IDs against the frozen pool. Check slot identity, revisions, uniqueness, eligibility, one correct key, current attempt and deadline. A model cannot override a failure. |
| MayaTutor, Swift | Return neutral playback references and, after the first choice, the approved explanation for LearningFeature to render. Explain recurrence using the reason code. Keep release decisions, rewards and camera control outside these roles. |

## A falsifiable comparison

Hold the profile, pool, mandatory signs, allowed variants, answer validity, exposure budget, fallback and measurement rules constant.

| Mode | Model requests per batch | What can differ |
| --- | ---: | --- |
| A · Local rules | 0 | Prefer unseen teaching variants, then the least recently used, breaking ties by stable variant ID inside Swift. |
| B · One proposal | At most 1 | One local model selects eligible variants for the whole batch. |
| C · Author and reviewer | At most 2 | Same author proposal as B during paired replay, followed by a serial veto check in an isolated context. |

For a reserved plan B, D, E, a proposal such as B2, D1, E1 can be resolved if each variant is approved for its slot. A duplicate slot, a changed answer key or an unknown revision invalidates the proposal. Validate the author output before sending it to the reviewer. On rejection, veto, malformed output or timeout, serve the reserved plan. A reviewer can return only `accept` or a veto code such as `recent_repeat`. An interrupted or obsolete attempt returns nothing. Recheck eligibility before display. Use one shared provisional five-second draft budget, with no model retries or unbounded debate. This budget covers the batch. [NFR-09](../Requirements/NonFunctional.md) measures request time and total preparation separately.

The [local runtime](../../ASLearner/Services/LocalLLM/LlamaCppRuntime.swift) currently queues calls serially. A cancelled caller may stop waiting while inference finishes. Bound admission and drop stale work. With missing weights use mode A. With only one approved variant per item all modes must produce the same plan. Skip model calls in that case. This is a useful negative control.

## Evidence before rollout

1. **Policy replay.** Run [the cases](../Testing/LearningPolicy.csv) before running a model. Check the expected signs, order, reasons, state changes and failed-plan paths. Compare the new three-item control with fixed catalogue selection at equal batch size. This isolates the contribution of scheduling from the contribution of model roles.
2. **Technical comparison.** Run paired profiles under A, B and C. Report accepted safety violations, invalid proposals, vetoes, fallback reasons and the fraction of final exposures that actually differ. Stop on an accepted invalid key, ambiguous item, privacy breach or stale write. Keep simulated and real calls distinct. Reuse [KAN-83](https://tverpokhdeb.atlassian.net/browse/KAN-83) and [KAN-84](https://tverpokhdeb.atlassian.net/browse/KAN-84) for cold and warm request and full-batch p50/p95, memory, energy, heat and cancellation. If the modes yield equivalent exposure, prefer A and stop the model comparison.
3. **Learner pilot, pending approval.** Before recruitment, agree on meaningful benefit, sample size, costs, stopping rules, consent, withdrawal and retention. Randomly assign comparable beginners within baseline bands. Match material opportunities and time. Record actual exposure. Keep fallback participants in their assigned group and report actual mode separately.
4. **Proposed primary measure.** Seven days after the last practice, divide correct first unassisted meaning choices on unseen reviewed clips by completed eligible probes. Use a separate bank and no intervening practice of the probed signs. Report correct, attempted and assigned counts, missing probes and attrition by group. Also report a conservative proportion over all assigned probes. Measure repeat errors among previously missed signs separately. A repeated familiar clip, XP or time in the app cannot substitute for transfer.
5. **Decision.** A small pilot informs feasibility. Follow [the measurement rules](../Requirements/NonFunctional.md#measurement-rules) and [KAN-87](https://tverpokhdeb.atlassian.net/browse/KAN-87) for a matched passive comparison before claiming learning effectiveness. Defer production claims until separately validated. Keep the simplest safe mode unless the additional role meets the agreed benefit and cost criteria.
