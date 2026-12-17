# KAN-24 · Evidence for assessing the 50 Slovo signs

[CV-01](../Backlog/Items.md#cv-01) · [FR-05 and FR-09](Functional.md) · [NFR-10 and NFR-11](NonFunctional.md) · 16 December 2026

**Automatic assessment is blocked for all 50 signs.** The [Maya course](../Content/Maya.md) at `815a9da` contains ten lessons of five signs. All 50 [catalogue entries](../../ASLearner/Resources/GestureRepository.swift) await qualified RSL review. None has an approved assessor, decision window, grade threshold or accepted variant. The [ten earlier entries](KAN-23.md) are historical. Never transfer an alias or validation by matching the Russian name.

[Camera rehearsal](../../ASLearner/Features/Maya/MayaRehearsal.swift) defaults to optional self-comparison without classification, recording, recognition credit or camera XP. An opt-in [KAN-104 Debug study](KAN-104.md) can compute uncertain candidates privately. It has no grading path. Reading a lesson has a separate completion rule. Keep pending material out of the reviewed release catalogue. A decision to include any graded exercises requires evidence and product approval.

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

## Course split audit · 17 December 2026

The [offline audit](../../Tools/Vision/audit_slovo.py) joins the 50 credited Maya takes and bundled GIF names at `e915a16` to the private `RSL-Dictionary` draft 1 export. It checks the exact class, source label, archive member and original split. The script pins the SHA-256 digests for `Entries.csv`, `Clips.csv` and the optional original tab-separated `annotations.csv`. Keep those files outside the checkout. Python 3.9 or later and the standard library suffice. Set `RECORDS` to the private export's `Records` folder. Run the final command only when the original annotations are available.

```sh
python3 -B -m unittest discover -s Tools/Vision -v
python3 -B Tools/Vision/audit_slovo.py "$RECORDS"
python3 -B Tools/Vision/audit_slovo.py "$RECORDS" --annotations "$ANNOTATIONS"
```

**Observed with Python 3.9.6 on macOS.** All 50 selected takes belonged to the source training partition. The index contained 750 training and 250 test clips across these classes, with 4–20 distinct signers per class. The aggregate rows identify a shared training and test signer within class `slovo-933` (помочь). No other course class reported overlap *within that class*. A signer could still appear under different labels across partitions. Treat the original split as unsuitable for measuring performance on unseen signers.

**Cross-class screening with the pinned Slovo annotation table.** Across the 50 course classes and the `no_event` controls, 57 test signers also occurred somewhere in the full training split. Removing their clips leaves 141 of 250 course test clips and 42 no-event controls. Nine classes lose every positive candidate (`602`, `766`, `776`, `818`, `840`, `856`, `900`, `901`, `933`). This filtered subset cannot measure performance on all 50 classes. Without the original table the tool reports `null` for this check. It retains only aggregate results and makes no assessment decision.

Before evaluation, group recordings by signer and duplicate content across all labels. Reserve any signers used in reference selection for development. Set aside a separate tuning group and independently verify the frozen holdout. For each approved target, compare held-out positives with reviewer-selected confusable signs, no-sign clips and stationary or interrupted motion. Multiple candidate labels can be valid variants, so another label alone cannot establish a negative example. No classifier ran on these clips and no device metrics were collected.

## Candidate signer split · slovo-split-v1

Use the [offline planner](../../Tools/Vision/split_slovo.py) to reproduce the candidate after the audit above. Set `MAYA_RECORDS` to the private production reference export directory. Its `Clips.json` includes the selected and alternate takes. The pilot selection is in `$RECORDS/Local.csv`. Both exports are pinned by SHA-256 in the planner. Missing or changed inputs stop the run.

```sh
python3 -B Tools/Vision/split_slovo.py "$RECORDS" "$ANNOTATIONS" "$MAYA_RECORDS/Clips.json"
python3 -B -m unittest discover -s Tools/Vision -v
```

1. Reassign **every** annotation, including unrelated signs and `no_event`, by signer. Original train/test flags locate archive members only. A repeated byte length and CRC-32 pair joins the signers transitively across indexed signs. Reserve every known production and pilot reference group for training, including all credited Maya takes.
2. Place the remaining groups in ascending order of relevant clip count, breaking ties by group ID. Prefer filling missing classes, then a second independent group, then a smaller normalized squared deviation from a proposed 70/15/15 train/tuning/test target per class and for background. Resolve placement ties in train, test, tuning order. Revisit groups for up to 20 passes, retaining assignments on ties. This heuristic can leave classes missing or supported by a single signer.
3. Inspect the three partitions for missing classes, single-signer classes and available background controls. `plan` returns assignments in original annotation order in memory. The CLI prints aggregate counts and a SHA-256 fingerprint of the partition names in that order, joined with LF and no final newline. Keep private inputs and assignments outside Git, logs and Jira. Reproduce the fingerprint with the pinned inputs before any downstream use.

For KAN-99, inspect `by_class` for clip and distinct signer counts by course ID in each partition. Compare the separate `no_event` counts and signer totals. The planner uses deterministic ordering without a random seed. For missing or single-signer classes, seek additional independently reviewed examples from new signers. If coverage remains insufficient, keep those signs ungraded and report the gap. Do not relax reference locks to fill a quota.

**Candidate only.** This repartition can move original training examples into evaluation. It cannot support a clean comparison to the published split or evaluate a model previously fitted to the original training set. Confirm all curation exposures, including any previews missing from both exports. Confirm signer identity consistency and independently check exact and near duplicates across all media, including background clips without archive fingerprints. Size and CRC alone cannot clear that check. If another link is discovered, reserve the full group and version a new split before training.

Use training for fitting and tuning for choosing thresholds. Freeze the split and evaluation protocol before scoring the test set. Sparse signer support, unreviewed controls and unverified source independence preclude release claims. No model, grade or camera behaviour changes here.

## Release evidence still needed

- **AC1 open.** For each [source take](../../ASLearner/Resources/Maya/MayaCredits.txt), record the class ID and reference revision, reviewer decision, accepted variants, required hands, orientation, location, motion and facial or body signals. Link the exact assessor version and configuration, decision window, thresholds, gap rules and approved positive and negative clips. Keep private recordings and signer identities outside Git.
- **AC2 blocked.** Validate on unseen signers with distinct training, tuning and holdout groups. Include stationary, similar-sign, wrong-path, interrupted and no-sign controls. Record dataset revision, signer split, counts, device, OS, lighting, camera position and actual sampling. Report false accepts over negatives, false rejects over positives, confusion counts and p50/p95 feedback delay. These metrics are unmeasured. [KAN-40](../Backlog/Items.md#us08) owns the single decision for feedback and credit once a validated method exists.
