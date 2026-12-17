"""Paired development study of isolated motion endings. Keep v3 identity and timing fixed."""
import argparse
import json
import os
import platform
from collections import defaultdict
from pathlib import Path

import numpy as np

import completion
import decision
import endpoint
import evaluate
import experiment
import recognition
import temporal
import windows
import train
from decision import REJECTIONS, array, decide
from temporal import BACKGROUND
from train import (COHORT, SPLIT, check, digest, encode, load_rows, local, read, revision,
                   samples, save, screen, signature, unique, verify)

REFERENCE = "1a75195bd9d27cdb201dea9ef342e917d3d535e8db35c53c627d6b6d14c2cdf9"
CUTS = ("half", "threeQuarter", "heldHalf")
PAUSE = 8


def frozen(folder):
    """The checkpoint pins the complete v2 admission rule, v3 identity and original gate."""
    local(folder)
    raw = read(folder / "checkpoint.json", 16 << 20)
    check(digest(raw) == REFERENCE)
    report = read(folder / "report.json", 2 << 20)
    check(read(folder / "COMPLETE", 64) == digest(report).encode())
    evidence = json.loads(report, object_pairs_hook=unique)
    check(evidence["checkpointSHA"] == REFERENCE and evidence["featureSHA"] == evaluate.FEATURES)
    check(evidence["cohortSHA"] == COHORT and evidence["splitSHA"] == SPLIT)
    for module in (decision, experiment, recognition, completion, evaluate, temporal, windows, train):
        path = Path(module.__file__)
        expected = evidence["sourceSHA"] if module not in (temporal, windows, train) else evidence["baselineSources"]
        check(digest(path.read_bytes()) == expected[path.name])
    return json.loads(raw, object_pairs_hook=unique), evidence["tuning"]["combined"]


def training_set(manifest, folder):
    local(manifest.parent)
    local(folder)
    rows = load_rows(read(manifest, 2 << 20), COHORT)
    hashes, marker = verify(folder, rows, COHORT)
    check(marker == evaluate.FEATURES)
    groups = {"train": [], "tuning": []}
    training, tuning = [], []
    for row, seq in samples(folder, rows, hashes):
        groups[row.part].append(signature(seq))
        if row.part == "train":
            if row.label != BACKGROUND:
                training.append((row.label, row.signer, array(temporal._timeline(seq))))
        else:
            check(row.part == "tuning")
            tuning.append((row, temporal._timeline(seq)))
    check(len(training) == 737 and len(tuning) == 178)
    return training, tuning, screen(groups)


def observe(reference, detector, frames):
    """Only the completion score changes. Reuse the identity and its quality checks."""
    old = decision.inspect(reference["baseline"], reference["classifier"], reference["detector"], frames)
    if old.identity in REJECTIONS:
        return old, old
    score = endpoint.score(detector, array(frames))
    check((score is None) == (old.ending is None))
    check(score is None or 0. <= score <= 1.)
    return old, old._replace(ending=score)


def guarded(pair, threshold, floor, previous, ticks):
    """A resumption can relax only the completion cutoff, never identity or support."""
    old, current, restarted = pair
    confirmed = restarted and decide(old, previous, ticks) not in REJECTIONS
    return decide(current, floor if confirmed else threshold, ticks)


def evidence(reference, detector, frames):
    old, current = observe(reference, detector, frames)
    return old, current, current.ending is not None and endpoint.resumed(array(frames))


def predict(reference, candidate, sequence):
    """Pass the verified frozen reference and a single attempt through the replacement gate."""
    check(candidate["referenceSHA"] == REFERENCE)
    pair = evidence(reference, candidate["detector"], temporal._timeline(sequence))
    return guarded(pair, candidate["threshold"], candidate["resumeFloor"],
                   reference["threshold"], reference["minimumTicks"])


