# ASLearner module architecture

**Required outcome** — ASLearner has independently compiled modules with explicit dependencies. The application can change how it presents a lesson without changing how it recognises signs or awards experience.

**Current build** — See the [ASLearnerKit manifest](../Packages/ASLearnerKit/Package.swift). [InformationScreens](Testing/KAN-13.md) presents instructions. [LearningDomain](Testing/KAN-17.md) defines shared study values and attempt contracts. [LearningProgress](Testing/KAN-18.md) depends on LearningDomain and computes rewards, streaks and step availability. [LearningFeature](Testing/KAN-21.md) composes the roadmap and lesson sessions with PracticeFeature and InformationScreens.

The [requirements baseline](Requirements/README.md) defines the Russian Sign Language training scope. Start with [the migration plan](MigrationPlan.md) for the first change and its acceptance criteria.

## Why start with instruction screens?

The industrial placement report, *Adaptive Interface and Information Screens for Yandex Disk on iOS*, describes a reusable screen that receives content from its host and returns a user choice. The host decides when to present the screen and what the choice means. Sections 4.1–4.5 and Figure 6 describe that boundary. Section 7 and Figure 15 apply the idea to the first sign practice exercise.

ASLearner shares [LearningTaskReferencePage](../ASLearner/Features/LearningFlow/Components/LearningTaskChrome.swift) across theory, practice and checkpoint code. This adapter reads a `LearningNode` and supplies colours and a resolved illustration. [InformationScreen](../Packages/ASLearnerKit/Sources/InformationScreens/InformationScreen.swift) lays out the title, explanation and notes. The existing host owns the scroll view, navigation and controls. [InformationScreenActions](../Packages/ASLearnerKit/Sources/InformationScreens/InformationScreenActions.swift) delivers the first enabled choice for each reference page to the host adapter.

This design applies the placement's engineering principles. It uses ASLearner's own screens and assets. The proposed practice layouts and their effect on learners still require evaluation.

## Baseline boundaries at `ca964cf`

