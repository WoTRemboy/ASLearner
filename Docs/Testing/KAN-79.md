# KAN-79 · Accessible navigation and camera layout

[QA-02](../Backlog/Items.md#qa-02) covers NFR-14, NFR-15 and FR-23. This is preparation for acceptance. The full journey still depends on [onboarding](../Backlog/Items.md#us03) (KAN-27), [mistake review](../Backlog/Items.md#us14) (KAN-58) and [progress and resume](../Backlog/Items.md#us18) (KAN-62).

## Automated checks

Follow [local CI setup](../ContinuousIntegration.md#run-locally) to resolve the pinned packages. Run the [hosted tests](../../ASLearnerTests/AccessibilityTests.swift) from the repository root.

```sh
xcodebuild -project ASLearner.xcodeproj -scheme ASLearner \
  -disableAutomaticPackageResolution -configuration Debug \
  -destination 'platform=iOS Simulator,name=iPhone 17,OS=latest' \
  -parallel-testing-enabled NO -only-testing:ASLearnerTests/AccessibilityTests test
```

| Criterion | Case | Regression detected |
| --- | --- | --- |
| AC1 | `testLongStudyCueReflowsInBothAppearances` | The longest current Russian movement cue stops growing with larger text or fails to reflow across dictionary card widths. |
| AC1 | `testIdleRehearsalCanScrollAfterResizeWithoutStartingCapture` | The same idle rehearsal loses its scrollable area at maximum type, starts capture through the host or modifies the private fixture on a 320 × 568 → 768 × 1024 → 320 × 568 pt resize. |
| AC1, AC2 | `testCameraActionVariantsFitTheFooterWidth` | The shared camera action component exceeds the available width or falls below 44 pt in either dimension. The two labels are component inputs. |
| AC2 | `testLargePermissionChoicesReserveSpaceForDeferral` | The denied and restricted states lose the expected deferral policy or their fitted actions exceed the compact width at maximum type. |

Component checks inject light and dark colour schemes. The study card and camera action cases use Large, XXXL and Accessibility 5. Measurements allow one point for rounding. A fitting size alone cannot establish full glyph visibility, actual hit areas, contrast or assistive output. The mounted rehearsal uses an isolated profile and a camera start spy. It exercises the idle screen only. The wide host is a layout fixture.

## Evidence still required

Use the [device matrix](KAN-78.md) and record build, OS, appearance, text size, permission state, actions, expected result and observation. Mark missing cases unverified. Keep images of learners and raw camera data out of reports.

- **AC1** · On a device, inspect long text, real camera preview, reference, hint and Stop together. Rotate within the supported orientation policy. Resize an active test host and check that the attempt stays active without restarting, grading or completing. Verify that the entire cue can be reached by scrolling, hands stay visible and Stop remains operable.
- **AC2** · Use VoiceOver for both [onboarding choices](KAN-27.md). Follow the lesson and dictionary, check playback names and speed, then practise, skip and retry. Verify focus order, skip announcement, summary and access to Stop. Check the selected answer, explanation, mistake review and resume with eligible reviewed content. Verify feedback with sound and haptics disabled, in both system appearances and at the largest text size.
