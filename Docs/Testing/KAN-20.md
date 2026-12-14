# KAN-20 · Shared practice

[MOD-03C](../Backlog/Items.md#mod-03c) · [FR-06, FR-07 and FR-24](../Requirements/Functional.md) · [NFR-02, NFR-05 and NFR-06](../Requirements/NonFunctional.md) · [A06](../Audits/01-Prototype.md)

## AC1 · Package boundary

[PracticeView](../../Packages/ASLearnerKit/Sources/PracticeFeature/PracticeView.swift) renders a host-supplied preview, guide, feedback, controls, illustration and instructions. The [host panel](../../ASLearner/Features/CameraRecognition/LiveGestureCameraPanel.swift) composes it for course, dictionary and quiz practice. The host still owns Help, navigation, localisation and rewards. The quiz origin identifies a practice presentation. It is independent of the legacy score callback.

[PracticeSession](../../Packages/ASLearnerKit/Sources/PracticeFeature/PracticeSession.swift) uses LearningDomain values and a single-delivery action from InformationScreens. A retry gets a new capture ID. A matching pose at the configured threshold can emit one accepted result per presentation. Cancellation and denial cannot produce an acceptance. This threshold checks the existing classifier signal only. Motion and RSL correctness remain unverified.

[CameraFrameProvider](../../ASLearner/Services/Camera/CameraFrameProvider.swift) controls permission and AVFoundation. The [host view model](../../ASLearner/Features/CameraRecognition/ViewModel/LiveGestureRecognitionViewModel.swift) passes transient buffers to the local recognition service and maps its output into typed observations. The package has no camera, MediaPipe, persistence or networking dependency. Source inspection found no new frame storage, upload or logging path.

**Passed locally.** The aggregate package scheme built from an isolated copy with Xcode 27.2. All 18 package tests passed. The app built in unsigned Release and Debug. All 29 hosted tests passed on an iPhone 17 Pro Max simulator running iOS 26.5 with zero skips. See the [CI commands](../ContinuousIntegration.md#run-locally).

## AC2 · Simulations and remaining checks

**Passed in simulation.** [Package tests](../../Packages/ASLearnerKit/Tests/PracticeFeatureTests/PracticeFeatureTests.swift) cover denial, cancellation, retry, wrong targets, unsupported evidence, threshold boundaries, duplicate delivery and stale IDs. [Host tests](../../ASLearnerTests/PracticeFeatureIntegrationTests.swift) exercise denial and retry, an obsolete permission callback, repeated stop requests, stale predictions and queued frames. Each capture delegate keeps its own handler. A simulated late callback after retry must not forward the old sample to recognition. The test checks the timestamps of the two frames that reach the stub. The [Help tests](../../ASLearnerTests/PracticeHelpTests.swift) cover suspension and matching dismissal.

**Unverified on hardware.** On a physical iPhone, start from the lesson and dictionary, deny and retry permission, then grant it. Confirm preview startup, pause matching during Help, stop, leave and check that camera use ends. Repeat with an interrupted startup and a delayed result. Record the device, OS, observed state and timing without saving frames. No device startup or shutdown timings, visual comparison or recognition accuracy are claimed here.

[US07](../Backlog/Items.md#us07) still owns readiness and background behaviour. The legacy scanning flag can precede hardware readiness. [A01 and A02](KAN-12.md) still apply to course credit and quiz scores. Revert the package changes together with the host panel, callers, adapter and project links to restore the previous layout implementation. No stored data migration is required.
