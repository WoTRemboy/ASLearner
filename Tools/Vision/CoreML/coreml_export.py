"""Offline Core ML scorer for the private frozen KAN-143 research model."""
import json
from typing import NamedTuple
import sys
from pathlib import Path

import coremltools as ct
import numpy as np
from coremltools.models import datatypes
from coremltools.models.neural_network import NeuralNetworkBuilder
from coremltools.models.tree_ensemble import TreeEnsembleRegressor

sys.path.insert(0, str(Path(__file__).resolve().parents[1] / "Motion"))
import stream
import stream_study
import endpoint_study as prior
import recognition
import completion
import decision
import endpoint
import temporal
from train import check, digest, encode, local, read, unique

LABEL_SHA = "19633125f9113a94e8cf9f5e01bbf44bc30fc01d1b2a7fda2744f183a846e4e6"
BASELINE_SHA = "1c3b62a8568ab4719ca2f14ae0495df5a254f720a5910e2e81c426f297683210"
CONTRACT = dict(version=1, stepMS=40, minimum=21, previous=.43, full=.55, resume=.45,
                v2=BASELINE_SHA, v3=prior.REFERENCE, v4=stream_study.CHECKPOINT,
                labels=LABEL_SHA, coremltools="8.3.0", numpy="2.0.2", units="CPU_ONLY")
INPUTS = dict(positions=(1, 180), visible=(1, 180), embedding=(1, 1000), movement=(1, 19))
OUTPUTS = dict(costs=(317, 1), identities=(1, 50), previous=(1, 1))
FILES = ("Scores.mlmodel", "Ending.mlmodel", "adapter.json")
TOLERANCE = 2e-5


def prototypes(baseline):
    """Stable label order, one class mean followed by its style references."""
    for label in sorted(baseline["prototypes"]):
        item = baseline["prototypes"][label]
        yield label, [item["mean"], *item["styles"]]


def scores(reference):
    def features(shapes):
        return [(k, datatypes.Array(*v)) for k, v in shapes.items()]

    graph = NeuralNetworkBuilder(features(INPUTS), features(OUTPUTS),
                                 disable_rank5_shape_mapping=True, use_float_arraytype=True)

    def constant(name, value):
        graph.add_load_constant_nd(name, name, np.asarray(value, dtype=np.float32), value.shape)

    def product(name, a, b):
        graph.add_multiply_broadcastable(name, [a, b], name)

    def matmul(name, source, matrix, bias=None):
        graph.add_batched_mat_mul(name, [source], name, weight_matrix_rows=matrix.shape[0],
                                  weight_matrix_columns=matrix.shape[1], W=matrix.astype(np.float32),
                                  bias=None if bias is None else bias.astype(np.float32))

    # Compare only jointly observed descriptor coordinates. The visibility
    # coordinates themselves are always present, so every denominator is positive.
    bank = np.array([row for _, rows in prototypes(reference["baseline"]) for row in rows], dtype=float)
    check(bank.shape == (317, 180))
    constant("bank", np.nan_to_num(bank))
    constant("weights", np.isfinite(bank) * np.tile(temporal.WEIGHTS, 12))
    graph.add_subtract_broadcastable("diff", ["positions", "bank"], "diff")
    product("joint", "weights", "visible")
    product("square", "diff", "diff")
    product("weighted", "joint", "square")
    graph.add_reduce_sum("error", "weighted", "error", axes=[1])
    graph.add_reduce_sum("mass", "joint", "mass", axes=[1])
    graph.add_divide_broadcastable("costs", ["error", "mass"], "costs")

    model = reference["classifier"]
    matmul("similarity", "embedding", model["vectors"].T)
    graph.add_reduce_sumsquare("norm", "embedding", "norm", axes=[1])
    constant("trainNorm", model["squared_norm"][None, :])
    graph.add_add_broadcastable("norms", ["norm", "trainNorm"], "norms")
    graph.add_activation("twice", "LINEAR", "similarity", "twice", [2., 0.])
    graph.add_subtract_broadcastable("delta", ["norms", "twice"], "delta")
    graph.add_activation("distance", "RELU", "delta", "distance")
    graph.add_unary("near", "distance", "near", "exp", scale=-1.)
    graph.add_unary("far", "distance", "far", "exp", scale=-2.5)
    graph.add_elementwise("sum", ["similarity", "near", "near", "far"], "sum", "ADD")
    matmul("identities", "sum", .25 * model["coefficients"])

    beta = np.asarray(reference["detector"]["weights"])
    matmul("logit", "movement", beta[1:, None], beta[:1])
    graph.add_clip("bounded", "logit", "bounded", -40., 40.)
    graph.add_activation("previous", "SIGMOID", "bounded", "previous")
    return graph.spec


