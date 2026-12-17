"""Rebuild and compare KAN-103 locally. Persist aggregate discrepancies only."""
import argparse
from collections import Counter, defaultdict
import json
import tempfile
import os
from pathlib import Path
import platform

import numpy as np

import coreml_export as core
from coreml_export import (CONTRACT, TOLERANCE, classify, decision, prior,
                           recognition, stream_study, temporal)
from train import check, digest, encode, local, revision


def probes(tuning):
    """Fixed Slovo development controls, without any evaluation-partition sources."""
    for item, frames in tuning:
        check(item.part == "tuning")
        if item.label == temporal.BACKGROUND:
            yield "background", frames
            continue
        yield from prior.experiment.variants(frames, item.source)
        for key, clip in prior.probes(frames):
            if key in ("resumed", "pausedCut", "sevenEighths"):
                yield key, clip
        yield "terminalLoss", frames[:-3] + [None] * 3
        for count in (20, 21, 22):
            if len(frames) >= count:
                yield f"ticks{count}", frames[:count]
    yield "absent", [None] * 21
    yield "absent", []


def compare_numbers(metrics, key, reference, observed):
    source = np.asarray(reference, dtype=float)
    target = np.asarray(observed, dtype=float)
    check(source.shape == target.shape and np.isfinite(source).all() and np.isfinite(target).all())
    error = np.abs(source - target)
    metrics["count"][key] += int(error.size)
    metrics["maxAbsolute"][key] = max(metrics["maxAbsolute"][key], float(error.max()))
    metrics["outside"][key] += int((error > TOLERANCE).sum())


def check_policy(reference, model):
    check(reference["minimumTicks"] == CONTRACT["minimum"])
    check(reference["threshold"] == CONTRACT["previous"])
    check(model["threshold"] == CONTRACT["full"])
    check(model["resumeFloor"] == CONTRACT["resume"])


def decisions(pair, label):
    previous, current, resumed = pair
    passed = decision.decide(previous, CONTRACT["previous"], CONTRACT["minimum"]) not in decision.REJECTIONS
    return dict(admission=previous.baseline, identity=current.identity, resumed=resumed,
                previous=passed, useLowerCutoff=passed and resumed,
                resume=decision.decide(current, CONTRACT["resume"], CONTRACT["minimum"]),
                full=decision.decide(current, CONTRACT["full"], CONTRACT["minimum"]),
                final=label, rejection=label in decision.REJECTIONS)


def check_coverage(counts):
    # This suite is fixed to one source revision and one development cohort.
    check(dict(counts) == dict(costs=507517, identity=80050, v3=1088, v4=1088))


def compare(reference, model, predictor, tuning):
    check_policy(reference, model)
    groups = defaultdict(Counter)
    metrics = {key: Counter() for key in ("count", "maxAbsolute", "outside", "changes")}
    bank = [p for _, rows in core.prototypes(reference["baseline"]) for p in rows]
    for name, frames in probes(tuning):
        row = groups[name]
        row["count"] += 1
        expected = prior.evidence(reference, model["detector"], frames)
        observed = predictor.inspect(frames)
        original = prior.guarded(expected, model["threshold"], model["resumeFloor"],
                                 reference["threshold"], reference["minimumTicks"])
        old = decisions(expected, original)
        new = decisions(observed.evidence, classify(observed.evidence))
        for key in old:
            metrics["changes"][key] += int(old[key] != new[key])
        row["differentFinal"] += int(old["final"] != new["final"])
        for side, result in (("source", old), ("coreml", new)):
            if result["rejection"]:
                row[side + "_" + result["final"]] += 1
            else:
                row[side + "_emitted"] += 1
        desc = temporal._descriptor(frames)
        has_motion = desc is not None and desc[1] > 1e-6 and desc[2] != 0
        check((observed.costs is not None) == has_motion)
        check(has_motion or observed.scores is None)
        if observed.costs is not None:
            vec = desc[0]
            source = temporal._score(reference["baseline"]["prototypes"], desc)
            native = core.rank(predictor.cfg, observed.costs, desc[2])
            metrics["changes"]["nearest"] += int(source[0] != native[0])
            rules = predictor.cfg["thresholds"]
            for component, limit, key in ((1, "minimum_margin", "margin"), (3, "background_ratio", "background")):
                bound = rules[limit]
                before = source[component] <= bound if component == 1 else source[component] < bound
                after = native[component] <= bound if component == 1 else native[component] < bound
                metrics["changes"][key] += int(before != after)
            compare_numbers(metrics, "costs", [temporal._cost(vec, p) for p in bank], observed.costs)
            scores = recognition.score(reference["classifier"], decision.array(frames))
            check(bool(scores) == (observed.scores is not None))
            if scores:
                compare_numbers(metrics, "identity", list(scores.values()), observed.scores)
        for i, key in enumerate(("v3", "v4")):
            a, b = expected[i].ending, observed.evidence[i].ending
            metrics["changes"][key + "Support"] += int((a is None) != (b is None))
            if a is not None and b is not None:
                compare_numbers(metrics, key, a, b)

    expected_groups = {name: 128 for name in ("positive", "quarter", "half", "heldHalf", "threeQuarter",
                                              "stationary", "shuffled", "resumed", "pausedCut",
                                              "sevenEighths", "terminalLoss")}
    expected_groups.update(absent=2, background=50, ticks20=126, ticks21=126, ticks22=123)
    check({k: row["count"] for k, row in groups.items()} == expected_groups)
    check_coverage(metrics["count"])
    metrics["groups"] = groups
    metrics["pass"] = not any(metrics["changes"].values()) and not any(metrics["outside"].values())
    return metrics


