"""Compare isolated-sign models on the pinned KAN-101 development cohort only."""

import argparse
import os
import platform
from collections import Counter, defaultdict
from fractions import Fraction
from pathlib import Path

import numpy as np

import completion
import recognition
from decision import INCOMPLETE, REJECTIONS, array, decide, inspect
import evaluate
import temporal
from temporal import BACKGROUND, INSUFFICIENT, UNKNOWN
from train import (COHORT, SPLIT, check, digest, encode, load_rows, local, read, revision,
                   samples, save, screen, signature, verify)
from windows import SCHEMA, STEP_US, WIDTH


def variants(frames, source):
    """Paired probes. Frame order and gaps are local to the observed prefix."""
    yield "positive", frames
    stationary, shuffled = temporal._controls(frames, 101, source)
    yield "stationary", stationary
    yield "shuffled", shuffled
    for fraction, name in enumerate(("quarter", "half", "threeQuarter"), 1):
        cut = (len(frames) * fraction + 3) // 4
        # Both window predictors trim trailing padding. A real all-masked frame
        # is a tuple, so it remains present even if no joint was observed.
        prefix = frames[:cut]
        while prefix and prefix[-1] is None:
            prefix.pop()
        yield name, prefix
        if fraction == 2:
            pivot = prefix[-1] if prefix else None
            yield "heldHalf", prefix + [pivot] * (len(frames) - len(prefix))


def fit(training, baseline):
    classifier = recognition.fit(training)
    check(classifier["labels"] == baseline["labels"])
    return dict(architecture="multiscale-kernel-ridge-completion-v3", schema=SCHEMA,
                step_us=STEP_US, width=WIDTH, provisional=True, baseline=baseline,
                classifier=classifier, detector=completion.fit(training))


def score_cases(model, tuning):
    rows = defaultdict(list)
    runtime = recognition.prepare(model["classifier"])
    for row, seq in tuning:
        check(row.part == "tuning")
        frames = temporal._timeline(seq)
        cases = [(BACKGROUND, frames)] if row.label == BACKGROUND else variants(frames, row.source)
        for group, clip in cases:
            evidence = inspect(model["baseline"], runtime, model["detector"], clip)
            rows[group].append((row.label, evidence))
    return rows


def count(rows, policy):
    counts = Counter()
    for label, evidence in rows:
        prediction = policy(evidence)
        if prediction in REJECTIONS:
            counts[prediction] += 1
        else:
            counts["accepted"] += 1
            counts["target"] += prediction == label
    return dict(total=len(rows), accepted=counts["accepted"], target=counts["target"],
                wrong=counts["accepted"] - counts["target"], insufficient=counts[INSUFFICIENT],
                incomplete=counts[INCOMPLETE], unrecognized=counts[UNKNOWN])


def report(rows, policy):
    return {name: count(group, policy) for name, group in rows.items()}


def loss(metrics, cuts=("half",)):
    pos = metrics["positive"]
    # Integer tenths keep the tie-break independent of floating-point rounding.
    cost = Fraction(10 * (pos["total"] - pos["target"]) + pos["wrong"], pos["total"])
    cost += sum(Fraction(5 * metrics[k]["accepted"], len(cuts) * metrics[k]["total"]) for k in cuts)
    cost += sum(Fraction(weight * metrics[k]["accepted"], metrics[k]["total"])
                for k, weight in (("stationary", 2), ("shuffled", 3), (BACKGROUND, 5)))
    return cost / 10


def duration(evidence, ticks):
    if evidence.identity in REJECTIONS or evidence.slots >= ticks:
        return evidence.identity
    return INCOMPLETE


def select(rows, rule, grid, cuts=("half",)):
    """Use the same objective for the learned gate and the duration-only comparator."""
    required = ("positive", "stationary", "shuffled", BACKGROUND) + cuts
    check(all(rows.get(k) and any(e.baseline != INSUFFICIENT for _, e in rows[k]) for k in required))
    candidates = []
    for cutoff in grid:
        metrics = report(rows, lambda e: rule(e, cutoff))
        if metrics["positive"]["target"]:
            candidates.append((loss(metrics, cuts), -metrics["positive"]["target"],
                               metrics["half"]["accepted"], -cutoff))
    check(candidates)
    return -min(candidates)[-1]


