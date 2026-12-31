# KAN-94 · Maya in the RSL beginner course

## Scope and provenance

The active prototype uses 50 Slovo classes in ten lessons. Each sign belongs to exactly one lesson. The same example, Russian label, observation cue and playback controls appear in the dictionary and lesson. The product owner retired the earlier demonstrations. The old lesson and gesture catalogues now live in test fixtures for persistence, assessment and quiz regression tests.

[GestureRepository](../../ASLearner/Resources/GestureRepository.swift) defines the ordered topics and their examples. Each raw value uses the Slovo class number, independently of the selected take. The suffix identifies a particular recording. [MayaCredits.txt](../../ASLearner/Resources/Maya/MayaCredits.txt) maps takes to archive members, credits the authors and describes adaptations. The [original licence](../../ASLearner/Resources/Maya/Slovo-license-ru.pdf) is bundled alongside the credits. The source recordings and raw motion measurements stay outside the app and repository.

The 50 GIFs use Maya revision 6. The [review register](SlovoRegister.md) identifies nine updated studies from 30 December and fourteen aligned observation cues. Their Slovo takes, lesson keys and timing are unchanged. This revision removes the sweatshirt emblem from the 2,526 frames of revision 5. Each file retains the recorded motion timing rounded to centiseconds and a 750 ms pause on the last frame. The [in-app player](../../ASLearner/Features/Maya/MayaAnimation.swift) removes that extra pause before applying the playback speed. It displays the last pose for its recorded interval and returns directly to the cached first frame. Manual replay uses the same frame and preserves the selected speed. The reference studies approximate depth, hidden digits, mouth shapes and contact. All 50 decisions remain pending qualified RSL review. The app labels these provisional examples. Course progress does not establish sign recognition, linguistic correctness or permission to publish a reviewed curriculum.

The [Signa practice map](../Testing/KAN-122-Integration.md) uses the same fifty labels and cues. Its [offline catalogue](../../ASLearner/Resources/MayaPractice/MayaPractice.json) points to silent H.264 adaptations with the learner-facing names omitted during recall. The GIFs remain in the course and dictionary. Keep the source map, attribution and original terms with both sets of materials.

## Learner routes

| Entry | Action | Expected state |
| --- | --- | --- |
| Dictionary and Profile | Browse by topic or type a partial sign or topic | The full list is available offline, including later lessons. Clearing a query restores it. |
| Sign detail | Play, pause, restart or change speed | A single illustration animates. Reduce Motion starts with a still. Leaving the page suspends playback. |
| Lesson | Inspect each of the five examples and proceed to the result | Only explicit lesson completion saves progress. The first completion grants the standard 10 theory XP. A replay adds zero XP. |
| Camera rehearsal | Open the comparison, then start capture explicitly | Preview only. Stop, background or exit cancels capture. Permission failure keeps the example accessible. No classification, recording, quiz or award occurs. |
| Unavailable GIF | Retry or use the visible cue | The app never substitutes a different sign. |
| Old installation | Open the new path | The original XP, history, achievements and legacy IDs survive. They do not unlock new lessons. |

The course uses new node IDs and the existing progression service. The prototype recognition exercises, quizzes and checkpoint remain outside this provisional path. Self-rehearsal is optional and ungraded. The tests continue to exercise the earlier mechanics with injected fixtures. Any future graded Slovo exercise needs its own approved reference and validation evidence.

## Checks

Run `shasum -a 256 -c Docs/Content/Maya.sha256` from the repository root to check the exact GIFs. [StarterReviewTests](../../ASLearnerTests/StarterReviewTests.swift) exercises course mapping, search, status, decoding, failed lookups, replay and migration. [MayaScreenTests](../../ASLearnerTests/MayaScreenTests.swift) records simulator layouts and checks that browsing never starts capture or changes progress. Test the actual preview, interruptions, camera permission recovery and VoiceOver on an iPhone before release.
