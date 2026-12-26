# KAN-104 · Camera landmarks

[Motion evidence](../Requirements/KAN-104.md) · [Settings](../../ASLearner/Features/Settings/SettingsView.swift) · [Overlay](../../ASLearner/Services/Camera/CameraLandmarks.swift) · [Tests](../../ASLearnerTests/CameraLandmarksTests.swift)

## Learner experience

Settings → Practice → Points and connections controls the three camera previews. The preference starts off and stays on this device. Changing it requires no camera permission. The camera still starts only on explicit request.

| State | Expected result |
| --- | --- |
| Off | Original preview layout. No overlay or additional Vision requests. |
| On in Maya rehearsal | Portrait, aspect-fit preview with the full captured frame. Maya and Stop remain accessible. |
| On in live practice or recognition | The drawing follows the existing centered crop and preview mirroring. |
| Partial tracking | Only measured points and adjacent visible joints appear. Ambiguous hand assignments remain hidden. |
| No observations, Stop, interruption or background | Clear the drawing. A retry cannot display the previous attempt. |

Cyan and yellow distinguish anatomical left and right hands. Mint marks the upper body and white marks the face. The overlay is passive and never participates in touch handling or VoiceOver navigation. Tracking points indicate what Vision can locate. They provide no sign validation, score or reward.

## Data and runtime

The display uses the 59 slots in [MotionSignals](../../ASLearner/Services/Motion/MotionVision.swift). A standalone detector processes one buffer at a time off the main actor. The optional research processor shares its Vision pass when active and still requires one body for scoring. Ordinary visualization also accepts isolated hands. Expire stale overlays 300 ms after submission. Only the Boolean preference is persisted. The overlay stores no recordings, coordinates or learner identifiers on disk and sends no camera data over the network.

## Verification

- Run CameraLandmarksTests, CameraResponsivenessTests, MotionInputTests and RehearsalMotionTests in the host scheme. Synthetic points cover projection, gaps between joints, replacement previews, expiry and late callbacks.
- On a physical device, compare fingertips with the dots while moving each hand separately. Move a hand out of frame, cross hands, turn tracking off, background the app and retry. Check lesson and dictionary entry points, the full-frame rehearsal preview and the existing live practice crop. Confirm the setting survives relaunch and a denied permission still allows leaving the camera screen.
- Physical alignment, latency and accuracy require separate evidence. The development probe can demonstrate visibility independently of the private classifier.
