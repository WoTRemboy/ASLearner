"""Validate a KAN-100 JSON object against an independently supplied source assignment."""

import math
import re
from typing import NamedTuple

SCHEMA = "slovo-vision-2d-v1"
STEP_US = 40_000
WIDTH = 64
POINTS = 59
HANDS = 42


class Assignment(NamedTuple):
    source: str
    signer: str
    part: str
    label: str


def require(condition):
    if not condition:
        raise ValueError("Invalid sequence, assignment or split")


def validate_assignments(rows):
    sources = set()
    owners = {}
    for source, signer, part, label in rows:
        require(all(isinstance(value, str) for value in (source, signer, part, label)))
        require(part in ("train", "tuning") and signer.strip() == signer and signer and label)
        require(re.fullmatch("[0-9a-f]{64}", source) and source not in sources)
        require(owners.setdefault(signer, part) == part)
        sources.add(source)


def frame(signals):
    points, mask = signals["points"], signals["mask"]
    require(isinstance(points, list) and isinstance(mask, list) and len(points) == len(mask) == POINTS)
    result = []
    for visible, point in zip(mask, points):
        require(visible is (point is not None))
        if visible:
            xy = point["x"], point["y"]
            require(all(type(c) in (int, float) and 0 <= c <= 1 and math.isfinite(c) for c in xy))
            result.append(xy)
        else:
            result.append(None)
    return tuple(result)


def windows(record, assignment, split_sha):
    """Reconstruct the exact nearest-tick index before yielding immutable windows."""
    try:
        return _decode(record, assignment, split_sha)
    except (KeyError, TypeError, IndexError) as exc:
        raise ValueError("Malformed sequence") from exc


def _decode(record, assignment, split_sha):
    require(record["schema"] == SCHEMA and record["provisional"] is True)
    require(re.fullmatch("[0-9a-f]{64}", split_sha) and record["splitSHA"] == split_sha)
    require(record["partition"] == assignment.part and record["sourceSHA"] == assignment.source)
    validate_assignments([assignment])
    samples = record["timeline"]["samples"]
    indices = record["timeline"]["windows"]
    require(isinstance(samples, list) and samples and isinstance(indices, list))
    frames, expected = [], []
    previous = -1
    for i, sample in enumerate(samples):
        time = sample["timeUS"]
        require(type(time) is int and previous < time < 60_000_000 and (i or time == 0))
        previous = time
        frames.append(frame(sample["signals"]))
        tick = (time + STEP_US // 2) // STEP_US
        block, slot = divmod(tick, WIDTH)
        while len(expected) <= block:
            expected.append([None] * WIDTH)
        old = expected[block][slot]
        target = tick * STEP_US
        if old is None or abs(time - target) < abs(samples[old]["timeUS"] - target):
            expected[block][slot] = i
    require(indices == expected and all(i is None or type(i) is int for row in indices for i in row))
    return [tuple(frames[i] if i is not None else None for i in row) for row in expected]


def motion(window):
    """Sparse adjacent differences. An absent marker contributes neither motion nor visibility."""
    require(len(window) == WIDTH)
    features = []
    runs = [0] * HANDS
    longest = 0
    for before, after in zip(window, window[1:]):
        if before is None or after is None:
            runs = [0] * HANDS
            continue
        step = []
        for j, (a, b) in enumerate(zip(before, after)):
            seen = a is not None and b is not None
            if j < HANDS:
                runs[j] = runs[j] + 1 if seen else 0
                longest = max(longest, runs[j])
            if seen:
                step.extend([(3*j, 40 * (b[0] - a[0])), (3*j+1, 40 * (b[1] - a[1])), (3*j+2, 1)])
        if step:
            features.append(step)
    return features if longest >= 8 else []
