# KAN-14 · Reopen an instruction during practice

[US05](../Backlog/Items.md#us05) · KAN-15 and KAN-16 · [FR-23](../Requirements/Functional.md) · [NFR-06, NFR-14 and NFR-15](../Requirements/NonFunctional.md)

## KAN-15 · Lesson behaviour

The initial instruction and the help sheet use [the same reference](../../ASLearner/Features/LearningFlow/Components/LearningTaskChrome.swift) and the existing `InformationScreens` package. The host chooses the gesture, image and Russian copy. If no diagram is mapped, the symbol is accompanied by a visible explanation and the movement description.

| From | Action | Expected result |
| --- | --- | --- |
| Theory or practice introduction | Continue | Advance a single page. Only the practice page exposes Help. |
| 10.01 Lesson practice | Open Help | Show 10.02 with the same gesture. Keep the camera panel mounted and the attempt ID stable. |
| 10.03 Camera active | Read the sheet | Keep capture running. Show the camera status and Stop above the scrollable instructions. A deliberate Stop leaves the sheet open and capture off. |
| 10.04 Missing diagram | Read the fallback | Explain the missing diagram and show the written instructions. |
| 10.05 Cancel dismissal | Start a downward drag and let the sheet settle back | Keep the same sheet open. Do not emit a return or process recognition results. |
| Open sheet | Return, accessibility escape or completed swipe | Resume the same attempt once. Keep XP, recognition history and prior success intact. Return focus to Help. |
| 10.06 Large text | Scroll through the instructions | Keep the last note reachable and Return available. |

[PracticeAttempt](../../ASLearner/Features/LearningFlow/ViewModel/PracticeAttempt.swift) separates the attempt from each sheet presentation. The host blocks opening during recognition preparation, sheet dismissal or a lesson transition waiting for the camera to stop. Camera startup requested by the learner is asynchronous. If capture starts while help is visible, the sheet shows the running status and Stop. Only a completed dismissal releases the frame gate. The [recognition model](../../ASLearner/Features/CameraRecognition/ViewModel/LiveGestureRecognitionViewModel.swift) ignores queued frames and delayed predictions from before or during help. A fresh frame can still be recognised. Help does not complete the exercise, control the lesson timer, change skip or scoring policy, or add a route to quiz or dictionary practice.

## KAN-16 · Verification

Checked with Xcode 27.2, iPhone 17 simulator, iOS 26.5. Use the [baseline setup](KAN-12.md) and the [package and workspace commands](KAN-13.md#ac1--build-the-package-and-host).

- **AC1 passed.** The package passed three standalone tests. The workspace built unsigned Release and Debug and passed 22 hosted tests. [PracticeHelpTests](../../ASLearnerTests/PracticeHelpTests.swift) covers the illustrated reference for “Yes” and the explicit fallback for the synthetic “Please” example. The existing bundle tests cover all four mapped diagrams.
- **AC2 passed in simulation.** The tests check idle and active attempts, repeated opening, stale dismissal IDs, a prediction held across dismissal, a frame queued behind the sheet, a fresh accepted result, the preparation guard and an intentional stop. The recognition spy receives a synthetic buffer. No real video is required.
- **Interaction checks.** Seven XCUITests exercised the lesson in a separate fixture that uses the original feature sources, a test menu and a simulated camera provider. The suite exercised the explicit return, a cancelled downward drag, full swipe, reopening, missing diagram, active capture indicator and deliberate Stop. With a synthetic accepted result, opening and closing help kept Continue enabled. A tap advanced to one result screen without automatically completing the lesson. After leaving practice, 33 XP, one previously recognised sign and zero completions were unchanged. The illustration sheet passed automated checks for hit regions, element descriptions and clipped text. Theory and quiz entry were also exercised.
- **Large text.** At the largest text setting in a 320 × 660 pt fixture, Stop and Return stayed tappable on opposite sides of a 278 pt scrolling region. At accessibility sizes the camera status stacks above Stop. Padded button backgrounds fit the dynamic labels, with Stop on one line and Return on up to two lines.
- **Still open.** Check the spoken focus sequence and Escape with VoiceOver on a physical iPhone. On hardware, open help immediately after Start. Check actual capture continuity, permission changes and interruption recovery. An accessibility audit and a simulated running state cannot establish these outcomes.

## Recovery

Revert the isolated KAN-14 change to return to [0341bcf](https://github.com/WoTRemboy/ASLearner/commit/0341bcf3e7b1d201903955fb5bc9f8c79491cf39) (`v0.0.3-rc.2`, build 10) and rerun the baseline. No stored progress, package dependencies or model files change.
