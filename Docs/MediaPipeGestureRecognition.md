# MediaPipe Gesture Recognition Integration

ASLearner uses `GestureRecognitionServiceProtocol` as the boundary between SwiftUI screens and the recognition engine. The default container uses [MediaPipeGestureRecognitionService](../ASLearner/Services/GestureRecognition/MediaPipeGestureRecognitionService.swift). Starting a camera session with a missing task file throws `modelMissing`. Only the separate frame-free `recognize(target:)` overload delegates to the fallback service.

## Dependency

Open `ASLearner.xcodeproj`. SwiftPM resolves the official Google [MediaPipeTasksVision product](https://github.com/google-ai-edge/mediapipe/blob/v1.4.0/Package.swift) at 1.4.0 using the [project lockfile](../ASLearner.xcodeproj/project.xcworkspace/xcshareddata/swiftpm/Package.resolved). The app links this product once. Xcode supplies the common framework and linker settings.

Run the [hosted tests](ContinuousIntegration.md#run-locally) on an Apple silicon iPhone simulator. [AppBundleTests](../ASLearnerTests/AppBundleTests.swift) starts the bundled recogniser in video mode and requires a no-detection result for two blank frames. A missing result indicates a processing failure.

## Model

The app already bundles the following tracked file. For its upstream artifact, digest and startup check see the [KAN-12 baseline](Testing/KAN-12.md).

```text
ASLearner/Resources/Models/gesture_recognizer.task
```

The bundled [MediaPipe model](https://developers.google.com/edge/mediapipe/solutions/vision/gesture_recognizer) contains a canned classifier with the labels `None`, `Closed_Fist`, `Open_Palm`, `Pointing_Up`, `Thumb_Down`, `Thumb_Up`, `Victory` and `ILoveYou`. The current practice path maps `Closed_Fist` to `.yes` and `Open_Palm` to `.hello`. It has no matching model labels for `.no` or `.thankYou`. A single pose cannot establish the required RSL movement.

The mapper also accepts the following application vocabulary for a future classifier.

```text
hello
thank_you
yes
no
please
help
good
bad
i_love_you
learn
none
```

`GestureRecognitionResultMapper` maps these labels to `GestureType`.

## Runtime Pipeline

The intended camera pipeline is:

```text
AVCaptureVideoDataOutput
  -> CMSampleBuffer
  -> GestureRecognitionFrame
  -> MediaPipeGestureRecognitionService.recognize(frame:target:)
  -> GestureRecognitionResult
  -> LiveGestureRecognitionViewModel
  -> CameraObservation
  -> PracticeSession / PracticeView (course, dictionary and quiz)
```

The MediaPipe service currently uses `.video` mode, which processes frames synchronously on a background caller. For a production live preview, the same service can be switched to `.liveStream` and a `GestureRecognizerLiveStreamDelegate`.

## Thresholds

The default thresholds are stored in `GestureRecognitionConfiguration`:

- `recognizedThreshold`: `0.75`
- `lowConfidenceThreshold`: `0.45`
- `exerciseCompletionThreshold`: `0.90`
- hand detection/presence/tracking confidence: `0.5...0.55`

These values are intentionally conservative for a learning app. They should be tuned after collecting test recordings.