| Area | Evidence at the baseline | Consequence |
| --- | --- | --- |
| Build | The [Xcode project](../ASLearner.xcodeproj/project.pbxproj) has one first-party application target, a synchronised source directory and no test target. | Folders organise code, but the compiler cannot enforce boundaries between features. |
| Composition | [AppContainer](../ASLearner/Core/AppContainer.swift) creates concrete services. [AppViewModel](../ASLearner/Core/AppViewModel.swift) exposes the container, content, progress, quiz context and persistence. | Extracted features need explicit inputs in place of access to the entire application. |
| Camera | [LiveGestureCameraPanel](../ASLearner/Features/CameraRecognition/LiveGestureCameraPanel.swift) shows feedback over the preview. The [recognition protocol](../ASLearner/Services/GestureRecognition/GestureRecognitionServiceProtocol.swift) exposes a Core Media sample buffer. | Keep frame processing inside the camera adapter and pass typed observations to the feature. |
| Progress | [LearningFlowView](../ASLearner/Features/LearningFlow/LearningFlowView.swift) awards a completed node through [MockGamificationService](https://github.com/WoTRemboy/ASLearner/blob/0eef5dc371cc957c869d4a71e08856ad7d53cf80/ASLearner/Services/Gamification/MockGamificationService.swift). | A node ID cannot communicate whether practice was skipped or how many quiz answers were correct. |
| Model integration | [MediaPipe](../ASLearner/Services/GestureRecognition/MediaPipeGestureRecognitionService.swift) and [llama.cpp](../ASLearner/Services/LocalLLM/LlamaCppRuntime.swift) resolve resources through the main bundle. | Keep binary linkage and model loading in the app during the first extractions. |

## Package dependencies

The app resolves [SwiftUIPager and MediaPipe](../ASLearner.xcodeproj/project.xcworkspace/xcshareddata/swiftpm/Package.resolved) directly. A second local package, [LlamaRuntime](../Packages/LlamaRuntime/Package.swift), pins the binary archive and exports the `llama` module. Both ML runtimes stay outside ASLearnerKit. Its libraries build without downloading the app dependencies.

[QuizGeneration](Testing/KAN-19.md) uses LearningDomain to assemble and check questions. Only the app links llama.cpp, loads the optional weights and shuffles the choices.

## Production build graph

The app is the composition root. It uses the [local Swift package](https://developer.apple.com/documentation/xcode/organizing-your-code-with-local-packages) at `Packages/ASLearnerKit/`, outside the synchronised `ASLearner/` source directory. Each module has a [Swift Package Manager target](https://docs.swift.org/package-manager/PackageDescription/PackageDescription.html) and a library product. One manifest defines all six libraries.

Arrows point from each consumer to its direct dependency. The graph shows first-party production targets after migration. Tests and third-party libraries are omitted.

```mermaid
flowchart TD
    App[ASLearner app] --> LearningFeature
    App --> PracticeFeature
    App --> LearningDomain
    App --> LearningProgress
    App --> QuizGeneration
    LearningFeature --> InformationScreens
    LearningFeature --> PracticeFeature
    LearningFeature --> LearningDomain
    PracticeFeature --> InformationScreens
    PracticeFeature --> LearningDomain
    LearningProgress --> LearningDomain
    QuizGeneration --> LearningDomain
```

[The graph check](../Tools/Architecture/check.py) verifies all twelve edges. The app imports LearningFeature for the [lesson reference](../Packages/ASLearnerKit/Sources/LearningFeature/Reference.swift). Only LearningFeature and PracticeFeature import InformationScreens.

[AppContainer](../ASLearner/Core/AppContainer.swift) injects a fresh course service per app model. The [roadmap](../Packages/ASLearnerKit/Sources/LearningFeature/Roadmap.swift) renders its ordered nodes. The app supplies markers and presents the selected destination. [Lesson content](../Packages/ASLearnerKit/Sources/LearningFeature/Lessons.swift) is keyed by step ID. Progress, quiz history and profile counts use the same catalogue. The host retains the gesture references, camera factory, concrete quiz adapter and award service.

| Target | Responsibility | Boundary |
| --- | --- | --- |
| ASLearner app | Compose services, coordinate tabs and navigation, supply localised content, assets and persistence. Host the dictionary, profile, onboarding and settings initially. | Own camera access, MediaPipe and llama.cpp adapters. Inject services into features. |
| InformationScreens | Render instructions, illustrations, notes and actions. Handle fitting, scrolling and presentation state. | SwiftUI and presentation types only. No gesture IDs, lesson state, XP, camera session or ML imports. |
| LearningDomain | Define identifiers, lesson data, attempt outcomes, quiz results and the service protocols used across targets. | Keep UI strings, storage keys, raw frames and vendor types outside the contracts. |
| PracticeFeature | Coordinate one attempt, render the supplied preview and reference, display evidence-based hints and emit an outcome. | Accept a session interface and preview provider. It cannot award XP or advance the course. |
| LearningFeature | Own the roadmap, theory, quizzes, checkpoints, lesson navigation and the decision to begin practice. | Request questions through an injected provider. Pass completed nodes to the host for awards. Receive content and progress through the course service and lesson values. |
| LearningProgress | Apply course progression, score, XP, streak and achievement rules to completed attempts. | Return a state change to the host. UI presentation and persistence stay with the host. |
| QuizGeneration | Choose question topics from lesson material and mistakes, validate drafts and use templates when necessary. | Expose the domain quiz service. Consume the domain draft provider through the app's local model adapter. |

### Dependency rules

- Neither a package target nor its tests may import the app. The app binds implementations to consumer-facing protocols in `AppContainer`. Remove direct reads of `AppViewModel` and `GestureRepository` as each consumer moves.
- Keep `InformationScreens` and `LearningDomain` independent. A change to XP policy must leave the presentation target unchanged. A new illustration must require no changes to the domain.
- Keep Apple camera types, MediaPipe, llama.cpp and model bundles behind app adapters. A simulated recognition event can test the learning flow without loading either model.
- Keep SwiftUI state on the main actor. Explicitly review actor boundaries during extraction because the app target currently defaults to main-actor isolation. Keep session lifetime and frame buffers with the adapter.
- Share only the visual inputs the new views need. Pass resolved images, style values or view builders from the host. If several features later need the same independent primitives, evaluate a design system target separately.

## Two contracts for the first exercise

### Instruction presentation

The host selects the lesson, resolves the illustration and provides a title, body, optional notes, ordered actions with stable IDs and allowed dismissal methods. The screen fits content to the available width, scrolls long text and keeps enabled actions reachable. It reports a selected ID or a completed dismissal once per presentation. The host maps that result to navigation.

An embedded page uses the lesson's existing navigation controls. A modal screen may own its controls and transition state. Cancelling an interactive dismissal leaves the screen visible and emits no completion. Recheck a pending presentation after an intervening transition. Discard it if the host has left the screen.

### Practice and scoring

The host provides a target sign and starts an attempt with a unique ID. The camera adapter emits observations scoped to that attempt. `PracticeFeature` ignores late events from older attempts, stops capture before leaving and reports the outcome. The lesson submits the outcome to the progress service once. A dictionary attempt can use the same practice UI without completing a course node.

| Event | Meaning for the caller |
| --- | --- |
| Instruction closed | Presentation ended. No recognition or learning outcome follows automatically. |
| Practice skipped | Record the skip and zero XP. Preserve earlier successes. Under the proposed advancement policy, open the next step and retain the skipped exercise for a rewarded first success later. |
| Pose detected | The classifier observed a pose. A static pose alone cannot establish correct motion. |
| Practice accepted | Record the attempt, recognition method and evidence under the chosen exercise policy. Replayed callbacks must have no extra effect. |
| Quiz submitted | Carry the actual correct and total answer counts independently of node completion. |

The distinction between detection and acceptance matters today. The [current mapper](../ASLearner/Services/GestureRecognition/GestureRecognitionResultMapper.swift) maps a closed fist to the sign for “yes”, while [the lesson description](../ASLearner/Resources/GestureRepository.swift) also calls for movement. A high score on one frame provides no measurement of motion quality.

## Continuous phrase input

[Stage 2](Backlog/Phrases.md) adds guided repetition of known RSL phrases to the ML backlog. The [sequence adapter](../Tools/Vision/Landmarks/PhraseSequence.swift) runs in the research tools. The six production libraries and the app's optional camera rehearsal are unchanged.

| Consumer | Input | Responsibility |
| --- | --- | --- |
| Isolated sign tools | [ML-02](Requirements/KAN-100.md) timeline window indices | Use 64 slots at 40 ms per slot for isolated experiments. |
| Phrase tools | [ML-07](Requirements/KAN-106.md) original timestamped samples | Preserve a continuous attempt across any window boundaries within the resource limits. |
| Future phrase model and alignment | Observations and separately supplied, reviewed prompt variants | Associate repeated occurrences with time intervals. Allow uncertainty and unsupported input. Require evidence for each correction. |

The future iPhone adapter should reuse opt-in capture and cancellation. Branch before the [pose sampling interval](../ASLearner/Features/CameraRecognition/ViewModel/LiveGestureRecognitionViewModel.swift) of 200 ms. Use media presentation times relative to the first frame and reject invalid time instead of using the [wall clock fallback](../ASLearner/Services/GestureRecognition/GestureRecognitionServiceProtocol.swift). Bound work off the main thread. Invalidate the attempt, buffered samples and pending results on interruption, retry or prompt change.

Keep prompt ID, revision and attempt ID in the controller. Check these identities and model eligibility before delivering a phrase result. Give phrase feedback a separate result type. Never convert it to a pose detection, an individual sign assessment or a reward event. KAN-111 owns device checks and KAN-113 owns the optional learner flow.

## Adaptive practice UI

[PracticeFeature](Testing/KAN-20.md) owns the practice layout and typed observation handling for the lesson, dictionary and quiz. The host supplies the preview, artwork and camera controls. The shared screen handles the full instruction before practice and when the learner asks for help.

| Available space | Layout | Check |
| --- | --- | --- |
| Narrow | Place the reference above the preview and the hint below it. Keep Stop reachable below the hint. Show the full explanation before the attempt. | Text never covers the hand. The learner can stop without first dismissing a hint. |
| Wide | Place the reference and explanation beside the preview. Keep the hint below the preview and Stop below both columns. | Resizing preserves one active attempt and the visible controls. |
| Large text or limited height | Reflow or scroll the explanation and keep the primary control accessible. | Labels remain readable and reachable using Dynamic Type and VoiceOver. |

Choose the layout from available space. The baseline targets iPhone only (`TARGETED_DEVICE_FAMILY = 1`). Exercise both width variants in a test host before deciding on native iPad support. Product support for iPad and multitasking requires a separate scope decision and device checks.

For low confidence, request another attempt. Give a specific instruction to move the hand back into view only when the adapter can support that conclusion. See [the evaluation protocol](MigrationPlan.md#practice-layout-evaluation) for how to measure the effect of hint placement.
