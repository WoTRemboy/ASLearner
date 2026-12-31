# KAN-122 · Signa lesson map and Maya practice 1.12

## What ships in the target

Practice is available through ordinary navigation in Debug and Release. The bundled [catalogue](../../ASLearner/Resources/MayaPractice/MayaPractice.json), 50 silent movies, [credits](../../ASLearner/Resources/Maya/MayaCredits.txt) and [licence](../../ASLearner/Resources/Maya/Slovo-license-ru.pdf) are project resources. No build switch, import phase, editor, account, model weights, network connection or camera permission is required. The [product verifier](../../Tools/MayaPractice/verify_product.py) checks the installed resource layout and executable. The host validates the catalogue against the active introductory course and checks a movie before playback.

1.12 describes the practice feature. The application's marketing and build numbers still follow the [repository versioning policy](../Versioning.md). The [Slovo register](../Content/SlovoRegister.md) records the status of all 50 examples. Opening the feature in a build does not grant distribution permission or establish language validity. All examples remain provisional, with no sign grading.

## Entry, state and return

Finish onboarding with «Пропустить» and «Позже» if needed. The latter is labelled «Продолжить без камеры» for assistive technologies. Use the introductory course. The original learning roadmap, prerequisites, dictionary and profile remain in place. A successful practice session cannot complete or unlock any course step. A completed theory lesson can earn the ordinary course reward once.

| Frame group | Native behavior |
| --- | --- |
| O1 | «Обучение» → «Майя» → «Карта уроков». The menu also offers daily practice and mistakes. An eligible selected node adds a lesson shortcut. Closing returns to the original course selection. |
| O2 | «Сегодня» links to the map. Return to the calling row. |
| O3 | Open the map from practice «Прогресс», including the profile route. Restore the section on return. |
| O4 | Open «Ещё» on a practice tab and choose «Карта уроков». Return to that tab. The map has its own memory control. |
| MAP1 | Open all ten topics immediately. Coverage counts distinct signs represented in practice scheduling or recorded activity. Show neither a mastery claim nor a course completion percentage. With saving on, test 0, 38 and 50 signs. |
| MAP2 | The path and numbered list share titles, counts and actions. Use the list at accessibility sizes. Check long titles, system bars, opaque control fallback, focus order and return to a scrolled row. |
| MAP3 | Each topic offers five individual examples, a ten-step session, twelve formats and comparison. The fourth format depends on the topic. Prefer a saved pair when eligible. Otherwise use the lesson's neutral pair, without attributing a mistake. |
| MAP4 | A due unassisted check takes priority over daily work, additional review or the suggested topic. Hide target names and topic-specific review cues. Affected lessons require a decision before showing names. The check selects globally. Deferring first marks the lesson as assisted. |
| MAP5 | Cancel or resume in place. On a study card, keep playback help visible before the clip ends. Offer repeat and advance only after playback. A failed clip can be retried on the same card without scoring the failure. A failed write keeps the answer for retry or explicit discard. Backgrounding closes the unfinished practice flow. |

The [map projection](../../ASLearner/Features/Maya/LessonMap/LessonMapModel.swift) is read-only. It reuses the practice recommendation. After the daily selection and outstanding review, suggest a less covered topic. At 50 of 50 use a less practised topic. Restoring the map recomputes the proposal. Reading a map row does not start a session. The course and dictionary examples still open their own card and return to the same sign. Camera rehearsal is a separate course action.

## Storage and assistance

- Saving starts off. «Начать без сохранения» works without creating practice data. The paused and unreadable states hide retained counts and recommendations while keeping all topics usable. A failed reread leaves the original file intact.
- Enabling saving stores a protected, backup-excluded `Library/Application Support/MayaPractice/Schedule.json`, separate from course progress. The v9 envelope keeps the 1.11 profile key across the catalogue repack, handles earlier supported schemas and rejects stale writes. Clearing all practice data disables saving and removes this file.
- The schedule includes a reason for repeating a sign, including an incorrect response. Storing mistaken pairs and analysis history requires separate consent. Clearing that history preserves scheduling and rewards. The calendar retains up to 366 activity days. Memory settings describe counters, current challenge periods, optional history and scope of erasure. No videos or answer transcripts are stored. Opponents are simulated.
- Visible names can help a later question in the same foreground session. Track these exposures in memory, including during a pause. A locked answer keeps its eligibility across a retry. Self-report, aided recognition, a later unassisted check, course XP and practice rewards are separate signals.

## Reproduction

Use Xcode with iOS 26 and an isolated, booted simulator named `KAN-122 M12 QA ` followed by a suffix. Set `SIM` to its UDID and `DD` to a fresh absolute path outside the checkout. Use Apple silicon for the pinned MediaPipe simulator slice. Run the package checks from [iOS CI](../../.github/workflows/ios.yml) separately.

```sh
python3 -B Tools/Architecture/check.py
python3 -B -m unittest discover -s Tools/MayaPractice
python3 -B Tools/MayaPractice/materials.py
shasum -a 256 -c Docs/Content/Maya.sha256
xcodebuild -project ASLearner.xcodeproj -scheme ASLearner -configuration Debug \
  -destination "platform=iOS Simulator,id=$SIM" -parallel-testing-enabled NO \
  -derivedDataPath "$DD" -resultBundlePath "$DD/Host.xcresult" test
xcodebuild -project ASLearner.xcodeproj -scheme ASLearner -configuration Release \
  -destination "platform=iOS Simulator,id=$SIM" -derivedDataPath "$DD" \
  ARCHS=arm64 ONLY_ACTIVE_ARCH=YES build
PRODUCT="$DD/Build/Products/Release-iphonesimulator/ASLearner.app"
python3 -B Tools/MayaPractice/verify_product.py "$PRODUCT"
codesign --verify --deep --strict "$PRODUCT"
xcrun simctl install "$SIM" "$PRODUCT"
xcodebuild test -project Tools/MayaPractice/UITests/MayaHostChecks.xcodeproj \
  -scheme MayaHostChecks -destination "platform=iOS Simulator,id=$SIM" \
  -parallel-testing-enabled NO -derivedDataPath "$DD/Runner"
```

