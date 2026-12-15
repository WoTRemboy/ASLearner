# KAN-78 · Release device matrix

[QA-01](../Backlog/Items.md#qa-01) · [NFR-13 to NFR-15](../Requirements/NonFunctional.md)

**Owner decision, 16 December 2026.** Use the iPhone SE (2nd generation) as the minimum test device and the iPhone 17 Pro as the reference. The owner's iPhone is the capture device for KAN-46. Keep the [deployment target](../../ASLearner.xcodeproj/project.pbxproj) at iOS 26.0 and the device family at iPhone. Both selected models appear on [Apple's iOS 26 list](https://support.apple.com/guide/iphone/iphone-models-compatible-with-ios-26-iphe3fa5df43/26/ios/26). This matrix records coverage to obtain. It does not certify compatibility.

## AC1 · Environments and checks

Use iOS 26.5 (23F77) as the reproducible simulator baseline, with Xcode 27.3 (27C47) in this inventory. Record the actual OS version and build on every physical run. Keep a separate iOS 26.0 boundary check even if the minimum device runs a later patch. Do not downgrade the owner's device.

| Environment | OS version and build | Evidence required | Current evidence |
| --- | --- | --- | --- |
| Physical iPhone SE (2nd generation) | Target iOS 26.0 if available. Record installed build | Small screen, safe areas, memory, startup, sustained capture, recovery and optional model cost | Hardware run pending |
| Physical iPhone 17 Pro | Target iOS 26.5 where available. Record installed build | Reference layout, performance, VoiceOver, offline progress and repeat camera sessions | Hardware run pending |
| Owner's physical iPhone | Record model, iOS version and build in KAN-46 | Fresh, delayed, denied and restored access, Stop, background and foreground, retry, late-frame rejection | Owner testing. No device results recorded here |
| iPhone 17 Pro simulator | iOS 26.5 (23F77) | Compile, hosted and package tests, injected camera states, navigation, save and restore | Runtime and destination enumerated |
| Narrow and wide layout hosts | Same simulator build, 320 × 568 and 768 × 1024 pt proposals | Long copy, constrained height, resizing while active, gesture reference, hint and Stop | Layout passes pending. Wide host is a layout fixture only |

Follow [the app orientation declarations](../../Config/ASLearner-Info.plist) in portrait. Rotate the device and confirm portrait remains usable. Exercise width changes in a resizable host. The [current root](../../ASLearner/App/ASLearnerApp.swift) requests light appearance. Check light content with the system in both light and dark modes, including the system permission dialog and increased contrast. Record any screens that follow a different setting.

- For both widths use Dynamic Type Large (default), XXXL and Accessibility 5 (largest). Repeat with long Russian text. Fail for clipping, hidden reference material, an obscured hand or unreachable Stop. Resizing must preserve the attempt without completing it.
- With VoiceOver, defer access, skip, hear the outcome and reach the summary. Retry with permission. Verify reading order, button names, answer selection, correctness without colour or sound and accessible Stop. Check that a skip earns zero XP.
- For KAN-46 record the event order for permission, departure and late callback. Stop capture on exit. Repeat with a new attempt. No old frame may advance the learner or earn credit. Never attach recordings, identifiers, private logs or weights.
- Record commit, app version and build, configuration, device model, iOS build, orientation, width, appearance, text size, assistive settings, permission history, installed artifacts, steps, expected and observed result. Mark each case passed, failed or unverified with a linked issue. For performance comparisons also record thermal state, power mode and run count.

## AC2 · Runtime inventory and blocked checks

Inventory checked at `c2089fa`. Recheck the [package lock](../../ASLearner.xcodeproj/project.xcworkspace/xcshareddata/swiftpm/Package.resolved) and both hashes for each candidate.

| Artifact | Required for | Evidence and gap if absent |
| --- | --- | --- |
| SwiftUIPager 2.5.0 and MediaPipe 1.4.0, including MediaPipeTasksVision | Host build and link | Locked versions inspected. Without resolved packages, host builds and hosted tests are blocked. Run the isolated kit separately. |
| [llama.cpp b6000](../../Packages/LlamaRuntime/Package.swift) XCFramework | Host link, including fallback runs | Cached archive SHA-256 matches `2689739518e0f7becde5bd86874011f8ec89c30d2d1db40fc35efafdd3174ecb`. An absent or corrupt binary blocks linking. |
| [gesture_recognizer.task](../../ASLearner/Resources/Models/gesture_recognizer.task) | Live recognizer startup | Observed SHA-256 `97952348cf6a6a4915c2ea1496b4b37ebabc50cbbf80571435643c455f2b0482`. Missing model blocks live recognition. A loaded graph provides no accuracy or language evidence. |
| Qwen3-0.6B-Q8_0.gguf | Optional local generation | Absent in this checkout. Run the fallback without it. Real inference, latency and memory remain unverified until measured separately with approved local weights. |

Follow the [local CI procedure](../ContinuousIntegration.md#run-locally) twice from independent clean checkouts for NFR-13. Use the iOS 26.5 simulator UDID from `xcrun simctl list devices available` in both the kit destination and `python3 -B Tools/Baseline/check.py --simulator <UDID>` when newer runtimes are installed. Verify the installed runtime build with `xcrun simctl list runtimes`. Hash the downloaded b6000 archive and bundled gesture file with `shasum -a 256`. Keep the two run records separate.

A missing iOS 26.0 runtime leaves the lower OS boundary open. Without the corresponding hardware, physical capture, permission timing, device performance, real VoiceOver interactions and thermal behaviour remain unverified. Simulator fixtures cover deterministic event ordering only.
