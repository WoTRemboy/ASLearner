# KAN-12 · Reproduce the iPhone baseline

[MOD-00](../Backlog/Items.md#mod-00) · [NFR-13](../Requirements/NonFunctional.md) · [Audit A01–A04 and A09](../Audits/01-Prototype.md) · [CI](../ContinuousIntegration.md)

This is the historical reference for the first screen extraction. For current build commands, use [the SwiftPM setup](../ContinuousIntegration.md#run-locally). The defect tests deliberately describe the prototype. A green run can reproduce a wrong award or a wrong answer key. Pair each product fix with a new expectation for the approved behaviour.

## AC1 · Toolchain and inputs

Recorded on 14 December 2026 against the app at [daec728](https://github.com/WoTRemboy/ASLearner/commit/daec7285ffa8550cdd382f8dfe1c13eb74bcafb8), candidate `v0.0.2-rc.6` build 7. KAN-12 leaves production code and settings unchanged. Use a full clone with tags for Xcode version resolution.

- Apple Silicon, macOS 27.2.1, Xcode 27.2 (27B52), iOS SDK 27.2, deployment target 26.0. Tests ran on iPhone 17, iOS **26.5**. There was also a 27.0 runtime. Selecting the latest OS would change the test.
- Open `ASLearner.xcworkspace`. The shared `ASLearner` scheme builds the app and hosts `ASLearnerTests` (Swift Testing). The other schemes were `MediaPipeTasksCommon`, `MediaPipeTasksVision`, `Pods-ASLearner` and `SwiftUIPager`. Link the MediaPipe graph in the host only.
- [Podfile.lock](https://github.com/WoTRemboy/ASLearner/blob/009a7fadbebb0423644818e98024686f6334421b/Podfile.lock) pins CocoaPods 1.16.2 and MediaPipeTasksVision / MediaPipeTasksCommon 0.10.35. The [workspace lock](https://github.com/WoTRemboy/ASLearner/blob/009a7fadbebb0423644818e98024686f6334421b/ASLearner.xcworkspace/xcshareddata/swiftpm/Package.resolved) pins SwiftUIPager 2.5.0 at `4ddc04c801aac143090bb14cf26603a3bf9c74cb`.
- **Required at link time** — `llama.xcframework` from [llama.cpp b6000](https://github.com/ggml-org/llama.cpp/releases/tag/b6000). The archive digest below matches [the original CI workflow](https://github.com/WoTRemboy/ASLearner/blob/009a7fadbebb0423644818e98024686f6334421b/.github/workflows/ios.yml).
- **Required for recognition** — the tracked `ASLearner/Resources/Models/gesture_recognizer.task`, introduced in [3952615](https://github.com/WoTRemboy/ASLearner/commit/3952615e73c97c1ab4c3692b33d17d0f0d8fa6ad). Its 8,373,440 bytes matched the [Google MediaPipe float16 v1 artifact](https://storage.googleapis.com/mediapipe-models/gesture_recognizer/gesture_recognizer/float16/1/gesture_recognizer.task) byte for byte. [Model limitations](../MediaPipeGestureRecognition.md#model) apply.
- **Optional for generation** — `Qwen3-0.6B-Q8_0.gguf` in the app bundle. [AppContainer](../../ASLearner/Core/AppContainer.swift) uses the unavailable runtime when loading fails. The local service falls back to templates. Never commit weights or infer real inference from the loading screen.

## AC2 · Repeat the build

From the root of each of two full clones of the same revision, run the following in a shell with Git, Python 3.9+, Xcode, an iOS 26 simulator and a Ruby installation compatible with CocoaPods 1.16.2. Use an empty checkout without an existing framework for this first setup. Keep generated outputs outside Git.

```sh
set -e
xcodebuild -version
xcrun simctl list devices available
setup=$(mktemp -d)
export GEM_HOME="$setup/gems"
gem install cocoapods -v 1.16.2 --no-document
"$GEM_HOME/bin/pod" _1.16.2_ install --deployment
cmp Podfile.lock Pods/Manifest.lock
curl -fsSL --retry 3 https://github.com/ggml-org/llama.cpp/releases/download/b6000/llama-b6000-xcframework.zip -o "$setup/llama.zip"
echo "2689739518e0f7becde5bd86874011f8ec89c30d2d1db40fc35efafdd3174ecb  $setup/llama.zip" | shasum -a 256 -c -
ditto -x -k "$setup/llama.zip" "$setup/unpacked"
test ! -e llama.xcframework
mv "$setup/unpacked/build-apple/llama.xcframework" .
echo "97952348cf6a6a4915c2ea1496b4b37ebabc50cbbf80571435643c455f2b0482  ASLearner/Resources/Models/gesture_recognizer.task" | shasum -a 256 -c -
xcodebuild -list -workspace ASLearner.xcworkspace -onlyUsePackageVersionsFromResolvedFile
xcodebuild -workspace ASLearner.xcworkspace -scheme ASLearner -showdestinations
python3 -B Tools/Baseline/check.py
```

For subsequent runs use **`python3 -B Tools/Baseline/check.py`**. Supply `--simulator UDID` to pick a specific iOS 26 iPhone from the list. By default the [runner](../../Tools/Baseline/check.py) creates fresh Derived Data, selects the newest available iOS 26 iPhone 17 and prints the exact commands. Use `--derived-data PATH` for an incremental run. Give concurrent jobs different destinations and paths.

The runner resolves the locked Swift package, builds Release for generic iOS with signing disabled and runs the Debug suite serially. It checks the result summary for passing, failing and skipped tests. Inspect `release.log`, `test.log`, `Tests.xcresult` and `summary.json` under its printed output directory. If Xcode stops before producing a readable bundle, use the stage log instead of the summary. Keep logs local. They can contain paths and device identifiers.

| Local run | Dependencies | Unsigned Release | Hosted Debug |
| --- | --- | --- | --- |
| Primary checkout | Existing Pods and framework, both iOS binaries matched b6000 | Passed | 15 passed, 0 failed, 0 skipped |
| Independent clone | Separate copy of the locked Pods installation and freshly extracted, verified b6000 archive | Passed | 15 passed, 0 failed, 0 skipped |

Both copies used the same app and tests, separate Derived Data and consecutive runs on the same simulator. No `pod` executable was on the local PATH. The local result covers compilation from cached Pods. The separate [PR workflow](../../.github/workflows/ios.yml) installs CocoaPods and the pinned Pods from scratch. The existing `llama_kv_self_clear` deprecation warning did not block linking.

**Blocked checks** — no physical iPhone destination was available. Camera permissions, capture, interruption, recognition quality and distribution signing remain unverified. Real GGUF inference remains unverified because the optional weights were absent. A simulator recognizer startup only verifies that MediaPipe can load its graph. These results cover the build baseline and leave the hardware and full-model checks in NFR-13 open.

## AC3 · Screen observations

An isolated simulator host presented [LearningNodeDestinationView](../../ASLearner/Features/LearningFlow/Destinations/LearningNodeDestinationView.swift) inside a navigation stack at 402 × 874 pt, light appearance. Inputs used demo progress, a mock camera and an unavailable language model. Each destination opened directly, bypassing unlocks. No completion callback fired. Scrolling, dismissal gestures and camera operation require separate interaction checks.

| Fixture | Observed result |
| --- | --- |
| `basic-01-theory-sign-language` | The first card shows a waving hand, a heading about visual language, a paragraph and three notes. Close, timer and forward controls are visible. |
| `basic-02-practice-yes` | The instruction shows the illustrated fist and vertical movement arrow, the execution text and three notes. The camera is on a later page. |
| Synthetic practice with `.please` | The unmapped illustration uses the heart symbol and the title wraps to two lines. All four real practice gestures have bundled images. A missing file for a mapped name is a separate failure. |
| `basic-03-quiz-yes` | Generation showed progress with no bottom controls. The first question showed a score of zero, four choices and a disabled next arrow. Answer order varies. The session constructs questions, practice and a result without an introductory theory page. |
| `basic-10-checkpoint` | A checkered flag and three notes introduce four checklist items. The initial page has close, timer and forward controls. |

### Regression fixtures

[BaselineRegressionTests](../../ASLearnerTests/BaselineRegressionTests.swift) uses synthetic inputs, isolated progress and the existing app services. [AppBundleTests](../../ASLearnerTests/AppBundleTests.swift) checks installed resources and starts the recognizer without capturing frames.

| Case | Input and current observation | Expected after remediation |
| --- | --- | --- |
| A01 · Skip | The [view](../../ASLearner/Features/LearningFlow/Destinations/LearningGesturePracticeView.swift) treats confirmed skip and recognition alike. The test exercises their shared node-only completion. It gives 25 XP, recognition and an achievement. Replay gives 0 XP. | Allow progress on skip with 0 XP and no recognition. |
| A02 · Quiz | A wrong answer on all three generated questions yields 0/3. Completing the node records 1/1 and mastery. A 3/3 retake leaves the fabricated score intact. | Preserve actual results and evaluate mastery from measured answers. |
| A02 · Checkpoint | Completing the ungraded checklist records 1/1 and mastery with no questions. | Keep checklist completion separate from quiz scores. |
| A03 · Motion | A synthetic `Closed_Fist` at 0.90 for `.yes` clears the numeric gates with no motion input. At 0.899 it misses the exercise gate. The same label for `.no` does not match. | Distinguish a static observation from a validated moving sign. |
| A04 · Answer key | An injected JSON draft replaces the execution key with a contradictory instruction and duplicates a distractor. The fallback control retains the reference key and four distinct choices. | Reject contradictions and repeated choices. Use the trusted key. |

The skip and pose probes exercise downstream logic. They do not tap the Skip button or classify a video. The synthetic draft demonstrates an acceptance hole and says nothing about the error rate of any real model.