Also build and verify simulator Debug and unsigned generic iOS Debug and Release (`-destination generic/platform=iOS CODE_SIGNING_ALLOWED=NO`). Run the verifier on each product. Exercise a clean tracked checkout. The optional `materials.py --compare` input is only for local migration evidence. The historical editor export must stay outside the product and Git.

### Isolated UI scenarios

The [UI suite](../../Tools/MayaPractice/UITests/MayaHostUITests.swift) operates the installed app through ordinary controls. Use an untouched first course lesson and no personal records. Tests create and erase synthetic practice data. The following conditions belong **only to the UI runner**. Isolate each variant by its build directory and runner identifier. Xcode can otherwise reuse an earlier test plug-in on the same simulator. Check the case names and counts in the result bundle. The host application keeps its normal identifier and launch flow.

```sh
MODE=MAYA_SYNTHETIC_MAP
SUFFIX=$(printf '%s' "$MODE" | tr -d '_')
xcodebuild test -project Tools/MayaPractice/UITests/MayaHostChecks.xcodeproj \
  -scheme MayaHostChecks -destination "platform=iOS Simulator,id=$SIM" \
  -parallel-testing-enabled NO -derivedDataPath "$DD/Runner-$SUFFIX" \
  SWIFT_ACTIVE_COMPILATION_CONDITIONS="$MODE" \
  PRODUCT_BUNDLE_IDENTIFIER="com.wotremb.MayaHostChecks.$SUFFIX"
```

| Runner condition | Setup and expected observation |
| --- | --- |
| Default | Exercise the course, dictionary, profile, tabs and map, every format entrance, neutral answers, consent, pause, backgrounding, scoped erasure and accessible text. |
| `MAYA_COURSE_CREDIT` | After the default suite complete and replay a theory step. Check one 10 XP award and unchanged credit after practice. |
| `MAYA_UPGRADE` | Upgrade a dedicated 1.11 installation with 10 course XP, four covered signs and three pending errors. Check both file digests before and after browsing. |
| `MAYA_MISSING_MEDIA` | Replace the final movie in a disposable simulator product copy, sign that copy ad hoc and require verifier rejection. In the app check failure, retry and a safe return. Reinstall the intact build. |
| `MAYA_UNAVAILABLE_MEMORY` | With the QA app stopped and the directory empty, create a new schedule containing only `invalid-ui-fixture`. Check retry, practice and return. Archive only the byte-identical fixture. |
| `MAYA_SYNTHETIC_MAP` | Use `SyntheticMapPartial` or `SyntheticMapFull`, one at a time. Check the suggestion, topic and return with the snapshot unchanged. |
| `MAYA_DELAYED_RECALL` | Use `SyntheticMayaRecall`. Run the map protection case first or supply a fresh fixture per case. Expose one topic's names, answer the other topic's question, then verify the result after relaunch. |

Export host test attachments with `xcrun xcresulttool export attachments --path "$DD/Host.xcresult" --output-path "$DD/Replay"`. Resolve the named JSON in `manifest.json`. Copy a fixture only into a new schedule in the stopped, disposable app. Avoid overwriting an existing profile. These snapshots are relative to the host test's clock and time zone. Regenerate them on a new day.

For write recovery use the [isolated harness](../../Tools/MayaPractice/UITests/test_save_failure.py) on a fresh practice directory. It temporarily denies writes to that directory only. It restores permissions before retry or explicit discard and checks the UI erased its test profile. Leave the simulator booted throughout.

```sh
python3 -B Tools/MayaPractice/UITests/test_save_failure.py "$SIM" "$DD/Write"
python3 -B Tools/MayaPractice/UITests/test_save_failure.py "$SIM" "$DD/Discard" --discard
python3 -B Tools/MayaPractice/UITests/test_save_failure.py "$SIM" "$DD/RecallWrite" --recall-from "$DD/Replay"
```

## Acceptance evidence

| Criteria | Required observations |
| --- | --- |
| H1 | Ordinary Debug and Release targets include the complete kit, with no editor resources or entry. Verify clean builds and a damaged copy. |
| H2, LG1 | O1–O4, onboarding without camera, lesson selection and locks, dictionary, profile, current tab, reading position and return. |
| H3, LG2 | MAP1–MAP3, all 50 bindings, first action reachable, ten guided steps and twelve format entrances. Inspect the first daily action within 360 points at default portrait size. |
| H4, LG4 | MAP4, separate storage and consent, scoped erasure, pause, replay, reward boundaries, retry and discard. Compare file digests around read-only visits. |
| H5, LG3, LG5 | MAP2 and MAP5 on compact and large portrait layouts. Check media geometry, playback targets, hidden choices, cancellation, large text, contrast, reduced effects and interruptions. |

Keep simulator observations and synthetic answers separate from learner data. Review VoiceOver order, physical-device behavior, language quality and publication permissions separately. Tests cannot establish those outcomes.
