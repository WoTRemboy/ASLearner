# KAN-25 · Local dictionary

[US02, KAN-31 and KAN-32](../Backlog/Items.md#us02) · [FR-04 and FR-05](Functional.md) · [Starter review](KAN-23.md)

[The index](../../ASLearner/Features/Dictionary/OfflineDictionary.swift) uses the local catalogue in course order. A query matches part of a name or category. It folds letter case and width using the interface locale, trims outer whitespace and collapses runs of whitespace. A whitespace-only query and Reset restore the current catalogue. No remote service or camera is required.

[The app model](../../ASLearner/Core/AppViewModel.swift) builds the dictionary and the shared gesture list from the same source. [The screen](../../ASLearner/Features/Dictionary/DictionaryView.swift) opens a sign by its stable ID within that dictionary. A missing ID shows a return action without exposing instructions or practice.

| Scope | Visible material | Camera and credit |
| --- | --- | --- |
| Current prototype | Ten provisional entries and four diagrams | Explicit experimental label. Existing trial and scoring rules continue. |
| Publication fixture | One unambiguous approval per sign, with the reviewed meaning and movement. A diagram requires the exact approved reference and a loadable local file. | Independent rehearsal on the detail screen. No recognition button. |
| Synthetic capability test | A validation matches the reference, evidence kind and an injected assessor version. | Tests the available label only. The host never substitutes its prototype pose service. |

A published catalogue can be empty. Search, cleared results, the detail route and the sign list supplied to quizzes respect that state. The publication fixture excludes the prototype course, its quiz and practice routes and its unreviewed previews. Saved prototype detections remain stored and confer no reviewed mastery. A reviewed course and an assessment or independent rehearsal route still need to be integrated. The app still launches in prototype mode.

## Verification

[OfflineDictionaryTests](../../ASLearnerTests/OfflineDictionaryTests.swift) exercise search, local images, direct navigation, changed wording, reviewed rehearsal, validation scope and course history. Run the [host tests](../ContinuousIntegration.md#run-locally).

Frames 14.01–14.04 cover browsing, a partial match, no matches and an empty catalogue. Frames 14.05–14.09 cover both prototype media states, rehearsal, synthetic eligibility and a missing entry. Check focus, text scaling, scroll reachability and contrast on release devices. Qualified RSL review remains pending.
