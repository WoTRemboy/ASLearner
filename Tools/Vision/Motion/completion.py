"""Learn full-clip versus synthetic prefix evidence, without sign or timing labels."""
import numpy as np


def _features(seq):
    """Use adjacent visible points for motion. All spatial units are shoulder widths."""
    if len(seq) < 5:
        return None
    hands = seq[:, :42].reshape(len(seq), 2, 21, 2)
    # A body wrist may supply a missing side's transition, always body-to-body.
    # Require hand observations independently. A body-only clip is insufficient.
    wrists = seq[:, [46, 49], None, :]
    points = np.concatenate((hands, wrists), axis=2)
    delta = np.diff(points, axis=0)
    visible = np.isfinite(delta).all(axis=-1)
    hand_pairs = visible[..., :-1].any(axis=-1)
    if not hand_pairs.any():
        return None
    visible[..., -1] &= ~hand_pairs
    pairs = visible.sum(axis=-1)
    usable = pairs.max(axis=1) > 0
    if not usable[-1] or usable.sum() < 4:
        return None

    a, b = seq[:, 44], seq[:, 47]
    widths = np.linalg.norm(a - b, axis=1)
    valid = np.isfinite(widths) & (widths >= .05)
    scale, center = .4, np.array([.5, .5])
    if valid.any():
        scale = np.median(widths[valid])
        center = np.median((a[valid] + b[valid]) * .5, axis=0)

    # The faster side can change. Never subtract locations from different hands.
    movement = np.where(visible[..., None], delta, 0.) / scale
    speed = np.linalg.norm(movement, axis=-1).sum(axis=-1) / np.maximum(1, pairs)
    side = speed.argmax(axis=1)
    steps = np.flatnonzero(usable)
    v = speed[steps, side[steps]]
    if v.max() <= 1e-6:
        return None
    vertical = movement[..., 1].sum(axis=-1) / np.maximum(1, pairs)
    dy = vertical[steps, side[steps]]
    peak = max(.01, np.quantile(v, .9))
    # Short windows use the actual grid, excluding unavailable transitions.
    recent = steps >= len(seq) - 5
    approach = steps >= steps[v > 1e-6][-1] - 2
    approach &= v > 1e-6
    end = v[recent].mean()
    q = max(1, len(v) // 4)

    # Posture and return towards the initial hand level. Coordinate y increases down.
    # Only compare a joint's observations to its own initial and highest positions.
    final = visible[-1]
    track = (points[:, final] - center) / scale
    y = track[..., 1]
    first = y[np.isfinite(y).argmax(axis=0), np.arange(y.shape[1])]
    high = np.nanmin(y, axis=0)
    low = np.nanmax(y, axis=0)
    return np.array([
        v[-1] / peak, end / peak, v[approach].mean() / peak,
        v[:q].mean() / peak, v[-q:].mean() / peak, v.mean() / peak,
        dy[recent].mean() / peak, dy[-q:].mean() / peak, dy.mean() / peak,
        np.log1p(20 * peak), np.log1p(20 * end),
        np.median(y[-1]), np.min(y[-1]), np.median(np.abs(track[-1, :, 0])),
        np.median(y[-1] - first), np.median(np.abs(y[-1] - first)),
        np.max(y[-1] - high), np.max(low - y[-1]), np.max(low - high),
    ])


def _cuts(seq):
    for fraction in (1, 2, 3):
        n = (len(seq) * fraction + 3) // 4
        yield seq[:n]
        if fraction == 2 and np.isfinite(seq[n - 1, :42]).all(axis=1).any():
            # Synthetic tail uses no suffix coordinates or visibility information.
            tail = np.repeat(seq[n - 1:n], len(seq) - n, axis=0)
            yield np.concatenate((seq[:n], tail))


def fit(samples):
    """Fit ridge logistic regression. Give a clip and its combined controls equal weight."""
    rows, labels, weights = [], [], []
    for label, _, seq in samples:
        if label == "no_event":
            continue
        full = _features(seq)
        if full is None:
            continue
        controls = [x for x in map(_features, _cuts(seq)) if x is not None]
        if not controls:
            continue
        rows.extend([full] + controls)
        labels.extend([1.] + [0.] * len(controls))
        weights.extend([1.] + [1. / len(controls)] * len(controls))
    if not rows:
        raise ValueError("No observable full-clip and prefix pairs")
    w = np.array(weights) / sum(weights)
    mean = np.einsum("n,ni->i", w, rows)
    scale = np.maximum(.01, np.sqrt(np.einsum("n,ni->i", w, np.square(rows - mean))))
    x = np.column_stack((np.ones(len(rows)), np.clip((rows - mean) / scale, -4., 4.)))
    beta = np.zeros(x.shape[1])
    ridge = np.diag([0.] + [.01] * len(mean))
    for _ in range(20):
        p = _sigmoid(np.einsum("ni,i->n", x, beta))
        gradient = np.einsum("ni,n->i", x, w * (p - labels)) + ridge.diagonal() * beta
        hessian = np.einsum("ni,n,nj->ij", x, w * p * (1 - p), x) + ridge
        step = np.linalg.solve(hessian, gradient)
        beta -= step
        if np.max(np.abs(step)) < 1e-8:
            break
    return dict(mean=mean.tolist(), scale=scale.tolist(), weights=beta.tolist())


def _sigmoid(x):
    return 1. / (1. + np.exp(-np.clip(x, -40., 40.)))


def score(model, seq):
    """Higher means more full-clip-like. This is an uncalibrated proxy."""
    row = _features(seq)
    if row is None:
        return None
    x = np.clip((row - model["mean"]) / model["scale"], -4., 4.)
    beta = model["weights"]
    return float(_sigmoid(beta[0] + np.dot(x, beta[1:])))
