# KAN-24 · Evidence for assessing the 50 Slovo signs

[CV-01](../Backlog/Items.md#cv-01) · [FR-05 and FR-09](Functional.md) · [NFR-10 and NFR-11](NonFunctional.md) · 16 December 2026

**Automatic assessment is blocked for all 50 signs.** The [Maya course](../Content/Maya.md) at `815a9da` contains ten lessons of five signs. All 50 [catalogue entries](../../ASLearner/Resources/GestureRepository.swift) await qualified RSL review. None has an approved assessor, decision window, grade threshold or accepted variant. The [ten earlier entries](KAN-23.md) are historical. Never transfer an alias or validation by matching the Russian name.

[Camera rehearsal](../../ASLearner/Features/Maya/MayaRehearsal.swift) offers optional self-comparison without classification, recording, recognition credit or camera XP. Reading a lesson has a separate completion rule. Keep pending material out of the reviewed release catalogue. A decision to include any graded exercises requires evidence and product approval.

## Model audit

The [lockfile](../../ASLearner.xcodeproj/project.xcworkspace/xcshareddata/swiftpm/Package.resolved) pins MediaPipe 1.4.0 at `9b967e0`. The SHA-256 of [gesture_recognizer.task](../../ASLearner/Resources/Models/gesture_recognizer.task) is `97952348cf6a6a4915c2ea1496b4b37ebabc50cbbf80571435643c455f2b0482`. Recheck the digest and embedded label list after any replacement.

```sh
python3 - <<'PY'
from hashlib import sha256
from io import BytesIO
from pathlib import Path
from zipfile import ZipFile

data = Path("ASLearner/Resources/Models/gesture_recognizer.task").read_bytes()
print(sha256(data).hexdigest())
for name in ("hand_gesture_recognizer.task", "canned_gesture_classifier.tflite", "labels.txt"):
    with ZipFile(BytesIO(data)) as archive:
        data = archive.read(name)
print(data.decode())
PY
```

The [adapter](../../ASLearner/Services/GestureRecognition/MediaPipeGestureRecognitionService.swift) forwards one top category and score per processed frame. It supplies no path, body anchor or coordinated hand pair. The [mapper](../../ASLearner/Services/GestureRecognition/GestureRecognitionResultMapper.swift) maps `Closed_Fist`, `Open_Palm`, `Thumb_Down`, `Thumb_Up` and `ILoveYou` to legacy IDs only. `None` has no detection. `Pointing_Up` and `Victory` have no alias. A fallback display ID can name the target even when no class was identified. None of these labels can verify a Slovo sign.

The [legacy configuration](../../ASLearner/Services/GestureRecognition/GestureRecognitionConfiguration.swift) tracks one hand with detection and presence at 0.55 and tracking at 0.50. Display cutoffs are 0.45 and 0.75. The practice cutoff is 0.90. The [legacy camera path](../../ASLearner/Features/CameraRecognition/ViewModel/LiveGestureRecognitionViewModel.swift) accepts at most one pending prediction and spaces selected frames by at least 200 ms. These values do not define RSL acceptance criteria.

## Reproducible checks

Run [hosted tests](../ContinuousIntegration.md#run-locally) including [AssessmentEvidenceTests](../../ASLearnerTests/AssessmentEvidenceTests.swift). Each of the 50 targets is checked against all eight labels, its own ID and its Russian name at full confidence. The mock and default no-frame fallback report no detection. Both services expose no [assessor](../../ASLearner/Services/GestureRecognition/GestureRecognitionServiceProtocol.swift). A synthetic report for a different method cannot enable assessment in [SignReview](../../Packages/ASLearnerKit/Sources/LearningDomain/SignReview.swift).

A synthetic motion attempt for `slovo-548` rejects repeated pose observations even with the right class. A test-only trajectory probe expects a rise and return over five samples at nominal 200 ms intervals. Its controls include a stationary hand, jitter, drift, reversed movement and incomplete input. A fast movement between ticks is missed. The probe measures control flow only and must stay outside grading.

## Release evidence still needed

- **AC1 open.** For each [source take](../../ASLearner/Resources/Maya/MayaCredits.txt), record the class ID and reference revision, reviewer decision, accepted variants, required hands, orientation, location, motion and facial or body signals. Link the exact assessor version and configuration, decision window, thresholds, gap rules and approved positive and negative clips. Keep private recordings and signer identities outside Git.
- **AC2 blocked.** Validate on unseen signers with distinct training, tuning and holdout groups. Include stationary, similar-sign, wrong-path, interrupted and no-sign controls. Record dataset revision, signer split, counts, device, OS, lighting, camera position and actual sampling. Report false accepts over negatives, false rejects over positives, confusion counts and p50/p95 feedback delay. These metrics are unmeasured. [KAN-40](../Backlog/Items.md#us08) owns the single decision for feedback and credit once a validated method exists.
