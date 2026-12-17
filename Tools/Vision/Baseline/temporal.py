"""Private KAN-101 experiment. Labels index source classes, never assessed RSL."""
import hashlib
import json
import math
import random
from collections import Counter, defaultdict
from heapq import nsmallest
from statistics import median

from windows import HANDS, POINTS, WIDTH, SCHEMA, STEP_US, validate_assignments

UNKNOWN = "unrecognized"
INSUFFICIENT = "insufficient"
BACKGROUND = "no_event"
BINS = 6
TIPS = (4, 8, 12, 16, 20)
MIN_RUN = 8


def _distance(p, q):
    return math.hypot(p[0] - q[0], p[1] - q[1])


def _clip(x):
    return max(-2.0, min(2.0, x))


def _timeline(sequence):
    frames = []
    for window in sequence:
        if len(window) != WIDTH:
            raise ValueError("Unexpected window width")
        for frm in window:
            if frm is not None and len(frm) != POINTS:
                raise ValueError("Unexpected point count")
            frames.append(frm)
    while frames and frames[-1] is None:
        frames.pop()
    return frames


def _anchor(frames):
    # Shoulders are slots 44 and 47 in slovo-vision-2d-v1.
    pairs = [(f[44], f[47]) for f in frames if f is not None and
             f[44] is not None and f[47] is not None and _distance(f[44], f[47]) >= .05]
    if not pairs:
        return (.5, .5), .4
    mid = tuple(median((a[i] + b[i]) / 2 for a, b in pairs) for i in (0, 1))
    return mid, median(_distance(a, b) for a, b in pairs)


