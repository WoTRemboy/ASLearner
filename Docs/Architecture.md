# ASLearner module architecture

**Required outcome** — ASLearner has independently compiled modules with explicit dependencies. The application can change how it presents a lesson without changing how it recognises signs or awards experience.

**Current build** — See the [ASLearnerKit manifest](../Packages/ASLearnerKit/Package.swift). [InformationScreens](Testing/KAN-13.md) presents instructions. [LearningDomain](Testing/KAN-17.md) defines shared study values and attempt contracts. [LearningProgress](Testing/KAN-18.md) depends on LearningDomain and computes rewards, streaks and step availability. [LearningFeature](Testing/KAN-21.md) composes the roadmap and lesson sessions with PracticeFeature and InformationScreens.

The [requirements baseline](Requirements/README.md) defines the Russian Sign Language training scope. Start with [the migration plan](MigrationPlan.md) for the first change and its acceptance criteria.

## On-device learning architecture for E12

[Implementation backlog](Backlog/LearningAgents.md#implementation-tasks) · [Target graph and rollout](MigrationPlan.md#on-device-learning-migration) · [Learner evidence](Requirements/LearnerEvidence.md) · [Batch contract](Requirements/ExerciseGeneration.md)

**Target design, 17 December 2026.** The first pilot helps a learner understand an unlabelled sign and revisit earlier mistakes. Three new SwiftPM libraries will separate coordination, reviewed teaching material and learning decisions. Each has its own product, target and tests inside ASLearnerKit. The checked [production graph](#production-build-graph) remains the baseline until each target ships. The proposed graph has nine libraries and 17 direct dependencies including the app. These are in-process roles on the phone. The Codex teams that develop and review the software are separate.

### Module boundaries

| Planned library | Direct first-party imports | Owns | Must stay outside |
| --- | --- | --- | --- |
| AgentCore | None | Typed `Agent`, immutable `AgentContext`, `AgentMessage`, one `AgentOrchestrator` per active batch and `InferenceBudget`. Correlate replies, limit admission and reject obsolete work. | RSL content, SwiftUI, model vendors, grading, storage and networking. |
| KnowledgeBase | LearningDomain | `RSLKnowledge`, `LessonKnowledge`, `ExerciseTemplates`, `ApprovedVariants` and `DistractorRules`. Validate host-supplied versioned descriptors and return eligible teaching combinations. | Mutable learner history, media loading, language approval decisions and evaluation probes. |
| LearningIntelligence | AgentCore, KnowledgeBase, LearningDomain | Six roles, a host-facing planning interface and an injected local proposal provider. Coordinate validation and return one plan or a recoverable exit. | Persistence, SwiftUI, camera control, native model handles and reward mutations. |

The app adds just one direct import, LearningIntelligence. Keep its public signatures in LearningIntelligence and LearningDomain types. Neither AgentCore nor KnowledgeBase types should escape through that interface. Existing library dependencies remain unchanged. In particular, LearningProgress and LearningFeature never import the planner. The host passes immutable values between them.

### Who owns each decision

| Owner | Input and permitted output |
| --- | --- |
| LearningProgress and LearningDomain | `LearnerProfile` contains revision-specific `SkillEvidence` and `ReviewSchedule` in LearningProgress. A pure reducer updates these values. LearningDomain defines the read-only projection, attempt and outcome values passed by the host. |
| LearningAnalyst | Classify the projected evidence for one completed lesson at the frozen start time. Supply local reasons and variant recency ranks. An old total alone gives no item history. |
| CurriculumPlanner | Choose the first valid ordered triple and a complete control plan. Freeze the approved prompt and option draw and eligible clip tuples before any model call. |
| ExerciseGenerator | Request at most one author proposal. Only per-batch aliases, reasons and coarse recency cross the inference boundary. |
| ExerciseReviewer | Optionally check the validated pick in a separate context of the same local model. Accept or veto a supported recent repeat. No rewriting or independent language approval. |
| ExerciseValidator | In Swift check the entire tuple before review and release, including exact revisions, answer validity and joint eligibility. Verify the veto. Use the complete valid control on model failure. A stale attempt releases nothing. |
| MayaTutor | Return neutral playback references before the first choice. After lock return the reviewed answer, explanation and recurrence reason. Defer cross-sign feedback to the summary. LearningFeature renders the interaction. |

### One attempt from start to save

1. The app verifies the selected lesson, freezes the profile epoch, base sequence and pool revision, and supplies teaching descriptors and a minimal evidence projection. Only a qualified reviewer may confer RSL approval. The [candidate register](Content/ReceptiveCandidates.csv) currently supplies no approved teaching material. No valid triple means study, retry or exit, with no inference or grade.
2. The planner reserves three signs. The host alone creates a fresh attempt-local map between aliases and catalogue identities. The app injects a bounded provider through [AppContainer](../ASLearner/Core/AppContainer.swift). Its private adapter resolves model picks and passes candidates for Swift validation. The provider cannot retrieve the learner profile, keys, media or stable identifiers from a model request.
3. AgentCore admits optional work against one monotonic deadline. Mode A uses rules, B allows a single proposal and C allows a proposal followed by a veto check. Missing weights, a busy runtime or just one valid tuple bypass inference. Keep native execution busy while a cancelled call drains on the [serial runtime](../ASLearner/Services/LocalLLM/LlamaCppRuntime.swift). Drop late replies. A cancelled or superseded session, revoked approval or reset invalidates even the control.
4. The host releases at most one validated plan and binds the actual presented variants. LearningFeature locks each first response. Recheck the active token and catalogue before display and commit. A complete batch can update the local evidence through one atomic [host snapshot](../ASLearner/Services/Gamification/ProgressStore.swift) write. An assisted item keeps its row unchanged. No tutor role can write progress, activate the camera, call a remote service or change a course reward.

Keep the existing [QuizGeneration](Testing/KAN-19.md) library and [graded host](../ASLearner/Features/Quiz/QuizAttemptHost.swift) on the course route. The optional pilot must bypass the [per-question adapter](../ASLearner/Services/QuizGeneration/AdaptiveQuizGenerationService.swift), which uses movement descriptions and different model inputs. Share the native runtime under bounded admission, with separate contexts and no raw prompts, answers or completions in the pilot record or logs.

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

## Adaptive navigation

The host supports iPhone and iPad (`TARGETED_DEVICE_FAMILY = 1,2`). The iPhone orientation declaration remains portrait. The system may present a wider window when a folding phone moves the app to its inner display. iPad supports all four interface orientations, tiled apps and resizable windows. One Signa scene owns course progress, practice memory and the current camera request. Multiple concurrent Signa scenes would need coordination between writers to the same progress store.

- [AppTabView](../ASLearner/App/AppTabView.swift) uses a single adaptive tab hierarchy. The system can display the destinations in a sidebar, a top tab bar or compact tabs. The iPad and iOS 27.1+ [dictionary](../ASLearner/Features/Dictionary/DictionaryView.swift) keeps the same `NavigationSplitView` across size changes. Its list owns the query. Its detail is keyed by the selected sign. Filtering out the selection clears the detail. The profile opens an independent search.
- [StudyLayout](../ASLearner/DesignSystem/StudyLayout.swift) uses the proposed content size after system chrome. In a wide course view the path and the selected step can scroll independently. In constrained space the detail sits next to the path vertically or scrolls with it. Selection alone never starts a lesson. Opening a reference can still mark a sign as assisted.
- [MayaPageLayout](../ASLearner/Features/Maya/Practice/MayaPageLayout.swift) repositions one set of practice views. The exercise, player, attempt token and pending answer live across the transition. Large text and shallow windows use a scrollable sequence. A layout change cannot unlock hidden answers or post an award.
- The course and the practice presenter live above the tab container. Each modal route gets a [MayaVisitHost](../ASLearner/App/AppTabView.swift) above its own navigation hierarchy. Collapsing a detail or switching displays leaves the existing exercise in place. On dismissal the caller resumes the lesson timer or restores the dictionary and accessibility focus.
- The [comparison session](../ASLearner/Features/Maya/Practice/MayaComparisonView.swift) belongs to a labelled study card and retains playback state through sheet recreation. It holds a decoded local animation frame or a pair of signs in one indexed lesson. The comparison has no camera input, reward writer or result submission. Visible labels count as assistance. The host never saves the still. At most one player advances. With the iOS 27.1 SDK or newer the layout uses active display divisions in local coordinates. Earlier systems use the proposed size and Dynamic Type.

See [KAN-79 iPad and folding display checks](Testing/KAN-79-iPad.md) for width boundaries, test conditions and device-only checks.

## Adaptive practice UI

[PracticeFeature](Testing/KAN-20.md) owns the practice layout and typed observation handling for the lesson, dictionary and quiz. The host supplies the preview, artwork and camera controls. The shared 4:3 preview is constrained to the measured viewport after reserving the controls and vertical margins. During capture it precedes the explanatory text. The shared screen handles the full instruction before practice and when the learner asks for help.

| Available space | Layout | Check |
| --- | --- | --- |
| Narrow | While active, place the preview first and the hint outside the image. The reference can scroll below them. Keep Stop outside the scroll view. Show the full explanation before the attempt. | Text never covers the hand. The learner can stop without first dismissing a hint. |
| Wide | Place the reference and explanation beside the preview. Keep the hint below the preview and Stop below both columns. | Resizing preserves one active attempt and the visible controls. |
| Large text or limited height | Reflow or scroll the explanation and keep the primary control accessible. | Labels remain readable and reachable using Dynamic Type and VoiceOver. |

The [camera provider](../ASLearner/Services/Camera/CameraFrameProvider.swift) enables multitasking access only on supported sessions, during configuration after an explicit start. Inactivity and backgrounding still stop capture. A system permission alert can temporarily suspend a pending request. Returning from Settings only refreshes the available action.

[Preview and landmark rendering](../ASLearner/Services/Camera/CameraPreviewView.swift) follows the preview layer's rotation. For the ordinary overlay, the capture horizon determines the image orientation passed to Vision. The detector maps results back into unmirrored buffer coordinates before projection. A changed quarter-turn invalidates pending geometry. The private motion adapter retains its 90-degree capture contract and separate evidence rules.

For low confidence, request another attempt. Give a specific instruction to move the hand back into view only when the adapter can support that conclusion. See [the evaluation protocol](MigrationPlan.md#practice-layout-evaluation) for how to measure the effect of hint placement.