def probes(frames):
    """Exploratory controls excluded from the initial threshold grid."""
    late = frames[:(7 * len(frames) + 7) // 8]
    while late and late[-1] is None:
        late.pop()
    yield "sevenEighths", late
    cut = (len(frames) + 1) // 2
    # A missing midpoint provides no pose to repeat. Retain missing observations.
    pivot = frames[cut - 1] if frames[cut - 1] is not None else (None,) * decision.POINTS
    pause = frames[:cut]
    for i in range(1, PAUSE + 1):
        pause = pause + [pivot]
        yield "pause" + str(i), pause
    yield "resumed", pause + frames[cut:]
    first = (len(frames) + 2) // 3
    end = (3 * len(frames) + 3) // 4
    shortened = frames[:first] + [frames[first - 1]] * 6 + frames[first:end]
    while shortened and shortened[-1] is None:
        shortened.pop()
    yield "pausedCut", shortened


def observable(frames):
    """The inserted midpoint has hand evidence and the suffix has fresh adjacent travel."""
    seq = array(frames)
    pivot = (len(seq) - 1) // 2
    valid = np.isfinite(seq[pivot, :42]).all(axis=-1)
    travel = np.linalg.norm(np.diff(seq[pivot:, :42], axis=0), axis=-1)
    return bool(valid.any() and (travel > 1e-6).any() and completion._features(seq) is not None)


def score(reference, detector, tuning, diagnostics=False, pairs=None):
    old, new = defaultdict(list), defaultdict(list)
    for row, frames in tuning:
        check(row.part == "tuning")
        if row.label == BACKGROUND:
            cases = [] if diagnostics else [(BACKGROUND, frames)]
        else:
            cases = probes(frames) if diagnostics else experiment.variants(frames, row.source)
        for key, clip in cases:
            a, b, restarted = evidence(reference, detector, clip)
            if pairs is not None:
                pairs[key].append((row.label, (a, b, restarted)))
            old[key].append((row.label, a))
            new[key].append((row.label, b))
    return old, new


def within_limits(results):
    p = results["positive"]
    ceilings = {"quarter": 0, "half": 4, "threeQuarter": 31, "heldHalf": 8,
                "stationary": 0, "shuffled": 1, BACKGROUND: 0}
    return (p["target"] >= 67 and p["wrong"] <= 19 and results["threeQuarter"]["target"] <= 23
            and all(results[name]["accepted"] <= limit for name, limit in ceilings.items()))


def select(rows, ticks):
    """Prefer a feasible threshold. A failed comparison remains a research result."""
    groups = ("positive", "stationary", "shuffled", BACKGROUND, "quarter", *CUTS)
    calibration = {k: rows[k] for k in groups}
    check(all(cases for cases in calibration.values()))
    options = []
    for percent in range(5, 100, 5):
        metrics = experiment.report(calibration, lambda e: decide(e, percent / 100, ticks))
        if metrics["positive"]["target"]:
            options.append((not within_limits(metrics), experiment.loss(metrics, CUTS),
                            -metrics["positive"]["target"], metrics["half"]["accepted"], -percent))
    check(options)
    return -min(options)[-1] / 100


def events(rows, policy):
    """A source contributes at most one event during the midpoint and eight pause ticks."""
    groups = [rows["half"]] + [rows["pause" + str(i)] for i in range(1, PAUSE + 1)]
    labels = [label for label, _ in rows["positive"]]
    check(all([label for label, _ in group] == labels for group in groups + [rows["resumed"]]))
    early = [any(policy(e) not in REJECTIONS for _, e in group) for group in zip(*groups)]
    after = [policy(e) == label for label, e in rows["resumed"]]
    return dict(premature=early, clearThenMatch=[hit and not stop for hit, stop in zip(after, early)])


def changes(before, after):
    check(len(before) == len(after))
    return dict(gained=sum(b and not a for a, b in zip(before, after)),
                lost=sum(a and not b for a, b in zip(before, after)))


def summarize(rows, policy, observable_sources):
    summary = experiment.report(rows, policy)
    flags = events(rows, policy)
    check(len(flags["premature"]) == len(observable_sources))
    summary["pause"] = dict(total=len(observable_sources), **{k: sum(v) for k, v in flags.items()})
    summary["observablePause"] = dict(total=sum(observable_sources), **{
        k: sum(event and allowed for event, allowed in zip(v, observable_sources)) for k, v in flags.items()})
    summary["fullToResumed"] = changes(*(
        [policy(e) == label for label, e in rows[k]] for k in ("positive", "resumed")))
    return summary


def paired(old, new, original, replacement):
    delta = {}
    for group in ("positive", "half", "threeQuarter", "heldHalf", "sevenEighths", "resumed", "pausedCut"):
        def hits(rows, policy):
            if group in ("positive", "resumed"):
                return [policy(e) == label for label, e in rows[group]]
            return [policy(e) not in REJECTIONS for _, e in rows[group]]

        check([k for k, _ in old[group]] == [k for k, _ in new[group]])
        delta[group] = changes(hits(old, original), hits(new, replacement))
    before, after = events(old, original), events(new, replacement)
    for key in before:
        delta[key] = changes(before[key], after[key])
    return delta


def stable(labels):
    """Require three consecutive predictions of the same ID for a diagnostic control."""
    if len(labels) < 3 or labels[-1] in REJECTIONS:
        return None
    return labels[-1] if labels[-1] == labels[-2] == labels[-3] else None


def scan_restart(reference, detector, tuning, original, replacement, supported):
    """Count sources emitting an ID at any observed tick after the pause through 75%."""
    flags = {"original": [], "plain": [], "candidate": [], "stable": []}
    endings = {"positive": [], "resumed": []}
    observations = 0
    for row, frames in tuning:
        check(row.part == "tuning")
        if row.label == BACKGROUND:
            continue
        middle = (len(frames) + 1) // 2
        end = (3 * len(frames) + 3) // 4
        # The inserted pose depends only on the midpoint. No suffix is sent to a predictor.
        clips = dict(probes(frames))
        paused = clips["pause" + str(PAUSE)]
        labels = []
        emitted = {key: False for key in flags}
        for stop in range(middle + 1, end + 1):
            if frames[stop - 1] is None:
                labels.clear()
                continue
            sample = paused + frames[middle:stop]
            pair = evidence(reference, detector, sample)
            observations += 1
            emitted["original"] |= original(pair[0]) not in REJECTIONS
            emitted["plain"] |= replacement(pair[1]) not in REJECTIONS
            labels.append(supported(pair))
            emitted["candidate"] |= labels[-1] not in REJECTIONS
            emitted["stable"] |= stable(labels) is not None
        for name in flags:
            flags[name].append(emitted[name])
        for key, clip in (("positive", frames), ("resumed", clips["resumed"])):
            last = [supported(evidence(reference, detector, clip[:n])) if clip[n - 1] is not None else None
                    for n in range(max(1, len(clip) - 2), len(clip) + 1)]
            endings[key].append((row.label, stable(last)))

    def final_counts(cases):
        return dict(target=sum(label == choice for label, choice in cases),
                    wrong=sum(choice is not None and label != choice for label, choice in cases))

    return dict(total=len(flags["candidate"]), observations=observations,
                stableEnds={k: final_counts(v) for k, v in endings.items()},
                changes=changes(flags["original"], flags["candidate"]),
                **{name: sum(values) for name, values in flags.items()})


def run(manifest, folder, previous, augment=False):
    reference, expected = frozen(previous)
    ticks = reference["minimumTicks"]
    reference["classifier"] = recognition.prepare(reference["classifier"])
    training, tuning, screening = training_set(manifest, folder)
    detector = endpoint.fit(training, augment=augment)
    pairs = defaultdict(list)
    old, new = score(reference, detector, tuning, pairs=pairs)

    def original(e):
        return decide(e, reference["threshold"], ticks)

    check(experiment.report(old, original) == expected)
    threshold = .55 if augment else select(new, ticks)
    check(threshold == .55)
    floor = .45
    eligible = [observable(frames) for row, frames in tuning if row.label != BACKGROUND]

    def replacement(e):
        return decide(e, threshold, ticks)

    def supported(pair):
        return guarded(pair, threshold, floor, reference["threshold"], ticks)

    extra_old, extra_new = score(reference, detector, tuning, diagnostics=True, pairs=pairs)
    old.update(extra_old)
    new.update(extra_new)
    v3 = summarize(old, original, eligible)
    plain = summarize(new, replacement, eligible)
    v4 = summarize(pairs, supported, eligible)
    # Exploratory safeguards. These probes were seen during design.
    diagnostic = (v4["pause"]["premature"] <= v3["pause"]["premature"]
                  and v4["pause"]["clearThenMatch"] >= v3["pause"]["clearThenMatch"]
                  and v4["resumed"]["target"] >= v3["resumed"]["target"]
                  and v4["resumed"]["wrong"] <= v3["resumed"]["wrong"]
                  and v4["pausedCut"]["accepted"] < v3["pausedCut"]["accepted"]
                  and v4["sevenEighths"]["accepted"] <= v3["sevenEighths"]["accepted"])
    model = dict(architecture="isolated-endpoint-v4", augmented=augment, detector=detector, threshold=threshold,
                 resumeFloor=floor, referenceSHA=REFERENCE, provisional=True)
    # Include the fallback ablations so gains can be compared with interrupted attempts.
    controls = {}
    for lower in (0., .275, floor, threshold):
        def rule(e):
            return guarded(e, threshold, lower, reference["threshold"], ticks)
        controls[str(lower)] = {name: experiment.count(pairs[name], rule) for name in ("resumed", "pausedCut")}
    scan = scan_restart(reference, detector, tuning, original, replacement, supported)
    report = dict(restartScan=scan, augmented=augment, original=v3, plain=plain, candidate=v4, threshold=threshold,
                  primaryPassed=within_limits(v4), diagnosticPassed=diagnostic, resumeFloors=controls,
                  changes=paired(old, pairs, original, supported), plainChanges=paired(old, new, original, replacement),
                  equalDuration=[experiment.equal_duration(rows) for rows in (old, new)],
                  referenceSHA=REFERENCE, splitSHA=SPLIT, cohortSHA=COHORT, featureSHA=evaluate.FEATURES,
                  screening=screening, provisional=True, revision=revision(), machine=platform.machine(),
                  sourceSHA={p.name: digest(p.read_bytes()) for p in (Path(__file__), Path(endpoint.__file__))},
                  python=platform.python_version(), numpy=np.__version__)
    return model, report


if __name__ == "__main__":
    class Parser(argparse.ArgumentParser):
        def error(self, message):
            super().error("Expected a manifest, sequences, v3 reference and new output directory.")

    parser = Parser(description=__doc__)
    for key in ("manifest", "sequences", "reference", "output"):
        parser.add_argument(key, type=Path)
    parser.add_argument("--pause-augmentation", action="store_true")
    args = parser.parse_args()
    os.umask(0o077)
    try:
        candidate, report = run(args.manifest, args.sequences, args.reference, args.pause_augmentation)
        save(args.output, candidate, report)
        print(encode({k: report[k] for k in ("threshold", "primaryPassed", "diagnosticPassed",
                                              "checkpointSHA")}).decode())
    except (OSError, ValueError, TypeError, LookupError, ArithmeticError):
        parser.exit(1, "Study stopped. Verify private inputs and discard incomplete output.\n")
