"""Offline full-take vs prefix proxy. No future observations or class inputs."""
import numpy as np

import completion


def _activity(points):
    """Track the fastest observable joint in a group on the original tick grid."""
    velocity = np.diff(points, axis=0)
    speed = np.linalg.norm(velocity, axis=-1)
    valid = np.isfinite(speed)
    steps = np.flatnonzero(valid.any(axis=1))
    if not len(steps) or steps[-1] != len(speed) - 1:
        return [-1.] * 7
    index = np.where(valid, speed, -1.).argmax(axis=1)[steps]
    v = np.minimum(speed[steps, index], .5)
    peak = max(.01, np.quantile(v, .9))
    # Compare observed transitions in fixed grid intervals. Short quiet tails
    # and prolonged stops have different profiles even at the same final speed.
    last = steps > len(speed) - 4
    tail = steps >= len(speed) - 8
    recent = v[last].mean()
    return [np.log1p(50 * recent), v[-1] / peak, recent / peak,
            v[tail].mean() / peak, (recent - v[tail].mean()) / peak,
            np.mean(v[tail] < .002), np.mean(v[tail] > peak * .5)]


def _return(points):
    """Compare poses of each tracked joint to itself, never infer travel over a gap."""
    present = np.isfinite(points[-2:]).all(axis=(0, 2))
    if not present.any():
        return [-1.] * 6
    path = points[:, present]
    first = path[np.isfinite(path[..., 0]).argmax(axis=0), np.arange(path.shape[1])]
    separation = np.linalg.norm(path - first, axis=-1)
    excursion = np.nanmax(separation, axis=0)
    y = path[..., 1]
    fall = y[-1] - np.nanmin(y, axis=0)
    rise = np.nanmax(y, axis=0) - y[-1]
    return [np.max(separation[-1]), np.max(excursion),
            np.max(separation[-1] / np.maximum(.12, excursion)),
            np.min(y[-1]), np.max(fall), np.max(rise)]


def _features(seq):
    base = completion._features(seq)
    if base is None:
        return None
    left, right = seq[:, 44], seq[:, 47]
    width = np.linalg.norm(left - right, axis=1)
    ok = np.isfinite(width) & (width >= .05)
    centre = np.median((left[ok] + right[ok]) / 2, axis=0) if ok.any() else .5
    scale = np.median(width[ok]) if ok.any() else .4
    body = (seq - centre) / scale
    # The body and hand detectors have independent trajectories. For fingers,
    # isolate articulation by subtracting the same finger's base at each tick.
    wrist = body[:, [0, 21]]
    arm = body[:, [46, 49]]
    elbow = body[:, [45, 48]]
    hand = body[:, :42].reshape(len(seq), 2, 21, 2)
    fingers = (hand[:, :, 4::4] - hand[:, :, 1::4]).reshape(len(seq), 10, 2)
    return np.concatenate([base, _activity(wrist), _activity(arm), _activity(elbow),
                           _activity(fingers), _return(wrist), _return(arm), _return(elbow)])


