"""Private isolated-clip classifier for slovo-vision-2d-v1.

The caller owns partition validation, evidence gates and abstention. Scores
rank source labels only. Keep the checkpoint private: it includes transformed
training examples even though source and signer identifiers are omitted.
"""
import numpy as np


def _norm(points):
    return np.linalg.norm(points, axis=-1)


def _mean(values, axis):
    mask = np.isfinite(values)
    count = mask.sum(axis=axis)
    total = np.where(mask, values, 0.).sum(axis=axis)
    return np.divide(total, count, out=np.full_like(total, np.nan), where=count > 0)


def _pool(values, levels=(1, 3, 6)):
    """Soft bins overlap by half a bin on each side, retaining real gap times."""
    n = len(values)
    x = values.reshape(n, -1)
    phase = (np.arange(n) + .5) / n
    weights = np.concatenate([
        np.maximum(0., 1. - np.abs(phase * k - np.arange(k)[:, None] - .5))
        if k > 1 else np.ones((1, n)) for k in levels
    ])
    count = np.einsum("ij,jk->ik", weights, np.isfinite(x))
    total = np.einsum("ij,jk->ik", weights, np.nan_to_num(x))
    return np.divide(total, count, out=np.full_like(total, np.nan), where=count > .1).ravel()


def _summary(x):
    """Observed centre, variation and range without filling unseen joints."""
    centre = _mean(x, 0)
    spread = np.sqrt(_mean((x - centre) ** 2, 0))
    return np.r_[centre.ravel(), spread.ravel(),
                 np.fmin.reduce(x).ravel(), np.fmax.reduce(x).ravel()]


def _motion(points):
    # Subtract same-source neighbours before pooling. Missing endpoints mask
    # both signed velocity and travel, even for an isolated missing joint.
    delta = np.clip(10. * np.diff(points, axis=0), -1., 1.)
    return _pool(np.concatenate([delta, abs(delta)], axis=-1), (1, 3, 5))


def _features(seq):
    seq = np.asarray(seq, dtype=float)
    if seq.ndim != 3 or seq.shape[1:] != (59, 2):
        raise ValueError("Expected T x 59 x 2 landmarks")
    seq = np.where(np.isfinite(seq).all(axis=-1, keepdims=True), seq, np.nan)
    if len(seq) < 2 or not np.isfinite(seq[:, (0, 21), :]).any():
        return None

    shoulders = seq[:, (44, 47)]
    width = _norm(shoulders[:, 0] - shoulders[:, 1])
    valid = width >= .05
    centre = np.median(shoulders[valid].mean(axis=1), axis=0) if valid.any() else .5
    scale = np.median(width[valid]) if valid.any() else .4
    body = np.clip((seq - centre) / scale, -3., 3.)
    hands = body[:, :42].reshape(-1, 2, 21, 2)
    wrist = hands[:, :, 0]
    tips = hands[:, :, 4::4]
    knuckles = hands[:, :, (5, 9, 13, 17)]
    palm = _mean(knuckles, 2)
    # Vision's body wrists and elbows survive some hand detector dropouts.
    arms = body[:, (46, 49, 45, 48)]
    path = np.concatenate([wrist, palm, _mean(tips, 2), arms], axis=1)
    offset = palm[:, 0] - palm[:, 1]
    nose = body[:, 42:43]
    relative = np.c_[offset, _norm(offset), _norm(palm - nose),
                     _norm(palm - arms[:, 2:]), _norm(wrist - nose)]
    location = np.r_[_pool(path), _summary(path), _pool(relative, (1, 3)),
                     _summary(relative)]
    motion = _motion(np.concatenate([wrist, arms[:, :2], hands[:, :, 9]], axis=1))

    # Retain direction in image axes as well as rotation-invariant finger
    # relations. Bound foreshortened palms to avoid magnifying detector noise.
    unit = np.clip(_mean(_norm(knuckles - wrist[:, :, None]), 2), .09, .5)
    local = np.clip((hands - wrist[:, :, None]) / unit[:, :, None, None], -3., 3.)
    orientation = _pool(local[:, :, (2, 4, 5, 8, 9, 12, 16, 17, 20)], (1, 3))
    finger = local[:, :, 4::4]
    shape = np.concatenate([_norm(finger), _norm(finger - local[:, :, 1::4]),
                            _norm(finger[:, :, 1:] - finger[:, :, :1]),
                            _norm(np.diff(finger, axis=2))], axis=2)
    shape = np.r_[_pool(shape, (1, 3)), _summary(shape)]
    return location, motion, orientation, shape


# Separate block normalization keeps a large set of correlated fingertips
# from overwhelming location. All moments are fitted on training clips only.
_WEIGHTS = (.35, .18, .27, .20)


def _embed(x, mean, scale):
    z = np.clip((x - mean) / scale, -3., 3.)
    z = np.nan_to_num(z)
    return z / np.maximum(np.linalg.norm(z, axis=1, keepdims=True), .1)


def _kernel(x, y, y_norm):
    similarity = np.dot(x, y.T)
    # A global linear term and two radial bandwidths support both shared
    # class structure and local variants. Missing blocks can have zero norm.
    distance = np.maximum((x * x).sum(1)[:, None] + y_norm - 2. * similarity, 0.)
    return .25 * similarity + .5 * np.exp(-distance) + .25 * np.exp(-2.5 * distance)


def fit(samples):
    """Fit one-vs-all kernel ridge regression on positive training clips."""
    examples = []
    for label, _, seq in samples:
        if label != "no_event":
            blocks = _features(seq)
            if blocks is not None:
                examples.append((label, blocks))
    labels = sorted({label for label, _ in examples})
    if len(labels) < 2:
        raise ValueError("Need at least two observable source classes")
    means, scales, vectors = [], [], []
    for weight, block in zip(_WEIGHTS, zip(*(features for _, features in examples))):
        x = np.stack(block)
        mean = np.nan_to_num(_mean(x, 0))
        scale = np.sqrt(np.nan_to_num(_mean((x - mean) ** 2, 0)) + .05 ** 2)
        means.append(mean.tolist())
        scales.append(scale.tolist())
        vectors.append(np.sqrt(weight) * _embed(x, mean, scale))
    x = np.concatenate(vectors, axis=1).round(7)
    targets = np.eye(len(labels))[[labels.index(label) for label, _ in examples]]
    k = _kernel(x, x, (x * x).sum(1))
    coefficients = np.linalg.solve(k + .12 * np.eye(len(x)), targets)
    return dict(labels=labels, means=means, scales=scales,
                vectors=x.tolist(), coefficients=coefficients.tolist())


def prepare(model):
    """Convert JSON lists once for repeated scoring."""
    vectors = np.asarray(model["vectors"])
    return dict(labels=model["labels"],
                means=list(map(np.asarray, model["means"])),
                scales=list(map(np.asarray, model["scales"])),
                vectors=vectors, squared_norm=(vectors * vectors).sum(1),
                coefficients=np.asarray(model["coefficients"]))


def score(model, seq):
    blocks = _features(seq)
    if blocks is None:
        return {}
    if not isinstance(model["vectors"], np.ndarray):
        model = prepare(model)
    x = np.concatenate([
        np.sqrt(w) * _embed(block[None], mean, scale)
        for w, block, mean, scale in zip(_WEIGHTS, blocks, model["means"], model["scales"])
    ], axis=1)
    kernel = _kernel(x.round(7), model["vectors"], model["squared_norm"])
    values = np.dot(kernel, model["coefficients"])
    return dict(zip(model["labels"], values[0].tolist()))