def ending(detector):
    """Rank each feature against its ordered, double-precision cutoffs.

    x <= cutoff[i] iff searchsorted(cutoffs, x, side='left') <= i.
    Each integer rank remains exact even if Core ML narrows the input.
    """
    cuts = [set() for _ in range(65)]

    def collect(node):
        if isinstance(node, list):
            feature, value, left, right = node
            cuts[feature].add(value)
            collect(left)
            collect(right)

    for root in detector["trees"]:
        collect(root)
    cuts = [sorted(c) for c in cuts]
    tree = TreeEnsembleRegressor([("ranks", datatypes.Array(65))], "value")
    tree.set_default_prediction_value(0.)

    def visit(index, node, number=0):
        if isinstance(node, list):
            feature, value, left, right = node
            yes, no = 2 * number + 1, 2 * number + 2
            tree.add_branch_node(index, number, feature, cuts[feature].index(value),
                                 "BranchOnValueLessThanEqual", yes, no)
            visit(index, left, yes)
            visit(index, right, no)
        else:
            tree.add_leaf_node(index, number, node)

    for i, root in enumerate(detector["trees"]):
        visit(i, root)
    return tree.spec, cuts


def toolchain():
    check(ct.__version__ == CONTRACT["coremltools"] and np.__version__ == CONTRACT["numpy"])


def source_digests():
    return {p.name: digest(p.read_bytes()) for p in
            (Path(m.__file__) for m in (stream, stream_study, temporal, recognition, completion,
                                        endpoint, decision, prior, sys.modules[__name__]))}


def export(folder, reference, model):
    """Call only after stream_study.load has authenticated both local checkpoints."""
    toolchain()
    local(folder.parent)
    classifier = reference["classifier"]
    baseline = reference["baseline"]
    check(digest(encode(baseline)) == BASELINE_SHA)
    check(digest(encode(classifier["labels"])) == LABEL_SHA)
    check(classifier["labels"] == baseline["labels"])
    check(digest(encode(model)) == stream_study.CHECKPOINT)
    head, cuts = ending(model["detector"])
    cfg = dict(labels=classifier["labels"], counts={k: len(rows) for k, rows in prototypes(baseline)},
               means=[a.tolist() for a in classifier["means"]], scales=[a.tolist() for a in classifier["scales"]],
               center=reference["detector"]["mean"], spread=reference["detector"]["scale"],
               thresholds=baseline["thresholds"], cuts=cuts)
    payloads = (scores(reference).SerializeToString(deterministic=True),
                head.SerializeToString(deterministic=True), encode(cfg))
    folder.mkdir(mode=0o700)
    local(folder)
    hashes = {}
    for filename, payload in zip(FILES, payloads):
        (folder / filename).write_bytes(payload)
        hashes[filename] = digest(payload)
    manifest = encode(dict(contract=CONTRACT, sources=source_digests(), files=hashes))
    (folder / "manifest.json").write_bytes(manifest)
    return digest(manifest)


def verify(folder, trusted_sha):
    """Trust comes from a separately pinned digest, never from the bundle itself."""
    local(folder)
    check({p.name for p in folder.iterdir()} == {*FILES, "manifest.json"})
    raw = read(folder / "manifest.json", 32 << 10)
    check(digest(raw) == trusted_sha)
    manifest = json.loads(raw, object_pairs_hook=unique)
    check(manifest["contract"] == CONTRACT and manifest["sources"] == source_digests())
    check(set(manifest["files"]) == set(FILES))
    data = []
    for name, limit in zip(FILES, (5 << 20, 128 << 10, 256 << 10)):
        payload = read(folder / name, limit)
        check(digest(payload) == manifest["files"][name])
        data.append(payload)
    cfg = json.loads(data.pop(), object_pairs_hook=unique)
    check(digest(encode(cfg["labels"])) == LABEL_SHA)
    check(set(cfg["counts"]) == {*cfg["labels"], temporal.BACKGROUND})
    check(all(type(n) is int and n >= 2 for n in cfg["counts"].values()))
    check(sum(cfg["counts"].values()) == OUTPUTS["costs"][0])
    check(len(cfg["cuts"]) == 65 and all(c == sorted(set(c)) for c in cfg["cuts"]))
    check(cfg["thresholds"] == dict(background_ratio=1.5, maximum_roughness=.08, minimum_margin=0.))
    for key in ("means", "scales"):
        check(list(map(len, cfg[key])) == [352, 216, 144, 288])
        cfg[key] = [np.asarray(v, dtype=float) for v in cfg[key]]
    check(len(cfg["center"]) == len(cfg["spread"]) == 19)
    for v in [*cfg["means"], *cfg["scales"], cfg["center"], cfg["spread"], *cfg["cuts"]]:
        check(np.isfinite(v).all())
    check(all((v > 0).all() for v in cfg["scales"]) and min(cfg["spread"]) > 0)
    return data, cfg


def check_arrays(items, shapes, dtype):
    check(len(items) == len(shapes))
    check({f.name: tuple(f.type.multiArrayType.shape) for f in items} == shapes)
    check(all(f.type.WhichOneof("Type") == "multiArrayType" and f.type.multiArrayType.dataType == dtype
              for f in items))


