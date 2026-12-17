"""Offline isolated-sign decisions. The caller supplies one attempt, never future frames."""
import sys
from pathlib import Path
from typing import NamedTuple, Optional

import numpy as np

import completion
import recognition

sys.path.insert(0, str(Path(__file__).resolve().parents[1] / "Baseline"))
import temporal
from temporal import UNKNOWN, INSUFFICIENT
from windows import POINTS

INCOMPLETE = "incomplete"
REJECTIONS = {INSUFFICIENT, UNKNOWN, INCOMPLETE}


class Evidence(NamedTuple):
    baseline: str
    identity: str
    ending: Optional[float]
    slots: int


def array(frames):
    """Convert decoded ticks to arrays. Keep masked joints and whole-frame gaps missing."""
    result = np.full((len(frames), POINTS, 2), np.nan)
    for t, frame in enumerate(frames):
        if frame is not None:
            for i, point in enumerate(frame):
                if point is not None:
                    result[t, i] = point
    return result


def inspect(baseline, classifier, detector, frames):
    """Share the frozen v2 motion, roughness and background checks across both models."""
    raw = temporal._score(baseline["prototypes"], temporal._descriptor(frames))
    original = temporal._decide(raw, **baseline["thresholds"])
    if original in REJECTIONS:
        return Evidence(original, original, None, len(frames))

    sequence = array(frames)
    scores = recognition.score(classifier, sequence)
    if not scores:
        return Evidence(original, INSUFFICIENT, None, len(frames))
    first, second = sorted(scores, key=scores.get, reverse=True)[:2]
    label = first if scores[first] > scores[second] else UNKNOWN
    return Evidence(original, label, completion.score(detector, sequence), len(frames))


def decide(evidence, threshold, minimum_ticks=1):
    if evidence.identity in REJECTIONS:
        return evidence.identity
    if evidence.ending is None or not np.isfinite(evidence.ending):
        return INSUFFICIENT
    if evidence.slots < minimum_ticks or evidence.ending < threshold:
        return INCOMPLETE
    return evidence.identity


def predict(model, sequence):
    """Read a JSON checkpoint and a single validated sequence of 64-slot windows."""
    evidence = inspect(model["baseline"], model["classifier"], model["detector"],
                       temporal._timeline(sequence))
    return decide(evidence, model["threshold"], model["minimumTicks"])
