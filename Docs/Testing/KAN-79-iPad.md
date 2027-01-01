# KAN-79 · iPad windows and folding displays

[QA-02](../Backlog/Items.md#qa-02) · [NFR-14 and NFR-15](../Requirements/NonFunctional.md) · [FR-04, FR-05 and FR-17](../Requirements/Functional.md)

## Scope and interaction

One resizable scene owns the learner profile. The same scene runs full screen, tiled beside another app or in a freely sized window. Multiple Signa windows editing the same account are outside this change. The introductory course, the ten-topic Maya map, progress, rewards, study aids and assessment keep their existing eligibility rules. A path selection alone never starts a lesson.

| Frames | Behaviour |
| --- | --- |
| A1–A2, B1–B3 · Course | Native adaptive tabs, sidebar and navigation actions. Keep the path and selected step together. Use two columns from 760 × 520 pt of usable space. Below 500 pt high or at XXLarge text and above, put the actions in the scrolling content. Preserve selection independently from completion. |
| C1–C4 · Dictionary | Split list and detail on iPad and iOS 27.1+. Collapse in compact space. Changing a search removes a selection that no longer matches. Profile search has its own return destination. |
| M1–M4 · Maya | Keep the source, map position, selected topic, exercise and pending answer when the window changes. A watched clip remains distinct from the active clip. A neighbour stays locked until viewed. |
| T1–T5 · Tasks | At least 800 pt of usable width enables a side-by-side lesson example at ordinary text sizes. During capture, the 4:3 preview fits above the fixed Stop area. Instructions can scroll. A background transition ends capture. |
| DU1 · Freeze a pose | Tap the pin on a labelled local example. The arrows step through the animation. The two circular arrows replace the still. Closing discards it. No camera image is read or stored. |
| DU2 · Compare examples | From the dictionary, choose another sign in the same indexed lesson. Both canvases use the smaller available scale. Only the selected animation advances. The source card keeps its own speed and pause state. |
| DU3 · One canvas | At widths below 600 pt, heights below 410 pt without a division or XXLarge text and above, switch between the two views. An active division can also split the media vertically. Each pane needs 284 × 260 pt including padding. Otherwise the selector stays in the larger region. No raw hinge angle drives product code. |

DU1–DU3 are study tools. They never submit a score, award XP, open a camera or show an answer inside a blind task. The existing assistance record covers exposed names. Language validation is unchanged.

The course uses a single next step and adjacent detail, informed by [Duolingo's learning path](https://blog.duolingo.com/new-duolingo-home-screen-design/) and [Khan Academy's course and unit progress](https://support.khanacademy.org/hc/en-us/articles/115002552631-What-are-Course-and-Unit-Mastery). The platform references are [adaptive tab navigation](https://developer.apple.com/documentation/swiftui/enhancing-your-app-content-with-tab-navigation), [split views](https://developer.apple.com/design/human-interface-guidelines/split-views) and [Apple's iPhone Duo guidance](https://developer.apple.com/videos/play/tech-talks/111461/).

## Evidence

Xcode 27.3 on Apple silicon. Dedicated simulators, Russian UI and local materials. Outcomes below describe individual runs across the change. The host and package counts are top-level xcresult totals, excluding duplicate parameter expansions.

| Check | Result and evidence |
| --- | --- |
| Unit and hosted suites | Passed. 184 host tests on iPhone Duo, iOS 27.3. 54 package tests on iPad mini A17 Pro, iPadOS 26.5. The older iPad Pro host run also passed 184 tests. These runs overlap. |
| AC1 · iPad Pro 13-inch M5, iPadOS 26.5 | Passed for sampled windows. The system divider moved between 431.5 and 962 pt beside Settings. Search selection, the paused frame and half speed survived. The window manager resized 1376 × 1032 to 375 × 636 and back. A separate dictionary practice check kept completed playback and restored the original sign. |
| AC1 · Course, practice and map | Passed for sampled routes. At 375 × 637 the last topic retained its five cards. Back returned to the tenth row. Guided step 2 of 10 kept answers hidden until playback. On mini, the course awarded once across replay and relaunch. The 12 training formats plus the focus variant passed. The family route used 16 explicit plays across 10 steps. Actions were scripted, with no learner accuracy inference. |
| AC1 · Duo transitions | Passed in simulator at 0°, 90° and 180°. The observed window was 466 × 678 on the cover and 951 × 669 on the inner screen. The course run recorded seven states including the initial one, preserving the third sign, pause and half speed. Ten exercise states retained the topic, selected clip and pair. The remaining clips stayed locked. Both runs ended at 0 course XP. |
| DU1–DU3 · Frame and pair | Passed. The test stepped once, replaced the still, retained the new frame and selected still through folding and recovered the source entry and speed. The Debug runner waited for ten animation-completion notifications, each for about 60 seconds. A separate clean Release run switched signs, paused, changed speed, folded and returned without those waits. No device latency conclusion follows. |
| Phone regression | Eight checks passed on iPhone SE (2nd generation), iOS 26.5. They include practice entry, dictionary, theory return, accessibility text, map, profile and cancellation. |
| Camera | Hosted layout checks pass with a mounted 4:3 surface, one active attempt and a fixed Stop at 320 × 520, 1194 × 790, 500 × 262 and 768 × 1024. Idle and denied states were exercised on iPad. Physical framing, landmarks, thermal performance and multitasking access during real capture remain unverified. |
| AC2 · Access | Partial. Automated checks cover selected state, hidden answers and returning to the dictionary and profile. The iPad run at Accessibility XXXL reached both the moving and frozen views. The existing root forces a light palette even with the simulator set to dark. On the Duo cover, XCTest reported the onboarding deferral button as non-hittable. A tap at its visible centre continued without camera permission. Recheck direct accessibility activation on hardware. Spoken VoiceOver focus, every appearance and text size, real Stop feedback and the complete skipped-practice and checkpoint journey remain unverified. The default ten lessons are theory. Keep KAN-79 open for these checks. |
| Release | Passed. Both the arm64 simulator app and an unsigned generic iOS build passed the offline product verifier for 50 clips and learner-only content. The existing llama.cpp deprecation warning remains. Optional GGUF weights were absent. No device installation or publication. |

## Reproduce

Use the checked-in package lock, the local binary dependencies and the [adaptive window tests](../../Tools/MayaPractice/UITests/AdaptiveWindowUITests.swift). Use a dedicated empty profile for the window checks and complete onboarding without camera access for Duo. For paired windows, put Signa on the left in the larger tile and Settings on the right. The simulator system menus use English. Start floating checks with Windowed Apps enabled. Use a separate mini profile with exactly lesson one completed for the selection check.

```sh
python3 -B Tools/Architecture/check.py
(cd Packages/ASLearnerKit && xcodebuild -scheme ASLearnerKit-Package \
  -destination "platform=iOS Simulator,id=$MINI" -parallel-testing-enabled NO test)
xcodebuild -project ASLearner.xcodeproj -scheme ASLearner \
  -destination "platform=iOS Simulator,id=$DUO" -derivedDataPath "$OUT" \
  -disableAutomaticPackageResolution -onlyUsePackageVersionsFromResolvedFile \
  -skipPackageUpdates -parallel-testing-enabled NO ARCHS=arm64 ONLY_ACTIVE_ARCH=YES test
python3 -B Tools/MayaPractice/verify_product.py "$OUT/Build/Products/Debug-iphonesimulator/ASLearner.app"
```

Install the verified host on the chosen simulator first. The opt-in runner checks the simulator name prefix `KAN-122 M12 QA PAD79 ` followed by `iPad Pro 13`, `iPad mini` or the exact suffix `iPhone Duo`. Use the method matching the prepared state.

```sh
xcodebuild -project Tools/MayaPractice/UITests/MayaHostChecks.xcodeproj -scheme MayaHostChecks \
  -destination "platform=iOS Simulator,id=$SIM" -parallel-testing-enabled NO \
  SWIFT_ACTIVE_COMPILATION_CONDITIONS=SIGNA_WINDOW_CHECKS \
  PRODUCT_BUNDLE_IDENTIFIER=com.wotremb.SignaWindowChecks \
  -only-testing:"MayaHostChecks/AdaptiveWindowUITests/$METHOD" test
```

On Pro use `testFloatingWindowPreservesCourse`, `testDictionaryPracticeRetainsCompletedPlayback` and `testPairedWindowsPreserveCourseAndDictionary` in their respective configurations. On mini use `testCompletedStepIsIndependentOfSelection`. On Duo use `testDuoStudyTools` with a simulator supporting the hinge API. Device measurements, spoken access checks and independent language review require separate evidence.
