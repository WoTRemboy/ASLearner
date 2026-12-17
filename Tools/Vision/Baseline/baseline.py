"""Deterministic temporal classifier smoke test. No file input or model export."""

import argparse
import hashlib
import json
import math
import platform
import random
from pathlib import Path

from windows import Assignment, POINTS, HANDS, WIDTH, SCHEMA, STEP_US, motion, validate_assignments, windows

LABELS = ("synthetic-left", "synthetic-right")
SEED = 101
HIDDEN = 8
EPOCHS = 8
RATE = 0.1
INSUFFICIENT = "insufficient"
UNKNOWN = "unrecognized"


def digest(value):
    return hashlib.sha256(json.dumps(value, sort_keys=True, separators=(",", ":")).encode()).hexdigest()


def assignments():
    # Generated trajectories only. No route from a private directory to the trainer.
    rows = []
    for actor in range(6):
        part = "train" if actor < 4 else "tuning"
        for label in LABELS:
            rows.append(Assignment(digest(["trajectory-v1", actor, label]), str(actor), part, label))
    validate_assignments(rows)
    return rows


def trajectory(row, split):
    sign = -1 if row.label == LABELS[0] else 1
    actor = int(row.signer)
    samples = []
    for i in range(20 + actor):
        points = [None] * POINTS
        x = 0.5 + sign * (i - 12) * (0.018 + actor * 0.001)
        points[0] = {"x": x, "y": 0.4 + 0.01 * actor}
        points[8] = {"x": x, "y": 0.35 + 0.01 * actor}
        signals = {"points": points, "mask": [p is not None for p in points]}
        samples.append({"timeUS": i * STEP_US, "signals": signals})
    ticks = list(range(len(samples))) + [None] * (WIDTH - len(samples))
    return {"schema": SCHEMA, "provisional": True, "sourceSHA": row.source,
            "partition": row.part, "splitSHA": split,
            "timeline": {"samples": samples, "windows": [ticks]}}


class TemporalNet:
    """Shared nonlinear filter over adjacent pairs, global mean pooling and softmax."""

    def __init__(self, rng):
        self.filters = [[rng.uniform(-0.2, 0.2) for _ in range(3 * POINTS)] for _ in range(HIDDEN)]
        self.head = [[rng.uniform(-0.2, 0.2) for _ in range(HIDDEN)] for _ in LABELS]

    def forward(self, steps):
        active = [[math.tanh(sum(weights[j] * x for j, x in step)) for weights in self.filters]
                  for step in steps]
        pooled = [sum(column) / len(steps) for column in zip(*active)]
        scores = [sum(w * x for w, x in zip(weights, pooled)) for weights in self.head]
        exp = [math.exp(s - max(scores)) for s in scores]
        return active, pooled, [e / sum(exp) for e in exp]

    def update(self, steps, target):
        if not steps:
            raise ValueError("Insufficient training observation")
        active, pooled, prob = self.forward(steps)
        error = [p - (i == target) for i, p in enumerate(prob)]
        for channel, weights in enumerate(self.filters):
            gradient = sum(e * row[channel] for e, row in zip(error, self.head)) / len(steps)
            for step, activations in zip(steps, active):
                factor = RATE * gradient * (1 - activations[channel] ** 2)
                for j, x in step:
                    weights[j] -= factor * x
            for e, row in zip(error, self.head):
                row[channel] -= RATE * e * pooled[channel]

    def predict(self, window, cutoff):
        steps = motion(window)
        if not steps:
            return INSUFFICIENT
        # The two toy classes both require movement. Static poses can never match.
        if not any(x for step in steps for j, x in step if j < HANDS * 3 and j % 3 != 2):
            return UNKNOWN
        _, _, prob = self.forward(steps)
        best = max(prob)
        if best < cutoff or prob.count(best) != 1:
            return UNKNOWN
        return LABELS[prob.index(best)]