def load(folder, trusted_sha):
    toolchain()
    payloads, cfg = verify(folder, trusted_sha)
    # Compile exactly the bytes checked above. Do not reopen untrusted file paths.
    specs = [ct.proto.Model_pb2.Model.FromString(b) for b in payloads]
    check(specs[0].WhichOneof("Type") == "neuralNetwork")
    check(specs[1].WhichOneof("Type") == "treeEnsembleRegressor")
    array = ct.proto.FeatureTypes_pb2.ArrayFeatureType
    check_arrays(specs[0].description.input, INPUTS, array.FLOAT32)
    check_arrays(specs[0].description.output, OUTPUTS, array.FLOAT32)
    check_arrays(specs[1].description.input, {"ranks": (65,)}, array.DOUBLE)
    output = specs[1].description.output
    check(len(output) == 1 and output[0].name == "value" and output[0].type.WhichOneof("Type") == "doubleType")
    return Predictor(cfg, *(ct.models.MLModel(s, compute_units=ct.ComputeUnit.CPU_ONLY) for s in specs))


def available(folder, trusted_sha):
    """An unavailable model yields no evidence. Callers must stay ungraded."""
    try:
        return load(folder, trusted_sha)
    except Exception:
        return None


def embedding(cfg, seq):
    blocks = recognition._features(seq)
    if blocks is None:
        return None
    normalized = [np.sqrt(weight) * recognition._embed(block[None], mean, scale)
                  for weight, block, mean, scale in
                  zip(recognition._WEIGHTS, blocks, cfg["means"], cfg["scales"])]
    return np.concatenate(normalized, axis=1).round(7)


def rank(cfg, costs, roughness):
    """Restore the frozen v2 global and two-nearest signer rule."""
    start = 0
    ranked = []
    for label, n in sorted(cfg["counts"].items()):
        mean, *styles = costs[start:start + n].tolist()
        start += n
        nearest = sorted(styles)[:2]
        if label == temporal.BACKGROUND:
            background = nearest[0]
        else:
            ranked.append((.30 * mean + .50 * nearest[0] + .20 * sum(nearest) / len(nearest), label))
    (best, label), (runner_up, _) = sorted(ranked)[:2]
    return label, (runner_up - best) / max(runner_up, 1e-9), roughness, background / max(best, 1e-9)


def classify(evidence):
    return prior.guarded(evidence, CONTRACT["full"], CONTRACT["resume"],
                         CONTRACT["previous"], CONTRACT["minimum"])


def ranks(cuts, row):
    check(row.shape == (65,) and np.isfinite(row).all())
    return np.array([np.searchsorted(c, x, side="left") for c, x in zip(cuts, row)], dtype=np.float64)


class Trace(NamedTuple):
    evidence: tuple
    costs: object = None
    scores: object = None


class Predictor:
    def __init__(self, cfg, net, trees):
        self.cfg, self.net, self.trees = cfg, net, trees

    def predict(self, frames):
        """Return no evidence on malformed input or runtime failure."""
        try:
            return classify(self.inspect(frames).evidence)
        except Exception:
            return None

    def inspect(self, frames):
        check(0 <= len(frames) <= 256)
        frames = [stream._snapshot(frame) for frame in frames]
        desc = temporal._descriptor(frames)
        if desc is None or desc[1] <= 1e-6 or desc[2] == 0:
            label = temporal.INSUFFICIENT if desc is None else temporal.UNKNOWN
            item = decision.Evidence(label, label, None, len(frames))
            return Trace((item, item, False))

        seq = decision.array(frames)
        vec = np.asarray(desc[0], dtype=float)[None, :]
        x = embedding(self.cfg, seq)
        row = endpoint._features(seq)
        movement = np.zeros((1, 19)) if row is None else np.clip(
            (row[None, :19] - self.cfg["center"]) / self.cfg["spread"], -4., 4.)
        values = dict(positions=np.nan_to_num(vec), visible=np.isfinite(vec), movement=movement,
                      embedding=x if x is not None else np.zeros(INPUTS["embedding"]))
        out = self.net.predict({k: v.astype(np.float32) for k, v in values.items()})
        for k, shape in OUTPUTS.items():
            check(out[k].shape == shape and np.isfinite(out[k]).all())
        costs, scores = out["costs"][:, 0], out["identities"][0] if x is not None else None
        check(costs.min() >= 0 and 0 <= out["previous"].item() <= 1)
        raw = rank(self.cfg, costs, desc[2])
        label = temporal._decide(raw, **self.cfg["thresholds"])
        identity = label
        if label not in decision.REJECTIONS:
            if scores is None:
                identity = temporal.INSUFFICIENT
            else:
                first, second = np.argsort(scores)[-2:][::-1]
                identity = self.cfg["labels"][first] if scores[first] > scores[second] else temporal.UNKNOWN
        old = decision.Evidence(label, identity, None, len(frames))
        current = old
        resumed = False
        if label not in decision.REJECTIONS and scores is not None and row is not None:
            old = old._replace(ending=out["previous"].item())
            # On a tied identity the reference keeps the v3 trace, skips
            # v4 inference and still rejects the attempt.
            current = old
            if identity not in decision.REJECTIONS:
                logit = self.trees.predict({"ranks": ranks(self.cfg["cuts"], row)})["value"]
                check(np.isfinite(logit))
                current = old._replace(ending=float(completion._sigmoid(logit)))
            resumed = endpoint.resumed(seq)
        return Trace((old, current, resumed), costs, scores)
