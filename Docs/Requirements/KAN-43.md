# KAN-43 · Reliable quiz assembly

[US11, KAN-53 and KAN-54](../Backlog/Items.md#us11) · [FR-12 and FR-13](Functional.md) · [NFR-12](NonFunctional.md)

## Source boundary

The host supplies the eligible catalogue and current lesson material. [KAN-23 v1](KAN-23.md) permits the ten provisional entries only in the prototype. Publication still requires reviewed sources and an expert check of every prompt, hint and distractor. Neither a model reply nor a passing fixture confers that approval.

A targeted course quiz requires its exact sign in the supplied catalogue. A stale mistake may reorder eligible topics but never supplies an answer. The first-gestures mini-quiz uses only the four signs from the introductory lesson, regardless of dictionary history. It also requires its follow-up practice target. The standalone quiz can start with the first four supplied entries. Removing a reference from the catalogue also removes it from review. Repeated or missing reference data, duplicate choices and conflicting facts can leave too little valid material.

## Assembly and recovery

[QuizGeneration](../../Packages/ASLearnerKit/Sources/QuizGeneration/QuizGenerator.swift) selects three to five distinct [templates](../../Packages/ASLearnerKit/Sources/QuizGeneration/QuestionTemplate.swift) before requesting drafts. Each draft can select the original prompt or a second phrasing tied to that subject. Its key, distractor set and hint must match the source. A rejected draft falls back to its reserved template. The app shuffles the final answers.

Each template gets at most one request. A provisional five-second budget covers all drafts in a batch. Missing runtime or expiry sends the remaining slots directly to templates. A cancelled caller stops waiting and cannot install late results. Native inference may finish separately. The budget is a software safeguard. Device performance remains unmeasured.

[The adapter](../../ASLearner/Services/QuizGeneration/AdaptiveQuizGenerationService.swift) exposes transient source and fallback decisions to tests. No learner text, recordings or private identifiers are logged. Source and validation are recorded together in each prepared item's source value.

| Fixture | Source and outcome |
| --- | --- |
| Exact answers, alternate prompt and source hint | Accepted draft |
| Missing runtime, deadline expiry | Template with unavailable or timeout |
| Empty output, malformed JSON or missing fields | Template with empty or malformed |
| Replaced answer or a second correct choice among distractors | Template with answerKey or choices |
| Duplicate distractor or fabricated option | Template with choices |
| Changed hint, unrelated or negated question | Template with wording |
| Reused prompt or a later template's reserved prompt | Template with repeatedPrompt |
| Fewer than three distinct playable questions | Retry or leave the lesson without a grade, timer, practice or award |

## Evidence

[Package fixtures](../../Packages/ASLearnerKit/Tests/QuizGenerationTests/GroundedDraftTests.swift) compare both draft and fallback output against the same synthetic source. [Session tests](../../Packages/ASLearnerKit/Tests/LearningFeatureTests/QuizSessionTests.swift) exercise incomplete batches and retries. [Adapter tests](../../ASLearnerTests/QuizGenerationIntegrationTests.swift) inject JSON and unavailable runtimes. [Course integration](../../ASLearnerTests/LearningFeatureIntegrationTests.swift) exercises the three introductory quizzes. Follow the [local test commands](../ContinuousIntegration.md#run-locally).

No GGUF file was present during development. The tests cover deterministic drafts and fallback, including a delayed provider. Live generation, device latency and semantic review by a qualified RSL reviewer remain open.

## Screen handoff

Frame 15.02 keeps Close available during preparation. Leaving cancels the view task. Three distinct valid questions start a quiz. A short or invalid batch opens 15.01 with Retry and Return, without practice, a timer, a grade or a completion. Retry starts a new preparation task. The course and standalone routes share the unavailable state.
