# KAN-43 · Reliable quiz assembly

[US11, KAN-53 and KAN-54](../Backlog/Items.md#us11) · [FR-12 and FR-13](Functional.md) · [NFR-12](NonFunctional.md)

## Source boundary

The [Maya beginner course](../Content/Maya.md) contains ten study lessons of five Slovo signs. All 50 language decisions are pending. The app ships no approved quiz items. Completing a lesson, opening a GIF, rehearsing in the camera or restoring an old result cannot make a question eligible. No graded quiz or camera check is added to this course.

The [host adapter](../../ASLearner/Services/QuizGeneration/AdaptiveQuizGenerationService.swift) takes a stable, completed lesson ID. Only signs in that lesson can supply an execution question. Each must appear exactly once in the active catalogue, match its current take, have a unique approved [reference](../../Packages/ASLearnerKit/Sources/LearningDomain/SignReview.swift) including its revision and have a separately reviewed quiz item with a hint, three distractors and an approval record. The approved movement supplies the key. An accepted variant cannot serve as a distractor. Empty, stale or conflicting entries contribute no question. The standalone route selects the last completed lesson in course order. Old mistake text, unrelated topics and archived theory facts cannot fill missing slots.

The retired practice and quiz path is exercised by explicitly injected regression fixtures. The [earlier register](KAN-23.md) describes that historical vocabulary. No draft or passing software test confers linguistic approval. A future camera gate also needs independent assessment evidence.

## Assembly and recovery

[QuizGeneration](../../Packages/ASLearnerKit/Sources/QuizGeneration/QuizGenerator.swift) selects three to five distinct [templates](../../Packages/ASLearnerKit/Sources/QuizGeneration/QuestionTemplate.swift) before requesting drafts. Each draft can select the original prompt or a second phrasing tied to that subject. Its key, distractor set and hint must match the source. A rejected draft falls back to its reserved template. The app shuffles the final answers. Each Slovo sign contributes at most one question. A matching execution mistake may change the order within a lesson.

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

The [private candidate review](../Content/QuizReview.md) checks both question sources across the 50 pending rows and produces a worksheet for separate language and quiz decisions. The app cannot load these fixtures.

[Package fixtures](../../Packages/ASLearnerKit/Tests/QuizGenerationTests/GroundedDraftTests.swift) compare valid draft, changed key and template output on the same synthetic Slovo lesson. They also reject raw Slovo rows, mixed lessons and accepted variants among wrong choices. [Session tests](../../Packages/ASLearnerKit/Tests/LearningFeatureTests/QuizSessionTests.swift) exercise incomplete batches and retries. [Adapter tests](../../ASLearnerTests/QuizGenerationIntegrationTests.swift) probe all ten pending lessons, duplicate references, incorrect recordings, stale history and a synthetic reviewed set without weights. [Course integration](../../ASLearnerTests/LearningFeatureIntegrationTests.swift) exercises the three retired quizzes solely as test fixtures. Follow the [local test commands](../ContinuousIntegration.md#run-locally).

No GGUF file was present during development. The tests cover deterministic drafts and fallback, including a delayed provider. Live generation, device latency and semantic review by a qualified RSL reviewer remain open.

## Screen handoff

Frame 15.02 keeps Close available during preparation. Leaving cancels the view task. Three distinct valid questions start a quiz. A short or invalid batch opens 15.01 with Retry and Return, without practice, a timer, a grade or a completion. Retry starts a new preparation task. The course and standalone routes share the unavailable state.
