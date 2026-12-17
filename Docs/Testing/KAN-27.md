# KAN-27 · Start learning without camera access

[US03 and KAN-36](../Backlog/Items.md#us03) cover [FR-01](../Requirements/Functional.md) and the onboarding portion of [NFR-01, NFR-02 and NFR-15](../Requirements/NonFunctional.md).

## AC1 · Camera choice

The first three pages advance to the explanation. «Пропустить» jumps directly to that page. Reading the system permission status on launch or foreground entry does not request access. The [view model](../../ASLearner/Features/Onboarding/ViewModel/OnboardingViewModel.swift) accepts only the current request's completion and rereads the system status. A permission result never completes onboarding.

| Frame | Learner action | Expected result |
| --- | --- | --- |
| 16.01 | Select «Позже» or «Разрешить» | VoiceOver identifies deferral as «Продолжить без камеры». Only «Разрешить» opens the system prompt. |
| 16.02 | Tap again while waiting | Both actions stay disabled. No duplicate request or navigation occurs. |
| 16.03 | Grant permission, then choose «Начать» | The app saves onboarding and opens the tabs. Capture stays idle. |
| 16.04 and 16.04a | Deny permission | «Позже» still works. «Настройки» explains the option to open Settings and offers «Отмена». Returning refreshes the actions. |
| 16.05 | Use a restricted profile | The only action is «Продолжить без камеры». |
| 16.06 | Simulate a write failure | «Остаться» keeps the page open. «Повторить» retries the save without another permission prompt. |

## AC2 · Study and relaunch

[ContentView](../../ASLearner/App/ContentView.swift) selects the tabs from the saved onboarding flag independently of camera authorization. The [progress store](../../ASLearner/Services/Gamification/ProgressStore.swift) keeps that flag alongside existing progress. Onboarding adds no camera status, recordings or rewards. The [rehearsal screen](../../ASLearner/Features/Maya/MayaRehearsal.swift) starts capture only when the learner explicitly starts a comparison.

Run the [hosted tests](../ContinuousIntegration.md#run-locally) and inspect [OnboardingTests](../../ASLearnerTests/OnboardingTests.swift). The fixture supplies permission responses and counts requests without opening a system prompt. After resolving the pinned dependencies, run the focused checks from the project root.

```sh
xcodebuild -project ASLearner.xcodeproj -scheme ASLearner \
  -disableAutomaticPackageResolution -configuration Debug \
  -destination 'platform=iOS Simulator,name=iPhone 17,OS=latest' \
  -parallel-testing-enabled NO -only-testing:ASLearnerTests/OnboardingTests \
  -only-testing:ASLearnerTests/MayaScreenTests test
```

| Test | Evidence to inspect |
| --- | --- |
| `introduction` | The first three actions and the shortcut reach the same explanation without requesting access. |
| `freshProfileAndRelaunch` | Each choice starts with empty storage. Only the onboarding flag and revision change. Opening the first five examples, searching for «приВЕ» and resolving the bundled GIF work before and after recreating the app model. The host camera start count stays zero. |
| `deniedAndRestricted` | Denial allows deferral. Restricted access offers no Settings route. |
| `staleCallbacks` | A permission reset or delayed response cannot start a second prompt, dismiss an active prompt or finish onboarding. |
| `retrySave` | A blocked storage path leaves completion unsaved. Restoring the path and retrying saves progress after one permission request. |

[MayaScreenTests](../../ASLearnerTests/MayaScreenTests.swift) separately mounts the study and rehearsal views and checks the host start callback. These fixtures simulate a fresh profile and reinitialization within one process.

## Accessibility handoff

Only the current page exposes its heading and description. The progress indicator exposes one «Шаг N из 4» label. Reduce Motion presents the static symbol immediately. The introduction test covers label values including the shortcut. Verify the actual reading order, focus after the system alert and absence of draw-on animation with Reduce Motion on a device.

## Device checks still required

Use a clean installation for each choice. Disable networking before launch. Verify the explanation, actual prompt count and both paths to the tabs. Open the first lesson, search the dictionary, view an animation, terminate the app and reopen it. Verify that onboarding stays complete even after changing access in Settings. Check the camera indicator and session start breakpoint through this sequence and until explicit practice. Include denied and restricted profiles, VoiceOver, the largest supported text and both appearances on the [release devices](KAN-78.md). Record app version, build, device and OS. Real permissions, offline cold launch, assistive interaction and camera activity require their own observations.