def _descriptor(frames):
    """One descriptor per clip. Preserve missing slots, never bridge them for motion."""
    center, scale = _anchor(frames)
    # A block contains visibility, position, shape relative to the wrist,
    # and signed motion in a fixed temporal bin for one anatomical hand.
    blocks = [[] for _ in range(2 * BINS)]
    lengths = [0] * len(blocks)
    run = [0] * HANDS
    longest = 0
    travel = transitions = 0
    extent = 0.0
    previous = None
    ranges = [[] for _ in range(HANDS)]
    for t, frame in enumerate(frames):
        slot = 2 * (t * BINS // len(frames))
        for side, offset in enumerate((0, 21)):
            idx = slot + side
            lengths[idx] += 1
            if frame is None:
                continue
            pts = frame[offset:offset + 21]
            wrist = pts[0]
            if wrist is None:
                continue
            palm = [_distance(wrist, pts[j]) for j in (5, 9, 13, 17) if pts[j] is not None]
            unit = max(.045 * scale, median(palm)) if palm else .2 * scale
            shape = []
            for j in TIPS:
                tip = pts[j]
                shape.extend([None, None] if tip is None else
                             [_clip((tip[d] - wrist[d]) / unit) for d in (0, 1)])
            old = previous[offset] if previous is not None else None
            delta = ([None, None] if old is None else
                     [_clip(8 * (wrist[d] - old[d]) / scale) for d in (0, 1)])
            blocks[idx].append([_clip((wrist[d] - center[d]) / scale) for d in (0, 1)]
                               + shape + delta)
        for j in range(HANDS):
            p = frame[j] if frame is not None else None
            q = previous[j] if previous is not None else None
            if p is not None:
                ranges[j].append(p)
            if p is None or q is None:
                run[j] = 0
            else:
                run[j] += 1
                longest = max(longest, run[j])
                travel += _distance(p, q)
                transitions += 1
        previous = frame
    if longest < MIN_RUN or not any(blocks):
        return None
    for points in ranges:
        if len(points) > 1:
            x, y = zip(*points)
            extent = max(extent, math.hypot(max(x) - min(x), max(y) - min(y)))
    roughness = travel / transitions / max(extent, 1e-9)
    vector = []
    for block, length in zip(blocks, lengths):
        vector.append(len(block) / max(length, 1))
        vector.extend(_mean(block) if block else [None] * 14)
    return vector, extent / scale, roughness


def _mean(vectors):
    result = []
    for column in zip(*vectors):
        visible = [x for x in column if x is not None]
        result.append(sum(visible) / len(visible) if visible else None)
    return result


# Penalise visibility disagreement, then compare only jointly observed values.
WEIGHTS = (.45, 1., 1.) + (.085,) * 10 + (.45, .45)


def _cost(vector, prototype):
    score = total = 0.
    for i, (a, b) in enumerate(zip(vector, prototype)):
        if a is not None and b is not None:
            w = WEIGHTS[i % len(WEIGHTS)]
            score += w * (a - b) ** 2
            total += w
    return score / total


def _score(prototypes, desc):
    if desc is None:
        return None
    vec, extent, roughness = desc
    # A position jump across a gap is not an observed transition.
    if extent <= 1e-6 or roughness == 0:
        return (UNKNOWN, 0., roughness, 0.)
    # Rank a class by its closest signer plus the overall signer-balanced mean.
    # A local match can survive style variation within the same source label.
    ranked = []
    background = float("inf")
    for label, model in prototypes.items():
        global_cost = _cost(vec, model["mean"])
        local_costs = [_cost(vec, signer) for signer in model["styles"]]
        nearest = nsmallest(2, local_costs)
        if label == BACKGROUND:
            background = nearest[0]
        else:
            score = .30 * global_cost + .50 * nearest[0] + .20 * sum(nearest) / len(nearest)
            ranked.append((score, label))
    (cost, label), (other, _) = nsmallest(2, ranked)
    margin = (other - cost) / max(other, 1e-9)
    return label, margin, roughness, background / max(cost, 1e-9)


def _decide(score, minimum_margin, maximum_roughness, background_ratio):
    if score is None:
        return INSUFFICIENT
    label, margin, roughness, ratio = score
    if margin <= minimum_margin or roughness > maximum_roughness or ratio < background_ratio:
        return UNKNOWN
    return label


def predict(checkpoint, sequence):
    score = _score(checkpoint["prototypes"], _descriptor(_timeline(sequence)))
    return _decide(score, **checkpoint["thresholds"])


def _controls(frames, seed, source):
    # Shuffle only observed frames, keeping gaps and padding positions fixed.
    observed = [f for f in frames if f is not None]
    if not observed:
        return frames, frames
    pivot = max(observed, key=lambda f: sum(p is not None for p in f[:HANDS]))
    stationary = [pivot if f is not None else None for f in frames]
    random.Random(str(seed) + ":" + source).shuffle(observed)
    order = iter(observed)
    return stationary, [next(order) if f is not None else None for f in frames]


def _counts(samples, thresholds):
    counts = Counter()
    for label, score in samples:
        pred = _decide(score, **thresholds)
        if pred == INSUFFICIENT:
            counts["insufficient"] += 1
        elif pred == UNKNOWN:
            counts["unrecognized"] += 1
        elif pred == label:
            counts["correct"] += 1
        else:
            counts["other"] += 1
    return dict(total=len(samples), **{k: counts[k] for k in
                                      ("correct", "insufficient", "unrecognized", "other")})


def _metric(rows, thresholds):
    positive = _counts(rows["positive"], thresholds)
    loss = 1 - (positive["correct"] - .10 * positive["other"]) / positive["total"]
    controls = [_counts(rows[key], thresholds) for key in ("stationary", "shuffled", BACKGROUND)]
    return loss + sum(w * c["other"] / c["total"] for w, c in zip((.2, .3, .5), controls))


def train(samples, seed=101):
    """Fit on training clips only, select a global abstention rule on tuning clips only."""
    assignments = []
    train_bins = defaultdict(lambda: defaultdict(list))
    counts = defaultdict(Counter)
    seen = defaultdict(lambda: defaultdict(set))
    tuning = defaultdict(list)
    for row, sequence in samples:
        validate_assignments([row])
        if row.label in (INSUFFICIENT, UNKNOWN):
            raise ValueError("Reserved output label")
        assignments.append(row)
        seen[row.label][row.part].add(row.signer)
        counts[row.label][row.part] += 1
        frames = _timeline(sequence)
        if row.part == "train":
            desc = _descriptor(frames)
            if desc is not None:
                train_bins[row.label][row.signer].append(desc[0])
        elif row.label == BACKGROUND:
            tuning[BACKGROUND].append((row.label, _descriptor(frames)))
        else:
            tuning["positive"].append((row.label, _descriptor(frames)))
            for key, control in zip(("stationary", "shuffled"), _controls(frames, seed, row.source)):
                tuning[key].append((row.label, _descriptor(control)))
    validate_assignments(assignments)
    if len(train_bins) < 3 or BACKGROUND not in train_bins or not tuning["positive"] or not tuning[BACKGROUND]:
        raise ValueError("Need two training signs, training background, tuning positives and tuning background")
    # One equally weighted prototype per signer, no clip IDs or signer IDs.
    prototypes = {}
    for label, block in sorted(train_bins.items()):
        styles = [_mean(block[g]) for g in sorted(block)]
        prototypes[label] = dict(mean=_mean(styles), styles=styles)
    scored = {k: [(label if k == "positive" else None, _score(prototypes, d)) for label, d in cases]
              for k, cases in tuning.items()}
    if any(not any(score is not None for _, score in values) for values in scored.values()):
        raise ValueError("Missing observable calibration population")

    def objective(t):
        return (_metric(scored, t), -t["background_ratio"], -t["minimum_margin"], t["maximum_roughness"])

    thresholds = min((dict(minimum_margin=m, maximum_roughness=r, background_ratio=b)
                      for m in (0., .025, .05, .1, .15, .2, .3, .4, .6, 1.)
                      for r in (.04, .06, .08, .1, .15, .2, .4, 2.)
                      for b in (0., .35, .5, .65, .8, 1., 1.25, 1.5)), key=objective)
    checkpoint = dict(architecture="ordered-hand-signer-prototypes-background-v2", schema=SCHEMA,
                      seed=seed, bins=BINS, step_us=STEP_US, window=WIDTH, min_run=MIN_RUN,
                      labels=sorted(set(prototypes) - {BACKGROUND}), thresholds=thresholds, prototypes=prototypes)
    metrics = {k: _counts(cases, thresholds) for k, cases in scored.items()}
    for k, result in metrics.items():
        result["confused" if k == "positive" else "accepted"] = result.pop("other")
    per_class = {}
    confusion = defaultdict(Counter)
    for label, score in scored["positive"]:
        pred = _decide(score, **thresholds)
        if pred in prototypes and pred != label:
            confusion[label][pred] += 1
    for label in sorted(set(counts) - {BACKGROUND}):
        result = _counts([(k, s) for k, s in scored["positive"] if k == label], thresholds)
        result["confused"] = result.pop("other")
        per_class[label] = dict(train=counts[label]["train"], train_signers=len(seen[label]["train"]),
                                usable_train_signers=len(train_bins.get(label, {})),
                                usable_train=sum(map(len, train_bins.get(label, {}).values())),
                                tuning_signers=len(seen[label]["tuning"]), tuning=result)
    report = {k: v for k, v in checkpoint.items() if k != "prototypes"}
    payload = json.dumps(checkpoint, sort_keys=True, separators=(",", ":"), allow_nan=False)
    report.update(checkpoint_sha256=hashlib.sha256(payload.encode()).hexdigest(),
                  per_class=per_class, tuning=metrics, confusion={k: dict(v) for k, v in confusion.items()},
                  control_counts=dict(counts[BACKGROUND]),
                  no_tuning_hits=sorted(k for k, v in per_class.items() if not v["tuning"]["correct"]),
                  unsupported=sorted(k for k, v in per_class.items()
                                     if not v["usable_train"] or not v["tuning"]["total"]),
                  scope="Provisional tuning only. No test estimate, RSL validation or release grading.")
    return checkpoint, report
