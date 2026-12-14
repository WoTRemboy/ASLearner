# KAN-19 · Quiz generation

[MOD-03B](../Backlog/Items.md#mod-03b) · [FR-12 and FR-13](../Requirements/Functional.md) · [NFR-06 and NFR-07](../Requirements/NonFunctional.md) · [Baseline](KAN-12.md)

## AC1 · Independent assembly and injected drafts

[QuizGenerator](../../Packages/ASLearnerKit/Sources/QuizGeneration/QuizGenerator.swift) uses Foundation and LearningDomain. The caller scopes the gesture references, material and mistakes. [Template selection](../../Packages/ASLearnerKit/Sources/QuizGeneration/QuestionTemplate.swift) prioritises eligible mistakes and keeps source IDs. The generator reserves prompts before calling the draft provider. A draft may change the wording and hint only if its key and distractors match the template after normalisation. The original answers and correctness flags survive even then.

**Passed locally.** Xcode 27.2 built QuizGeneration separately in a clean copy of ASLearnerKit. The [package tests](../../Packages/ASLearnerKit/Tests/QuizGenerationTests/QuizGenerationTests.swift) inject valid, malformed, repetitive, missing and throwing providers. They also cover cancellation, conflicting prompts, review order and missing references. All 22 package tests passed on an iPhone 17 simulator running iOS 26.5. Use the [CI commands](../ContinuousIntegration.md#run-locally) to reproduce the builds.

## AC2 · Host and fallback comparison

[AdaptiveQuizGenerationService](../../ASLearner/Services/QuizGeneration/AdaptiveQuizGenerationService.swift) maps the app's content, adapts the local service to DraftProviding and shuffles choices for display. The app still owns llama.cpp, JSON parsing and optional model resources. A starter reference alone cannot make a stored gesture mistake eligible for review.

**Passed locally.** The app built in unsigned Release and Debug. All 30 hosted tests passed without skips. The [host tests](../../ASLearnerTests/QuizGenerationIntegrationTests.swift) cover unavailable weights, invalid JSON, eligible history and a fixed valid response. The [A04 regression](../../ASLearnerTests/BaselineRegressionTests.swift) now requires rejection of a contradictory key with repeated distractors. This deliberately changes the unsafe draft path.

A temporary comparison test called the same host service with UnavailableLlamaCppRuntime, an empty context and topic “Да” on [the previous revision](https://github.com/WoTRemboy/ASLearner/commit/546c79b8d7ab0f318339d34f4b5246d06ecaf807) and this extraction. One gesture (“Да”) produced three questions, the ten-gesture repository produced four and an empty list produced zero. The question types, prompts, keys, sorted choices and hints matched in order. The comparison excluded random IDs and answer order.

**Unverified.** No GGUF weights were present. No live inference, latency, semantic or RSL validation was performed. A matching set of answers does not establish that a rewritten prompt is accurate. Empty results and slow-provider recovery in the lesson UI remain separate work (A08). The quiz score and XP paths are unchanged.

Revert the extraction together with the app adapter, project links, manifest and tests to restore the previous implementation. No stored data migration is required.