def faults(bundle, pin):
    """Exercise the public failure path with isolated copies of the real payload."""
    with tempfile.TemporaryDirectory(dir=bundle.parent) as path:
        bad = Path(path)
        for name in (*core.FILES, "manifest.json"):
            if name != "Ending.mlmodel":
                (bad / name).write_bytes((bundle / name).read_bytes())
        check(core.available(bad, pin) is None)
        tree = (bundle / "Ending.mlmodel").read_bytes()
        (bad / "Ending.mlmodel").write_bytes(tree[:-1])
        check(core.available(bad, pin) is None)
        (bad / "Ending.mlmodel").write_bytes(tree)
        check(core.available(bad, "0" * 64) is None)
        # A freshly hashed package with the wrong label order or schema must
        # still fail independently of its internal checksum agreement.
        cfg = json.loads((bad / "adapter.json").read_bytes())
        cfg["labels"].reverse()
        manifest = json.loads((bad / "manifest.json").read_bytes())
        (bad / "adapter.json").write_bytes(encode(cfg))
        manifest["files"]["adapter.json"] = digest(encode(cfg))
        (bad / "manifest.json").write_bytes(encode(manifest))
        check(core.available(bad, digest(encode(manifest))) is None)
        manifest = json.loads((bundle / "manifest.json").read_bytes())
        (bad / "adapter.json").write_bytes((bundle / "adapter.json").read_bytes())
        manifest["contract"]["version"] += 1
        (bad / "manifest.json").write_bytes(encode(manifest))
        check(core.available(bad, digest(encode(manifest))) is None)


def run(v3, v4, entries, features, output):
    local(output.parent)
    output.mkdir(mode=0o700)
    local(output)
    reference, model = stream_study.load(v3, v4)
    _, tuning, overlap = prior.training_set(entries, features)
    bundle = output / "bundle"
    pin = core.export(bundle, reference, model)
    scorer = core.load(bundle, pin)
    faults(bundle, pin)
    stats = compare(reference, model, scorer, tuning)
    report = dict(contract=CONTRACT, bundleFaultChecks=5, manifestSHA=pin, stats=stats, screening=overlap,
                  revision=revision(), tolerance=TOLERANCE, machine=platform.machine(),
                  python=platform.python_version(), macOS=platform.mac_ver()[0],
                  runnerSHA=digest(Path(__file__).read_bytes()), featureSHA=prior.evaluate.FEATURES)
    raw = encode(report)
    (output / "report.json").write_bytes(raw)
    (output / "COMPLETE").write_bytes(digest(raw).encode())
    return stats["pass"]


if __name__ == "__main__":
    class Parser(argparse.ArgumentParser):
        def error(self, message):
            super().error("Expected private v3, v4, manifest, features and new output paths.")

    parser = Parser(description=__doc__)
    for name in ("v3", "v4", "entries", "features", "output"):
        parser.add_argument(name, type=Path)
    os.umask(0o077)
    try:
        passed = run(**vars(parser.parse_args()))
    except Exception:
        parser.exit(1, "Export or parity unavailable. Discard incomplete output and check inputs.\n")
    if not passed:
        parser.exit(2, "Parity differences recorded. Block model promotion.\n")
    print("Core ML CPU parity passed on the development suite.")
