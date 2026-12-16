# KAN-25 · Offline RSL dictionary

[US02, KAN-31 and KAN-32](../Backlog/Items.md#us02) · [FR-04 and FR-05](Functional.md) · [Current course](../Content/Maya.md)

[Search](../../ASLearner/Resources/GestureRepository.swift) preserves the order of the supplied catalogue. A query matches a partial name or topic. It folds letter case and width with the interface locale, treats ё and е alike and collapses whitespace. Reset and blank input restore the scoped list. An empty catalogue has its own state.

[The app model](../../ASLearner/Core/AppViewModel.swift) builds the list and [detail lookup](../../ASLearner/Features/Dictionary/OfflineDictionary.swift) from one source. The [screen](../../ASLearner/Features/Dictionary/DictionaryView.swift) resolves each route by stable sign ID. A missing ID offers a way back. Saved detections remain stored and confer no reviewed mastery.

| Scope | Visible material | Practice |
| --- | --- | --- |
| Prototype | Ten topics of five provisional Slovo studies. Each card has a Russian name, difficulty, movement cue, source details and a replayable Maya example. | Optional visual comparison. Opening a card never starts capture. The learner explicitly starts the preview. No classification or reward. |
| Publication fixture | Only unambiguous approvals, with reviewed wording. The bundled GIFs carry a draft mark and stay out of this fixture, including thumbnails. No provisional course or quiz route is available. | Independent rehearsal from the written movement. The host has no validated assessor. |
| Capability test | Synthetic matching of a versioned reference, evidence type and assessor against its report. | Exercises the availability label in isolation. |

## Verification

[OfflineDictionaryTests](../../ASLearnerTests/OfflineDictionaryTests.swift) cover all 50 local files, search, reset, stale IDs, rejected or conflicting reviews, missing media, capability and course history. [MayaScreenTests](../../ASLearnerTests/MayaScreenTests.swift) capture the catalogue, a detail, an archived route and enlarged text with camera and progress assertions. Run the [host tests](../ContinuousIntegration.md#run-locally).

Reuse frames 14.01–14.04 for browsing, results, no matches and empty content, and 14.05–14.09 for details and recovery. The live prototype replaces the original diagram study with topic headers and the shared Maya card. Release checks still include physical screens, assistive technology, qualified RSL review and separate approval of reference media.