def equal_duration(rows):
    """Compare usable full and truncated scores within the same duration in grid ticks."""
    result = {}
    for name in ("half", "threeQuarter"):
        pairs = Counter()
        for _, full in rows["positive"]:
            if full.ending is None:
                continue
            for _, cut in rows[name]:
                if cut.slots == full.slots and cut.ending is not None:
                    pairs["pairs"] += 1
                    pairs["higher"] += full.ending > cut.ending
                    pairs["tied"] += full.ending == cut.ending
        result[name] = {k: pairs[k] for k in ("pairs", "higher", "tied")}
    return result


def compare(model, rows):
    grid = [i / 100 for i in range(101)]
    threshold = select(rows, decide, grid)
    ticks = select(rows, duration, range(1, 1 + max(e.slots for _, e in rows["positive"])))
    # Exploratory follow-up. Retain both original rules and their measurements.
    # Hold the timer fixed, then balance half, late and held interruptions.
    def hybrid(e, cutoff):
        return decide(e, cutoff, ticks)

    joint = select(rows, hybrid, grid, cuts=("half", "threeQuarter", "heldHalf"))
    model.update(threshold=joint, minimumTicks=ticks)
    policies = {"baseline": lambda e: e.baseline, "identity": lambda e: e.identity,
                "duration": lambda e: duration(e, ticks), "motion": lambda e: decide(e, threshold),
                "combined": lambda e: hybrid(e, joint)}
    metrics = {name: report(rows, policy) for name, policy in policies.items()}
    per_class = {}
    for label in model["classifier"]["labels"]:
        group = [(target, e) for target, e in rows["positive"] if target == label]
        check(group)
        per_class[label] = {name: count(group, policy) for name, policy in policies.items()}
    return dict(tuning=metrics, threshold=joint, motionThreshold=threshold, durationTicks=ticks,
                perClass=per_class,
                equalDuration=equal_duration(rows))


def develop(manifest, folder, frozen):
    local(manifest.parent)
    local(folder)
    baseline, _ = evaluate.frozen(frozen)
    rows = load_rows(read(manifest, 2 << 20), COHORT)
    hashes, marker = verify(folder, rows, COHORT)
    check(marker == evaluate.FEATURES)
    groups = {"train": [], "tuning": []}
    training, tuning = [], []
    for row, seq in samples(folder, rows, hashes):
        groups[row.part].append(signature(seq))
        if row.part == "train":
            training.append((row.label, row.signer, array(temporal._timeline(seq))))
        else:
            tuning.append((row, seq))
    screening = screen(groups)
    model = fit(training, baseline)
    result = compare(model, score_cases(model, tuning))
    reference = result["tuning"]["baseline"]
    check(reference["positive"] == dict(total=128, accepted=115, target=61, wrong=54,
                                         insufficient=0, incomplete=0, unrecognized=13))
    check([reference[k]["accepted"] for k in (BACKGROUND, "stationary", "shuffled")] == [0, 0, 7])
    sources = [Path(__file__), Path(completion.__file__), Path(recognition.__file__),
               Path(__file__).with_name("decision.py"), Path(evaluate.__file__)]
    result.update(revision=revision(), sourceSHA={s.name: digest(s.read_bytes()) for s in sources},
                  baselineSHA=evaluate.MODEL, baselineSources=evaluate.CODE, schema=SCHEMA,
                  cohortSHA=COHORT, splitSHA=SPLIT, featureSHA=marker, screening=screening,
                  python=platform.python_version(), machine=platform.machine(), numpy=np.__version__,
                  provisional=True, training=len(training), tuningClips=len(tuning),
                  frames=sum(r["frames"] for r, _ in rows))
    return model, result


if __name__ == "__main__":
    class Parser(argparse.ArgumentParser):
        def error(self, message):
            super().error("Expected a manifest, sequences, frozen baseline and a new output directory.")

    parser = Parser(description=__doc__)
    for name in ("manifest", "sequences", "frozen", "output"):
        parser.add_argument(name, type=Path)
    args = parser.parse_args()
    os.umask(0o077)
    try:
        checkpoint, summary = develop(args.manifest, args.sequences, args.frozen)
        save(args.output, checkpoint, summary)
        print(encode({k: summary[k] for k in ("checkpointSHA", "tuning", "threshold", "durationTicks")}).decode())
    except (OSError, ValueError, TypeError, LookupError, ArithmeticError, np.linalg.LinAlgError):
        parser.exit(1, "Development run stopped. Verify inputs and discard incomplete output.\n")
