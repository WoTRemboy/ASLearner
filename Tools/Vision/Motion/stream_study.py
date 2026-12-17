"""Paired causal replay of synthetic streams with the pinned KAN-143 detector."""
import argparse
import json
import math
import os
import platform
from collections import Counter
from functools import lru_cache
from pathlib import Path
from typing import NamedTuple

import numpy as np

import endpoint_study as prior
import recognition
import stream
from decision import REJECTIONS
from stream import Stream, Vote, POLICIES
from temporal import BACKGROUND
from train import check, digest, local, read, revision, save, unique

CHECKPOINT = "37d03a99ba33fd2f5d7827a73d9ff2696e308764238d029c1c402f6f18153f42"
GRACE = 14
CONTROLS = {"half", "late", "last", "held", "lost"}
SHORT_WAIT = 10
VARIANTS = (*POLICIES, "short", "retain")


def jitter(frame, tick):
    """Small deterministic hand tracking errors on synthetic quiet ticks."""
    if frame is None:
        return None
    def shift(value, direction):
        return min(1., max(0., value + direction * .0008))
    return [p if i >= 42 or p is None else
            (shift(p[0], (-1) ** (i + tick)), shift(p[1], (-1) ** (i // 2 + tick // 2)))
            for i, p in enumerate(frame)]


def load(v3, v4):
    reference, _ = prior.frozen(v3)
    local(v4)
    blob = read(v4 / "checkpoint.json", 2 << 20)
    check(digest(blob) == CHECKPOINT)
    model = json.loads(blob, object_pairs_hook=unique)
    check(model["referenceSHA"] == prior.REFERENCE)
    report = read(v4 / "report.json", 2 << 20)
    check(read(v4 / "COMPLETE", 64) == digest(report).encode())
    evidence = json.loads(report, object_pairs_hook=unique)
    check(evidence["checkpointSHA"] == CHECKPOINT)
    for module in (prior, prior.endpoint):
        path = Path(module.__file__)
        check(digest(path.read_bytes()) == evidence["sourceSHA"][path.name])
    reference["classifier"] = recognition.prepare(reference["classifier"])
    return reference, model


def scorer(ref, model):
    # A benchmark-only cache of immutable inputs. Each Stream keeps bounded state.
    @lru_cache(maxsize=2048)
    def vote(frames):
        if len(frames) < ref["minimumTicks"]:
            return Vote(None, None)
        pair = prior.evidence(ref, model["detector"], frames)
        label = prior.guarded(pair, model["threshold"], model["resumeFloor"],
                              ref["threshold"], ref["minimumTicks"])
        if pair[1].ending is None or not math.isfinite(pair[1].ending):
            return Vote(None, None)
        identity = pair[1].identity
        return Vote(identity if identity not in REJECTIONS else None,
                    label if label not in REJECTIONS else None)
    return vote


class Trial(NamedTuple):
    label: str
    start: int
    length: int
    pause: int
    end: int
    stop: int

    def cut(self, fraction):
        n = math.ceil(self.length * fraction)
        added = self.pause if n > (self.length + 1) // 2 else 0
        return self.start + n - 1 + added


def partners(positives):
    """Use every recording once in each position with different source labels."""
    order = sorted(range(len(positives)), key=lambda i: positives[i][0])
    step = max(Counter(label for label, _ in positives).values())
    check(step * 2 <= len(order))
    return dict(zip(order, order[step:] + order[:step]))


def fixtures(positives, index, other_index):
    """Splice outside the detector. Each yielded trial is an independent session."""
    label, src = positives[index]
    other = positives[other_index]
    check(other[0] != label)
    lead = [src[0]] * (8 + index % 9)
    start = len(lead) + 1
    n = len(src)
    mid = (n + 1) // 2
    check(n >= 6)

    def trial(clip, pause=0):
        end = len(lead) + len(clip)
        frames = lead + clip + [clip[-1]] * GRACE
        return frames, [Trial(label, start, n, pause, end, len(frames))]

    yield "full", trial(src)
    noisy, windows = trial(src)
    noisy[-GRACE:] = [jitter(src[-1], j) for j in range(GRACE)]
    yield "jitter", (noisy, windows)
    for length in (8, 12, 16, 24):
        yield "pause" + str(length), trial(src[:mid] + [src[mid - 1]] * length + src[mid:], length)
    for key, fraction in (("half", .5), ("late", .75), ("last", .875)):
        yield key, trial(src[:math.ceil(n * fraction)])
    yield "held", trial(src[:mid] + [src[mid - 1]] * (n - mid))
    yield "gap", trial(src[:mid] + [None] + src[mid + 1:])
    yield "lost", trial(src[:-3] + [None] * 3)
    for gap in (4, GRACE):
        for kind, (target, following) in (("same", (label, src)), ("different", other)):
            left = lead + src + [src[-1]] * gap
            joined = left + following + [following[-1]] * GRACE
            windows = [Trial(label, start, n, 0, len(lead) + n, len(left)),
                       Trial(target, len(left) + 1, len(following), 0, len(left) + len(following), len(joined))]
            yield kind + str(gap), (joined, windows)


def replay(score, frames):
    """Each configuration runs from identical ticks with independent state."""
    primary = Stream(score)
    alternatives = (("short", Stream(score, SHORT_WAIT)), ("retain", Stream(score, retain_ticks=stream.RETAIN)))
    calls = []
    for frame in frames:
        calls.extend(primary.push(frame))
        for name, detector in alternatives:
            calls.extend(e._replace(policy=name) for e in detector.push(frame) if e.policy == "settled")
    return calls


def outcome(events, trial, fraction=.75):
    """Use the first emission in the disjoint time window. Never credit a correction."""
    calls = [e for e in events if trial.start <= e.tick <= trial.stop]
    if not calls:
        return "miss", 0, None
    first = calls[0]
    if first.tick <= trial.cut(fraction):
        result = "early"
    elif first.label != trial.label:
        result = "wrong"
    else:
        result = "match"
    return result, len(calls) - 1, first.tick - trial.end


def quantile(offsets, q):
    if not offsets:
        return None
    return sorted(offsets)[math.ceil(len(offsets) * q) - 1]


def summarize(trials, policy, control=None):
    rows = Counter()
    lag = []
    hits = []
    for calls, windows in trials:
        events = [e for e in calls if e.policy == policy]
        rows["trials"] += 1
        rows["any"] += bool(events)
        if control:
            rows["events"] += len(events)
            if control == "lost":
                loss = windows[0].end - 2
                rows["beforeLoss"] += any(e.tick < loss for e in events)
                during = any(e.tick >= loss for e in events)
                rows["duringLoss"] += during
                hits.append(not during)
            else:
                hits.append(not events)
            continue
        rows["stray"] += sum(e.tick < windows[0].start for e in events)
        clean = len(events) == len(windows)
        for index, trial in enumerate(windows):
            key, extra, delta = outcome(events, trial)
            rows[key] += 1
            if len(windows) == 2 and key == "match" and not extra:
                rows["second" if index else "first"] += 1
            rows["extra"] += extra
            clean &= key == "match"
            if key == "match":
                lag.append(delta)
            rows["matchAfterSevenEighths"] += outcome(events, trial, .875)[0] == "match"
            rows["matchAfterEnd"] += outcome(events, trial, 1.)[0] == "match"
            if trial.pause:
                middle = trial.cut(.5)
                rows["duringPause"] += any(middle <= e.tick <= middle + trial.pause for e in events)
                rows["afterRestart"] += any(middle + trial.pause < e.tick <= trial.cut(.75) for e in events)
        hits.append(clean)
    if control:
        keys = ["trials", "any", "events"]
        if control == "lost":
            keys.extend(("beforeLoss", "duringLoss"))
        return {k: rows[k] for k in keys}, hits
    result = {k: rows[k] for k in ("trials", "any", "stray", "match", "wrong", "early", "miss", "extra",
                                   "matchAfterSevenEighths", "matchAfterEnd", "duringPause", "afterRestart")}
    if trials and len(trials[0][1]) == 2:
        result.update(first=rows["first"], second=rows["second"])
    result.update(clean=sum(hits), p50=quantile(lag, .50), p95=quantile(lag, .95))
    return result, hits


def compare(score, tuning):
    check(tuning and all(row.part == "tuning" for row, _ in tuning))
    positives = [(r.label, seq) for r, seq in tuning if r.label != BACKGROUND]
    background = [frame for r, seq in tuning if r.label == BACKGROUND for frame in seq]
    check(len({label for label, _ in positives}) >= 2 and background)
    trials = {}
    other = partners(positives)
    observable = Counter()
    for i, (_, src) in enumerate(positives):
        for key, fraction in (("half", .5), ("late", .75), ("last", .875), ("full", 1.)):
            pose = src[math.ceil(len(src) * fraction) - 1]
            observable[key] += stream.speeds(pose, pose, .4) != (None, None)
        for name, (frames, windows) in fixtures(positives, i, other[i]):
            calls = replay(score, frames)
            trials.setdefault(name, []).append((calls, windows))
    results = {}
    for name, group in trials.items():
        data = {p: summarize(group, p, name if name in CONTROLS else None) for p in VARIANTS}
        results[name] = {p: report for p, (report, _) in data.items()}
        results[name]["paired"] = prior.changes(data["first"][1], data["settled"][1])
        results[name]["retention"] = prior.changes(data["settled"][1], data["retain"][1])
    counts = Counter(e.policy for e in replay(score, background))
    return dict(trials=results, visiblePivots=dict(observable), backgroundTicks=len(background),
                backgroundEvents={p: counts[p] for p in VARIANTS})


def run(manifest, folder, v3, v4):
    reference, model = load(v3, v4)
    _, tuning, screen = prior.training_set(manifest, folder)
    check(sum(r.label == BACKGROUND for r, _ in tuning) == 50)
    check(len({r.signer for r, _ in tuning}) == 37)
    vote = scorer(reference, model)
    try:
        metrics = compare(vote, tuning)
    finally:
        vote.cache_clear()
    params = dict(version=1, detector=CHECKPOINT, reference=prior.REFERENCE, stepMs=40,
                  onset=stream.ONSET, rest=stream.REST, settle=stream.SETTLE, limit=stream.LIMIT,
                  grace=GRACE, shortWait=SHORT_WAIT, retain=stream.RETAIN, provisional=True)
    metrics.update(screening=screen, python=platform.python_version(), numpy=np.__version__,
                   machine=platform.machine(), revision=revision(), featureSHA=prior.evaluate.FEATURES,
                   sourceSHA={path.name: digest(path.read_bytes())
                              for path in (Path(__file__), Path(stream.__file__))})
    return params, metrics


if __name__ == "__main__":
    class Parser(argparse.ArgumentParser):
        def error(self, message):
            super().error("Expected a manifest, sequences, v3, v4 and fresh output directory.")

    parser = Parser(description=__doc__)
    for key in ("manifest", "sequences", "reference", "candidate", "output"):
        parser.add_argument(key, type=Path)
    args = parser.parse_args()
    os.umask(0o077)
    try:
        configuration, report = run(args.manifest, args.sequences, args.reference, args.candidate)
        save(args.output, configuration, report)
        print("Saved aggregate stream results.")
    except (OSError, ValueError, TypeError, LookupError, ArithmeticError):
        parser.exit(1, "Stream replay stopped. Check private inputs and discard incomplete output.\n")
