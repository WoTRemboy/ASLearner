# ASLearner · First product audit

**13 December 2026 · Application baseline `ca964cf` · [Architecture](../Architecture.md) and [migration plan](../MigrationPlan.md)**

This audit predates the shared test scheme, CI and automated versioning. See the [current verification guide](../ContinuousIntegration.md) for build and test commands.

**Decision.** The prototype supports a guided lesson walkthrough. Its progress data cannot yet support claims about Russian Sign Language (RSL) proficiency. The highest priority is to distinguish moving through a course from demonstrating a skill. The [requirements baseline](../Requirements/README.md) translates the evidence below into acceptance criteria.

## Scope and evidence

Three parallel reviews covered learner needs and research sources, application architecture and model boundaries, and independent QA counterexamples. The lead checked the live code paths, inspected the bundled classifier and ran isolated Swift probes. The [source key](../Requirements/README.md#sources) identifies the research and placement reports. The owner selected RSL, permitted skipping practice without XP and deferred translation.

- **Executed** means a result from the existing types evaluated with Swift 6.4.2 on macOS. The probes used temporary input and in-memory fixtures. They did not launch the iOS app.
- **Inspected** means a source path, build setting or bundled artifact was read. Interaction risks inferred from source still require a device or simulator.
- **Unverified** covers complete app builds, device permissions, live inference, accessibility, energy use, data flows at runtime and learning outcomes. No test recordings were collected.

The active path runs from [ASLearnerApp](../../ASLearner/App/ASLearnerApp.swift) through [SplashScreenView](../../ASLearner/Features/Opening/SplashScreenView.swift) and [ContentView](../../ASLearner/App/ContentView.swift) to [AppTabView](../../ASLearner/App/AppTabView.swift). The four tabs expose the learning path, profile, settings and dictionary. No active tab route to the standalone legacy quiz, camera or statistics screens was found. Findings below concern the paths a learner can reach.

## Findings

**Critical** findings can give the learner false evidence of success. **High** findings can lose work, prevent a task or compromise assessment. **Medium** findings affect clarity, scale or evaluation. Each finding maps to [functional](../Requirements/Functional.md) or [quality requirements](../Requirements/NonFunctional.md).

### Critical · Correct the evidence of learning

| ID | Evidence and impact | Acceptance references |
| --- | --- | --- |
| A01 | **Skip can grant recognition.** The [practice view](https://github.com/WoTRemboy/ASLearner/blob/546c79b8d7ab0f318339d34f4b5246d06ecaf807/ASLearner/Features/LearningFlow/Destinations/LearningGesturePracticeView.swift#L63-L66) sets the same flag on skip and camera acceptance. [Completion](../../ASLearner/Features/LearningFlow/LearningFlowView.swift#L103-L109) passes only the node. The [award service](https://github.com/WoTRemboy/ASLearner/blob/0eef5dc371cc957c869d4a71e08856ad7d53cf80/ASLearner/Services/Gamification/MockGamificationService.swift#L71-L89) grants full XP and adds the sign on first completion. A real success after that receives no further node XP. See E1. | FR-10, FR-11, FR-18, NFR-04 |
| A02 | **A zero score can earn quiz mastery.** [The quiz](https://github.com/WoTRemboy/ASLearner/blob/546c79b8d7ab0f318339d34f4b5246d06ecaf807/ASLearner/Features/LearningFlow/Destinations/LearningQuizStepView.swift#L201-L212) records errors separately. The award service stores 1/1 on first completion of both quiz and [checklist](../../ASLearner/Features/LearningFlow/Destinations/LearningCheckpointView.swift#L127-L175). A retry adds no score. E2 reproduced a 0/3 result and an immediate mastery badge. | FR-15, FR-16, FR-17, FR-20 |
| A03 | **The camera lacks evidence for the taught movements.** Only five of ten catalogue IDs have a matching output label, including two of the four starter entries. A stationary fist can pass the pose test for a sign whose [reference](../../ASLearner/Resources/GestureRepository.swift) describes movement. No target-language review or signer-independent evaluation was found in the checkout. See E3. | FR-05, FR-08, FR-09, NFR-10, NFR-11 |
| A04 | **A generated draft can replace the answer key.** [Draft validation](https://github.com/WoTRemboy/ASLearner/blob/546c79b8d7ab0f318339d34f4b5246d06ecaf807/ASLearner/Services/LocalLLM/LlamaCppLocalLLMService.swift) checks the prompt and hint. [Answer assembly](https://github.com/WoTRemboy/ASLearner/blob/546c79b8d7ab0f318339d34f4b5246d06ecaf807/ASLearner/Services/QuizGeneration/AdaptiveQuizGenerationService.swift#L285-L319) accepts a plausible-length answer and merges two separately filtered lists. E4 reproduced an unrelated correct answer and duplicate choices. | FR-12, FR-13, NFR-12 |

### High · Make the core journey reliable

| ID | Evidence and impact | Acceptance references |
| --- | --- | --- |
| A05 | **Progress is held in memory.** R2 §2 describes durable storage. [AppViewModel](../../ASLearner/Core/AppViewModel.swift#L18-L24) starts from demo progress and restores onboarding and up to 24 mistakes. [LocalLearningFlowService](../../ASLearner/Services/LearningFlow/LocalLearningFlowService.swift#L4-L10) creates default nodes. E1 confirmed reset for a fresh service instance. A device relaunch remains unverified. | FR-03, FR-19, NFR-03 |
| A06 | **Camera readiness can be reported prematurely.** The [live view model](https://github.com/WoTRemboy/ASLearner/blob/546c79b8d7ab0f318339d34f4b5246d06ecaf807/ASLearner/Features/CameraRecognition/ViewModel/LiveGestureRecognitionViewModel.swift#L60-L84) sets scanning before access and startup finish. [Provider errors](https://github.com/WoTRemboy/ASLearner/blob/546c79b8d7ab0f318339d34f4b5246d06ecaf807/ASLearner/Services/Camera/CameraFrameProvider.swift#L39-L59) have no observed route to the panel. A late permission grant may start capture after Stop. Reproduce with a delayed permission response. | FR-01, FR-06, FR-07, NFR-02, NFR-05 |
| A07 | **Acceptance messages disagree with progression.** At 0.80 the [mapper](../../ASLearner/Services/GestureRecognition/GestureRecognitionResultMapper.swift#L91-L114) reports recognised and the view model gives success feedback. The [panel](https://github.com/WoTRemboy/ASLearner/blob/546c79b8d7ab0f318339d34f4b5246d06ecaf807/ASLearner/Features/CameraRecognition/LiveGestureCameraPanel.swift#L169-L182) still requires 0.90. Unknown labels may display the requested sign. See E3. | FR-08, FR-09 |
| A08 | **Quiz generation has weak recovery.** [Controls](https://github.com/WoTRemboy/ASLearner/blob/546c79b8d7ab0f318339d34f4b5246d06ecaf807/ASLearner/Features/LearningFlow/Destinations/LearningQuizStepView.swift#L34-L100) disappear while generation runs. An empty question list can still produce [practice and result pages](../../ASLearner/Features/LearningFlow/ViewModel/LearningQuizSessionViewModel.swift#L62-L72). A stalled request and cancellation need explicit tests. Mistakes influence topic selection, but the [draft request](https://github.com/WoTRemboy/ASLearner/blob/546c79b8d7ab0f318339d34f4b5246d06ecaf807/ASLearner/Services/QuizGeneration/AdaptiveQuizGenerationService.swift#L233-L243) passes no specific mistake. | FR-12, FR-14, FR-15, NFR-05, NFR-09 |
| A09 | **Clean builds and isolated checks are not reproducible from the checkout alone.** The [project](../../ASLearner.xcodeproj/project.pbxproj) references the llama binary and CocoaPods. This checkout lacks Pods, the framework and GGUF weights. The [runtime fallback](../../ASLearner/Core/AppContainer.swift) handles missing weights only after linking succeeds. One app target, no first-party test target, local package manifest or tracked CI workflow were found. | NFR-06, NFR-07, NFR-13 |

### Medium · Improve transparency and reach

| ID | Evidence and impact | Acceptance references |
| --- | --- | --- |
| A10 | **Progress displays can mislead.** [Profile](../../ASLearner/Features/Profile/ProfileView.swift) caps completed steps at ten and shows the first four achievement templates as recent. The [start card](../../ASLearner/Features/LearningFlow/Components/LearningFlowComponents.swift#L351-L353) shows zero replay XP while the [result page](https://github.com/WoTRemboy/ASLearner/blob/546c79b8d7ab0f318339d34f4b5246d06ecaf807/ASLearner/Features/LearningFlow/Destinations/LearningGesturePracticeView.swift#L138-L146) uses nominal XP. [Settings](../../ASLearner/Features/Settings/SettingsView.swift) shows constant values, including enabled reminders. | FR-18, FR-20, FR-21, FR-22 |
| A11 | **Access and layout risks.** Only four [gesture illustrations](../../ASLearner/SupportFiles/ImageExtension.swift) are mapped. [Feedback](https://github.com/WoTRemboy/ASLearner/blob/546c79b8d7ab0f318339d34f4b5246d06ecaf807/ASLearner/Features/CameraRecognition/LiveGestureCameraPanel.swift#L75-L123) overlays the preview with a line limit. [Quiz options](https://github.com/WoTRemboy/ASLearner/blob/546c79b8d7ab0f318339d34f4b5246d06ecaf807/ASLearner/Features/LearningFlow/Destinations/LearningQuizStepView.swift#L343-L360) use tap gestures and colour. Verify semantic actions, reading order and large text on device. | FR-04, FR-23, NFR-14, NFR-15 |
| A12 | **Performance claims lack measurements.** The [sampling interval](https://github.com/WoTRemboy/ASLearner/blob/546c79b8d7ab0f318339d34f4b5246d06ecaf807/ASLearner/Features/CameraRecognition/ViewModel/LiveGestureRecognitionViewModel.swift#L20) limits analysis starts to roughly five per second. The preview rate can differ. [Quiz drafting](https://github.com/WoTRemboy/ASLearner/blob/546c79b8d7ab0f318339d34f4b5246d06ecaf807/ASLearner/Services/QuizGeneration/AdaptiveQuizGenerationService.swift) awaits each question in sequence. No throughput, latency or thermal results were established. | NFR-08, NFR-09, NFR-16 |

## Probe record

The following inputs describe how to repeat the observations. Run each with fresh in-memory state unless specified. The probes used the Swift interpreter with the existing models, repository, service protocols and implementations supplied through standard input. E2 also used the quiz session view model and its colour dependencies. These checks complement the proposed regression suite.

### E1 · Progression and awards

- Initialise the default course and demo progress. Completing the locked second node returned no completion. Completing nodes 1–3 in order advanced progress to 10%, 20% and 30%. A new service instance returned 0%.
- Pass each completed node to `MockGamificationService.awardLearningNode` without supplying camera events or answers. Node 2 added 25 XP and unlocked first recognition. Replaying node 3 gave zero more XP. Passing all ten nodes in order from a fresh profile yielded 210 XP, four recognised signs and four 1/1 entries. This service-level probe bypassed the UI and demonstrates what evidence the service accepts.
- Two direct dictionary awards for the same sign each added 25 XP. With an initial streak of three, the same local day, the next day and one missed day produced streaks of three, four and one respectively.

### E2 · Quiz and checkpoint

Use node 3 with `LearningQuizSessionViewModel`, empty prior context and an unavailable local runtime. Select one wrong answer for every question. Pass the node to the same award method used by the learning path. Retain progress and repeat with all answers correct.

| Input | Session result | Score history after award | Quiz mastery | XP change |
| --- | --- | --- | --- | --- |
| First attempt, all wrong | 0/3, 0% | One entry of 1/1 | Unlocked | +15 |
| Retry, all correct | 3/3, 100% | Still one entry of 1/1 | Already unlocked | 0 |
| Checkpoint alone, fresh profile, award service only | No graded questions | One entry of 1/1 | Unlocked | +40 |

### E3 Classifier coverage and thresholds

Read `labels.txt` from the canned classifier inside `hand_gesture_recognizer.task` in the [bundled model](../../ASLearner/Resources/Models/gesture_recognizer.task). Its outer SHA-256 is `97952348cf6a6a4915c2ea1496b4b37ebabc50cbbf80571435643c455f2b0482`. Passing each label through [the mapper](../../ASLearner/Services/GestureRecognition/GestureRecognitionResultMapper.swift#L31-L63) produced this inventory.

| Bundled label | Catalogue ID | Interpretation |
| --- | --- | --- |
| Closed_Fist, Open_Palm | yes, hello | Introductory pose proxies |
| Thumb_Up, Thumb_Down, ILoveYou | good, bad, iLoveYou | Additional mapped IDs |
| None, Pointing_Up, Victory | None | No mapped sign |
| No available output | no, thankYou, please, help, learn | No direct target match possible with this artifact |

With matching `Closed_Fist` input, 0.74 returned low confidence. Scores 0.75, 0.80 and 0.899 returned recognised but missed the panel threshold. At 0.90 both numeric checks passed. With target `no`, `Victory` at 0.98 returned the target ID and low confidence. These fixtures test mapping and gating only. No video was classified.

### E4 · Quiz generation

With `UnavailableLlamaCppRuntime`, one sign and one execution fact per run, all four introductory entries yielded three distinct prompts with four distinct options and one marked key per question. This is a structural control. In a separate single-sign run a synthetic provider returned an unrelated answer and the first existing distractor. The generator marked the fabricated answer correct and produced four options with only three distinct texts. This establishes a validation weakness without claiming a real model produced that output.

## Recommended sequence

1. Preserve the working controls in E1 and E4. Restore a reproducible build and add isolated checks alongside [MOD-00 and MOD-01](../MigrationPlan.md).
2. Define an attempt ID, learning context, evidence, outcome and actual score before migrating progress rules. Address A01–A04 before using app history to measure learning.
3. Verify recovery, accessibility and performance on designated devices. Use independent RSL production and comprehension assessments to evaluate learning. XP and camera confidence measure different things.