def _boost(x, target, weight):
    """Deterministic Newton boosting with shared training quantiles for split search."""
    n, columns = x.shape
    bins = 32
    cuts = np.quantile(x, np.arange(bins) / bins, axis=0, method="lower").T
    # Cell (j, k) holds observations in column j that first satisfy cut k.
    # The extra bin contains values above the last candidate threshold.
    cells = np.column_stack([np.searchsorted(cuts[j], x[:, j]) + j * (bins + 1)
                             for j in range(columns)])
    minimum = min(20, max(1, n // 120))
    logits = np.zeros(n)
    trees = []

    def node(rows, depth):
        g, h = gradient[rows], curvature[rows]
        total_g, total_h = g.sum(), h.sum()
        if depth and len(rows) >= 2 * minimum:
            subset = cells[rows].ravel()

            def cumulative(weights=None):
                totals = np.bincount(subset, weights, minlength=columns * (bins + 1))
                return totals.reshape(columns, bins + 1)[:, :-1].cumsum(axis=1)

            count = cumulative()
            gl = cumulative(np.repeat(g, columns))
            hl = cumulative(np.repeat(h, columns))
            gain = (gl ** 2 / (hl + 1.) + (total_g - gl) ** 2 / (total_h - hl + 1.)
                    - total_g ** 2 / (total_h + 1.))
            gain[(count < minimum) | (len(rows) - count < minimum)] = -np.inf
            j, k = np.unravel_index(gain.argmax(), gain.shape)
            if gain[j, k] > 1e-8:
                cutoff = float(cuts[j, k])
                left = x[rows, j] <= cutoff
                return [int(j), cutoff, node(rows[left], depth - 1), node(rows[~left], depth - 1)]
        update = .10 * total_g / (total_h + 1.)
        logits[rows] += update
        return float(update)

    for _ in range(64):
        probability = completion._sigmoid(logits)
        gradient = weight * (target - probability)
        curvature = weight * probability * (1. - probability)
        trees.append(node(np.arange(n), 3))
    return trees


def _paused_pair(seq):
    """Insert a short pause into a full take and its incomplete counterpart."""
    pivot = (len(seq) + 2) // 3
    stop = (3 * len(seq) + 3) // 4
    if not np.isfinite(seq[pivot - 1, :42]).all(axis=-1).any():
        return None
    travel = np.linalg.norm(np.diff(seq[pivot - 1:stop, :42], axis=0), axis=-1)
    if not (travel > 1e-6).any():
        return None
    pause = np.repeat(seq[pivot - 1:pivot], 6, axis=0)
    resumed = np.concatenate((seq[:pivot], pause, seq[pivot:]))
    positive, negative = _features(resumed), _features(resumed[:stop + 6])
    if positive is None or negative is None:
        return None
    return positive, negative


def fit(training, augment=False):
    """Balance each positive take against its observable synthetic controls."""
    rows, target, weight = [], [], []
    for label, _, seq in training:
        if label == "no_event":
            continue
        full = _features(seq)
        if full is None:
            continue
        controls = [x for x in map(_features, completion._cuts(seq)) if x is not None]
        if not controls:
            continue
        rows.extend([full] + controls)
        target.extend([1.] + [0.] * len(controls))
        pair = _paused_pair(seq) if augment else None
        original = .75 if pair is not None else 1.
        weight.extend([original] + [original / len(controls)] * len(controls))
        if pair is not None:
            rows.extend(pair)
            target.extend([1., 0.])
            weight.extend([.25, .25])
    if not rows:
        raise ValueError("No observable positive and control pairs")
    return dict(trees=_boost(np.stack(rows), np.array(target), np.array(weight)))


def score(model, seq):
    """Return an uncalibrated score for the observed prefix or None if insufficient."""
    row = _features(seq)
    if row is None:
        return None
    logit = 0.
    for node in model["trees"]:
        while isinstance(node, list):
            column, cutoff, left, right = node
            node = left if row[column] <= cutoff else right
        logit += node
    return float(completion._sigmoid(logit))


def resumed(seq):
    """Find an internal pause followed by fresh motion without bridging gaps."""
    if len(seq) < 13:
        return False
    width = np.linalg.norm(seq[:, 44] - seq[:, 47], axis=1)
    reliable = width[np.isfinite(width) & (width >= .05)]
    scale = np.median(reliable) if len(reliable) else .4
    hands = seq[:, :42].reshape(len(seq), 2, 21, 2)
    travel = np.linalg.norm(np.diff(hands, axis=0), axis=-1)
    speed = np.where(np.isfinite(travel), travel, -1.).max(axis=2)
    moving = speed >= .002 * scale
    quiet = (speed >= 0.) & ~moving
    idle = quiet.any(axis=1) & ~moving.any(axis=1)
    starts = np.flatnonzero(idle & ~np.r_[False, idle[:-1]])
    stops = np.flatnonzero(idle & ~np.r_[idle[1:], False]) + 1
    for start, stop in zip(starts, stops):
        # Require the same tracked hand before and after the quiet interval.
        # Require at least eight observed transitions after the pause.
        if not start or stop - start < 3 or stop + 8 >= len(seq):
            continue
        same = moving[start - 1] & quiet[start:stop].all(axis=0)
        # A stationary opposite hand cannot stand in for the moving side.
        continued = (speed[stop:] >= 0.).all(axis=0)
        if (same & moving[stop] & moving[stop + 1] & continued).any():
            return True
    return False
