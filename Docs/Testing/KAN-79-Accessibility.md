# KAN-79 · Accessibility and VoiceOver

[QA-02](../Backlog/Items.md#qa-02) · [NFR-14 and NFR-15](../Requirements/NonFunctional.md) · [iPad and Duo windows](KAN-79-iPad.md)

## Scope

The integrated baseline is `26b711a`. The final app and UI tests are at `0dbf421`. The simulator matrix uses Xcode 27.3 (27C47), arm64, iOS 27.3, Russian app text and the app’s light appearance. Devices are iPhone 17 Pro, iPad Pro 13-inch (M5) and iPhone Duo. All accounts are disposable. No camera recording, external service, GGUF or change to progress rules is involved.

[Xcode’s VoiceOver service](https://developer.apple.com/documentation/xcuiautomation/xcuivoiceoverservice) returns utterances for the focused element. The test enables the service, focuses a control by touch, reads the utterance and uses forward navigation for adjacent elements. Ordinary XCTest taps change screens with the service disabled. Each sample checks app copy because system role language may vary. These readings establish sampled speech and order. Continuous gesture activation, pronunciation, screen curtain use, system alerts and live recognition need independent checks.

[Accessibility audits](https://developer.apple.com/documentation/accessibility/performing-accessibility-audits-for-your-app) collect the screen image and every reported issue in the result bundle. Description, target size, element detection and trait issues fail the check. Contrast, text clipping and Dynamic Type require visual review and remain in the per-screen report. A green navigation test alone cannot clear these findings.

## What changed

- At baseline, all three models found the visible camera deferral action but reported it as non-hittable. The primary control still covered its frame after the page transition. Independent buttons now keep separate frames. The page heading includes its position. Voice Control also accepts the short visible deferral wording.
- The course has a single progress reading. It retains the skipped count independently of completion. At accessibility sizes the selected step keeps its practice menu in the scroll area, including on the folded cover. Profile, lesson metadata, results and settings use grouped, scalable text.
- The example player exposes the labelled gesture and larger controls. Retry and comparison selection use independent layout space. Blind practice keeps its own anonymous player. Only the revealed feedback conveys correctness. A check receipt stays neutral.
- The optional graded flow lets the saved skip take priority over a delayed score. The shipped introductory course has ten theory steps. The live rehearsal is ungraded. The graded camera skip, retry and quiz belong to separate fixtures.

## Observations

The fixes were checked in stages. After the three-device speech pass, the remaining changes covered skipped quiz focus, the roadmap and lesson progress regions and spoken timer units. The final iPhone hosted regression run passed 184 tests with no skips. The final simulator Release build passed the offline verifier for 50 clips. The iPad lesson check verified all five examples, the final screen, progress and next-step availability. The final regression also checks the timer’s Russian units and the 44-point progress region.

| Requirement | Result | Evidence |
| --- | --- | --- |
| QA-02 AC2 · first launch | Passed for sampled speech | All three models returned the deferral and permission actions in order, the welcome heading with step 1 of 4, the first course marker with status, slower playback and the play action. The names appeared in Russian. Some system roles were in English. |
| NFR-15 · first launch through dictionary | Passed for interaction | The iPhone and iPad inventories reached a practice card from the dictionary after deferral. The final iPhone audit covered eight screens. The previously overlapping frames are separate. The restart control reports at least 44 points in each dimension. |
| NFR-15 · practice | Passed for the sampled task | The iPhone and Duo speech checks returned the anonymous playback action before any option was available, then an answer and the feedback heading. The recorded answer is a test action, with no claim about a learner's accuracy. |
| NFR-14/15 · largest text | Passed for the exercised path | iPhone and folded Duo at Accessibility XXXL reached a meaning question and feedback, scrolled to the discard action and returned to the menu. The selected lesson keeps its menu in the scroll area. |
| QA-02 AC1 · DU2 and DU3 | Passed with timing caveat | Duo retained the chosen comparison pane across opening and closing. The independent selection button no longer produced the clipped label warning in the follow-up. During one run XCTest waited twice for an animation-idle notification. Navigation finished. |
| NFR-14 · camera | Partial | The iPad rehearsal opened ungraded with the camera idle, then returned to the same sign with playback paused and speed retained. Synthetic camera tests cover denial, stop and retry. Physical framing and live Stop remain unverified. |
| QA-02 AC2 · skip | Partial | Hosted tests cover cancellation, retries, skips and persistence. The score no longer requests focus after a skipped camera attempt. The introductory route cannot demonstrate a spoken graded skip. |
| NFR-15 · visual audit | Partial | The iPhone inventory retained 21 contrast, four clipping and three Dynamic Type reports. The screenshot checks below sample them. The iPad audit also returned some Dynamic Type reports without an identified element. |

### Visual checks

The iPad timer now returns Russian units even when the simulator uses English system roles. At normal size the timer and result values were complete. The iPhone screenshots show the complete settings heading, dictionary prompt and both copies of the gesture cue that the audit marked as clipped. The folded AX5 question wraps with a hyphen. Its final line and punctuation are visible. Scrolling is required for the player and the rest of the feedback. The open comparison view places the choice action below the animation.

Six iPhone screenshot samples used the 1st and 99th percentiles of relative luminance in each text region, converted to sRGB. The estimated ratios were 19.70 for Skip, 6.32 for Next, 6.32 for Allow, 11.73 for the course subtitle, 19.12 for the second topic and 12.23 for the first dictionary name. These are local spot checks. They cannot establish the minimum contrast across variable glass backgrounds or all sizes. Keep full contrast, physical-device VoiceOver and the unobserved skip path open.

## Reproduce

Use a freshly installed simulator Release app for each method, including the first lesson and onboarding checks. The following recipe creates a separate simulator and leaves it shut down with its results intact. Run from the repository root and use an output directory outside the checkout. Prepare the pinned dependencies as described in the [build baseline](KAN-12.md).

```sh
set -eu
OUT=$(mktemp -d)
xcodebuild -project ASLearner.xcodeproj -scheme ASLearner -configuration Release \
  -destination 'generic/platform=iOS Simulator' -derivedDataPath "$OUT/Host" \
  -onlyUsePackageVersionsFromResolvedFile ARCHS=arm64 build
APP="$OUT/Host/Build/Products/Release-iphonesimulator/ASLearner.app"
python3 -B Tools/MayaPractice/verify_product.py "$APP"

run_accessibility_case() (
  set -eu
  MODEL=$1
  METHOD=$2
  ID=$(xcrun simctl create "Signa KAN-79 AX $MODEL $METHOD" \
    "com.apple.CoreSimulator.SimDeviceType.$MODEL" com.apple.CoreSimulator.SimRuntime.iOS-27-3)
  trap 'xcrun simctl shutdown "$ID" || true' EXIT
  xcrun simctl bootstatus "$ID" -b
  xcrun simctl install "$ID" "$APP"
  xcodebuild -project Tools/MayaPractice/UITests/MayaHostChecks.xcodeproj \
    -scheme MayaHostChecks -destination "platform=iOS Simulator,id=$ID" \
    -derivedDataPath "$OUT/Runner" -parallel-testing-enabled NO \
    SWIFT_ACTIVE_COMPILATION_CONDITIONS=SIGNA_AX_CHECKS \
    PRODUCT_BUNDLE_IDENTIFIER=com.wotremb.SignaAX \
    -resultBundlePath "$OUT/$ID.xcresult" \
    -only-testing:"MayaHostChecks/AccessibilityUITests/$METHOD" test
)
run_accessibility_case iPhone-17-Pro testVoice
```

Other device types are `iPad-Pro-13-inch-M5-12GB` and `iPhone-Duo`. Use `testInventory` for the route from welcome through profile, settings, dictionary and practice, `testLargestText` for AX5, `testLesson` for the first completed lesson, `testBlindSpeech` for an unlabelled question, `testRehearsal` for the camera-off state and `testFoldingComparison` on Duo. A skipped test supplies no evidence.