def fit(rows, split):
    if rows != [row for row in assignments() if row.part == "train"] or split != digest(assignments()):
        raise ValueError("Expected the synthetic training split")
    rng = random.Random(SEED)
    model = TemporalNet(rng)
    data = []
    for row in rows:
        for window in windows(trajectory(row, split), row, split):
            data.append((motion(window), LABELS.index(row.label)))
    for _ in range(EPOCHS):
        rng.shuffle(data)
        for steps, target in data:
            model.update(steps, target)
    return model


def tuning_cases(rows, split):
    if rows != [row for row in assignments() if row.part == "tuning"] or split != digest(assignments()):
        raise ValueError("Expected the synthetic tuning split")
    cases = []
    rng = random.Random(SEED)
    for row in rows:
        window, = windows(trajectory(row, split), row, split)
        frames = [frame for frame in window if frame is not None]
        shuffled = frames.copy()
        rng.shuffle(shuffled)
        padding = (None,) * (WIDTH - len(frames))
        cases.append((row.label, window, (frames[0],) * len(frames) + padding, tuple(shuffled) + padding))
    return cases


def evaluate(model, cases, cutoff):
    # Rejecting a positive, confusing its direction and accepting a control are distinct failures.
    summary = dict(positive=len(cases), rejected=0, confused=0, unobservable=0,
                   static_accepted=0, shuffled_accepted=0, controls_unobservable=0)
    for target, original, static, shuffled in cases:
        prediction = model.predict(original, cutoff)
        summary["rejected"] += prediction == UNKNOWN
        summary["unobservable"] += prediction == INSUFFICIENT
        summary["confused"] += prediction in LABELS and prediction != target
        for key, control in (("static_accepted", static), ("shuffled_accepted", shuffled)):
            prediction = model.predict(control, cutoff)
            summary[key] += prediction in LABELS
            summary["controls_unobservable"] += prediction == INSUFFICIENT
    return summary


def calibrate(model, cases):
    if not cases:
        raise ValueError("No tuning cases")
    candidates = []
    for hundredths in range(50, 101, 5):
        cutoff = hundredths / 100
        result = evaluate(model, cases, cutoff)
        if result["controls_unobservable"]:
            raise ValueError("Unobservable tuning control")
        missed = result["rejected"] + result["unobservable"] + result["confused"]
        false_accepts = result["static_accepted"] + result["shuffled_accepted"]
        # Equal total weight for positives and the two controls. Break ties towards abstention.
        candidates.append((2 * missed + false_accepts, -cutoff, result))
    _, negative_cutoff, summary = min(candidates)
    return -negative_cutoff, summary


def run():
    rows = assignments()
    split = digest(rows)
    training = [r for r in rows if r.part == "train"]
    tuning = [r for r in rows if r.part == "tuning"]
    model = fit(training, split)
    cutoff, results = calibrate(model, tuning_cases(tuning, split))
    code = {name: hashlib.sha256(Path(__file__).with_name(name).read_bytes()).hexdigest()
            for name in ("windows.py", "baseline.py")}
    return {
        "dataset": "synthetic-trajectory-v1", "schema": SCHEMA, "split_sha256": split,
        "code_sha256": digest(code), "parameters_sha256": digest([model.filters, model.head]),
        "runtime": [platform.python_version(), platform.system(), platform.machine()],
        "training": {"seed": SEED, "labels": LABELS, "examples": len(training), "epochs": EPOCHS,
                     "augmentation": "none", "optimizer": "SGD", "learning_rate": RATE,
                     "architecture": f"adjacent delta and visibility / tanh {HIDDEN} / mean / softmax"},
        "tuning": {"cutoff": cutoff, "each_control_count": len(tuning), **results},
        "unsupported": "All real signs. No RSL accuracy, deployment or device claim.",
    }


if __name__ == "__main__":
    argparse.ArgumentParser(description=__doc__).parse_args()
    print(json.dumps(run(), indent=2, sort_keys=True))
