# KAN-13 · Shared instructions

[MOD-01](../MigrationPlan.md#mod-01--first-extraction) · [FR-23](../Requirements/Functional.md) · [NFR-06, NFR-14 and NFR-15](../Requirements/NonFunctional.md) · [Baseline](KAN-12.md)

## AC1 · Build the package and host

At KAN-13, [ASLearnerKit](../../Packages/ASLearnerKit/Package.swift) targeted iOS 26 and exposed one library, `InformationScreens`. The production target imports SwiftUI only. It accepts text, ordered notes, colours and an illustration builder. The app supplies a diagram or fallback symbol and keeps its existing scroll view, navigation, timer and safe-area controls. Each embedded reference has one action dispatcher. A disabled forward action leaves it available. The first enabled choice consumes it before the callback. Changing the page ID creates a new dispatcher. Camera, checklist and question pages keep their existing actions.

At the original KAN-13 revision the package scheme was `ASLearnerKit`. With [KAN-17](KAN-17.md) the aggregate scheme is `ASLearnerKit-Package`.

From the repository root with the iPhone 17 simulator and iOS 26.5 installed, run the following commands. See [current app prerequisites](../ContinuousIntegration.md#run-locally) for the hosted check.

```sh
xcrun simctl list devices available
# Set SIMULATOR_ID to the UDID of the iPhone 17 under iOS 26.5.
(cd Packages/ASLearnerKit && swift package show-dependencies && \
  xcodebuild -scheme ASLearnerKit-Package -destination 'platform=iOS Simulator,name=iPhone 17,OS=26.5' \
  -parallel-testing-enabled NO test)
python3 -B Tools/Baseline/check.py --simulator "$SIMULATOR_ID"
```

On 14 December 2026, Xcode 27.2 ran three [package tests](../../Packages/ASLearnerKit/Tests/InformationScreensTests/InformationScreenTests.swift) in a separate directory containing only the manifest, Sources and Tests. No external dependencies were resolved. The workspace linked an unsigned Release build and ran 18 hosted Debug tests on iPhone 17 with iOS 26.5. Both suites had zero failures and zero skips. [CI](../../.github/workflows/ios.yml) runs the package suite before fetching the binary framework or installing Pods.

## AC2 · Checks on embedded pages

| Check | Result | Evidence |
| --- | --- | --- |
| IS-1 | Passed | The independent build and host build above cover the package boundary and the temporary app dependency. |
| IS-2 | Passed | At 402 × 874 pt in light mode, the opening theory page, the illustrated “Yes” reference, the synthetic `.please` heart fallback and the checkpoint introduction matched the KAN-12 PNGs byte for byte. All real practice diagrams also passed the bundle check. |
| IS-3 | Partial | A temporary host at 320 × 660 and 700 × 660 pt used the largest accessibility size, a long heading, five repetitions of a sentence, a final word and three notes including a duplicate. Scrolling to the bottom exposed the final word, all notes and both actions without horizontal overflow. In a separate 320 pt XCUITest fixture the final note ended 36 pt above the next button. Both controls were hittable, had Russian accessibility labels and were at least 44 pt high. Manual VoiceOver focus traversal and speech remain unverified. |
| IS-4 | Passed for embedded pages | The package rejects repeated and reentrant choices. [Host tests](../../ASLearnerTests/ReferencePageTests.swift) cover disabled forward, replay, a fresh page and closing without advance. In a temporary XCUITest app with the same destinations, two separate taps advanced through the three theory cards. A short edge drag left the practice reference visible. Closing returned to the test menu with zero completions. No modal consumer exists yet. Interactive modal dismissal and reopening help belong to the later help flow. |
| IS-5 | Passed in the host fixture | Presenting and removing theory, practice and checkpoint introductions left seeded XP, recognition history and the rest of progress unchanged. Completion and recognition service calls stayed at zero. The live camera path requires recognition startup before capture. This check does not establish hardware readiness. |

## AC3 · Callers and rollback

Each inspected destination had one screen-sized scroll view and one navigation bar after layout. The quiz still opens with loading, then presents a question with four choices and a disabled forward arrow. The progress animation and shuffled answers can vary between runs. [Quiz page generation](../../ASLearner/Features/LearningFlow/ViewModel/LearningQuizSessionViewModel.swift) omits the theory card. Its adapter was compiled and inspected only. The checkpoint introduction led to a checklist with a disabled forward arrow. XCUITest also confirmed that the first quiz question had a disabled forward arrow.

If integration breaks a caller, revert the isolated KAN-13 change, including the package, project references, host adapters, tests and package check, together. The pre-extraction reference is [e4926ce](https://github.com/WoTRemboy/ASLearner/commit/e4926ce03b0a2b32820fdfc16159dbff00fc2720), `v0.0.3-rc.1` build 9. Run the workspace baseline again. There is no storage migration. The known skip, scoring and recognition issues and camera hint layout are unchanged.
