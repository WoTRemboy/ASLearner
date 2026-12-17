"""Paired offline replay of the frozen KAN-144 retention rule and retry variants."""
import argparse
import os
import platform
from collections import Counter, defaultdict
from pathlib import Path

import numpy as np

import retry
import stream
import stream_study as base
from train import check, digest, revision, save


POLICIES = ("retain", "fast", "extended")
PINS = {
    "stream.py": "78e323a8087abbca7ed755bc39a32fa2fd2a0c2fd4fc46aa4966a8b2bc942b1f",
    "stream_study.py": "d12361b1069184e6101cb2ef991912d7734aacaff86dc594579d777461b2f6a9",
}


def fixtures(positives, index, partner):
    """Perturb only the replay inputs. Boundaries stay with the evaluator."""
    for name, (frames, windows) in base.fixtures(positives, index, partner):
        yield name, (frames, windows)
        if name == "full":
            trial, = windows
            mid = trial.cut(.5)
            # Match the rapid retry's wait inside one uninterrupted source.
            for key, noisy in (("pause4", False), ("noisyPause4", True)):
                pivot = frames[mid - 1]
                wait = [base.jitter(pivot, t) if noisy else pivot for t in range(4)]
                clip = frames[:mid] + wait + frames[mid:]
                yield key, (clip, [trial._replace(pause=4, end=trial.end + 4, stop=len(clip))])
            # Remove hand evidence three quiet ticks into the confirmation.
            lost = frames.copy()
            tick = trial.end + 2
            if lost[tick] is not None:
                lost[tick] = [None] * 42 + list(lost[tick][42:])
            yield "handLoss", (lost, windows)
        if len(windows) == 2:
            left, right = windows
            gap = left.stop - left.end
            kind = name[:-len(str(gap))]
            pivot = frames[left.end - 1]
            for delta in (-1, 1):
                wait = [pivot] * (gap + delta)
                clip = frames[:left.end] + wait + frames[left.stop:]
                yield kind + str(len(wait)), (clip, [
                    left._replace(stop=left.stop + delta),
                    right._replace(start=right.start + delta, end=right.end + delta, stop=len(clip))])
            noisy = frames.copy()
            noisy[left.end:left.stop] = [base.jitter(pivot, t) for t in range(gap)]
            yield name + "Noise", (noisy, windows)


def replay(score, frames):
    """Share immutable prefix scores, never policy state or knowledge of the splice."""
    retain = stream.Stream(score, retain_ticks=stream.RETAIN)
    candidates = (retry.Retry(score), retry.Retry(score, extended=True))
    calls = []
    for frame in frames:
        calls.extend(e._replace(policy="retain") for e in retain.push(frame) if e.policy == "settled")
        for detector in candidates:
            calls.extend(detector.push(frame))
    return calls


def summarize(name, group):
    results = {}
    successes = {}
    for policy in POLICIES:
        control = name if name in base.CONTROLS else None
        if name == "handLoss":
            # Event timing is one-based. An earlier decision cannot count as
            # a recovery from lost observations.
            before = during = 0
            successes[policy] = []
            for calls, (trial,) in group:
                times = [e.tick for e in calls if e.policy == policy]
                loss = trial.end + 3
                before += any(t < loss for t in times)
                after = any(t >= loss for t in times)
                during += after
                successes[policy].append(not after)
            results[policy] = dict(trials=len(group), beforeLoss=before, fromLoss=during)
        else:
            results[policy], successes[policy] = base.summarize(group, policy, control)
    results["paired"] = {p: base.prior.changes(successes["retain"], successes[p])
                         for p in POLICIES[1:]}
    return results


def compare(score, tuning):
    check(tuning and all(r.part == "tuning" for r, _ in tuning))
    positives = [(r.label, seq) for r, seq in tuning if r.label != base.BACKGROUND]
    background = [f for r, seq in tuning if r.label == base.BACKGROUND for f in seq]
    check(len({k for k, _ in positives}) >= 2 and background)
    pairs = base.partners(positives)
    groups = defaultdict(list)
    for index in range(len(positives)):
        for key, (frames, windows) in fixtures(positives, index, pairs[index]):
            groups[key].append((replay(score, frames), windows))
    trials = {name: summarize(name, group) for name, group in groups.items()}
    counts = Counter(e.policy for e in replay(score, background))
    return dict(trials=trials, backgroundTicks=len(background),
                backgroundEvents={p: counts[p] for p in POLICIES})


def run(manifest, folder, v3, v4):
    sources = {path.name: digest(path.read_bytes())
               for path in map(Path, (__file__, retry.__file__, stream.__file__, base.__file__))}
    check(all(sources[k] == v for k, v in PINS.items()))
    reference, model = base.load(v3, v4)
    _, tuning, screen = base.prior.training_set(manifest, folder)
    check(sum(r.label == base.BACKGROUND for r, _ in tuning) == 50)
    check(len({r.signer for r, _ in tuning}) == 37)
    vote = base.scorer(reference, model)
    try:
        metrics = compare(vote, tuning)
    finally:
        vote.cache_clear()
    # Verify the retained comparator before reporting candidate results.
    expected = dict(full=44, same4=0, different4=0, same14=38, different14=11,
                    pause8=49, pause12=49, pause16=45, pause24=8, gap=40, jitter=40)
    check(all(metrics["trials"][k]["retain"]["clean"] == n for k, n in expected.items()))
    params = dict(version=1, provisional=True, reference=base.prior.REFERENCE,
                  detector=base.CHECKPOINT, stepMs=40, settle=stream.SETTLE,
                  retain=stream.RETAIN, fast=retry.FAST, extended=retry.EXTENDED,
                  limit=stream.LIMIT, grace=base.GRACE)
    metrics.update(screening=screen, python=platform.python_version(), numpy=np.__version__,
                   machine=platform.machine(), revision=revision(), sourceSHA=sources,
                   featureSHA=base.prior.evaluate.FEATURES, cohortSHA=base.prior.COHORT,
                   splitSHA=base.prior.SPLIT, provisional=True)
    return params, metrics


if __name__ == "__main__":
    class Parser(argparse.ArgumentParser):
        def error(self, message):
            super().error("Expected a manifest, sequences, v3, v4 and a new output directory.")

    parser = Parser(description=__doc__)
    for key in ("manifest", "sequences", "reference", "candidate", "output"):
        parser.add_argument(key, type=Path)
    args = parser.parse_args()
    os.umask(0o077)
    try:
        config, report = run(args.manifest, args.sequences, args.reference, args.candidate)
        save(args.output, config, report)
        print("Saved aggregate retry results.")
    except (OSError, ValueError, TypeError, KeyError, LookupError, ArithmeticError):
        parser.exit(1, "Retry replay stopped. Verify private inputs and discard incomplete output.")
