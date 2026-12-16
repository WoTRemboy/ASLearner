# KAN-24 · Starter sign assessment evidence

[CV-01](../Backlog/Items.md#cv-01) · [FR-05 and FR-09](Functional.md) · [NFR-10 and NFR-11](NonFunctional.md) · 16 December 2026

**Assessed release path blocked.** The [v1 inventory](KAN-23.md) has ten candidates, four diagrams, zero approved RSL references and **0/10 validated sign assessors**. No per-sign decision window, grade threshold, accepted variant or signed-off example set exists. Accuracy, false acceptance, false rejection and device latency are unmeasured. Zero coverage says nothing about accuracy.

The owner permits prototype work with all ten candidates pending review. Its camera still runs pose experiments with the existing progress rules. A prototype success is insufficient evidence for a graded release. **Proposed owner decision.** If coverage stays empty, offer optional ungraded rehearsal for approved material and defer camera-dependent grading and rewards. Keep unreviewed material outside publication. The owner still needs to decide the graded scope.

## Audit of the shipped adapter

At `3e33b6a` the [lockfile](../../ASLearner.xcodeproj/project.xcworkspace/xcshareddata/swiftpm/Package.resolved) pins MediaPipe 1.4.0 at `9b967e0`. The SHA-256 of [gesture_recognizer.task](../../ASLearner/Resources/Models/gesture_recognizer.task) is `97952348cf6a6a4915c2ea1496b4b37ebabc50cbbf80571435643c455f2b0482`. Read the classifier labels directly from the tracked file with this command at the repository root.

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

The [service](../../ASLearner/Services/GestureRecognition/MediaPipeGestureRecognitionService.swift) returns a single top category and score per processed video frame. It passes no trajectory, body anchors or hand pair to the [mapper](../../ASLearner/Services/GestureRecognition/GestureRecognitionResultMapper.swift). Five of eight labels have prototype aliases in the table below. `None` signals no detection. `Pointing_Up` and `Victory` have no alias. The mapper accepts other strings that this model cannot emit. Its display ID can fall back to the requested sign, so it cannot identify the observed class reliably.

[Configuration](../../ASLearner/Services/GestureRecognition/GestureRecognitionConfiguration.swift) allows one hand with detection and presence at 0.55 and tracking at 0.50. Display thresholds are 0.45 and 0.75. The practice cutoff is 0.90. The [live view model](../../ASLearner/Features/CameraRecognition/ViewModel/LiveGestureRecognitionViewModel.swift) creates pose attempts, handles one prediction at a time and spaces inputs by at least 200 ms. That limits selected inputs to about five per second before further delays. Repeated high scores cannot recover missing movement.

## Candidate signals and controls

Each row follows the [prototype copy](../../ASLearner/Resources/GestureRepository.swift). These are hypotheses for review. For each future positive clip a qualified RSL reviewer must confirm the full example, including hand count, dominant side, location, orientation, path, timing and relevant face or body cues. The right column lists proposed comparison clips with one condition changed.

| ID | Canned alias | Candidate positive evidence to check | Negative controls to request |
| --- | --- | --- | --- |
| `yes` | `Closed_Fist` | Fist shape, orientation and vertical reversal | Held fist, single drift |
| `no` | — | Finger distances and two closures with release | One closure, held pinch |
| `hello` | `Open_Palm` | Forehead anchor, palm shape and outward arc | Still palm, arc at wrong location |
| `thankYou` | — | Chin contact, forward path and palm orientation | Missing contact, reversed travel |
| `please` | — | Chest anchor, palm and circular path | Straight path, circle away from chest |
| `help` | — | Supporting hand, fist and simultaneous lift | One hand, asynchronous lift |
| `good` | `Thumb_Up` | Travel from mouth toward the other palm | Isolated thumb, missing other hand |
| `bad` | `Thumb_Down` | Travel from mouth with palm rotation | Isolated thumb, omitted rotation |
| `iLoveYou` | `ILoveYou` | Verify language and meaning first, then finger configuration and any movement | Near handshape with a finger changed |
| `learn` | — | Two hands, palm origin and travel to forehead | One hand, reversed path |

## Local motion experiment

[AssessmentEvidenceTests](../../ASLearnerTests/AssessmentEvidenceTests.swift) contains a test-only vertical trajectory probe v1. It uses five synthetic upward coordinates in palm widths at nominal 200 ms spacing over 800 ms. Two rises of at least 0.25 each, two equivalent falls and a return within 0.10 of the origin trigger the probe. These deliberately simple constants exercise control flow. They have no grading authority.

The isolated Swift test passed on arm64 macOS. The reference pulse passed at the boundary. A held position, jitter, one spike, one-way drift, reversed path, incomplete return, infinite coordinate and missing sample all failed the probe. A pulse between sampling ticks disappeared completely. The domain separately rejected five full-confidence fist observations with pose evidence on a motion attempt. This check uses an explicit motion requirement. The live prototype still requests pose evidence.

The probe cannot distinguish a hand from camera movement or check language, location, orientation or articulators. Do not deploy it for grading. Evaluate timestamped landmark tracks in a signer-relative coordinate system with stable hand identity, visibility and gap checks. Measure sampling needs from reviewed clips. Add a second hand and appropriate anchors only where the reviewed form requires them.

## Release handoff

- **AC1 open.** For each proposed grade attach a versioned [reference](KAN-23.md#review-handoff), accepted variants, method and model digest, configuration revision, required signals, decision duration, allowed gaps, thresholds, reviewer decisions and positive and negative clip IDs. Keep private clips and signer identities outside Git.
- **AC2 blocked for release.** [The recognition service](../../ASLearner/Services/GestureRecognition/GestureRecognitionServiceProtocol.swift) exposes `assessor(for:)` per sign. Both shipped services return nil. Query [SignReview](../../Packages/ASLearnerKit/Sources/LearningDomain/SignReview.swift) with that sign and its exact deployed assessor. Even an approved reference with a validation for another method stays rehearsal-only. [KAN-40](../Backlog/Items.md#us08) owns connecting the final decision to feedback and awards.
- **Verification.** Run the [hosted tests](../ContinuousIntegration.md#run-locally) including `AssessmentEvidenceTests`. A model change requires a fresh label audit. A future provider needs validation per reference and variant on unseen signers with separate training, tuning and holdout groups. Include no-sign, similar-sign, wrong-path, stationary and interrupted attempts. Record dataset revision, signer split, clip counts, device, OS, camera position, lighting and actual sampling. Report per-sign false accepts over negatives, false rejects over positives, confusion counts and p50/p95 time from final required evidence to feedback. The synthetic checks used no people, recordings or camera.
